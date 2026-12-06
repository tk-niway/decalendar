import EventKit
import Foundation
import Testing
@testable import decalendar

/// EventKit の予定から `CalendarEvent` を作るときの、値がないときの扱い。
struct CalendarEventTests {
    @Test("カレンダーと日時のない EKEvent からは作らない")
    func eventWithoutCalendarAndDates() {
        let event = EKEvent(eventStore: EKEventStore())
        #expect(CalendarEvent(event) == nil)
        #expect(MCPEventCandidate(event, collationLocale: Locale(identifier: "ja_JP")) == nil)
    }
}
