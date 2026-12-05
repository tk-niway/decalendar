import Foundation
import Observation

/// 予定の書き込み。`CalendarStore` が準拠し、テストでは偽物に差し替える。
protocol CalendarWriting: AnyObject {
    func eventExists(_ ref: EventRef) -> Bool
    func createEvent(_ values: EventValues, calendarID: String) throws
    func updateEvent(_ ref: EventRef, with values: EventValues, span: EventSpan) throws
    func deleteEvent(_ ref: EventRef, span: EventSpan) throws
}

/// 予定のポップオーバー(一覧・詳細・入力フォーム)に何を出しているか、フォームの入力値、確認の状態、エラーの文言を持つ。
/// ポップオーバーは `presentation` に合わせて開閉する(状態が主、ポップオーバーは従)。
@Observable
final class EventEditor {
    enum Content: Equatable {
        case dayList(Date)
        case detail(CalendarEvent)
        case form(EventForm)
    }

    struct Presentation: Equatable {
        var content: Content
        var anchor: PopoverAnchor
    }

    /// ポップオーバーの中の確認の帯。
    enum Confirmation: Equatable {
        /// 変更を破棄しますか。
        case discard
        /// 繰り返しの予定の保存で、どの予定を変更するか。
        case saveSpan
        case delete(isRecurring: Bool)
    }

    enum SaveResult: Equatable {
        case saved(createdCalendarID: String?)
        case needsSpan
        case failed
        case invalid
    }

    static let saveFailedMessage = String(localized: "保存できませんでした")
    static let deleteFailedMessage = String(localized: "削除できませんでした")
    static let openCalendarFailedMessage = String(localized: "カレンダーを開けませんでした")

    /// 今出しているもの。代入のたびに(同じ値でも)`onPresentationChange` を呼ぶ。
    private(set) var presentation: Presentation? {
        didSet { onPresentationChange?() }
    }
    private(set) var confirmation: Confirmation?
    private(set) var errorMessage: String?

    @ObservationIgnored var onPresentationChange: (() -> Void)?
    /// 壁紙に戻ったときに取っておいたフォーム(下書き)。1 つだけ。
    @ObservationIgnored private var suspendedForm: Presentation?

    var isFormOpen: Bool {
        if case .form = presentation?.content { return true }
        return false
    }

    var form: EventForm? {
        if case .form(let form) = presentation?.content { return form }
        return nil
    }

    /// 入力の途中で、まだ保存していない下書きがあるか。
    /// 表示中のフォームの変更と、壁紙に戻ったときに取っておいたフォームの変更の、両方を見る
    /// (取っておいた下書きは `form` が nil なので、`form` だけを見ると見逃す)。
    var hasUnsavedDraft: Bool {
        if form?.isDirty == true { return true }
        if case .form(let suspended)? = suspendedForm?.content { return suspended.isDirty }
        return false
    }

    var contentKind: EventInteractionRules.ContentKind? {
        switch presentation?.content {
        case .dayList: .dayList
        case .detail: .detail
        case .form: .form
        case nil: nil
        }
    }

    // MARK: - 開く

    func showDayList(_ day: Date, anchor: PopoverAnchor) {
        show(Presentation(content: .dayList(day), anchor: anchor))
    }

    /// 一覧から開いたときは、一覧のアンカーを引き継ぐ。
    func showDetail(_ event: CalendarEvent, anchor: PopoverAnchor) {
        var anchor = anchor
        if let current = presentation, case .dayList = current.content {
            anchor = current.anchor
        }
        show(Presentation(content: .detail(event), anchor: anchor))
    }

    func openNew(_ draft: EventDraft, anchor: PopoverAnchor) {
        let form = EventForm(mode: .new, draft: draft, original: draft)
        show(Presentation(content: .form(form), anchor: anchor))
    }

    /// 詳細から編集のフォームに切り替える。
    func beginEdit() {
        guard let current = presentation, case .detail(let event) = current.content,
              event.editRestriction == .none else { return }
        let draft = EventFormLogic.draft(from: event)
        let form = EventForm(mode: .edit(event), draft: draft, original: draft)
        show(Presentation(content: .form(form), anchor: current.anchor))
    }

    private func show(_ new: Presentation) {
        confirmation = nil
        errorMessage = nil
        presentation = new
    }

    // MARK: - 入力

    func setTitle(_ title: String) {
        updateForm { $0.draft.title = title }
    }

    func setAllDay(_ isAllDay: Bool) {
        updateForm { $0 = EventFormLogic.settingAllDay(isAllDay, in: $0) }
    }

    func setStart(_ start: Date) {
        updateForm { $0.draft = EventFormLogic.settingStart(start, in: $0.draft) }
    }

    func setEnd(_ end: Date) {
        updateForm { $0.draft.end = end }
    }

    func setCalendarID(_ id: String?) {
        updateForm { $0.draft.calendarID = id }
    }

    func setLocation(_ location: String) {
        updateForm { $0.draft.location = location }
    }

    func setNotes(_ notes: String) {
        updateForm { $0.draft.notes = notes }
    }

    /// 候補の変化による選び直し。利用者の変更として数えない(変えていなければ `original` も合わせる)。
    func setCalendarIDAutomatically(_ id: String?) {
        updateForm(clearsError: false) { form in
            let isUnchanged = form.draft.calendarID == form.original.calendarID
            form.draft.calendarID = id
            if isUnchanged { form.original.calendarID = id }
        }
    }

    private func updateForm(clearsError: Bool = true, _ change: (inout EventForm) -> Void) {
        guard var current = presentation, case .form(var form) = current.content else { return }
        change(&form)
        current.content = .form(form)
        if clearsError { errorMessage = nil }
        presentation = current
    }

    // MARK: - 保存

    /// 保存する。繰り返しの予定の編集では、書き込まずに範囲の選択を出す(`.needsSpan`)。
    func requestSave(validation: EventFormLogic.Validation, using writer: CalendarWriting) -> SaveResult {
        guard let form, validation.canSave else { return .invalid }
        if case .edit(let event) = form.mode, event.isRecurring {
            confirmation = .saveSpan
            return .needsSpan
        }
        return write(form, span: .thisEvent, using: writer)
    }

    /// 繰り返しの予定の範囲を選んで保存する。nil はキャンセル(フォームに戻る)。
    /// 検証が通らなければ書き込まない(`.invalid`)。
    func chooseSaveSpan(_ span: EventSpan?, validation: EventFormLogic.Validation, using writer: CalendarWriting) -> SaveResult? {
        guard confirmation == .saveSpan, let form else { return nil }
        confirmation = nil
        guard let span else { return nil }
        guard validation.canSave else { return .invalid }
        return write(form, span: span, using: writer)
    }

    private func write(_ form: EventForm, span: EventSpan, using writer: CalendarWriting) -> SaveResult {
        let values = EventFormLogic.normalized(form.draft)
        do {
            switch form.mode {
            case .new:
                guard let calendarID = form.draft.calendarID else { return fail(Self.saveFailedMessage) }
                try writer.createEvent(values, calendarID: calendarID)
                finishWriting()
                return .saved(createdCalendarID: calendarID)
            case .edit(let event):
                try writer.updateEvent(event.ref, with: values, span: span)
                finishWriting()
                return .saved(createdCalendarID: nil)
            }
        } catch {
            return fail(Self.saveFailedMessage)
        }
    }

    private func fail(_ message: String) -> SaveResult {
        errorMessage = message
        return .failed
    }

    private func finishWriting() {
        confirmation = nil
        errorMessage = nil
        presentation = nil
    }

    // MARK: - 削除

    func requestDelete() {
        guard let current = presentation, case .detail(let event) = current.content,
              event.editRestriction == .none else { return }
        errorMessage = nil
        confirmation = .delete(isRecurring: event.isRecurring)
    }

    /// 削除を確定する。nil はキャンセル(詳細に戻る)。失敗したら詳細に戻して文言を出す。
    func confirmDelete(span: EventSpan?, using writer: CalendarWriting) {
        guard case .delete = confirmation, let current = presentation, case .detail(let event) = current.content else { return }
        confirmation = nil
        guard let span else { return }
        do {
            try writer.deleteEvent(event.ref, span: event.isRecurring ? span : .thisEvent)
            finishWriting()
        } catch {
            errorMessage = Self.deleteFailedMessage
        }
    }

    // MARK: - カレンダーで開く

    /// 開こうとした予定の詳細を、まだ出しているときだけ、カレンダーを開けなかった文言を出す(詳細は閉じない)。
    func showOpenFailure(for event: CalendarEvent) {
        guard case .detail(let current) = presentation?.content,
              current.occurrenceKey == event.occurrenceKey else { return }
        errorMessage = Self.openCalendarFailedMessage
    }

    // MARK: - キャンセル

    /// 変更がなければ閉じる(編集は詳細に戻る)。あれば破棄の確認を出す。
    func requestCancel() {
        guard let form else { return }
        if form.isDirty {
            confirmation = .discard
        } else {
            closeForm(form)
        }
    }

    func resolveDiscard(_ discard: Bool) {
        guard confirmation == .discard, let form else { return }
        confirmation = nil
        if discard { closeForm(form) }
    }

    /// 編集は元の予定の詳細に戻る(元の予定が見つからないときと新規は閉じる)。
    private func closeForm(_ form: EventForm) {
        guard let current = presentation else { return }
        confirmation = nil
        errorMessage = nil
        if case .edit(let event) = form.mode, !form.isOriginalMissing {
            presentation = Presentation(content: .detail(event), anchor: current.anchor)
        } else {
            presentation = nil
        }
    }

    /// ポップオーバーを閉じる。
    func dismiss() {
        confirmation = nil
        errorMessage = nil
        presentation = nil
    }

    /// 利用者がポップオーバーの外をクリックして閉じたとき。詳細・一覧なら閉じ、フォームなら何もしない。
    func popoverClosedByUser() {
        switch contentKind {
        case .dayList, .detail: dismiss()
        case .form, nil: break
        }
    }

    /// Esc。何か処理したら true、何も出していなければ false。
    @discardableResult
    func handleEscape() -> Bool {
        if confirmation != nil {
            confirmation = nil
            return true
        }
        switch contentKind {
        case .form:
            requestCancel()
            return true
        case .detail, .dayList:
            dismiss()
            return true
        case nil:
            return false
        }
    }

    // MARK: - 下書き

    /// 壁紙に戻るとき。フォームなら下書きとして取っておき、ポップオーバーを閉じる。
    /// 何も出していなければ何もしない(下書きは残る)。
    func suspend() {
        guard let current = presentation else { return }
        if case .form = current.content {
            suspendedForm = current
        }
        confirmation = nil
        errorMessage = nil
        presentation = nil
    }

    /// 最前面に出したとき、下書きのフォームを開き直す。
    /// すでに何か出していれば何もしない(下書きは残す)。開けない下書きは捨てる。
    func resume(
        canEdit: Bool,
        writer: CalendarWriting,
        events: [CalendarEvent],
        reconcileCalendar: (String?) -> String?
    ) {
        guard presentation == nil, var draft = suspendedForm, case .form(var form) = draft.content else { return }
        guard canEdit else {
            suspendedForm = nil
            return
        }
        switch form.mode {
        case .edit(let event):
            guard writer.eventExists(event.ref) else {
                suspendedForm = nil
                return
            }
        case .new:
            let id = reconcileCalendar(form.draft.calendarID)
            let isUnchanged = form.draft.calendarID == form.original.calendarID
            form.draft.calendarID = id
            if isUnchanged { form.original.calendarID = id }
        }
        draft.content = .form(form)
        suspendedForm = nil
        show(draft)
        // 下書きの間に変わった元の予定を、最新の値に差し替える。
        storeDidReload(events: events, using: writer)
    }

    // MARK: - 表示の更新

    /// 予定を読み込み直したとき。詳細は最新の値に差し替え(なければ閉じる)、
    /// 編集のフォームは元の予定を差し替える(入力と変更の判定の基準は変えない)。
    /// 編集のフォームの元の予定が一覧になくても、EventKit にまだあれば(月送りで期間外に出ただけなど)「見つからない」とはしない。
    /// 開始時刻が変わって `id` が変わったときは、アンカーも新しい `id` に付け替える。
    func storeDidReload(events: [CalendarEvent], using writer: CalendarWriting) {
        guard var current = presentation else { return }
        switch current.content {
        case .dayList:
            return
        case .detail(let event):
            guard let latest = events.first(where: { $0.occurrenceKey == event.occurrenceKey }) else {
                dismiss()
                return
            }
            guard latest != event else { return }
            current.content = .detail(latest)
            current.anchor = Self.anchor(current.anchor, following: event, to: latest)
        case .form(var form):
            guard case .edit(let event) = form.mode else { return }
            if let latest = events.first(where: { $0.occurrenceKey == event.occurrenceKey }) {
                guard latest != event || form.isOriginalMissing else { return }
                form.mode = .edit(latest)
                form.isOriginalMissing = false
                current.anchor = Self.anchor(current.anchor, following: event, to: latest)
            } else {
                let isMissing = !writer.eventExists(event.ref)
                guard form.isOriginalMissing != isMissing else { return }
                form.isOriginalMissing = isMissing
            }
            current.content = .form(form)
        }
        presentation = current
    }

    /// 予定の `id` が変わったとき、その予定の行をアンカーにしていれば、新しい `id` に付け替える。
    private static func anchor(_ anchor: PopoverAnchor, following old: CalendarEvent, to new: CalendarEvent) -> PopoverAnchor {
        guard old.id != new.id else { return anchor }
        switch anchor {
        case .mainEvent(let id, let day) where id == old.id: return .mainEvent(id: new.id, day: day)
        case .upcomingEvent(let id, let day) where id == old.id: return .upcomingEvent(id: new.id, day: day)
        default: return anchor
        }
    }
}
