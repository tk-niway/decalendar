import Foundation

/// 予定とカレンダーを、AI に返す JSON の値にする(F12)。
/// 値が false の真偽と、値がないものは項目ごと省く。
enum MCPEventJSON {
    // MARK: - カレンダー

    static func calendar(_ calendar: MCPCalendar, isDefaultForNewEvents: Bool) -> JSONValue {
        var object: [String: JSONValue] = [
            "id": .string(calendar.id),
            "title": .string(calendar.title),
            "account": .string(calendar.account),
            "writable": .bool(calendar.writable),
        ]
        if calendar.holiday { object["holiday"] = true }
        if isDefaultForNewEvents { object["default_for_new_events"] = true }
        return .object(object)
    }

    // MARK: - 予定

    /// 一覧の項目。
    static func listItem(_ event: CalendarEvent, calendar: Calendar = DateUtil.calendar) -> JSONValue {
        var object = common(event, calendar: calendar)
        object["calendar_id"] = .string(event.calendarID)
        return .object(object)
    }

    /// 詳細。一覧の項目に加えて、メモ、主催者、参加者、会議 URL、変更できない理由を出す。`calendar_id` の代わりに `calendar` を出す。
    static func detail(_ event: CalendarEvent, calendar: Calendar = DateUtil.calendar) -> JSONValue {
        var object = common(event, calendar: calendar)
        object["calendar"] = .object(["id": .string(event.calendarID), "title": .string(event.calendarTitle)])
        if let notes = event.notes {
            let text = NoteText.plain(notes)
            if !text.isEmpty { object["notes"] = .string(text) }
        }
        let attendees = event.attendance.attendees
        if let organizer = attendees.first(where: \.isOrganizer) {
            object["organizer"] = person(organizer, includesFlags: false)
        }
        if !attendees.isEmpty {
            object["attendees"] = .array(attendees.map { person($0, includesFlags: true) })
        }
        if let url = event.meetingURL { object["meeting_url"] = .string(url.absoluteString) }
        if let message = event.editRestriction.message { object["edit_restriction"] = .string(message) }
        return .object(object)
    }

    private static func common(_ event: CalendarEvent, calendar: Calendar) -> [String: JSONValue] {
        let timeZone = calendar.timeZone
        var object: [String: JSONValue] = [
            "id": .string(MCPEventID.string(for: event)),
            "title": .string(event.editableTitle),
        ]
        if event.isAllDay {
            let days = AllDayDates.days(start: event.startDate, end: event.endDate, calendar: calendar)
            object["start"] = .string(MCPDateFormat.dayString(from: days.first, timeZone: timeZone))
            object["end"] = .string(MCPDateFormat.dayString(from: days.last, timeZone: timeZone))
            object["all_day"] = true
        } else {
            object["start"] = .string(MCPDateFormat.string(from: event.startDate, timeZone: timeZone))
            object["end"] = .string(MCPDateFormat.string(from: event.endDate, timeZone: timeZone))
        }
        if let location = event.location, !location.isEmpty { object["location"] = .string(location) }
        if event.isRecurring { object["recurring"] = true }
        if event.isInvitation { object["invitation"] = true }
        if let response = event.attendance.myResponse { object["my_response"] = .string(responseName(response)) }
        if event.editRestriction != .none { object["read_only"] = true }
        return object
    }

    private static func person(_ attendee: Attendee, includesFlags: Bool) -> JSONValue {
        var object: [String: JSONValue] = [:]
        if let name = attendee.name { object["name"] = .string(name) }
        if let email = attendee.email { object["email"] = .string(email) }
        if includesFlags {
            object["response"] = .string(responseName(attendee.response))
            if attendee.isOrganizer { object["organizer"] = true }
            if attendee.isCurrentUser { object["me"] = true }
        }
        return .object(object)
    }

    static func responseName(_ response: AttendanceResponse) -> String {
        switch response {
        case .accepted: "accepted"
        case .declined: "declined"
        case .tentative: "tentative"
        case .noReply: "no_reply"
        case .delegated: "delegated"
        }
    }
}
