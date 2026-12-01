import EventKit
import Observation
import SwiftUI

/// EventKit から予定と祝日を読み込み、予定の作成・変更・削除を書き込む(F1, F6)。
@Observable
final class CalendarStore: CalendarWriting {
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

    /// 祝日カレンダーごとの祝日。外側のキーはカレンダーの識別子、内側のキーはその日の 0 時。
    private(set) var holidays: [String: [Date: String]] = [:]

    /// `reload(range:)` を終えるたびに呼ぶ(アクセスがなく早期に抜けたときも)。
    @ObservationIgnored var onEventsReload: (() -> Void)?

    @ObservationIgnored private let eventStore = EKEventStore()
    @ObservationIgnored private var lastRange: DateInterval?
    @ObservationIgnored private var changeObserver: Task<Void, Never>?

    init() {
        changeObserver = Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged) {
                self?.reloadLastRange()
            }
        }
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

    func reload(range: DateInterval) {
        defer { onEventsReload?() }
        lastRange = range

        guard access == .granted else {
            calendars = []
            events = []
            holidayCalendars = []
            holidays = [:]
            return
        }

        let allCalendars = eventStore.calendars(for: .event)
        let holidayCalendars = allCalendars.filter { Self.isHolidayCalendar($0) }
        let normalCalendars = allCalendars.filter { !Self.isHolidayCalendar($0) }

        calendars = Self.makeInfos(normalCalendars)
        self.holidayCalendars = Self.makeInfos(holidayCalendars)

        events = fetchEvents(in: range, calendars: normalCalendars).map { CalendarEvent($0) }
        holidays = Dictionary(uniqueKeysWithValues: holidayCalendars.map {
            ($0.calendarIdentifier, makeHolidays(fetchEvents(in: range, calendars: [$0])))
        })
    }

    private static func makeInfos(_ calendars: [EKCalendar]) -> [CalendarInfo] {
        calendars
            .map {
                CalendarInfo(
                    id: $0.calendarIdentifier,
                    title: $0.title,
                    sourceTitle: $0.source?.title ?? "その他",
                    color: Color(cgColor: $0.cgColor),
                    isWritable: $0.allowsContentModifications
                )
            }
            .sorted { ($0.sourceTitle, $0.title) < ($1.sourceTitle, $1.title) }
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
        var result: [Date: String] = [:]
        for event in events {
            guard let title = event.title, !title.isEmpty else { continue }
            // 連休などで複数日にまたがる場合も、各日を祝日として扱う。
            var day = DateUtil.startOfDay(event.startDate)
            while day < event.endDate {
                result[day] = result[day].map { "\($0)・\(title)" } ?? title
                day = DateUtil.addDays(day, 1)
            }
        }
        return result
    }

    /// macOS の「日本の祝日」カレンダー(英語環境では "Japanese Holidays" など)を判定する。
    static func isHolidayCalendar(_ calendar: EKCalendar) -> Bool {
        let title = calendar.title
        if title.contains("祝日") { return true }
        return title.localizedCaseInsensitiveContains("holiday")
            && title.localizedCaseInsensitiveContains("japan")
    }

    // MARK: - 書き込み

    /// 予定がまだ EventKit にあるか。
    func eventExists(_ ref: EventRef) -> Bool {
        access == .granted && findEvent(ref) != nil
    }

    func createEvent(_ values: EventValues, calendarID: String) throws {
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
    }

    func updateEvent(_ ref: EventRef, with values: EventValues, span: EventSpan) throws {
        guard access == .granted else { throw CalendarWriteError.notAuthorized }
        guard let event = findEvent(ref) else { throw CalendarWriteError.notFound }
        apply(values, to: event)
        try commit {
            try eventStore.save(event, span: ref.isRecurring ? span.ekSpan : .thisEvent, commit: true)
        }
    }

    func deleteEvent(_ ref: EventRef, span: EventSpan) throws {
        guard access == .granted else { throw CalendarWriteError.notAuthorized }
        guard let event = findEvent(ref) else { throw CalendarWriteError.notFound }
        try commit {
            try eventStore.remove(event, span: ref.isRecurring ? span.ekSpan : .thisEvent, commit: true)
        }
    }

    /// 書き込みを行い、成功したら表示をすぐ更新する(`EKEventStoreChanged` の到着を待たない)。
    /// 失敗したら、保存されなかった変更を捨てる。
    private func commit(_ write: () throws -> Void) throws {
        do {
            try write()
        } catch {
            eventStore.reset()
            throw error
        }
        reloadLastRange()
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

private extension EventSpan {
    var ekSpan: EKSpan {
        switch self {
        case .thisEvent: .thisEvent
        case .futureEvents: .futureEvents
        }
    }
}
