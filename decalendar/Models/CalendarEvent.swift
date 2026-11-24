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
    }
}

/// 設定画面に並べるカレンダー。
struct CalendarInfo: Identifiable, Hashable {
    let id: String
    let title: String
    let sourceTitle: String
    let color: Color
}
