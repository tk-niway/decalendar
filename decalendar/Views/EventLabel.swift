import SwiftUI

/// 1 行で表示する予定。終日予定はカレンダーの色の帯、時刻のある予定は色の点と開始時刻を付ける。
struct EventLabel: View {
    let event: CalendarEvent
    var style: AppFont = .caption
    var showsEndTime = false

    @Environment(\.fontScale) private var scale

    var body: some View {
        if event.isAllDay {
            Text(event.title)
                .appFont(style)
                .lineLimit(1)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(event.color.opacity(0.35), in: .rect(cornerRadius: 4))
        } else {
            HStack(spacing: 4) {
                Circle()
                    .fill(event.color)
                    .frame(width: 6 * scale, height: 6 * scale)
                Text(timeText)
                    .appFont(style)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                Text(event.title)
                    .appFont(style)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var timeText: String {
        let start = DateUtil.time(event.startDate)
        return showsEndTime ? "\(start)〜\(DateUtil.time(event.endDate))" : start
    }
}

/// 収まらなかった予定の件数。
struct MoreLabel: View {
    let count: Int
    var style: AppFont = .caption

    var body: some View {
        Text("他 \(count) 件")
            .appFont(style)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
