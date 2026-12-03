import EventKit
import SwiftUI

/// 画面に表示する予定。EKEvent から必要な値だけを取り出したもの。
struct CalendarEvent: Identifiable, Hashable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date
    let isAllDay: Bool
    let color: Color
    let calendarID: String
    /// 会議 URL(Zoom、Google Meet など)。見つからなければ nil(F9)。
    var meetingURL: URL?
    /// 自分が辞退した予定か(F9)。
    var isDeclined = false

    /// `calendarItemIdentifier`。繰り返しの予定の各回は同じ値を共有する。
    let itemID: String
    /// 繰り返しの予定(個別に変更済みの回を含む)か。
    let isRecurring: Bool
    /// 繰り返しの予定のとき、その回の元の開始日時。ほかで動かしても変わらない。
    let occurrenceDate: Date?
    /// 元のタイトル。ないときは ""(`title` は表示用で、ないときは「(タイトルなし)」)。
    let editableTitle: String
    let location: String?
    let notes: String?
    let calendarTitle: String
    let sourceTitle: String
    /// 変更・削除できない理由。
    let editRestriction: EditRestriction
    /// 招待された予定か。書き込めないカレンダーの招待は `editRestriction` が `.readOnlyCalendar` になるので、別に持つ(F12)。
    let isInvitation: Bool
    /// 招待の ID(iCalendar の UID に当たる値)。同じ会議が複数のカレンダーに入っているとき、どれも同じ値になる。取れないときは nil(F9)。
    let externalID: String?
    /// 参加者と、自分の出欠。
    let attendance: EventAttendance

    init(
        id: String,
        title: String,
        startDate: Date,
        endDate: Date,
        isAllDay: Bool,
        color: Color,
        calendarID: String,
        meetingURL: URL? = nil,
        isDeclined: Bool = false,
        itemID: String? = nil,
        isRecurring: Bool = false,
        occurrenceDate: Date? = nil,
        editableTitle: String? = nil,
        location: String? = nil,
        notes: String? = nil,
        calendarTitle: String = "",
        sourceTitle: String = "",
        editRestriction: EditRestriction = .none,
        isInvitation: Bool = false,
        externalID: String? = nil,
        attendance: EventAttendance = .none
    ) {
        self.id = id
        self.title = title
        self.startDate = startDate
        self.endDate = endDate
        self.isAllDay = isAllDay
        self.color = color
        self.calendarID = calendarID
        self.meetingURL = meetingURL
        self.isDeclined = isDeclined
        self.itemID = itemID ?? id
        self.isRecurring = isRecurring
        self.occurrenceDate = occurrenceDate
        self.editableTitle = editableTitle ?? title
        self.location = location
        self.notes = notes
        self.calendarTitle = calendarTitle
        self.sourceTitle = sourceTitle
        self.editRestriction = editRestriction
        self.isInvitation = isInvitation
        self.externalID = Self.normalizedExternalID(externalID)
        self.attendance = attendance
    }

    init(_ event: EKEvent) {
        // 繰り返し予定は同じ識別子を共有するので、開始日時を加えて区別する。
        id = "\(event.calendarItemIdentifier)-\(event.startDate.timeIntervalSince1970)"
        let trimmed = event.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        title = trimmed.isEmpty ? "(タイトルなし)" : trimmed
        startDate = event.startDate
        endDate = event.endDate
        isAllDay = event.isAllDay
        color = Color(cgColor: event.calendar.cgColor)
        calendarID = event.calendar.calendarIdentifier
        meetingURL = MeetingURL.find(in: [event.url?.absoluteString, event.location, event.notes])
        isDeclined = event.attendees?.first(where: \.isCurrentUser)?.participantStatus == .declined
        itemID = event.calendarItemIdentifier
        isRecurring = event.hasRecurrenceRules || event.isDetached
        occurrenceDate = isRecurring ? event.occurrenceDate : nil
        editableTitle = event.title ?? ""
        location = event.location
        notes = event.notes
        calendarTitle = event.calendar.title
        sourceTitle = event.calendar.source?.title ?? "その他"
        editRestriction = EditRestriction.make(
            allowsContentModifications: event.calendar.allowsContentModifications,
            hasAttendees: !(event.attendees ?? []).isEmpty,
            organizerIsCurrentUser: event.organizer?.isCurrentUser
        )
        isInvitation = EditRestriction.isInvitation(
            hasAttendees: !(event.attendees ?? []).isEmpty,
            organizerIsCurrentUser: event.organizer?.isCurrentUser
        )
        externalID = Self.normalizedExternalID(event.calendarItemExternalIdentifier)
        attendance = EventAttendance.make(
            attendees: (event.attendees ?? []).map { ParticipantSnapshot($0) },
            organizer: event.organizer.map { ParticipantSnapshot($0) },
            organizerIsCurrentUser: event.organizer?.isCurrentUser
        )
    }

    /// 「同じ会議」を表す値。招待の ID と開始時刻が同じなら同じ会議とみなす。
    struct MeetingKey: Hashable {
        let externalID: String
        let startDate: Date
    }

    /// 同じ会議を見分ける値。`externalID` がないときは nil(nil どうしは同じ会議とみなさない)。
    var meetingKey: MeetingKey? {
        externalID.map { MeetingKey(externalID: $0, startDate: startDate) }
    }

    /// 前後の空白を除く。空のときは nil。UID は大文字小文字を区別するので、変えない。
    static func normalizedExternalID(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    /// 書き込みで予定を特定する情報。
    var ref: EventRef {
        EventRef(
            itemID: itemID,
            isRecurring: isRecurring,
            occurrenceDate: occurrenceDate,
            startDate: startDate,
            endDate: endDate,
            calendarID: calendarID
        )
    }

    /// 同じ予定(繰り返しなら同じ回)を指す値。開始時刻がほかで変わっても同じになる(`id` は開始時刻を含むので変わる)。
    var occurrenceKey: String {
        if isRecurring, let occurrenceDate {
            return "\(itemID)-\(occurrenceDate.timeIntervalSince1970)"
        }
        return itemID
    }
}

/// 設定画面に並べるカレンダー。
struct CalendarInfo: Identifiable, Hashable {
    let id: String
    let title: String
    let sourceTitle: String
    let color: Color
    /// 予定を書き込めるカレンダーか。
    let isWritable: Bool
}
