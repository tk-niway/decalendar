import SwiftUI

/// 1 行で表示する予定。終日予定はカレンダーの色の帯、時刻のある予定は色の点と開始時刻を付ける。
struct EventLabel: View {
    let event: CalendarEvent
    var style: AppFont = .caption
    var showsEndTime = false

    @Environment(\.fontScale) private var scale

    private var appearance: AttendanceAppearance {
        AttendanceAppearance.make(myResponse: event.attendance.myResponse)
    }

    var body: some View {
        content
            // 不参加は、行の中身を薄くして取り消し線を引く。
            .opacity(appearance == .declined ? AttendanceAppearance.declinedOpacity : 1)
    }

    @ViewBuilder
    private var content: some View {
        if event.isAllDay {
            Text(event.title)
                .appFont(style)
                .strikethrough(appearance == .declined)
                .lineLimit(1)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background {
                    // 未回答は、帯の塗りをやめて破線の枠にする。
                    if appearance == .needsReply {
                        RoundedRectangle(cornerRadius: 4)
                            .strokeBorder(event.color, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    } else {
                        RoundedRectangle(cornerRadius: 4).fill(event.color.opacity(0.35))
                    }
                }
        } else {
            HStack(spacing: 4) {
                dot
                Text(timeText)
                    .appFont(style)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .strikethrough(appearance == .declined)
                Text(event.title)
                    .appFont(style)
                    .strikethrough(appearance == .declined)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 色の点。未回答は中抜きの丸にする(大きさは変えない)。
    @ViewBuilder
    private var dot: some View {
        let size = 6 * scale
        if appearance == .needsReply {
            Circle()
                .strokeBorder(event.color, lineWidth: 1.5 * scale)
                .frame(width: size, height: size)
        } else {
            Circle()
                .fill(event.color)
                .frame(width: size, height: size)
        }
    }

    private var timeText: String {
        let start = DateUtil.time(event.startDate)
        return showsEndTime ? String(localized: "\(start)〜\(DateUtil.time(event.endDate))") : start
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
    /// 壁紙表示では無効にして、クリックをこれまでどおりに扱う。
    func peekTapGesture(count: Int = 1, isEnabled: Bool, perform action: @escaping () -> Void) -> some View {
        contentShape(Rectangle())
            .gesture(TapGesture(count: count).onEnded { action() }, including: isEnabled ? .all : .subviews)
    }

    /// 最前面表示中だけ、マウスを乗せたときのカーソルを指の形(クリックできることを表す形)にする。
    /// 壁紙表示では既定のカーソルのままにする。`peekTapGesture` の外側に付け、行の幅全体で効かせる。
    func peekLinkPointer(isEnabled: Bool) -> some View {
        pointerStyle(isEnabled ? .link : nil)
    }
}
