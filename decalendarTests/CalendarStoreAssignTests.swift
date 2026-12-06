import EventKit
import Foundation
import Testing
@testable import decalendar

/// 予定への代入(終日から時刻付きにするときのタイムゾーン)。EKEvent の作成にカレンダーの許可は要らない。
struct CalendarStoreAssignTests {
    /// テストの実行環境のタイムゾーン(Asia/Tokyo)と違うものにする(環境の値が入っただけでは通らないように)。
    private let losAngeles = TimeZone(identifier: "America/Los_Angeles")!
    private let london = TimeZone(identifier: "Europe/London")!

    private func values(allDay: Bool) -> EventValues {
        EventValues(
            title: "予定", isAllDay: allDay,
            startDate: TestDate.make(2026, 12, 3, 15), endDate: TestDate.make(2026, 12, 3, 16),
            location: nil, notes: nil
        )
    }

    private func allDayEvent() -> EKEvent {
        let event = EKEvent(eventStore: EKEventStore())
        event.isAllDay = true
        event.timeZone = nil
        return event
    }

    @Test("終日から時刻付きにするとき、タイムゾーンがなければ入れる")
    func setsTimeZoneWhenLeavingAllDay() {
        let event = allDayEvent()
        CalendarStore.assign(values(allDay: false), fields: [.isAllDay, .dates], to: event, timeZone: losAngeles)
        #expect(!event.isAllDay)
        #expect(event.timeZone == losAngeles)
        #expect(event.timeZone != DateUtil.calendar.timeZone)
    }

    @Test("タイムゾーンがあれば変えない")
    func keepsExistingTimeZone() {
        let event = allDayEvent()
        event.isAllDay = false
        event.timeZone = london
        CalendarStore.assign(values(allDay: false), fields: [.isAllDay, .dates], to: event, timeZone: losAngeles)
        #expect(event.timeZone == london)
    }

    @Test("終日にするときは触らない")
    func leavesTimeZoneWhenBecomingAllDay() {
        let event = EKEvent(eventStore: EKEventStore())
        event.isAllDay = false
        event.timeZone = nil
        CalendarStore.assign(values(allDay: true), fields: [.isAllDay, .dates], to: event, timeZone: losAngeles)
        #expect(event.isAllDay)
        #expect(event.timeZone == nil)
    }

    @Test("終日の切り替えを含まない代入では、タイムゾーンを入れない")
    func ignoresWhenAllDayIsNotAssigned() {
        let event = allDayEvent()
        CalendarStore.assign(values(allDay: false), fields: [.title], to: event, timeZone: losAngeles)
        #expect(event.timeZone == nil)
    }
}
