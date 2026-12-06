import Foundation
import Testing
@testable import decalendar

struct HolidayCalendarRuleTests {
    /// 調べた各国の祝日カレンダーの名前(書き込めない購読のカレンダー)。
    nonisolated static let researchedNames = [
        // iCloud
        "日本の祝日", "Japan Holidays", "US Holidays", "UK Holidays", "中国大陆节假日",
        "台灣節日", "Taiwan Holidays", "香港節日", "Hong Kong Holidays",
        // Google
        "Holidays in Japan", "日本の祝日", "日本节假日", "日本節慶假日",
        "Holidays in United States", "アメリカ合衆国の祝日", "Holidays in United Kingdom",
        "Holidays in China", "中国节假日", "Holidays in Taiwan", "台灣的節慶假日",
        "Holidays in Hong Kong", "香港節慶假日",
        // 仕様の例
        "香港公眾假期",
    ]

    @Test("書き込めない + 調べた名前は、祝日カレンダー", arguments: researchedNames)
    func readOnlyResearchedNames(title: String) {
        #expect(HolidayCalendarRule.isHolidayCalendar(title: title, isWritable: false))
    }

    @Test("書き込めるカレンダーは、新しい規則では祝日カレンダーにならない")
    func writableIsNotHoliday() {
        #expect(!HolidayCalendarRule.isHolidayCalendar(title: "US Holidays", isWritable: true))
        #expect(!HolidayCalendarRule.isHolidayCalendar(title: "Holiday plans", isWritable: true))
        #expect(!HolidayCalendarRule.isHolidayCalendar(title: "中国大陆节假日", isWritable: true))
    }

    @Test("日本の祝日カレンダーは、今の規則どおり、書き込めるかを問わず祝日カレンダー", arguments: [
        "日本の祝日", "Japan Holidays", "Japanese Holidays", "Holidays in Japan", "JAPAN HOLIDAYS",
    ])
    func japaneseRuleIgnoresWritable(title: String) {
        #expect(HolidayCalendarRule.isHolidayCalendar(title: title, isWritable: true))
        #expect(HolidayCalendarRule.isHolidayCalendar(title: title, isWritable: false))
    }

    @Test("書き込めない + 祝日の名前でないものは、祝日カレンダーにならない", arguments: [
        "誕生日", "Birthdays", "仕事", "Work", "Home", "予定", "",
    ])
    func unrelatedNames(title: String) {
        #expect(!HolidayCalendarRule.isHolidayCalendar(title: title, isWritable: false))
        #expect(!HolidayCalendarRule.isHolidayCalendar(title: title, isWritable: true))
    }

    @Test("大文字と小文字は区別しない")
    func caseInsensitive() {
        #expect(HolidayCalendarRule.isHolidayCalendar(title: "US HOLIDAYS", isWritable: false))
        #expect(HolidayCalendarRule.isHolidayCalendar(title: "us holidays", isWritable: false))
        #expect(HolidayCalendarRule.isHolidayCalendar(title: "japan HOLIDAYS", isWritable: true))
    }

    @Test("出勤日の予定", arguments: [
        "春节（班）", "国庆节（班）", "劳动节（班）", "元旦(班)", "元旦（班）",
        "農曆春節補班", "补班", "调休上班", "補行上班", "班", " 班 ",
        "Special Working Day", "Workday", "work day", "WORKING DAY",
    ])
    func workdays(title: String) {
        #expect(HolidayCalendarRule.isWorkday(title: title))
    }

    @Test("休みの予定は、出勤日ではない", arguments: [
        "春节（休）", "春节", "春節補假", "Labor Day", "Labour Day", "振替休日", "International Workers' Day",
        "元日", "Christmas Day", "班長の日", "",
    ])
    func holidays(title: String) {
        // 「班長の日」は「班」で終わらず、「班」だけでもないので出勤日ではない。
        #expect(!HolidayCalendarRule.isWorkday(title: title))
    }
}
