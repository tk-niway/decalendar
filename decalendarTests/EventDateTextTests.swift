import Foundation
import Testing
@testable import decalendar

nonisolated private func date(_ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
    TestDate.make(2026, 12, day, hour, minute, second)
}

struct EventDateTextTests {
    private func text(_ start: Date, _ end: Date, allDay: Bool = false) -> String {
        EventDateText.make(start: start, end: end, isAllDay: allDay, calendar: TestDate.calendar)
    }

    @Test("時刻付きで 1 日")
    func timedSingleDay() {
        #expect(text(date(3, 15), date(3, 16)) == "12月3日(木) 15:00〜16:00")
    }

    @Test("終日 1 日は、終了が翌日 0:00 でも 23:59:59 でも同じ", arguments: [date(4), date(3, 23, 59, 59)])
    func allDaySingleDay(end: Date) {
        #expect(text(date(3), end, allDay: true) == "12月3日(木) 終日")
    }

    @Test("終日で複数日")
    func allDayMultipleDays() {
        #expect(text(date(3), date(6), allDay: true) == "12月3日(木)〜12月5日(土) 終日")
    }

    @Test("日をまたぐ")
    func crossingMidnight() {
        #expect(text(date(3, 22), date(4, 1)) == "12月3日(木) 22:00〜12月4日(金) 1:00")
    }

    @Test("翌日 0:00 に終わる")
    func endingAtMidnight() {
        #expect(text(date(3, 23), date(4, 0)) == "12月3日(木) 23:00〜12月4日(金) 0:00")
    }

    @Test("時の 0 埋めはしない")
    func noZeroPaddedHour() {
        #expect(text(date(3, 9, 5), date(3, 10)) == "12月3日(木) 9:05〜10:00")
    }
}
