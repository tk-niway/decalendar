import Foundation
import Testing
@testable import decalendar

nonisolated private func date(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
    TestDate.make(2026, month, day, hour, minute, second)
}

struct AllDayDatesTests {
    @Test("EventKit の値から最初の日と最後の日を求める", arguments: [
        (date(12, 3), date(12, 4), date(12, 3), date(12, 3)),            // 終了が翌日の 0:00
        (date(12, 3), date(12, 3, 23, 59, 59), date(12, 3), date(12, 3)),  // 終了が最後の日の 23:59:59
        (date(12, 3), date(12, 6), date(12, 3), date(12, 5)),            // 複数日
        (date(12, 3), date(12, 3), date(12, 3), date(12, 3)),            // 終了が開始と同じ
    ])
    func readDays(start: Date, end: Date, first: Date, last: Date) {
        let days = AllDayDates.days(start: start, end: end, calendar: TestDate.calendar)
        #expect(days.first == first)
        #expect(days.last == last)
    }

    @Test("書き込む値は、最初の日の 0:00 と最後の日の 23:59:59")
    func writeRange() {
        let range = AllDayDates.eventKitRange(first: date(12, 3), last: date(12, 5), calendar: TestDate.calendar)
        #expect(range.start == date(12, 3))
        #expect(range.end == date(12, 5, 23, 59, 59))
    }

    @Test("書き込んだ値を読み込むと元の日に戻る", arguments: [
        (date(12, 3), date(12, 3)),
        (date(12, 3), date(12, 5)),
        (date(12, 31), date(12, 31)),
    ])
    func roundTrip(first: Date, last: Date) {
        let range = AllDayDates.eventKitRange(first: first, last: last, calendar: TestDate.calendar)
        let days = AllDayDates.days(start: range.start, end: range.end, calendar: TestDate.calendar)
        #expect(days.first == first)
        #expect(days.last == last)
    }
}
