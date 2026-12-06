import Foundation

/// 日ごとの予定と祝日名の索引(F1, F4, F5, F6)。読み込んだときに 1 回だけ作り、画面は日付で引くだけにする。
struct DayIndex {
    /// 祝日カレンダー 1 つ分。`titles` のキーは日の 0 時、値はその日の祝日名(複数あれば「・」でつないだもの)。
    struct HolidaySource {
        let calendarID: String
        let titles: [Date: String]
    }

    /// ある日の、祝日カレンダー 1 つ分の祝日名。「・」で分けた形で持つ。
    private struct HolidayEntry {
        let calendarID: String
        let names: [String]
    }

    private let calendar: Calendar
    private var eventsByDay: [Date: [CalendarEvent]] = [:]
    private var holidayEntriesByDay: [Date: [HolidayEntry]] = [:]

    /// 空の索引(アクセスがないとき、予定がないとき)。
    init(calendar: Calendar = DateUtil.calendar) {
        self.calendar = calendar
    }

    /// `events` は並べ替える前の読み込み結果。`holidays` は、非表示の判定の前の、祝日カレンダーの並び順(アカウント名 → 名前)。
    /// `range` の外の日には入れない。
    init(events: [CalendarEvent], holidays: [HolidaySource], range: DateInterval, calendar: Calendar = DateUtil.calendar) {
        self.init(events: events, holidays: holidays, ranges: [range], calendar: calendar)
    }

    /// `ranges` の外の日には入れない。重なる・接する期間はまとめてから使う。
    init(events: [CalendarEvent], holidays: [HolidaySource], ranges: [DateInterval], calendar: Calendar = DateUtil.calendar) {
        self.calendar = calendar

        // 終日を先頭、その後は開始時刻順、同じならタイトル順。並べ替えは読み込みのときに 1 回だけ行う。
        let sorted = events.sorted { lhs, rhs in
            if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
            if lhs.startDate != rhs.startDate { return lhs.startDate < rhs.startDate }
            return lhs.title < rhs.title
        }

        // 複数日にまたがる予定は、含まれるそれぞれの日に入れる。期間の外の日には入れない。
        let ranges = EventLoadRanges.merged(ranges)
        for event in sorted {
            // 長さ 0 の予定は、開始の日に入れる(0:00 ちょうどでも、その日に出す)。
            let end = event.endDate > event.startDate ? event.endDate : event.startDate.addingTimeInterval(1)
            var day = calendar.startOfDay(for: event.startDate)
            // 期間の間の日には入れない。日は期間をまたいで前へだけ進むので、同じ日に 2 回入れない。
            for range in ranges {
                let limit = min(end, range.end)
                day = max(day, calendar.startOfDay(for: range.start))
                while day < limit {
                    eventsByDay[day, default: []].append(event)
                    guard let nextDay = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                    // 0 時に夏時間が始まる日は 0 時がなく、翌日が 1 時になる。引くときのキー(日の 0 時)に合わせて丸め直す。
                    let next = calendar.startOfDay(for: nextDay)
                    guard next > day else { break }
                    day = next
                }
            }
        }

        for source in holidays {
            for (day, text) in source.titles {
                // 1 つのカレンダーの中で「・」でつないだ祝日名もあるため、分けて持つ。
                holidayEntriesByDay[day, default: []].append(
                    HolidayEntry(calendarID: source.calendarID, names: text.components(separatedBy: "・"))  // l10n:keep
                )
            }
        }
    }

    /// その日の予定。`hiddenCalendarIDs` のカレンダーは除く。終日が先、その後は開始時刻順、同じならタイトル順。
    func events(on day: Date, hiddenCalendarIDs: Set<String>) -> [CalendarEvent] {
        let events = eventsByDay[calendar.startOfDay(for: day)] ?? []
        if hiddenCalendarIDs.isEmpty { return events }
        return events.filter { !hiddenCalendarIDs.contains($0.calendarID) }
    }

    /// その日の祝日名。`hiddenCalendarIDs` の祝日カレンダーは除く。複数あれば「・」でつなぎ、同じ名前は 1 つにまとめる。
    func holidayName(on day: Date, hiddenCalendarIDs: Set<String>) -> String? {
        guard let entries = holidayEntriesByDay[calendar.startOfDay(for: day)] else { return nil }
        var names: [String] = []
        for entry in entries where !hiddenCalendarIDs.contains(entry.calendarID) {
            for name in entry.names where !names.contains(name) {
                names.append(name)
            }
        }
        return names.isEmpty ? nil : names.joined(separator: "・")  // l10n:keep
    }
}
