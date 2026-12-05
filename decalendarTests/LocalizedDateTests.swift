import Foundation
import Testing
@testable import decalendar

/// 日付と時刻の書式を、4 言語で確かめる。
struct LocalizedDateTests {
    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        TestDate.make(year, month, day, hour, minute)
    }

    private func week(containing date: Date) -> [Date] {
        DateUtil.weekDays(containing: date)
    }

    @Test("月の見出し", arguments: [
        (AppLanguage.ja, "2026年12月"),
        (.en, "December 2026"),
        (.zhHans, "2026年12月"),
        (.zhHant, "2026年12月"),
    ])
    func monthTitle(language: AppLanguage, expected: String) {
        #expect(DateUtil.monthTitle(date(2026, 12, 5), language: language) == expected)
    }

    @Test("ミニカレンダーの月の見出し(英語は短い月名)", arguments: [
        (AppLanguage.ja, "2026年12月"),
        (.en, "Dec 2026"),
        (.zhHans, "2026年12月"),
        (.zhHant, "2026年12月"),
    ])
    func compactMonthTitle(language: AppLanguage, expected: String) {
        #expect(DateUtil.monthTitle(date(2026, 12, 5), compact: true, language: language) == expected)
        #expect(DateUtil.monthTitle(date(2026, 9, 5), compact: true, language: .en) == "Sep 2026")
    }

    @Test("週の見出し(同じ月)", arguments: [
        (AppLanguage.ja, "2026年11月22日 〜 11月28日"),
        (.en, "Nov 22 – Nov 28, 2026"),
        (.zhHans, "2026年11月22日 – 11月28日"),
        (.zhHant, "2026年11月22日 – 11月28日"),
    ])
    func weekTitle(language: AppLanguage, expected: String) {
        #expect(DateUtil.weekTitle(week(containing: date(2026, 11, 24)), language: language) == expected)
    }

    @Test("週の見出し(月をまたぐ)")
    func weekTitleAcrossMonths() {
        let days = week(containing: date(2026, 12, 1))  // 11/29 〜 12/5
        #expect(DateUtil.weekTitle(days, language: .ja) == "2026年11月29日 〜 12月5日")
        #expect(DateUtil.weekTitle(days, language: .en) == "Nov 29 – Dec 5, 2026")
        #expect(DateUtil.weekTitle(days, language: .zhHans) == "2026年11月29日 – 12月5日")
    }

    @Test("週の見出し(年をまたぐ。日本語・中国語は最初の日の年を 1 回、英語は両方に付ける)")
    func weekTitleAcrossYears() {
        let days = week(containing: date(2027, 1, 1))  // 2026/12/27 〜 2027/1/2
        #expect(DateUtil.weekTitle(days, language: .ja) == "2026年12月27日 〜 1月2日")
        #expect(DateUtil.weekTitle(days, language: .en) == "Dec 27, 2026 – Jan 2, 2027")
        #expect(DateUtil.weekTitle(days, language: .zhHans) == "2026年12月27日 – 1月2日")
        #expect(DateUtil.weekTitle(days, language: .zhHant) == "2026年12月27日 – 1月2日")
        #expect(DateUtil.weekTitle([], language: .en) == "")
    }

    @Test("週の見出しの幅の候補")
    func weekTitleWidthSamples() {
        #expect(DateUtil.weekTitleWidthSamples(language: .ja) == ["2026年12月28日 〜 12月28日"])
        #expect(DateUtil.weekTitleWidthSamples(language: .zhHans) == ["2026年12月28日 – 12月28日"])
        #expect(DateUtil.weekTitleWidthSamples(language: .zhHant) == ["2026年12月28日 – 12月28日"])
        let english = DateUtil.weekTitleWidthSamples(language: .en)
        #expect(english.count == 13)
        #expect(english.contains("Sep 28 – Sep 28, 2026"))
        #expect(english.contains("May 28 – May 28, 2026"))
        #expect(english.last == "Dec 28, 2026 – Dec 28, 2027")
    }

    @Test("日付の見出し", arguments: [
        (AppLanguage.ja, "12月5日(土)"),
        (.en, "Sat, Dec 5"),
        (.zhHans, "12月5日 周六"),
        (.zhHant, "12月5日 週六"),
    ])
    func dayHeader(language: AppLanguage, expected: String) {
        #expect(DateUtil.dayHeader(date(2026, 12, 5), language: language) == expected)
    }

    @Test("曜日の記号")
    func weekdaySymbols() {
        #expect(DateUtil.weekdaySymbols(language: .ja) == ["日", "月", "火", "水", "木", "金", "土"])
        #expect(DateUtil.weekdaySymbols(.narrow, language: .ja) == ["日", "月", "火", "水", "木", "金", "土"])
        #expect(DateUtil.weekdaySymbols(language: .en) == ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"])
        #expect(DateUtil.weekdaySymbols(.narrow, language: .en) == ["S", "M", "T", "W", "T", "F", "S"])
        #expect(DateUtil.weekdaySymbols(language: .zhHans) == ["日", "一", "二", "三", "四", "五", "六"])
        #expect(DateUtil.weekdaySymbols(.narrow, language: .zhHant) == ["日", "一", "二", "三", "四", "五", "六"])
    }

    @Test("週表示の列の曜日", arguments: [
        (AppLanguage.ja, "(土)"),
        (.en, "Sat"),
        (.zhHans, "周六"),
        (.zhHant, "週六"),
    ])
    func weekColumnWeekday(language: AppLanguage, expected: String) {
        #expect(DateUtil.weekColumnWeekday(date(2026, 12, 5), language: language) == expected)
    }

    @Test("時刻は、どの言語でも 24 時間表記(時は 0 埋めなし)", arguments: AppLanguage.allCases)
    func time(language: AppLanguage) {
        #expect(DateUtil.time(date(2026, 12, 5, 9, 5), language: language) == "9:05")
        #expect(DateUtil.time(date(2026, 12, 5, 15, 0), language: language) == "15:00")
        #expect(DateUtil.time(date(2026, 12, 5, 0, 0), language: language) == "0:00")
    }

    @Test("時刻の範囲", arguments: [
        (AppLanguage.ja, "9:00〜10:00"),
        (.en, "9:00–10:00"),
        (.zhHans, "9:00–10:00"),
        (.zhHant, "9:00–10:00"),
    ])
    func timeRange(language: AppLanguage, expected: String) {
        #expect(DateUtil.timeRange(date(2026, 12, 5, 9, 0), date(2026, 12, 5, 10, 0), language: language) == expected)
    }

    @Test("日本語の既定の書式は、今までと同じ")
    func japaneseDefaults() {
        #expect(DateUtil.monthTitle(date(2026, 11, 24)) == "2026年11月")
        #expect(DateUtil.dayHeader(date(2026, 11, 24)) == "11月24日(火)")
        #expect(DateUtil.timeRange(date(2026, 11, 24, 9, 0), date(2026, 11, 24, 10, 0)) == "9:00〜10:00")
    }
}
