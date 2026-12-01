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
}
