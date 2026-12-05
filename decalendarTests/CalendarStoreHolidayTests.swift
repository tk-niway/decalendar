import Foundation
import Testing
@testable import decalendar

struct CalendarStoreHolidayTests {
    private func day(_ month: Int, _ dayOfMonth: Int) -> Date {
        TestDate.make(2027, month, dayOfMonth)
    }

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
        ])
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
        ])
        #expect(holidays.isEmpty)
    }

    @Test("同じ日に祝日が重なると、「・」でつなぐ。タイトルのない予定は飛ばす")
    func joinsNames() {
        let holidays = CalendarStore.makeHolidays([
            (title: "元日", start: day(1, 1), end: endOfDay(1, 1)),
            (title: "New Year", start: day(1, 1), end: endOfDay(1, 1)),
            (title: nil, start: day(1, 2), end: endOfDay(1, 2)),
            (title: "", start: day(1, 3), end: endOfDay(1, 3)),
        ])
        #expect(holidays == [day(1, 1): "元日・New Year"])
    }
}
