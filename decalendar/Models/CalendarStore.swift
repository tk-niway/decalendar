import EventKit
import Observation
import SwiftUI

/// EventKit から予定と祝日を読み込む(F1, F6)。読み取り専用。
@Observable
final class CalendarStore {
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
                    color: Color(cgColor: $0.cgColor)
                )
            }
            .sorted { ($0.sourceTitle, $0.title) < ($1.sourceTitle, $1.title) }
    }

    private func reloadLastRange() {
        guard let lastRange else { return }
        reload(range: lastRange)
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
}
