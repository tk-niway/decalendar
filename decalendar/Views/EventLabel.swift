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

extension View {
    /// 最前面表示中だけ反応するタップ。行の幅全体で押せるようにする。
    /// 壁紙表示・配置調整モードでは無効にして、クリックをこれまでどおりに扱う。
    func peekTapGesture(count: Int = 1, isEnabled: Bool, perform action: @escaping () -> Void) -> some View {
        contentShape(Rectangle())
            .gesture(TapGesture(count: count).onEnded { action() }, including: isEnabled ? .all : .subviews)
    }

    /// 最前面表示中だけ、マウスを乗せたときのカーソルを指の形(クリックできることを表す形)にする。
    /// 壁紙表示・配置調整モードでは既定のカーソルのままにする。`peekTapGesture` の外側に付け、行の幅全体で効かせる。
    func peekLinkPointer(isEnabled: Bool) -> some View {
        pointerStyle(isEnabled ? .link : nil)
    }
}
