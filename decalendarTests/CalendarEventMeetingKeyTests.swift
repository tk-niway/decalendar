import Foundation
import Testing
@testable import decalendar

struct CalendarEventMeetingKeyTests {
    @Test("招待の ID の整え方", arguments: [
        (nil, nil),
        ("", nil),
        ("  \n", nil),
        ("abc", "abc"),
        (" abc ", "abc"),
    ] as [(String?, String?)])
    func normalizedExternalID(raw: String?, expected: String?) {
        #expect(CalendarEvent.normalizedExternalID(raw) == expected)
    }

    @Test("招待の ID は大文字小文字を区別する")
    func externalIDIsCaseSensitive() {
        #expect(CalendarEvent.normalizedExternalID("ABC") != CalendarEvent.normalizedExternalID("abc"))
    }

    @Test("招待の ID がないと、会議のキーも nil")
    func meetingKeyIsNilWithoutExternalID() {
        #expect(makeEvent("A", at(14), at(15)).meetingKey == nil)
        #expect(makeEvent("A", at(14), at(15), externalID: "  ").meetingKey == nil)
    }

    @Test("招待の ID と開始時刻が同じなら、会議のキーが等しい")
    func meetingKeyEquality() {
        let base = makeEvent("A", at(14), at(15), calendarID: "x", externalID: "uid-1")
        let sameInOtherCalendar = makeEvent("B", at(14), at(16), calendarID: "y", externalID: "uid-1")
        let otherStart = makeEvent("A", at(15), at(16), externalID: "uid-1")
        let otherID = makeEvent("A", at(14), at(15), externalID: "uid-2")
        #expect(base.meetingKey != nil)
        #expect(base.meetingKey == sameInOtherCalendar.meetingKey)
        #expect(base.meetingKey != otherStart.meetingKey)
        #expect(base.meetingKey != otherID.meetingKey)
    }
}
