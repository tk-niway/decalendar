import Foundation
import Testing
@testable import decalendar

struct CalendarStoreHolidayTests {
    private func day(_ month: Int, _ dayOfMonth: Int) -> Date {
        TestDate.make(2027, month, dayOfMonth)
    }

    /// 予定が入る日を絞らない、広い期間。
    private let wide = DateInterval(start: TestDate.make(2026, 1, 1), end: TestDate.make(2028, 1, 1))

    /// 終日の予定の終わり(最後の日の 23:59:59)。
    private func endOfDay(_ month: Int, _ dayOfMonth: Int) -> Date {
        TestDate.make(2027, month, dayOfMonth, 23, 59, 59)
    }

    @Test("出勤日の予定は祝日名にならず、休みの期間と祝日は残る")
    func skipsWorkdays() {
        let holidays = CalendarStore.makeHolidays([
            (title: "春节（休）", start: day(2, 10), end: endOfDay(2, 12)),  // 3 日間
            (title: "春节（班）", start: day(2, 7), end: endOfDay(2, 7)),
            (title: "春节（班）", start: day(2, 20), end: endOfDay(2, 20)),
            (title: "春节", start: day(2, 6), end: endOfDay(2, 6)),
        ], within: [wide])
        #expect(holidays[day(2, 6)] == "春节")
        #expect(holidays[day(2, 7)] == nil)
        #expect(holidays[day(2, 10)] == "春节（休）")
        #expect(holidays[day(2, 11)] == "春节（休）")
        #expect(holidays[day(2, 12)] == "春节（休）")
        #expect(holidays[day(2, 20)] == nil)
        #expect(holidays.count == 4)
    }

    @Test("出勤日だけの日は、祝日名が付かない")
    func workdayOnlyDay() {
        let holidays = CalendarStore.makeHolidays([
            (title: "Special Working Day", start: day(2, 7), end: endOfDay(2, 7)),
            (title: "調休上班", start: day(2, 8), end: endOfDay(2, 8)),
        ], within: [wide])
        #expect(holidays.isEmpty)
    }

    @Test("同じ日に祝日が重なると、「・」でつなぐ。タイトルのない予定は飛ばす")
    func joinsNames() {
        let holidays = CalendarStore.makeHolidays([
            (title: "元日", start: day(1, 1), end: endOfDay(1, 1)),
            (title: "New Year", start: day(1, 1), end: endOfDay(1, 1)),
            (title: nil, start: day(1, 2), end: endOfDay(1, 2)),
            (title: "", start: day(1, 3), end: endOfDay(1, 3)),
        ], within: [wide])
        #expect(holidays == [day(1, 1): "元日・New Year"])
    }
}

// MARK: - 期間、夏時間

extension CalendarStoreHolidayTests {
    @Test("1900〜2100 年の祝日の予定でも、期間の日だけに入る")
    func longEventIsClippedToRange() {
        let february = DateInterval(start: TestDate.make(2027, 2, 1), end: TestDate.make(2027, 3, 1))
        let clock = ContinuousClock()
        var holidays: [Date: String] = [:]
        let elapsed = clock.measure {
            holidays = CalendarStore.makeHolidays(
                [(title: "長い祝日", start: TestDate.make(1900, 1, 1), end: TestDate.make(2100, 1, 1))],
                within: [february]
            )
        }
        #expect(holidays.count == 28)
        #expect(holidays[day(2, 1)] == "長い祝日")
        #expect(holidays[day(2, 28)] == "長い祝日")
        #expect(holidays[day(3, 1)] == nil)
        #expect(elapsed < .seconds(1))
    }

    @Test("0 時に夏時間が始まる日をまたぐ連休でも、各日のキーが 0 時")
    func daylightSavingStartingAtMidnight() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/Sao_Paulo"))
        func date(_ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: 2017, month: month, day: day))!
        }
        // 2017/10/15 の 0 時に夏時間が始まる(0 時がなく、1 時から始まる)。
        let holidays = CalendarStore.makeHolidays(
            [(title: "連休", start: date(10, 14), end: date(10, 17))],
            within: [DateInterval(start: date(10, 1), end: date(11, 1))],
            calendar: calendar
        )
        let expected = [14, 15, 16].map { calendar.startOfDay(for: date(10, $0)) }
        #expect(holidays.keys.sorted() == expected)
    }

    @Test("2 つの期間にまたがる祝日は、同じ名前を 2 回つながない")
    func overlappingRangesDoNotRepeatNames() {
        let ranges = [
            DateInterval(start: day(2, 1), end: day(2, 12)),
            DateInterval(start: day(2, 8), end: day(2, 20)),
        ]
        let holidays = CalendarStore.makeHolidays(
            [(title: "春节", start: day(2, 9), end: endOfDay(2, 11))],
            within: ranges
        )
        #expect(holidays == [day(2, 9): "春节", day(2, 10): "春节", day(2, 11): "春节"])
    }

    @Test("離れた 2 つの期間にまたがる祝日は、間の日に入らない")
    func daysBetweenRangesAreSkipped() {
        let ranges = [
            DateInterval(start: day(2, 1), end: day(2, 5)),
            DateInterval(start: day(2, 10), end: day(2, 15)),
        ]
        let holidays = CalendarStore.makeHolidays(
            [(title: "長期", start: day(2, 3), end: endOfDay(2, 12))],
            within: ranges
        )
        #expect(Set(holidays.keys) == [day(2, 3), day(2, 4), day(2, 10), day(2, 11), day(2, 12)])
    }
}
