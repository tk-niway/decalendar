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

    /// 日ごとの予定と祝日名の索引。`reload(ranges:)` で作り直す。
    private(set) var dayIndex = DayIndex()

    /// 読み直したときに呼ぶ(アクセスがなく早期に抜けたときも。期間が同じで省いたときは呼ばない)。
    @ObservationIgnored var onEventsReload: (() -> Void)?

    @ObservationIgnored private let eventStore = EKEventStore()
    /// 直前に読み込んだ期間。
    @ObservationIgnored private(set) var lastRanges: [DateInterval]?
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
            // 拒否と同じ扱いにする(予定を表示せず、カレンダーだけを表示する)。拒否(エラーなしで false)は利用者の選択なので記録しない。
            let nsError = error as NSError
            AppLog.calendar.error("Calendar access request failed: \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public)")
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
    func reloadIfNeeded(ranges: [DateInterval], force: Bool = false) {
        if !force, ranges == lastRanges { return }
        reload(ranges: ranges)
    }

    func reload(ranges: [DateInterval]) {
        defer { onEventsReload?() }
        // この読み直しは、待っている変更通知の分も含む。
        changeGate.reloadPerformed()
        lastRanges = ranges

        guard access == .granted else {
            calendars = []
            events = []
            holidayCalendars = []
            dayIndex = DayIndex()
            return
        }

        // 呼び出し側が重なる期間を渡しても、索引に同じ予定を 2 回入れない。
        let ranges = EventLoadRanges.merged(ranges)
        let allCalendars = Self.uniqueByID(eventStore.calendars(for: .event))
        let holidayCalendars = allCalendars.filter { Self.isHolidayCalendar($0) }
        let normalCalendars = allCalendars.filter { !Self.isHolidayCalendar($0) }

        calendars = Self.makeInfos(normalCalendars)
        self.holidayCalendars = Self.makeInfos(holidayCalendars)

        let titles = Dictionary(holidayCalendars.map {
            ($0.calendarIdentifier, makeHolidays(fetchEvents(in: ranges, calendars: [$0]), within: ranges))
        }, uniquingKeysWith: { first, _ in first })
        // 索引には、並べ替えた後の祝日カレンダーの順(アカウント名 → 名前)で渡す。
        let sources = self.holidayCalendars.map { DayIndex.HolidaySource(calendarID: $0.id, titles: titles[$0.id] ?? [:]) }
        events = fetchEvents(in: ranges, calendars: normalCalendars).compactMap { CalendarEvent($0) }
        dayIndex = DayIndex(events: events, holidays: sources, ranges: ranges)
    }

    /// 同じ `calendarIdentifier` のカレンダーが 2 つ返っても落ちないよう、先に出たものを残す。
    static func uniqueByID(_ calendars: [EKCalendar]) -> [EKCalendar] {
        var seen = Set<String>()
        return calendars.filter { seen.insert($0.calendarIdentifier).inserted }
    }

    private static func makeInfos(_ calendars: [EKCalendar]) -> [CalendarInfo] {
        calendars
            .map {
                CalendarInfo(
                    id: $0.calendarIdentifier,
                    title: $0.title,
                    sourceTitle: $0.source?.title ?? String(localized: "その他"),
                    color: $0.cgColor.map { Color(cgColor: $0) } ?? CalendarEvent.fallbackColor,
                    isWritable: $0.allowsContentModifications
                )
            }
            .sorted { AppLanguage.calendarListPrecedes(($0.sourceTitle, $0.title), ($1.sourceTitle, $1.title)) }
    }

    private func reloadLastRange() {
        guard let lastRanges else { return }
        reload(ranges: lastRanges)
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

    /// 期間ごとに取り、前の期間ですでに出た予定(同じ予定の同じ回)を除く。期間が 1 つなら、1 回の取得と同じ結果。
    private func fetchEvents(in ranges: [DateInterval], calendars: [EKCalendar]) -> [EKEvent] {
        let batches = ranges.map { fetchEvents(in: $0, calendars: calendars) }
        return EventFetchMerge.merge(batches) { EventOccurrenceKey($0) }
    }

    private func makeHolidays(_ events: [EKEvent], within ranges: [DateInterval]) -> [Date: String] {
        let items = events.compactMap { event -> (title: String?, start: Date, end: Date)? in
            guard let start = event.startDate, let end = event.endDate else { return nil }
            return (event.title, start, end)
        }
        return Self.makeHolidays(items, within: ranges)
    }

    /// 祝日カレンダーの予定から、日付ごとの祝日名を作る。EventKit に依存しない(テストのため)。
    /// 出勤日の予定(`春节（班）` など)は、祝日ではないので飛ばす。`ranges` の外の日には入れない。
    static func makeHolidays(
        _ items: [(title: String?, start: Date, end: Date)],
        within ranges: [DateInterval],
        calendar: Calendar = DateUtil.calendar
    ) -> [Date: String] {
        let ranges = EventLoadRanges.merged(ranges)
        var result: [Date: String] = [:]
        for item in items {
            guard let title = item.title, !title.isEmpty, !HolidayCalendarRule.isWorkday(title: title) else { continue }
            // 連休などで複数日にまたがる場合も、各日を祝日として扱う。期間の外の日には入れない。
            var day = calendar.startOfDay(for: item.start)
            for range in ranges {
                let limit = min(item.end, range.end)
                day = max(day, calendar.startOfDay(for: range.start))
                while day < limit {
                    // l10n:keep(祝日名をつなぐ記号。言語で変えない)
                    result[day] = result[day].map { "\($0)・\(title)" } ?? title
                    guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                    // 0 時に夏時間が始まる日は 0 時がなく、翌日が 1 時になる。日のキー(0 時)に合わせて丸め直す。
                    let next = calendar.startOfDay(for: nextDay)
                    guard next > day else { break }
                    day = next
                }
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
        try logged("create") {
            guard access == .granted else { throw CalendarWriteError.notAuthorized }
            guard let calendar = eventStore.calendar(withIdentifier: calendarID), calendar.allowsContentModifications else {
                throw CalendarWriteError.noCalendar
            }
            let event = EKEvent(eventStore: eventStore)
            event.calendar = calendar
            Self.assign(values, fields: [.title, .isAllDay, .dates, .location, .notes], to: event)
            try commit {
                try eventStore.save(event, span: .thisEvent, commit: true)
            }
            return event
        }
    }

    /// 予定を変えて保存し、保存した `EKEvent` を返す。
    private func saveUpdatedEvent(_ ref: EventRef, with values: EventValues, span: EventSpan) throws -> EKEvent {
        try logged("update") {
            guard access == .granted else { throw CalendarWriteError.notAuthorized }
            guard let event = findEvent(ref) else { throw CalendarWriteError.notFound }
            apply(values, to: event)
            try commit {
                try eventStore.save(event, span: ref.isRecurring ? span.ekSpan : .thisEvent, commit: true)
            }
            return event
        }
    }

    func deleteEvent(_ ref: EventRef, span: EventSpan) throws {
        try logged("delete") {
            guard access == .granted else { throw CalendarWriteError.notAuthorized }
            guard let event = findEvent(ref) else { throw CalendarWriteError.notFound }
            try commit {
                try eventStore.remove(event, span: ref.isRecurring ? span.ekSpan : .thisEvent, commit: true)
            }
        }
    }

    /// 書き込みを行い、失敗したら理由(エラーの種類と番号)を記録して投げ直す。予定の中身は記録しない。
    private func logged<T>(_ operation: String, _ body: () throws -> T) rethrows -> T {
        do {
            return try body()
        } catch {
            let nsError = error as NSError
            AppLog.calendar.error("Event \(operation, privacy: .public) failed: \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public)")
            throw error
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
    /// 繰り返しの回は、まず予定の前後の狭い範囲で探し、なければ前後 1 年の範囲で探す。
    private func findEvent(_ ref: EventRef) -> EKEvent? {
        guard ref.isRecurring, let occurrenceDate = ref.occurrenceDate else {
            return eventStore.calendarItem(withIdentifier: ref.itemID) as? EKEvent
        }
        // calendarItem(withIdentifier:) は先頭の回を返すので使えない。
        guard let calendar = eventStore.calendar(withIdentifier: ref.calendarID) else { return nil }
        let ranges = [
            EventSearchRange.aroundOccurrence(startDate: ref.startDate, endDate: ref.endDate),
            EventSearchRange.forOccurrence(occurrenceDate: occurrenceDate, startDate: ref.startDate, endDate: ref.endDate),
        ]
        return EventSearchRange.search(ranges) { range in
            eventStore.events(matching: eventStore.predicateForEvents(withStart: range.start, end: range.end, calendars: [calendar]))
        } pick: { events in
            events.first { $0.calendarItemIdentifier == ref.itemID && $0.occurrenceDate == occurrenceDate }
        }
    }

    private func currentValues(of event: EKEvent) -> EventValues {
        EventValues(
            title: event.title ?? "",
            isAllDay: event.isAllDay,
            // 日時がない予定は「日時が変わった」と判定され、保存する値で書き直される。
            startDate: event.startDate ?? .distantPast,
            endDate: event.endDate ?? .distantPast,
            location: event.location.flatMap { $0.isEmpty ? nil : $0 },
            notes: event.notes.flatMap { $0.isEmpty ? nil : $0 }
        )
    }

    /// 今の値と違う項目だけを代入する。
    private func apply(_ values: EventValues, to event: EKEvent) {
        let fields = EventFieldDiff.changes(current: currentValues(of: event), desired: values)
        Self.assign(values, fields: fields, to: event)
    }

    /// 終日の切り替え、日時、そのほかの順に代入する(終日の代入で EventKit が日時を丸め直すのを、後の日時の代入で上書きするため)。
    static func assign(
        _ values: EventValues,
        fields: Set<EventField>,
        to event: EKEvent,
        timeZone: TimeZone = DateUtil.calendar.timeZone
    ) {
        if fields.contains(.isAllDay) { event.isAllDay = values.isAllDay }
        // 終日の予定はタイムゾーンを持たない(浮動)。時刻付きにするときは、日時を入れる前に今のタイムゾーンを入れる。
        if fields.contains(.isAllDay), !values.isAllDay, event.timeZone == nil { event.timeZone = timeZone }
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
    func mcpEvents(start: Date, end: Date, calendarIDs: [String]?) -> [MCPEventCandidate] {
        guard access == .granted else { return [] }
        let calendars: [EKCalendar]
        if let calendarIDs {
            calendars = calendarIDs.compactMap { eventStore.calendar(withIdentifier: $0) }
        } else {
            calendars = eventStore.calendars(for: .event)
        }
        return fetchEvents(in: DateInterval(start: start, end: max(end, start)), calendars: calendars).compactMap { MCPEventCandidate($0, collationLocale: Self.aiCollationLocale) }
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
            guard isRecurring, let calendar = item.calendar else { return nil }
            let range = EventSearchRange.forOccurrence(
                occurrenceDate: occurrenceDate, startDate: occurrenceDate, endDate: occurrenceDate
            )
            // 狭い範囲で探し、なければ前後 1 年の範囲で探す。同じ予定の回だけを CalendarEvent にする(範囲の全予定を変換しない)。
            let ranges = [
                EventSearchRange.aroundOccurrence(startDate: occurrenceDate, endDate: occurrenceDate),
                EventSearchRange.forOccurrence(occurrenceDate: occurrenceDate, startDate: occurrenceDate, endDate: occurrenceDate),
            ]
            return EventSearchRange.search(ranges) { range in
                fetchEvents(in: range, calendars: [calendar])
                    .filter { $0.calendarItemIdentifier == itemID }
                    .compactMap { CalendarEvent($0, collationLocale: Self.aiCollationLocale) }
            } pick: { candidates in
                MCPOccurrenceMatch.pick(candidates: candidates, itemID: itemID, occurrenceDate: occurrenceDate)
            }
        }
    }

    /// 作成して、保存した予定を返す(読み込み直しの前の `EKEvent` から作る)。
    func createEventForMCP(_ values: EventValues, calendarID: String) throws -> CalendarEvent {
        // 保存した直後の予定にはカレンダーと日時が必ずあるので、nil にはならない。
        guard let event = CalendarEvent(try saveNewEvent(values, calendarID: calendarID), collationLocale: Self.aiCollationLocale) else {
            throw CalendarWriteError.notFound
        }
        return event
    }

    /// 変更して、保存した予定を返す。「これ以降すべて」で EventKit が繰り返しを分けても、保存した値から新しい ID を作れる。
    func updateEventForMCP(_ ref: EventRef, with values: EventValues, span: EventSpan) throws -> CalendarEvent {
        guard let event = CalendarEvent(try saveUpdatedEvent(ref, with: values, span: span), collationLocale: Self.aiCollationLocale) else {
            throw CalendarWriteError.notFound
        }
        return event
    }
}

/// 同じ予定の同じ回を見分けるキー。期間をまたいで取った予定の重複を除くために使う。
private struct EventOccurrenceKey: Hashable {
    let itemID: String
    let date: Date?

    init(_ event: EKEvent) {
        itemID = event.calendarItemIdentifier
        date = event.occurrenceDate ?? event.startDate
    }
}
