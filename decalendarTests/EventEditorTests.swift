import Foundation
import Testing
@testable import decalendar

nonisolated private func dec(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
    TestDate.make(2026, 12, day, hour, minute)
}

private let day = dec(3)
private let valid = EventFormLogic.Validation(canSave: true, message: nil)

private func newDraft(title: String = "会議", calendarID: String? = "work") -> EventDraft {
    EventDraft(title: title, isAllDay: false, start: dec(3, 15), end: dec(3, 16), calendarID: calendarID, location: "", notes: "")
}

private func plainEvent(id: String = "e1", title: String = "打ち合わせ") -> CalendarEvent {
    makeEvent(title, dec(3, 15), dec(3, 16), calendarID: "work", id: id)
}

private func recurringEvent(occurrence: Date = dec(3, 15), id: String = "r1") -> CalendarEvent {
    makeEvent("定例", dec(3, 15), dec(3, 16), calendarID: "work", id: id, itemID: "series", recurring: true, occurrenceDate: occurrence)
}

/// 変更の回数を数えるための入れ物。
private final class Counter {
    var value = 0
}

struct EventEditorTests {
    private let writer = FakeCalendarWriter()
    private let editor = EventEditor()

    private func openEdit(_ event: CalendarEvent) {
        editor.showDetail(event, anchor: .mainEvent(id: event.id, day: day))
        editor.beginEdit()
    }

    // MARK: - 開く

    @Test("一覧から詳細に切り替えても、アンカーは一覧のまま")
    func detailFromListKeepsAnchor() {
        editor.showDayList(day, anchor: .more(day))
        editor.showDetail(plainEvent(), anchor: .mainEvent(id: "e1", day: day))
        #expect(editor.presentation?.anchor == .more(day))
        #expect(editor.contentKind == .detail)
    }

    @Test("同じ詳細を 2 回出しても、値は同じで、変更の通知は 2 回")
    func showDetailTwice() {
        let counter = Counter()
        editor.onPresentationChange = { counter.value += 1 }
        let event = plainEvent()
        editor.showDetail(event, anchor: .mainEvent(id: "e1", day: day))
        let first = editor.presentation
        editor.showDetail(event, anchor: .mainEvent(id: "e1", day: day))
        #expect(editor.presentation == first)
        #expect(counter.value == 2)
    }

    @Test("編集できない予定では編集に入れない")
    func cannotEditRestricted() {
        let event = makeEvent("休日", dec(3, 15), dec(3, 16), restriction: .readOnlyCalendar)
        editor.showDetail(event, anchor: .plusButton)
        editor.beginEdit()
        #expect(editor.contentKind == .detail)
    }

    // MARK: - キャンセルと Esc

    @Test("変更のない編集をキャンセルすると詳細に戻る")
    func cancelUnchangedEdit() {
        let event = plainEvent()
        openEdit(event)
        editor.requestCancel()
        #expect(editor.presentation?.content == .detail(event))
        #expect(editor.presentation?.anchor == .mainEvent(id: "e1", day: day))
    }

    @Test("変更のない新規をキャンセルすると閉じる")
    func cancelUnchangedNew() {
        editor.openNew(newDraft(), anchor: .plusButton)
        editor.requestCancel()
        #expect(editor.presentation == nil)
    }

    @Test("変更のあるフォームをキャンセルすると破棄の確認が出て、破棄で閉じる")
    func cancelDirtyThenDiscard() {
        let event = plainEvent()
        openEdit(event)
        editor.setTitle("変えた")
        editor.requestCancel()
        #expect(editor.confirmation == .discard)
        editor.resolveDiscard(true)
        #expect(editor.confirmation == nil)
        #expect(editor.presentation?.content == .detail(event))
    }

    @Test("破棄しないを選ぶと、帯だけ閉じて入力は残る")
    func keepEditing() {
        openEdit(plainEvent())
        editor.setTitle("変えた")
        editor.requestCancel()
        editor.resolveDiscard(false)
        #expect(editor.confirmation == nil)
        #expect(editor.form?.draft.title == "変えた")
    }

    @Test("新規の破棄で閉じる")
    func discardNew() {
        editor.openNew(newDraft(), anchor: .plusButton)
        editor.setTitle("変えた")
        editor.requestCancel()
        editor.resolveDiscard(true)
        #expect(editor.presentation == nil)
    }

    @Test("Esc は、確認の帯、フォーム、詳細の順に閉じ、何もなければ false")
    func escapeOrder() {
        let event = plainEvent()
        openEdit(event)
        editor.setTitle("変えた")

        #expect(editor.handleEscape())             // フォーム → 破棄の確認
        #expect(editor.confirmation == .discard)
        #expect(editor.handleEscape())             // 確認の帯を閉じる
        #expect(editor.confirmation == nil)
        #expect(editor.isFormOpen)
        editor.setTitle(event.title)
        #expect(editor.handleEscape())             // 変更なし → 詳細に戻る
        #expect(editor.contentKind == .detail)
        #expect(editor.handleEscape())             // 詳細 → 閉じる
        #expect(editor.presentation == nil)
        #expect(editor.handleEscape() == false)
    }

    @Test("Esc で削除の確認を閉じると詳細に戻る")
    func escapeDeleteConfirmation() {
        editor.showDetail(plainEvent(), anchor: .plusButton)
        editor.requestDelete()
        #expect(editor.handleEscape())
        #expect(editor.confirmation == nil)
        #expect(editor.contentKind == .detail)
    }

    @Test("外のクリックで閉じるのは、詳細と一覧だけ")
    func popoverClosedByUser() {
        editor.showDetail(plainEvent(), anchor: .plusButton)
        editor.popoverClosedByUser()
        #expect(editor.presentation == nil)

        editor.showDayList(day, anchor: .more(day))
        editor.popoverClosedByUser()
        #expect(editor.presentation == nil)

        editor.openNew(newDraft(), anchor: .plusButton)
        editor.popoverClosedByUser()
        #expect(editor.isFormOpen)
    }

    // MARK: - 保存

    @Test("新規の保存は、正規化した値と選んだカレンダーで書き込んで閉じる")
    func saveNew() {
        editor.openNew(newDraft(title: "  会議 "), anchor: .plusButton)
        let result = editor.requestSave(validation: valid, using: writer)
        #expect(result == .saved(createdCalendarID: "work"))
        #expect(editor.presentation == nil)
        let expected = EventFormLogic.normalized(newDraft(title: "会議"))
        #expect(writer.calls == [.create(expected, calendarID: "work")])
        #expect(expected.title == "会議")
    }

    @Test("繰り返しでない予定の保存は thisEvent")
    func saveNonRecurring() {
        let event = plainEvent()
        openEdit(event)
        editor.setTitle("変えた")
        let result = editor.requestSave(validation: valid, using: writer)
        #expect(result == .saved(createdCalendarID: nil))
        #expect(editor.presentation == nil)
        guard case .update(let ref, let values, let span)? = writer.calls.first else {
            Issue.record("update が呼ばれていない")
            return
        }
        #expect(ref == event.ref)
        #expect(values.title == "変えた")
        #expect(span == .thisEvent)
    }

    @Test("繰り返しの予定の保存は、範囲を選ぶまで書き込まない")
    func saveRecurring() {
        openEdit(recurringEvent())
        editor.setTitle("変えた")
        #expect(editor.requestSave(validation: valid, using: writer) == .needsSpan)
        #expect(editor.confirmation == .saveSpan)
        #expect(writer.calls.isEmpty)

        let result = editor.chooseSaveSpan(.futureEvents, validation: valid, using: writer)
        #expect(result == .saved(createdCalendarID: nil))
        #expect(editor.confirmation == nil)
        #expect(editor.presentation == nil)
        guard case .update(_, _, let span)? = writer.calls.first else {
            Issue.record("update が呼ばれていない")
            return
        }
        #expect(span == .futureEvents)
    }

    @Test("範囲の選択をキャンセルすると、フォームに戻り、書き込まない")
    func cancelSpan() {
        openEdit(recurringEvent())
        editor.setTitle("変えた")
        _ = editor.requestSave(validation: valid, using: writer)
        #expect(editor.chooseSaveSpan(nil, validation: valid, using: writer) == nil)
        #expect(editor.confirmation == nil)
        #expect(editor.isFormOpen)
        #expect(writer.calls.isEmpty)
    }

    @Test("範囲を選んだ保存が失敗すると、帯は消え、文言が出て、入力は残る")
    func spanSaveFails() {
        openEdit(recurringEvent())
        editor.setTitle("変えた")
        _ = editor.requestSave(validation: valid, using: writer)
        writer.shouldThrow = true
        #expect(editor.chooseSaveSpan(.thisEvent, validation: valid, using: writer) == .failed)
        #expect(editor.confirmation == nil)
        #expect(editor.errorMessage == "保存できませんでした")
        #expect(editor.form?.draft.title == "変えた")
    }

    @Test("保存が失敗すると、文言が出て入力は残り、入力を変えると文言が消える")
    func saveFails() {
        editor.openNew(newDraft(), anchor: .plusButton)
        writer.shouldThrow = true
        #expect(editor.requestSave(validation: valid, using: writer) == .failed)
        #expect(editor.errorMessage == "保存できませんでした")
        #expect(editor.isFormOpen)
        #expect(editor.form?.draft.title == "会議")
        editor.setTitle("会議2")
        #expect(editor.errorMessage == nil)
    }

    @Test("検証が通らなければ書き込まない")
    func invalid() {
        editor.openNew(newDraft(title: ""), anchor: .plusButton)
        let result = editor.requestSave(validation: .init(canSave: false, message: nil), using: writer)
        #expect(result == .invalid)
        #expect(writer.calls.isEmpty)
        #expect(editor.isFormOpen)
    }

    // MARK: - カレンダーの自動の選び直し

    @Test("自動の選び直しは、変更として数えない")
    func automaticCalendarIsNotDirty() {
        editor.openNew(newDraft(calendarID: "gone"), anchor: .plusButton)
        editor.setCalendarIDAutomatically("home")
        #expect(editor.form?.draft.calendarID == "home")
        #expect(editor.form?.isDirty == false)
    }

    @Test("利用者がカレンダーを変えた後の自動の選び直しでは、変更のまま")
    func automaticCalendarKeepsDirty() {
        editor.openNew(newDraft(calendarID: "work"), anchor: .plusButton)
        editor.setCalendarID("home")
        editor.setCalendarIDAutomatically("other")
        #expect(editor.form?.isDirty == true)
    }

    // MARK: - 削除

    @Test("繰り返しでない予定の削除は、確認の後に thisEvent で消して閉じる")
    func deleteNonRecurring() {
        let event = plainEvent()
        editor.showDetail(event, anchor: .plusButton)
        editor.requestDelete()
        #expect(editor.confirmation == .delete(isRecurring: false))
        editor.confirmDelete(span: .thisEvent, using: writer)
        #expect(writer.calls == [.delete(event.ref, .thisEvent)])
        #expect(editor.presentation == nil)
    }

    @Test("削除をキャンセルすると、詳細のまま")
    func deleteCancel() {
        editor.showDetail(plainEvent(), anchor: .plusButton)
        editor.requestDelete()
        editor.confirmDelete(span: nil, using: writer)
        #expect(editor.confirmation == nil)
        #expect(editor.contentKind == .detail)
        #expect(writer.calls.isEmpty)
    }

    @Test("繰り返しの予定の削除は、選んだ範囲がそのまま渡る", arguments: [EventSpan.thisEvent, .futureEvents])
    func deleteRecurring(span: EventSpan) {
        let event = recurringEvent()
        editor.showDetail(event, anchor: .plusButton)
        editor.requestDelete()
        #expect(editor.confirmation == .delete(isRecurring: true))
        editor.confirmDelete(span: span, using: writer)
        #expect(writer.calls == [.delete(event.ref, span)])
    }

    @Test("削除が失敗すると、詳細に戻って文言が出る")
    func deleteFails() {
        editor.showDetail(plainEvent(), anchor: .plusButton)
        editor.requestDelete()
        writer.shouldThrow = true
        editor.confirmDelete(span: .thisEvent, using: writer)
        #expect(editor.contentKind == .detail)
        #expect(editor.confirmation == nil)
        #expect(editor.errorMessage == "削除できませんでした")
    }

    // MARK: - 下書き

    private func resume(canEdit: Bool = true, calendarID: String? = nil, events: [CalendarEvent] = []) {
        editor.resume(canEdit: canEdit, writer: writer, events: events, reconcileCalendar: { calendarID ?? $0 })
    }

    @Test("フォームを suspend すると閉じ、確認の帯と文言は消え、resume で同じ入力・同じアンカーで戻る")
    func suspendAndResume() {
        editor.openNew(newDraft(title: "下書き"), anchor: .weekColumn(day))
        editor.setTitle("下書き2")
        editor.requestCancel()
        #expect(editor.confirmation == .discard)
        let form = editor.form

        editor.suspend()
        #expect(editor.presentation == nil)
        #expect(editor.confirmation == nil)
        #expect(editor.errorMessage == nil)

        resume()
        #expect(editor.form == form)
        #expect(editor.presentation?.anchor == .weekColumn(day))
    }

    @Test("hasUnsavedDraft: フォームなし、変更なしは false、変更ありは true")
    func hasUnsavedDraftBasics() {
        #expect(!editor.hasUnsavedDraft)
        editor.openNew(newDraft(), anchor: .plusButton)
        #expect(!editor.hasUnsavedDraft)
        editor.setTitle("変更")
        #expect(editor.hasUnsavedDraft)
    }

    @Test("hasUnsavedDraft: 変更ありのまま壁紙表示に戻ると、form は nil でも true。resume の後も同じ")
    func hasUnsavedDraftWhenSuspended() {
        editor.openNew(newDraft(), anchor: .plusButton)
        editor.setTitle("変更")
        editor.suspend()
        #expect(editor.form == nil)
        #expect(editor.hasUnsavedDraft)
        resume()
        #expect(editor.form != nil)
        #expect(editor.hasUnsavedDraft)
    }

    @Test("hasUnsavedDraft: 変更なしのまま壁紙表示に戻ると false。resume の後も false")
    func hasUnsavedDraftWhenSuspendedUnchanged() {
        editor.openNew(newDraft(), anchor: .plusButton)
        editor.suspend()
        #expect(!editor.hasUnsavedDraft)
        resume()
        #expect(!editor.hasUnsavedDraft)
    }

    @Test("hasUnsavedDraft: 破棄した後、保存した後は false")
    func hasUnsavedDraftAfterDiscardAndSave() {
        editor.openNew(newDraft(), anchor: .plusButton)
        editor.setTitle("変更")
        editor.requestCancel()
        editor.resolveDiscard(true)
        #expect(!editor.hasUnsavedDraft)

        editor.openNew(newDraft(), anchor: .plusButton)
        editor.setTitle("変更")
        let result = editor.requestSave(validation: valid, using: writer)
        #expect(result == .saved(createdCalendarID: "work"))
        #expect(!editor.hasUnsavedDraft)
    }

    @Test("suspend を 2 回呼んでも下書きは消えない")
    func suspendTwice() {
        editor.openNew(newDraft(), anchor: .plusButton)
        editor.suspend()
        editor.suspend()
        resume()
        #expect(editor.isFormOpen)
    }

    @Test("下書きがあって何も出していない状態で suspend しても、下書きが残る")
    func suspendWhenEmpty() {
        editor.openNew(newDraft(title: "下書き"), anchor: .plusButton)
        editor.suspend()
        #expect(editor.presentation == nil)
        editor.suspend()   // 何も出していない状態
        resume()
        #expect(editor.form?.draft.title == "下書き")
    }

    @Test("詳細・一覧の suspend は、resume しても何も開かない")
    func suspendDetail() {
        editor.showDetail(plainEvent(), anchor: .plusButton)
        editor.suspend()
        resume()
        #expect(editor.presentation == nil)

        editor.showDayList(day, anchor: .more(day))
        editor.suspend()
        resume()
        #expect(editor.presentation == nil)
    }

    @Test("下書きがある状態で詳細を開いて suspend しても、下書きは残る")
    func draftSurvivesDetailSuspend() {
        editor.openNew(newDraft(title: "下書き"), anchor: .plusButton)
        editor.suspend()
        editor.showDetail(plainEvent(), anchor: .plusButton)
        editor.suspend()
        resume()
        #expect(editor.form?.draft.title == "下書き")
    }

    @Test("resume の時点で何か出していれば何も変えず、下書きは残る")
    func resumeWhileShowing() {
        editor.openNew(newDraft(title: "下書き"), anchor: .plusButton)
        editor.suspend()
        editor.openNew(newDraft(title: "別のフォーム"), anchor: .plusButton)
        resume()
        #expect(editor.form?.draft.title == "別のフォーム")
        // 出していたものがフォームなら、そちらが新しい下書きになる。
        editor.suspend()
        resume()
        #expect(editor.form?.draft.title == "別のフォーム")
    }

    @Test("resume の時点で詳細を出していても、下書きは残る")
    func resumeWhileDetail() {
        editor.openNew(newDraft(title: "下書き"), anchor: .plusButton)
        editor.suspend()
        editor.showDetail(plainEvent(), anchor: .plusButton)
        resume()
        #expect(editor.contentKind == .detail)
        editor.dismiss()
        resume()
        #expect(editor.form?.draft.title == "下書き")
    }

    @Test("編集の下書きで、もとの予定がなければ捨てる")
    func resumeDropsMissingEvent() {
        openEdit(plainEvent())
        editor.setTitle("変えた")
        editor.suspend()
        writer.eventExistsResult = false
        resume()
        #expect(editor.presentation == nil)
        writer.eventExistsResult = true
        resume()
        #expect(editor.presentation == nil)
    }

    @Test("編集の下書きで、もとの予定があれば入力は下書きのまま")
    func resumeKeepsEditInput() {
        openEdit(plainEvent())
        editor.setTitle("変えた")
        editor.suspend()
        resume()
        #expect(editor.form?.draft.title == "変えた")
    }

    @Test("アクセスがなければ下書きを捨てる")
    func resumeWithoutAccess() {
        editor.openNew(newDraft(), anchor: .plusButton)
        editor.suspend()
        resume(canEdit: false)
        #expect(editor.presentation == nil)
        resume()
        #expect(editor.presentation == nil)
    }

    @Test("新規の下書きで、選んでいたカレンダーが候補にないときは選び直す")
    func resumeReconcilesCalendar() {
        editor.openNew(newDraft(calendarID: "gone"), anchor: .plusButton)
        editor.suspend()
        resume(calendarID: "home")
        #expect(editor.form?.draft.calendarID == "home")
        #expect(editor.form?.isDirty == false)
    }

    @Test("resume を 2 回呼んでも 2 回は開かない")
    func resumeOnce() {
        editor.openNew(newDraft(), anchor: .plusButton)
        editor.suspend()
        resume()
        editor.dismiss()
        resume()
        #expect(editor.presentation == nil)
    }

    // MARK: - 表示の更新

    @Test("詳細の予定が一覧になければ閉じる")
    func reloadClosesDeletedDetail() {
        editor.showDetail(plainEvent(), anchor: .plusButton)
        editor.storeDidReload(events: [], using: writer)
        #expect(editor.presentation == nil)
    }

    @Test("詳細の予定が最新の値に差し替わる")
    func reloadReplacesDetail() {
        editor.showDetail(plainEvent(id: "e1", title: "古い"), anchor: .plusButton)
        let latest = makeEvent("新しい", dec(3, 15), dec(3, 16), calendarID: "work", id: "e1")
        editor.storeDidReload(events: [latest], using: writer)
        #expect(editor.presentation?.content == .detail(latest))
    }

    @Test("同じ繰り返しの予定の別の回ではなく、同じ回に差し替わる")
    func reloadMatchesOccurrence() {
        let first = recurringEvent(occurrence: dec(3, 15), id: "r1")
        let second = recurringEvent(occurrence: dec(10, 15), id: "r2")
        editor.showDetail(second, anchor: .plusButton)
        editor.storeDidReload(events: [first, second], using: writer)
        #expect(editor.presentation?.content == .detail(second))
    }

    @Test("ほかで開始時刻が変わっても、閉じずに新しい値に差し替わる")
    func reloadFollowsMovedEvent() {
        editor.showDetail(plainEvent(id: "old-id"), anchor: .plusButton)
        let moved = makeEvent("打ち合わせ", dec(3, 18), dec(3, 19), calendarID: "work", id: "new-id", itemID: "old-id")
        editor.storeDidReload(events: [moved], using: writer)
        #expect(editor.presentation?.content == .detail(moved))
    }

    @Test("編集のフォームでは、元の予定だけ差し替わり、入力と判定の基準は変わらない")
    func reloadReplacesEditOriginal() {
        openEdit(plainEvent(id: "e1", title: "古い"))
        editor.setTitle("変えた")
        let before = editor.form
        let latest = makeEvent("新しい", dec(3, 15), dec(3, 16), calendarID: "work", id: "e1")
        editor.storeDidReload(events: [latest], using: writer)
        #expect(editor.form?.mode == .edit(latest))
        #expect(editor.form?.draft == before?.draft)
        #expect(editor.form?.original == before?.original)
    }

    @Test("編集のフォームで元の予定がなくなると、開いたまま印が付き、キャンセルで閉じる")
    func reloadMissingOriginalThenCancel() {
        openEdit(plainEvent())
        writer.eventExistsResult = false   // EventKit からも消えた
        editor.storeDidReload(events: [], using: writer)
        #expect(editor.isFormOpen)
        #expect(editor.form?.isOriginalMissing == true)
        editor.requestCancel()
        #expect(editor.presentation == nil)
    }

    @Test("元の予定がなくなったフォームの破棄でも閉じる")
    func reloadMissingOriginalThenDiscard() {
        openEdit(plainEvent())
        editor.setTitle("変えた")
        writer.eventExistsResult = false   // EventKit からも消えた
        editor.storeDidReload(events: [], using: writer)
        editor.requestCancel()
        editor.resolveDiscard(true)
        #expect(editor.presentation == nil)
    }

    // MARK: - レビューの指摘

    @Test("範囲を選んだときの検証が通らなければ、書き込まない")
    func spanSaveInvalid() {
        openEdit(recurringEvent())
        editor.setTitle("変えた")
        _ = editor.requestSave(validation: valid, using: writer)
        let result = editor.chooseSaveSpan(.thisEvent, validation: .init(canSave: false, message: nil), using: writer)
        #expect(result == .invalid)
        #expect(writer.calls.isEmpty)
        #expect(editor.isFormOpen)
    }

    @Test("元の予定が一覧になくても EventKit にあれば、見つからない印は付かない")
    func reloadOriginalOutOfRangeButExists() {
        openEdit(plainEvent())
        writer.eventExistsResult = true
        editor.storeDidReload(events: [], using: writer)
        #expect(editor.form?.isOriginalMissing == false)
        editor.requestCancel()
        #expect(editor.contentKind == .detail)
    }

    @Test("見つからない印は、EventKit にまた見つかれば消える")
    func reloadMissingMarkClears() {
        openEdit(plainEvent())
        writer.eventExistsResult = false
        editor.storeDidReload(events: [], using: writer)
        #expect(editor.form?.isOriginalMissing == true)
        writer.eventExistsResult = true
        editor.storeDidReload(events: [], using: writer)
        #expect(editor.form?.isOriginalMissing == false)
    }

    @Test("下書きを開き直すとき、元の予定を最新の値に差し替える")
    func resumeRefreshesOriginal() {
        openEdit(plainEvent(id: "e1", title: "古い"))
        editor.setTitle("変えた")
        editor.suspend()
        let latest = makeEvent("新しい", dec(3, 15), dec(3, 16), calendarID: "work", id: "e1")
        resume(events: [latest])
        #expect(editor.form?.mode == .edit(latest))
        #expect(editor.form?.draft.title == "変えた")
    }

    @Test("開始時刻が変わって id が変わったら、アンカーも付け替える")
    func reloadRebasesAnchor() {
        editor.showDetail(plainEvent(id: "old-id"), anchor: .mainEvent(id: "old-id", day: day))
        let moved = makeEvent("打ち合わせ", dec(3, 18), dec(3, 19), calendarID: "work", id: "new-id", itemID: "old-id")
        editor.storeDidReload(events: [moved], using: writer)
        #expect(editor.presentation?.anchor == .mainEvent(id: "new-id", day: day))

        editor.dismiss()
        editor.showDetail(plainEvent(id: "old-id"), anchor: .upcomingEvent(id: "old-id", day: day))
        editor.storeDidReload(events: [moved], using: writer)
        #expect(editor.presentation?.anchor == .upcomingEvent(id: "new-id", day: day))
    }

    // MARK: - 出欠・カレンダーで開く

    @Test("詳細を出している間に出欠だけが変わった予定が来たら、詳細が差し替わる")
    func detailFollowsAttendanceChange() {
        let before = makeEvent("会議", dec(3, 15), dec(3, 16), calendarID: "work", id: "e1", itemID: "item",
                               attendance: EventAttendance(attendees: [], myResponse: .noReply))
        let after = makeEvent("会議", dec(3, 15), dec(3, 16), calendarID: "work", id: "e1", itemID: "item",
                              attendance: EventAttendance(attendees: [], myResponse: .accepted))
        editor.showDetail(before, anchor: .mainEvent(id: "e1", day: day))
        editor.storeDidReload(events: [after], using: writer)
        #expect(editor.contentKind == .detail)
        guard case .detail(let shown) = editor.presentation?.content else {
            Issue.record("詳細が閉じた")
            return
        }
        #expect(shown.attendance.myResponse == .accepted)
    }

    @Test("カレンダーを開けなかったときは、文言が出て、詳細は閉じない")
    func openFailureShowsMessage() {
        let event = plainEvent()
        editor.showDetail(event, anchor: .mainEvent(id: "e1", day: day))
        editor.showOpenFailure(for: event)
        #expect(editor.errorMessage == "カレンダーを開けませんでした")
        #expect(editor.contentKind == .detail)
    }

    @Test("詳細を出していなければ、開けなかった文言は出さない")
    func openFailureWithoutDetail() {
        editor.showOpenFailure(for: plainEvent())
        #expect(editor.errorMessage == nil)
    }
}
