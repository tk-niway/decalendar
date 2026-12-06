import Foundation
import Testing
@testable import decalendar

nonisolated private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
    TestDate.make(year, month, day, hour, minute, second)
}

struct DateUtilTests {
    // MARK: - Calendar の使い回し

    @Test("DateUtil.calendar を何度読んでも、Calendar を作り直さない")
    func calendarIsReused() {
        _ = DateUtil.calendar
        let before = DateUtil.calendarBuildCount
        for _ in 0..<1000 {
            _ = DateUtil.calendar
        }
        #expect(DateUtil.calendarBuildCount == before)
    }

    // MARK: - 日曜始まりの週

    @Test("週の 7 日間は日曜始まり", arguments: [
        date(2026, 11, 24, 15, 30),  // 火曜
        date(2026, 11, 22, 0, 0),    // 日曜の 0:00
        date(2026, 11, 28, 23, 59),  // 土曜の深夜
    ])
    func weekDays(_ day: Date) {
        #expect(DateUtil.weekDays(containing: day) == (22...28).map { date(2026, 11, $0) })
    }

    @Test("年をまたぐ週")
    func weekDaysAcrossYear() {
        let expected = [
            date(2026, 12, 27), date(2026, 12, 28), date(2026, 12, 29), date(2026, 12, 30),
            date(2026, 12, 31), date(2027, 1, 1), date(2027, 1, 2),
        ]
        #expect(DateUtil.weekDays(containing: date(2027, 1, 1, 12)) == expected)
    }

    // MARK: - 月のマス目

    @Test("月のマス目の件数、最初、最後", arguments: [
        (date(2026, 2, 10), 28, date(2026, 2, 1), date(2026, 2, 28)),        // 日曜始まりの 28 日の月はちょうど 4 週
        (date(2026, 11, 30, 23, 59), 35, date(2026, 11, 1), date(2026, 12, 5)),  // 5 週。月末の深夜でも同じ月
        (date(2026, 5, 1), 42, date(2026, 4, 26), date(2026, 6, 6)),         // 金曜始まりの 31 日の月は 6 週
        (date(2026, 8, 15), 42, date(2026, 7, 26), date(2026, 9, 5)),        // 土曜始まりは 6 週
        (date(2026, 12, 1), 35, date(2026, 11, 29), date(2027, 1, 2)),       // 翌年の日付を含む
        (date(2027, 1, 1), 42, date(2026, 12, 27), date(2027, 2, 6)),        // 前年の日付を含む
        (date(2028, 2, 29), 35, date(2028, 1, 30), date(2028, 3, 4)),        // うるう年の 2 月
        (date(2027, 2, 1), 35, date(2027, 1, 31), date(2027, 3, 6)),         // うるう年でない 2 月
    ])
    func monthGrid(_ day: Date, _ count: Int, _ first: Date, _ last: Date) {
        let grid = DateUtil.monthGrid(containing: day)
        #expect(grid.count == count)
        #expect(grid.first == first)
        #expect(grid.last == last)
    }

    @Test("うるう日")
    func leapDay() {
        #expect(DateUtil.monthGrid(containing: date(2028, 2, 1)).contains(date(2028, 2, 29)))
        let february2027 = date(2027, 2, 1)
        let daysInFebruary = DateUtil.monthGrid(containing: february2027).filter { DateUtil.isSameMonth($0, february2027) }
        #expect(daysInFebruary.count == 28)
    }

    @Test("36 か月(2026/1〜2028/12)のマス目の性質", arguments: 0..<36)
    func monthGridProperties(_ index: Int) {
        let month = date(2026 + index / 12, index % 12 + 1, 1)
        let grid = DateUtil.monthGrid(containing: month)
        #expect(grid.count % 7 == 0)
        #expect((28...42).contains(grid.count))
        #expect(DateUtil.weekday(grid.first!) == 1)
        let daysInMonth = TestDate.calendar.range(of: .day, in: .month, for: month)!.count
        #expect(grid.filter { DateUtil.isSameMonth($0, month) }.count == daysInMonth)
        let isContinuous = zip(grid, grid.dropFirst()).allSatisfy {
            TestDate.calendar.dateComponents([.day], from: $0, to: $1).day == 1
        }
        #expect(isContinuous)
    }

    // MARK: - 書式

    @Test("年月の書式")
    func monthTitle() {
        #expect(DateUtil.monthTitle(date(2026, 11, 24)) == "2026年11月")
    }

    @Test("週の書式")
    func weekTitle() {
        #expect(DateUtil.weekTitle(DateUtil.weekDays(containing: date(2026, 11, 24))) == "2026年11月22日 〜 11月28日")
        // 年は最初の日の年。
        #expect(DateUtil.weekTitle(DateUtil.weekDays(containing: date(2027, 1, 1))) == "2026年12月27日 〜 1月2日")
        #expect(DateUtil.weekTitle([]) == "")
    }

    @Test("日付の見出しの書式")
    func dayHeader() {
        #expect(DateUtil.dayHeader(date(2026, 11, 24)) == "11月24日(火)")
        #expect(DateUtil.dayHeader(date(2026, 11, 22)) == "11月22日(日)")
    }

    @Test("時刻の書式(時は 0 埋めなし、分は 2 桁)", arguments: [
        (date(2026, 11, 24, 9, 5), "9:05"),
        (date(2026, 11, 24, 0, 0), "0:00"),
        (date(2026, 11, 24, 23, 59), "23:59"),
    ])
    func time(_ day: Date, _ expected: String) {
        #expect(DateUtil.time(day) == expected)
    }

    // MARK: - その他の計算

    @Test("曜日(1 = 日曜、7 = 土曜)")
    func weekday() {
        #expect(DateUtil.weekday(date(2026, 11, 22)) == 1)
        #expect(DateUtil.weekday(date(2026, 11, 28)) == 7)
    }

    @Test("月の初日")
    func startOfMonth() {
        #expect(DateUtil.startOfMonth(date(2026, 11, 24, 15)) == date(2026, 11, 1))
    }

    @Test("月を足す(年をまたぐ)")
    func addMonths() {
        #expect(DateUtil.addMonths(date(2026, 12, 1), 1) == date(2027, 1, 1))
        #expect(DateUtil.addMonths(date(2027, 1, 1), -1) == date(2026, 12, 1))
    }

    @Test("日の始まり")
    func startOfDay() {
        #expect(DateUtil.startOfDay(date(2026, 11, 24, 23, 59)) == date(2026, 11, 24))
    }

    @Test("同じ日か")
    func isSameDay() {
        #expect(DateUtil.isSameDay(date(2026, 11, 24, 0, 0), date(2026, 11, 24, 23, 59, 59)))
        #expect(!DateUtil.isSameDay(date(2026, 11, 24, 23, 59, 59), date(2026, 11, 25)))
    }

    // MARK: - 書式の使い回し

    @Test("タイムゾーンが変わったら、書式を作り直し、新しいタイムゾーンで書く")
    func formatterFollowsTimeZone() throws {
        var cache = DateFormatterCache()
        let tokyo = CalendarCache.make(timeZone: try #require(TimeZone(identifier: "Asia/Tokyo")))
        let utc = CalendarCache.make(timeZone: try #require(TimeZone(identifier: "UTC")))
        let instant = Date(timeIntervalSince1970: 0)  // UTC の 0:00

        #expect(cache.formatter("HH:mm", language: .ja, calendar: tokyo).string(from: instant) == "09:00")
        #expect(cache.formatter("HH:mm", language: .ja, calendar: utc).string(from: instant) == "00:00")
        #expect(cache.buildCount == 2)
    }

    @Test("同じタイムゾーンなら作り直さない")
    func formatterIsReusedInSameTimeZone() throws {
        var cache = DateFormatterCache()
        let tokyo = CalendarCache.make(timeZone: try #require(TimeZone(identifier: "Asia/Tokyo")))
        for _ in 0..<10 {
            _ = cache.formatter("HH:mm", language: .ja, calendar: tokyo)
            _ = cache.formatter("H:mm", language: .ja, calendar: tokyo)
        }
        #expect(cache.buildCount == 2)
    }
}
