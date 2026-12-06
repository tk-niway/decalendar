import Foundation

/// 繰り返しの予定の回を探す範囲。
enum EventSearchRange {
    /// EventKit の述語が受け付ける期間の上限は 4 年。
    private static let maxYears = 4

    /// `occurrenceDate` の前後 1 年と、`startDate` の 1 日前〜`endDate` の 1 日後を合わせた範囲。
    /// 上限を超えないよう、長さを 4 年 − 1 日までに切り詰める(開始側を残す)。
    /// その回をほかで 1 年以内に動かしても見つかる。
    static func forOccurrence(
        occurrenceDate: Date,
        startDate: Date,
        endDate: Date,
        calendar: Calendar = DateUtil.calendar
    ) -> DateInterval {
        func shift(_ date: Date, _ component: Calendar.Component, _ value: Int) -> Date {
            calendar.date(byAdding: component, value: value, to: date) ?? date
        }
        let lower = min(shift(occurrenceDate, .year, -1), shift(startDate, .day, -1))
        var upper = max(shift(occurrenceDate, .year, 1), shift(endDate, .day, 1))
        let limit = shift(shift(lower, .year, maxYears), .day, -1)
        if upper > limit { upper = limit }
        return DateInterval(start: lower, end: max(upper, lower))
    }

    /// まず探す狭い範囲。`startDate` の 1 日前 〜 `endDate` の 1 日後。長さは 4 年 − 1 日までに切る(開始側を残す)。
    static func aroundOccurrence(startDate: Date, endDate: Date, calendar: Calendar = DateUtil.calendar) -> DateInterval {
        func shift(_ date: Date, _ component: Calendar.Component, _ value: Int) -> Date {
            calendar.date(byAdding: component, value: value, to: date) ?? date
        }
        let lower = shift(startDate, .day, -1)
        var upper = shift(endDate, .day, 1)
        let limit = shift(shift(lower, .year, maxYears), .day, -1)
        if upper > limit { upper = limit }
        return DateInterval(start: lower, end: max(upper, lower))
    }

    /// `ranges` を前から順に `fetch` し、`pick` が見つけた最初のものを返す。見つからなければ nil。
    static func search<Item, Found>(
        _ ranges: [DateInterval],
        fetch: (DateInterval) -> [Item],
        pick: ([Item]) -> Found?
    ) -> Found? {
        for range in ranges {
            if let found = pick(fetch(range)) { return found }
        }
        return nil
    }
}
