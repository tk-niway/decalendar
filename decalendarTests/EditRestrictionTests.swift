import Testing
@testable import decalendar

struct EditRestrictionTests {
    @Test("書き込めるカレンダーで参加者なし")
    func editable() {
        #expect(EditRestriction.make(allowsContentModifications: true, hasAttendees: false, organizerIsCurrentUser: nil) == .none)
        #expect(EditRestriction.none.message == nil)
    }

    @Test("書き込めないカレンダー")
    func readOnly() {
        let result = EditRestriction.make(allowsContentModifications: false, hasAttendees: false, organizerIsCurrentUser: nil)
        #expect(result == .readOnlyCalendar)
        #expect(result.message == "このカレンダーの予定は変更できません")
    }

    @Test("参加者がいて主催者が自分でない")
    func invitation() {
        let result = EditRestriction.make(allowsContentModifications: true, hasAttendees: true, organizerIsCurrentUser: false)
        #expect(result == .invitation)
        #expect(result.message == "招待された予定は変更できません")
    }

    @Test("参加者がいて主催者が自分")
    func ownEvent() {
        #expect(EditRestriction.make(allowsContentModifications: true, hasAttendees: true, organizerIsCurrentUser: true) == .none)
    }

    @Test("参加者がいて主催者が取れないときは招待として扱う")
    func organizerUnknown() {
        #expect(EditRestriction.make(allowsContentModifications: true, hasAttendees: true, organizerIsCurrentUser: nil) == .invitation)
    }

    @Test("参加者がいなければ、主催者が自分でなくても変更できる")
    func noAttendees() {
        #expect(EditRestriction.make(allowsContentModifications: true, hasAttendees: false, organizerIsCurrentUser: false) == .none)
    }

    @Test("書き込めないカレンダーと招待の両方に当てはまるときは、カレンダーの理由")
    func both() {
        #expect(EditRestriction.make(allowsContentModifications: false, hasAttendees: true, organizerIsCurrentUser: false) == .readOnlyCalendar)
    }
}
