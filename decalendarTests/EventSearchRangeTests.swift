import Foundation
import Testing
@testable import decalendar

nonisolated private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
    TestDate.make(year, month, day, hour)
}

struct EventSearchRangeTests {
    private let calendar = TestDate.calendar

    private func range(_ occurrence: Date, _ start: Date, _ end: Date) -> DateInterval {
        EventSearchRange.forOccurrence(occurrenceDate: occurrence, startDate: start, endDate: end, calendar: calendar)
    }

    private func years(_ value: Int, from date: Date) -> Date {
        calendar.date(byAdding: .year, value: value, to: date)!
    }

    @Test("回が動いていなければ、前後 1 年")
    func notMoved() {
        let start = date(2026, 12, 3, 15)
        let result = range(start, start, date(2026, 12, 3, 16))
        #expect(result.start == years(-1, from: start))
        #expect(result.end == years(1, from: start))
    }

    @Test("回が 2 か月後に動いていても、動いた先を含む")
    func movedTwoMonths() {
        let occurrence = date(2026, 12, 3, 15)
        let start = date(2027, 2, 3, 15)
        let end = date(2027, 2, 3, 16)
        let result = range(occurrence, start, end)
        #expect(result.start <= start)
        #expect(result.end >= end)
    }

    @Test("回が 1 年より後に動いていると、動いた先の前後 1 日まで広がる")
    func movedMoreThanOneYear() {
        let occurrence = date(2026, 12, 3, 15)
        let start = date(2028, 6, 3, 15)
        let end = date(2028, 6, 3, 16)
        let result = range(occurrence, start, end)
        #expect(result.end == calendar.date(byAdding: .day, value: 1, to: end))
        #expect(result.start == years(-1, from: occurrence))
    }

    @Test("長さが 4 年を超えるときは、4 年 - 1 日に切り詰めて開始側を残す")
    func truncatedToLimit() {
        let occurrence = date(2026, 12, 3, 15)
        let start = date(2031, 1, 1, 15)
        let end = date(2031, 1, 1, 16)
        let result = range(occurrence, start, end)
        let lower = years(-1, from: occurrence)
        let limit = calendar.date(byAdding: .day, value: -1, to: years(4, from: lower))!
        #expect(result.start == lower)
        #expect(result.end == limit)
    }

    @Test("長さは常に 4 年未満")
    func alwaysUnderFourYears() {
        let occurrence = date(2026, 12, 3, 15)
        for start in [date(2026, 12, 3, 15), date(2028, 6, 3, 15), date(2031, 1, 1, 15), date(2020, 1, 1, 15)] {
            let result = range(occurrence, start, start.addingTimeInterval(3600))
            #expect(result.end < years(4, from: result.start))
        }
    }

    // MARK: - 狭い範囲と段階的な探索

    @Test("aroundOccurrence は、開始の 1 日前から終了の 1 日後")
    func aroundOccurrenceIsOneDayEitherSide() {
        let start = date(2026, 12, 3, 15)
        let end = date(2026, 12, 3, 16)
        let result = EventSearchRange.aroundOccurrence(startDate: start, endDate: end, calendar: calendar)
        #expect(result.start == calendar.date(byAdding: .day, value: -1, to: start))
        #expect(result.end == calendar.date(byAdding: .day, value: 1, to: end))
    }

    @Test("aroundOccurrence は、長さを 4 年 − 1 日に切る")
    func aroundOccurrenceIsLimited() {
        let start = date(2026, 12, 3, 15)
        let end = date(2036, 12, 3, 15)
        let result = EventSearchRange.aroundOccurrence(startDate: start, endDate: end, calendar: calendar)
        let lower = calendar.date(byAdding: .day, value: -1, to: start)!
        let limit = calendar.date(byAdding: .day, value: -1, to: calendar.date(byAdding: .year, value: 4, to: lower)!)!
        #expect(result.start == lower)
        #expect(result.end == limit)
    }

    private final class FetchLog {
        var fetched: [DateInterval] = []
    }

    private let narrow = DateInterval(start: date(2026, 12, 1), end: date(2026, 12, 5))
    private let wide = DateInterval(start: date(2025, 12, 1), end: date(2027, 12, 1))

    @Test("search は、最初の範囲で見つかれば次を取らない")
    func searchStopsAtFirstHit() {
        let log = FetchLog()
        let found: Int? = EventSearchRange.search([narrow, wide]) { range in
            log.fetched.append(range)
            return [1, 2, 3]
        } pick: { items in
            items.first { $0 == 2 }
        }
        #expect(found == 2)
        #expect(log.fetched == [narrow])
    }

    @Test("search は、見つからなければ次の範囲で探す")
    func searchFallsBackToNextRange() {
        let log = FetchLog()
        let found: Int? = EventSearchRange.search([narrow, wide]) { range in
            log.fetched.append(range)
            return range == narrow ? [1] : [1, 2]
        } pick: { items in
            items.first { $0 == 2 }
        }
        #expect(found == 2)
        #expect(log.fetched == [narrow, wide])
    }

    @Test("search は、どの範囲でも見つからなければ nil")
    func searchReturnsNilWhenMissing() {
        let found: Int? = EventSearchRange.search([narrow, wide]) { _ in [1] } pick: { items in
            items.first { $0 == 9 }
        }
        #expect(found == nil)
    }

    @Test("狭い範囲で見つかる回は、広い範囲で探したときと同じ")
    func narrowHitMatchesWideSearch() {
        struct Occurrence: Equatable {
            let itemID: String
            let date: Date
        }
        // 毎日の繰り返し。回の元の日時が回ごとに違う。
        let occurrences = (0..<800).map { Occurrence(itemID: "R", date: date(2025, 12, 1).addingTimeInterval(Double($0) * 86_400)) }
        let target = date(2026, 12, 3)
        func fetch(_ range: DateInterval) -> [Occurrence] {
            occurrences.filter { range.start <= $0.date && $0.date < range.end }
        }
        func pick(_ items: [Occurrence]) -> Occurrence? {
            items.first { $0.itemID == "R" && $0.date == target }
        }
        let narrowRange = EventSearchRange.aroundOccurrence(startDate: target, endDate: target.addingTimeInterval(3600), calendar: calendar)
        let wideRange = EventSearchRange.forOccurrence(
            occurrenceDate: target, startDate: target, endDate: target.addingTimeInterval(3600), calendar: calendar
        )
        let viaSteps = EventSearchRange.search([narrowRange, wideRange], fetch: fetch, pick: pick)
        #expect(viaSteps == pick(fetch(wideRange)))
        #expect(viaSteps?.date == target)
    }
}
