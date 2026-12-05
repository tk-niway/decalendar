import Foundation

/// 予定の詳細に出す日時の文字列。
enum EventDateText {
    /// 例: 「12月3日(木) 15:00〜16:00」「12月3日(木) 終日」「12月3日(木)〜12月5日(土) 終日」
    ///     「12月3日(木) 22:00〜12月4日(金) 1:00」
    static func make(start: Date, end: Date, isAllDay: Bool, calendar: Calendar = DateUtil.calendar) -> String {
        if isAllDay {
            let days = AllDayDates.days(start: start, end: end, calendar: calendar)
            if days.first == days.last {
                return String(localized: "\(DateUtil.dayHeader(days.first)) 終日")
            }
            return String(localized: "\(DateUtil.dayHeader(days.first))〜\(DateUtil.dayHeader(days.last)) 終日")
        }
        if calendar.isDate(start, inSameDayAs: end) {
            return String(localized: "\(DateUtil.dayHeader(start)) \(DateUtil.time(start))〜\(DateUtil.time(end))")
        }
        return String(localized: "\(DateUtil.dayHeader(start)) \(DateUtil.time(start))〜\(DateUtil.dayHeader(end)) \(DateUtil.time(end))")
    }
}
