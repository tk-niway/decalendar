import EventKit
import Observation
import SwiftUI

/// EventKit から予定と祝日を読み込み、予定の作成・変更・削除を書き込む(F1, F6)。
@Observable
final class CalendarStore: CalendarWriting, MCPCalendarSource {
    enum Access {
        case notDetermined
        case granted
        case denied
    }

    private(set) var access: Access = CalendarStore.currentAccess()

    /// 表示・非表示を選べるカレンダー(祝日カレンダーを除く)。
    private(set) var calendars: [CalendarInfo] = []

    /// 読み込んだ期間の予定(祝日カレンダーの予定を除く)。
    private(set) var events: [CalendarEvent] = []

    /// 祝日カレンダー(「日本の祝日」など)。予定としては表示せず、日付のハイライトにだけ使う(F6)。
    private(set) var holidayCalendars: [CalendarInfo] = []

    /// 日ごとの予定と祝日名の索引。`reload(range:)` で作り直す。
    private(set) var dayIndex = DayIndex()

    /// 読み直したときに呼ぶ(アクセスがなく早期に抜けたときも。期間が同じで省いたときは呼ばない)。
    @ObservationIgnored var onEventsReload: (() -> Void)?

    @ObservationIgnored private let eventStore = EKEventStore()
    /// 直前に読み込んだ期間。
    @ObservationIgnored private(set) var lastRange: DateInterval?
    @ObservationIgnored private var changeObserver: Task<Void, Never>?
    /// 変更通知をまとめ、自分の書き込みの通知を見分ける。
    @ObservationIgnored private let changeGate: ChangeNotificationGate

    /// `observesStoreChanges` が false のときは、変更通知を待たない(テストで、本物の通知に左右されないため)。
    init(changeGate: ChangeNotificationGate = ChangeNotificationGate(), observesStoreChanges: Bool = true) {
        self.changeGate = changeGate
        changeGate.onFire = { [weak self] in self?.reloadLastRange() }
        guard observesStoreChanges else { return }
        changeObserver = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged) {
                self?.storeDidChange()
            }
        }
    }

    /// カレンダーの内容が変わったという通知を受けたとき。通知のループとテストから呼ぶ。
    func storeDidChange() {
        changeGate.notificationArrived()
    }

    // MARK: - アクセス許可

    func requestAccessIfNeeded() async {
        guard Self.currentAccess() == .notDetermined else {
            refreshAuthorization()
            return
        }
        do {
            _ = try await eventStore.requestFullAccessToEvents()
        } catch {
            // 拒否と同じ扱いにする(予定を表示せず、カレンダーだけを表示する)。
        }
        eventStore.reset()
        refreshAuthorization()
    }

    /// システム設定で許可が変わった場合に備えて、状態を確認し直す。
    func refreshAuthorization() {
        let newAccess = Self.currentAccess()
        guard newAccess != access else { return }
        access = newAccess
        if newAccess == .granted { eventStore.reset() }
        reloadLastRange()
    }

    private static func currentAccess() -> Access {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .fullAccess:
            .granted
        case .notDetermined:
            .notDetermined
        default:
            .denied
        }
    }

    // MARK: - 読み込み

    /// 期間が直前の読み込みと同じなら読み直さない。`force` が true のときは、同じでも読み直す。
    func reloadIfNeeded(range: DateInterval, force: Bool = false) {
        if !force, range == lastRange { return }
        reload(range: range)
    }

    func reload(range: DateInterval) {
        defer { onEventsReload?() }
        // この読み直しは、待っている変更通知の分も含む。
        changeGate.reloadPerformed()
        lastRange = range

        guard access == .granted else {
            calendars = []
            events = []
            holidayCalendars = []
            dayIndex = DayIndex()
            return
        }

        let allCalendars = eventStore.calendars(for: .event)
        let holidayCalendars = allCalendars.filter { Self.isHolidayCalendar($0) }
        let normalCalendars = allCalendars.filter { !Self.isHolidayCalendar($0) }

        calendars = Self.makeInfos(normalCalendars)
        self.holidayCalendars = Self.makeInfos(holidayCalendars)

        let titles = Dictionary(uniqueKeysWithValues: holidayCalendars.map {
            ($0.calendarIdentifier, makeHolidays(fetchEvents(in: range, calendars: [$0])))
        })
        // 索引には、並べ替えた後の祝日カレンダーの順(アカウント名 → 名前)で渡す。
        let sources = self.holidayCalendars.map { DayIndex.HolidaySource(calendarID: $0.id, titles: titles[$0.id] ?? [:]) }
        events = fetchEvents(in: range, calendars: normalCalendars).map { CalendarEvent($0) }
        dayIndex = DayIndex(events: events, holidays: sources, range: range)
    }

    private static func makeInfos(_ calendars: [EKCalendar]) -> [CalendarInfo] {
        calendars
            .map {
                CalendarInfo(
                    id: $0.calendarIdentifier,
                    title: $0.title,
                    sourceTitle: $0.source?.title ?? String(localized: "その他"),
                    color: Color(cgColor: $0.cgColor),
                    isWritable: $0.allowsContentModifications
                )
            }
            .sorted { AppLanguage.calendarListPrecedes(($0.sourceTitle, $0.title), ($1.sourceTitle, $1.title)) }
    }

    private func reloadLastRange() {
        guard let lastRange else { return }
        reload(range: lastRange)
    }

    /// macOS の既定のカレンダー(新規の予定の登録先)の識別子。
    var defaultCalendarID: String? {
        eventStore.defaultCalendarForNewEvents?.calendarIdentifier
    }

    private func fetchEvents(in range: DateInterval, calendars: [EKCalendar]) -> [EKEvent] {
        // 空配列を渡すと全カレンダーが対象になるため、ここで除外する。
        guard !calendars.isEmpty else { return [] }
        let predicate = eventStore.predicateForEvents(withStart: range.start, end: range.end, calendars: calendars)
        return eventStore.events(matching: predicate)
    }

    private func makeHolidays(_ events: [EKEvent]) -> [Date: String] {
        Self.makeHolidays(events.map { (title: $0.title, start: $0.startDate, end: $0.endDate) })
    }

    /// 祝日カレンダーの予定から、日付ごとの祝日名を作る。EventKit に依存しない(テストのため)。
    /// 出勤日の予定(`春节（班）` など)は、祝日ではないので飛ばす。
    static func makeHolidays(_ items: [(title: String?, start: Date, end: Date)]) -> [Date: String] {
        var result: [Date: String] = [:]
        for item in items {
            guard let title = item.title, !title.isEmpty, !HolidayCalendarRule.isWorkday(title: title) else { continue }
            // 連休などで複数日にまたがる場合も、各日を祝日として扱う。
            var day = DateUtil.startOfDay(item.start)
            while day < item.end {
                // l10n:keep(祝日名をつなぐ記号。言語で変えない)
                result[day] = result[day].map { "\($0)・\(title)" } ?? title
                day = DateUtil.addDays(day, 1)
            }
        }
        return result
    }

    /// 祝日カレンダーか。日本の祝日カレンダーに加えて、各国の祝日カレンダー(書き込めないもの)も対象にする。
    static func isHolidayCalendar(_ calendar: EKCalendar) -> Bool {
        HolidayCalendarRule.isHolidayCalendar(title: calendar.title, isWritable: calendar.allowsContentModifications)
    }

    // MARK: - 書き込み

    /// 予定がまだ EventKit にあるか。
    func eventExists(_ ref: EventRef) -> Bool {
        access == .granted && findEvent(ref) != nil
    }

    func createEvent(_ values: EventValues, calendarID: String) throws {
        _ = try saveNewEvent(values, calendarID: calendarID)
    }

    func updateEvent(_ ref: EventRef, with values: EventValues, span: EventSpan) throws {
        _ = try saveUpdatedEvent(ref, with: values, span: span)
    }

    /// 予定を作って保存し、保存した `EKEvent` を返す(F11。AI 連携 F12 は、返った値から結果を作る)。
    private func saveNewEvent(_ values: EventValues, calendarID: String) throws -> EKEvent {
        guard access == .granted else { throw CalendarWriteError.notAuthorized }
        guard let calendar = eventStore.calendar(withIdentifier: calendarID), calendar.allowsContentModifications else {
            throw CalendarWriteError.noCalendar
        }
        let event = EKEvent(eventStore: eventStore)
        event.calendar = calendar
        assign(values, fields: [.title, .isAllDay, .dates, .location, .notes], to: event)
        try commit {
            try eventStore.save(event, span: .thisEvent, commit: true)
        }
        return event
    }

    /// 予定を変えて保存し、保存した `EKEvent` を返す。
    private func saveUpdatedEvent(_ ref: EventRef, with values: EventValues, span: EventSpan) throws -> EKEvent {
        guard access == .granted else { throw CalendarWriteError.notAuthorized }
        guard let event = findEvent(ref) else { throw CalendarWriteError.notFound }
        apply(values, to: event)
        try commit {
            try eventStore.save(event, span: ref.isRecurring ? span.ekSpan : .thisEvent, commit: true)
        }
        return event
    }

    func deleteEvent(_ ref: EventRef, span: EventSpan) throws {
        guard access == .granted else { throw CalendarWriteError.notAuthorized }
        guard let event = findEvent(ref) else { throw CalendarWriteError.notFound }
        try commit {
            try eventStore.remove(event, span: ref.isRecurring ? span.ekSpan : .thisEvent, commit: true)
        }
    }

    /// 書き込みを行い、成功したら表示をすぐ更新する(`EKEventStoreChanged` の到着を待たない)。
    /// その書き込みで届く変更通知では読み直さない。失敗したら、保存されなかった変更を捨てる。
    /// テストから呼ぶ。
    func commit(_ write: () throws -> Void) throws {
        do {
            try write()
        } catch {
            eventStore.reset()
            throw error
        }
        reloadLastRange()
        changeGate.ownWriteCommitted()
    }

    /// 繰り返しでない予定は識別子で、繰り返しの予定は回の元の開始日時で探す。
    private func findEvent(_ ref: EventRef) -> EKEvent? {
        guard ref.isRecurring, let occurrenceDate = ref.occurrenceDate else {
            return eventStore.calendarItem(withIdentifier: ref.itemID) as? EKEvent
        }
        // calendarItem(withIdentifier:) は先頭の回を返すので使えない。
        guard let calendar = eventStore.calendar(withIdentifier: ref.calendarID) else { return nil }
        let range = EventSearchRange.forOccurrence(
            occurrenceDate: occurrenceDate,
            startDate: ref.startDate,
            endDate: ref.endDate
        )
        let predicate = eventStore.predicateForEvents(withStart: range.start, end: range.end, calendars: [calendar])
        return eventStore.events(matching: predicate).first {
            $0.calendarItemIdentifier == ref.itemID && $0.occurrenceDate == occurrenceDate
        }
    }

    private func currentValues(of event: EKEvent) -> EventValues {
        EventValues(
            title: event.title ?? "",
            isAllDay: event.isAllDay,
            startDate: event.startDate,
            endDate: event.endDate,
            location: event.location.flatMap { $0.isEmpty ? nil : $0 },
            notes: event.notes.flatMap { $0.isEmpty ? nil : $0 }
        )
    }

    /// 今の値と違う項目だけを代入する。
    private func apply(_ values: EventValues, to event: EKEvent) {
        let fields = EventFieldDiff.changes(current: currentValues(of: event), desired: values)
        assign(values, fields: fields, to: event)
    }

    /// 終日の切り替え、日時、そのほかの順に代入する(終日の代入で EventKit が日時を丸め直すのを、後の日時の代入で上書きするため)。
    private func assign(_ values: EventValues, fields: Set<EventField>, to event: EKEvent) {
        if fields.contains(.isAllDay) { event.isAllDay = values.isAllDay }
        if fields.contains(.dates) {
            event.startDate = values.startDate
            event.endDate = values.endDate
        }
        if fields.contains(.title) { event.title = values.title }
        if fields.contains(.location) { event.location = values.location }
        if fields.contains(.notes) { event.notes = values.notes }
    }
}

/// 予定の書き込みの失敗。
enum CalendarWriteError: Error {
    case notAuthorized
    case notFound
    case noCalendar
}

extension CalendarWriteError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .notAuthorized: String(localized: "カレンダーへのアクセスが許可されていません")
        case .notFound: String(localized: "予定が見つかりません")
        case .noCalendar: String(localized: "カレンダーが見つかりません")
        }
    }
}

private extension EventSpan {
    var ekSpan: EKSpan {
        switch self {
        case .thisEvent: .thisEvent
        case .futureEvents: .futureEvents
        }
    }
}

// MARK: - AI 連携(F12)

extension CalendarStore {
    /// 祝日を含むすべてのカレンダー。表示の設定(F2)には関係しない。アカウント名 → 名前の順。
    func mcpCalendars() -> [MCPCalendar] {
        guard access == .granted else { return [] }
        return eventStore.calendars(for: .event)
            .map {
                MCPCalendar(
                    id: $0.calendarIdentifier,
                    title: $0.title,
                    account: $0.source?.title ?? "その他",  // l10n:keep
                    writable: $0.allowsContentModifications,
                    holiday: Self.isHolidayCalendar($0)
                )
            }
            .sorted { ($0.account, $0.title) < ($1.account, $1.title) }
    }

    /// 期間と重なる予定。`calendarIDs` が nil なら、祝日を含むすべてのカレンダー。
    func mcpEvents(start: Date, end: Date, calendarIDs: [String]?) -> [CalendarEvent] {
        guard access == .granted else { return [] }
        let calendars: [EKCalendar]
        if let calendarIDs {
            calendars = calendarIDs.compactMap { eventStore.calendar(withIdentifier: $0) }
        } else {
            calendars = eventStore.calendars(for: .event)
        }
        return fetchEvents(in: DateInterval(start: start, end: max(end, start)), calendars: calendars).map { CalendarEvent($0, collationLocale: Self.aiCollationLocale) }
    }

    /// AI に返す参加者の並びは、画面の言語によらず今までと同じ(日本語の辞書順)。
    private static let aiCollationLocale = Locale(identifier: "ja_JP")

    /// ID で予定を探す。繰り返しの予定を `e.` で引いたとき、繰り返しでなくなった予定を `r.` で引いたときは nil。
    func mcpEvent(id: MCPEventID) -> CalendarEvent? {
        guard access == .granted else { return nil }
        guard let item = eventStore.calendarItem(withIdentifier: id.itemID) as? EKEvent else { return nil }
        let isRecurring = item.hasRecurrenceRules || item.isDetached
        switch id {
        case .single:
            return isRecurring ? nil : CalendarEvent(item, collationLocale: Self.aiCollationLocale)
        case .occurrence(let itemID, let occurrenceDate):
            guard isRecurring else { return nil }
            let range = EventSearchRange.forOccurrence(
                occurrenceDate: occurrenceDate, startDate: occurrenceDate, endDate: occurrenceDate
            )
            // 同じ予定の回だけを CalendarEvent にする(前後 1 年の全予定を変換しない)。
            let candidates = fetchEvents(in: range, calendars: [item.calendar])
                .filter { $0.calendarItemIdentifier == itemID }
                .map { CalendarEvent($0, collationLocale: Self.aiCollationLocale) }
            return MCPOccurrenceMatch.pick(candidates: candidates, itemID: itemID, occurrenceDate: occurrenceDate)
        }
    }

    /// 作成して、保存した予定を返す(読み込み直しの前の `EKEvent` から作る)。
    func createEventForMCP(_ values: EventValues, calendarID: String) throws -> CalendarEvent {
        CalendarEvent(try saveNewEvent(values, calendarID: calendarID), collationLocale: Self.aiCollationLocale)
    }

    /// 変更して、保存した予定を返す。「これ以降すべて」で EventKit が繰り返しを分けても、保存した値から新しい ID を作れる。
    func updateEventForMCP(_ ref: EventRef, with values: EventValues, span: EventSpan) throws -> CalendarEvent {
        CalendarEvent(try saveUpdatedEvent(ref, with: values, span: span), collationLocale: Self.aiCollationLocale)
    }
}
