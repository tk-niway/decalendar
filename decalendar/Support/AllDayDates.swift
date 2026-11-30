import Foundation

/// 終日予定の日付と、EventKit の startDate / endDate の変換。
enum AllDayDates {
    /// EventKit の値から、最初の日と最後の日(どちらも 0:00)を求める。
    /// endDate が「最後の日の 23:59:59」でも「翌日の 0:00」でも同じ結果になる。
    static func days(start: Date, end: Date, calendar: Calendar = DateUtil.calendar) -> (first: Date, last: Date) {
        let first = calendar.startOfDay(for: start)
        let last = max(first, calendar.startOfDay(for: end.addingTimeInterval(-1)))
        return (first, last)
    }

    /// EventKit に書き込む startDate / endDate を求める。
    /// endDate は最後の日の 23:59:59 にする(どちらの解釈でも最後の日に収まる)。
    static func eventKitRange(first: Date, last: Date, calendar: Calendar = DateUtil.calendar) -> (start: Date, end: Date) {
        let start = calendar.startOfDay(for: first)
        let lastDay = calendar.startOfDay(for: last)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: lastDay) ?? lastDay.addingTimeInterval(86_400)
        return (start, nextDay.addingTimeInterval(-1))
    }
}
