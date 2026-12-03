import Foundation
import Testing
@testable import decalendar

private let calendar = TestDate.calendar

private func person(
    _ name: String?, email: String? = nil, _ status: ParticipantStatus = .accepted,
    kind: ParticipantKind = .person, me: Bool = false
) -> ParticipantSnapshot {
    ParticipantSnapshot(name: name, url: email.map { "mailto:\($0)" }, status: status, kind: kind, isCurrentUser: me)
}

struct MCPEventJSONTests {
    @Test("カレンダーの項目: false は省く")
    func calendarItems() {
        let work = MCPCalendar(id: "w", title: "仕事", account: "iCloud", writable: true, holiday: false)
        #expect(MCPEventJSON.calendar(work, isDefaultForNewEvents: true).compactString()
            == #"{"account":"iCloud","default_for_new_events":true,"id":"w","title":"仕事","writable":true}"#)
        #expect(MCPEventJSON.calendar(work, isDefaultForNewEvents: false)["default_for_new_events"] == nil)
        let holiday = MCPCalendar(id: "h", title: "日本の祝日", account: "Google", writable: false, holiday: true)
        let json = MCPEventJSON.calendar(holiday, isDefaultForNewEvents: false)
        #expect(json["writable"] == false)
        #expect(json["holiday"] == true)
    }

    @Test("一覧の項目: 時刻付きの予定")
    func listItemTimed() {
        let event = makeEvent("定例", at(15), at(16), calendarID: "work", itemID: "ABC")
        let json = MCPEventJSON.listItem(event, calendar: calendar)
        #expect(json.compactString() == #"{"calendar_id":"work","end":"2026-11-24T16:00:00+09:00","id":"e.ABC","start":"2026-11-24T15:00:00+09:00","title":"定例"}"#)
    }

    @Test("一覧の項目: 終日の end は最後の日")
    func listItemAllDay() {
        // 2 日間(EventKit の end は最後の日の 23:59:59)。
        let event = makeEvent("出張", TestDate.make(2026, 12, 3), TestDate.make(2026, 12, 4, 23, 59, 59), allDay: true, itemID: "T")
        let json = MCPEventJSON.listItem(event, calendar: calendar)
        #expect(json["start"] == "2026-12-03")
        #expect(json["end"] == "2026-12-04")
        #expect(json["all_day"] == true)
        // 翌日の 0:00 の形でも同じ。
        let next = makeEvent("出張", TestDate.make(2026, 12, 3), TestDate.make(2026, 12, 5), allDay: true, itemID: "T")
        #expect(MCPEventJSON.listItem(next, calendar: calendar)["end"] == "2026-12-04")
        // 1 日だけなら start と同じ日。
        let one = makeEvent("休み", TestDate.make(2026, 12, 3), TestDate.make(2026, 12, 3, 23, 59, 59), allDay: true, itemID: "O")
        #expect(MCPEventJSON.listItem(one, calendar: calendar)["end"] == "2026-12-03")
    }

    @Test("一覧の項目: 繰り返し、招待、自分の出欠、変更できない、場所")
    func listItemFlags() {
        let attendance = EventAttendance.make(
            attendees: [person("私", .tentative, me: true), person("山田", email: "y@example.com")],
            organizer: person("山田", email: "y@example.com"), organizerIsCurrentUser: false
        )
        let event = makeEvent(
            "定例", at(10), at(11), itemID: "R", recurring: true, occurrenceDate: at(10), location: "会議室A",
            restriction: .invitation, invitation: true, attendance: attendance
        )
        let json = MCPEventJSON.listItem(event, calendar: calendar)
        #expect(json["id"] == "r.20261124T010000Z.R")
        #expect(json["recurring"] == true)
        #expect(json["invitation"] == true)
        #expect(json["my_response"] == "tentative")
        #expect(json["read_only"] == true)
        #expect(json["location"] == "会議室A")
        #expect(json["notes"] == nil)
    }

    @Test("書き込めないカレンダーの招待でも、invitation が分かる")
    func readOnlyInvitation() {
        let event = makeEvent("祝賀会", at(10), at(11), restriction: .readOnlyCalendar, invitation: true)
        let json = MCPEventJSON.listItem(event, calendar: calendar)
        #expect(json["invitation"] == true)
        #expect(json["read_only"] == true)
    }

    @Test("タイトルが空なら \"\" を出す。値のない項目は省く")
    func emptyTitle() {
        let event = CalendarEvent(
            id: "x", title: "(タイトルなし)", startDate: at(9), endDate: at(10), isAllDay: false, color: .blue, calendarID: "c",
            itemID: "x", editableTitle: ""
        )
        let json = MCPEventJSON.listItem(event, calendar: calendar)
        #expect(json["title"] == "")
        #expect(json["location"] == nil)
        #expect(json["recurring"] == nil)
        #expect(json["invitation"] == nil)
        #expect(json["my_response"] == nil)
        #expect(json["read_only"] == nil)
        #expect(json["all_day"] == nil)
    }

    @Test("出欠の値", arguments: [
        (AttendanceResponse.accepted, "accepted"), (.declined, "declined"), (.tentative, "tentative"),
        (.noReply, "no_reply"), (.delegated, "delegated"),
    ])
    func responseNames(response: AttendanceResponse, name: String) {
        #expect(MCPEventJSON.responseName(response) == name)
    }

    @Test("詳細: calendar、メモ、主催者、参加者、会議 URL、変更できない理由")
    func detail() {
        let attendance = EventAttendance.make(
            attendees: [
                person("私", email: "me@example.com", .accepted, me: true),
                person("佐藤", email: "sato@example.com", .declined),
                person("会議室1", kind: .room),
                person(nil, email: "nobody@example.com", .pending),
            ],
            organizer: person("山田", email: "yamada@example.com"),
            organizerIsCurrentUser: false
        )
        let event = makeEvent(
            "打ち合わせ", at(10), at(11), calendarID: "work", itemID: "D",
            notes: "<p>議題</p><p>見積もり</p>", restriction: .invitation, invitation: true, attendance: attendance
        )
        let withURL = CalendarEvent(
            id: event.id, title: event.title, startDate: event.startDate, endDate: event.endDate, isAllDay: false, color: .blue,
            calendarID: "work", meetingURL: URL(string: "https://meet.google.com/abc-defg-hij"), itemID: "D",
            notes: event.notes, calendarTitle: "仕事", editRestriction: .invitation, isInvitation: true, attendance: attendance
        )
        let json = MCPEventJSON.detail(withURL, calendar: calendar)
        #expect(json["calendar"]?["id"] == "work")
        #expect(json["calendar"]?["title"] == "仕事")
        #expect(json["calendar_id"] == nil)
        #expect(json["notes"] == "議題\n見積もり")
        #expect(json["meeting_url"] == "https://meet.google.com/abc-defg-hij")
        #expect(json["edit_restriction"] == "招待された予定は変更できません")
        #expect(json["my_response"] == "accepted")
        #expect(json["organizer"] == ["name": "山田", "email": "yamada@example.com"])

        let attendees = json["attendees"]?.arrayValue ?? []
        // 主催者 → 自分 → ほか(F11 と同じ並び。名前がなければメールアドレスで並べる)。会議室は除く。
        #expect(attendees.map { $0["name"]?.stringValue } == ["山田", "私", nil, "佐藤"])
        #expect(attendees[0]["organizer"] == true)
        #expect(attendees[0]["response"] == "accepted")
        #expect(attendees[1]["me"] == true)
        #expect(attendees[2]["email"] == "nobody@example.com")
        #expect(attendees[2]["response"] == "no_reply")
        #expect(attendees[3]["response"] == "declined")
        #expect(attendees[3]["me"] == nil)
    }

    @Test("詳細: 参加者がいなければ項目を出さない")
    func detailWithoutAttendees() {
        let json = MCPEventJSON.detail(makeEvent("一人", at(9), at(10), itemID: "S"), calendar: calendar)
        #expect(json["attendees"] == nil)
        #expect(json["organizer"] == nil)
        #expect(json["meeting_url"] == nil)
        #expect(json["edit_restriction"] == nil)
        #expect(json["notes"] == nil)
    }

    @Test("詳細: 書き込めないカレンダーの理由")
    func detailReadOnly() {
        let json = MCPEventJSON.detail(makeEvent("祝", at(9), at(10), restriction: .readOnlyCalendar), calendar: calendar)
        #expect(json["edit_restriction"] == "このカレンダーの予定は変更できません")
        #expect(json["read_only"] == true)
    }

    @Test("Attendee は name と email を持つ")
    func attendeeNameAndEmail() {
        let attendance = EventAttendance.make(
            attendees: [person("  佐藤  ", email: "sato%40x@example.com?subject=a"), person(nil, email: "a@b.c"), person("  ")],
            organizer: nil, organizerIsCurrentUser: false
        )
        let byName = Dictionary(uniqueKeysWithValues: attendance.attendees.map { ($0.displayName, $0) })
        #expect(byName["佐藤"]?.name == "佐藤")
        #expect(byName["佐藤"]?.email == "sato@x@example.com")
        #expect(byName["a@b.c"]?.name == nil)
        #expect(byName[EventAttendance.nameless]?.name == nil)
        #expect(byName[EventAttendance.nameless]?.email == nil)
    }
}
