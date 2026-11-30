import Foundation
import SwiftUI
@testable import decalendar

/// テストで使う日時。タイムゾーンは Asia/Tokyo に固定し、実行する Mac の設定に頼らない。
nonisolated enum TestDate {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    /// 年月日時分秒から日時を作る。
    static func make(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
    }

    /// 基準日(2026 年 11 月 24 日(火))の時刻。
    static func today(_ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
        make(2026, 11, 24, hour, minute, second)
    }
}

/// 基準日の時刻を短く書くための関数。
nonisolated func at(_ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
    TestDate.today(hour, minute, second)
}

/// テスト用の予定を作る。
func makeEvent(
    _ title: String,
    _ start: Date,
    _ end: Date,
    allDay: Bool = false,
    calendarID: String = "cal",
    meetingURL: URL? = nil,
    declined: Bool = false
) -> CalendarEvent {
    CalendarEvent(
        id: UUID().uuidString,
        title: title,
        startDate: start,
        endDate: end,
        isAllDay: allDay,
        color: .blue,
        calendarID: calendarID,
        meetingURL: meetingURL,
        isDeclined: declined
    )
}

/// 基準日(11/24)の終日予定。
func makeAllDayEvent(_ title: String, meetingURL: URL? = nil) -> CalendarEvent {
    makeEvent(title, TestDate.make(2026, 11, 24), TestDate.make(2026, 11, 25), allDay: true, meetingURL: meetingURL)
}

/// メニューバーの予定の選び方の設定を作る。書かない項目は既定値。
func makeOptions(
    hiddenCalendarIDs: Set<String> = [],
    leadMinutes: Int = 30,
    meetingOnly: Bool = false,
    showAllDay: Bool = false,
    hideTitle: Bool = false
) -> MenuBarEventOptions {
    MenuBarEventOptions(
        hiddenCalendarIDs: hiddenCalendarIDs,
        leadMinutes: leadMinutes,
        meetingOnly: meetingOnly,
        showAllDay: showAllDay,
        hideTitle: hideTitle
    )
}

/// `MenuBarEvent.pick` を、Asia/Tokyo の `Calendar` を渡して呼ぶ。
func pickMenuBarEvent(
    _ events: [CalendarEvent],
    now: Date,
    options: MenuBarEventOptions = makeOptions()
) -> MenuBarEvent? {
    MenuBarEvent.pick(from: events, now: now, options: options, calendar: TestDate.calendar)
}
