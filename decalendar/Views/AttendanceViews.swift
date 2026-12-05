import SwiftUI

// MARK: - 出欠の区分の見た目

extension AttendanceResponse {
    /// 区分ごとに形が違う、丸の中に記号のあるアイコン(色だけで区分を表さない)。
    var symbolName: String {
        switch self {
        case .accepted: "checkmark.circle.fill"
        case .declined: "xmark.circle.fill"
        case .tentative: "questionmark.circle.fill"
        case .noReply: "envelope.circle.fill"
        case .delegated: "arrowshape.turn.up.right.circle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .accepted: .green
        case .declined: .red
        case .tentative: .orange
        case .noReply: .blue
        case .delegated: .gray
        }
    }
}

/// 出欠の区分のアイコン(色付きの丸 + 白い記号)。
struct AttendanceIcon: View {
    let response: AttendanceResponse
    var size: CGFloat = 14

    var body: some View {
        Image(systemName: response.symbolName)
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, response.tint)
            .font(.system(size: size))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

// MARK: - 自分の出欠

/// 詳細の「自分の出欠」。色付きの丸 + 記号 + 文字。
struct OwnAttendanceRow: View {
    let response: AttendanceResponse

    var body: some View {
        HStack(spacing: 6) {
            AttendanceIcon(response: response, size: 15)
            Text(response.label)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("自分の出欠: \(response.label)")
    }
}

// MARK: - 参加者の欄

/// 詳細の参加者の欄。見出しの行を押すと開閉する(開閉に動きは付けない)。
struct AttendeeSectionView: View {
    let attendance: EventAttendance
    @Binding var isExpanded: Bool

    /// 欄の中の最大の高さ(1 行 22pt で約 9 人)。
    static let maxListHeight: CGFloat = 200
    static let rowHeight: CGFloat = 22

    @State private var isHovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                isExpanded.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: 10)
                    Text("参加者 \(attendance.count) 人")
                    Text("・ 参加 \(attendance.acceptedCount)")
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 3)
                .padding(.horizontal, 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(isHovering ? Color.primary.opacity(0.08) : .clear, in: .rect(cornerRadius: 6))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { isHovering = $0 }
            .accessibilityLabel("参加者 \(attendance.count) 人")
            .accessibilityValue(isExpanded ? String(localized: "開いている") : String(localized: "閉じている"))

            if isExpanded {
                HeightLimitedScrollView(maxHeight: Self.maxListHeight) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(attendance.attendees) { attendee in
                            AttendeeRow(attendee: attendee)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}

private struct AttendeeRow: View {
    let attendee: Attendee

    var body: some View {
        HStack(spacing: 8) {
            AttendanceIcon(response: attendee.response)
            Text(attendee.displayName)
                .lineLimit(1)
                .truncationMode(.tail)
            if attendee.isOrganizer { tag(String(localized: "主催者")) }
            if attendee.isCurrentUser { tag(String(localized: "自分")) }
            Spacer(minLength: 0)
        }
        .frame(height: AttendeeSectionView.rowHeight)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 6)
            .frame(height: 14)
            .background(Color.primary.opacity(0.07), in: .capsule)
            .fixedSize()
    }

    private var accessibilityText: String {
        var parts = [attendee.displayName, attendee.response.label]
        if attendee.isOrganizer { parts.append(String(localized: "主催者")) }
        if attendee.isCurrentUser { parts.append(String(localized: "自分")) }
        return parts.joined(separator: String(localized: "、", comment: "アクセシビリティの読み上げで項目をつなぐ区切り"))
    }
}

// MARK: - カレンダーで開く

/// タイトルの右の、「カレンダーで開く」アイコンのボタン。
struct OpenInCalendarButton: View {
    let action: () -> Void

    @State private var isHovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "arrow.up.forward.app")
                .font(.system(size: 14))
                .foregroundStyle(isHovering ? Color.primary : Color.secondary)
                .frame(width: 24, height: 24)
                .background(isHovering ? Color.primary.opacity(0.09) : .clear, in: .rect(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { isHovering = $0 }
        .help("カレンダーで開く")
        .accessibilityLabel("カレンダーで開く")
    }
}

// MARK: - 一覧での見え方

extension AttendanceAppearance {
    /// 不参加の行の不透明度(0.45〜0.6 の範囲で調整する)。
    static let declinedOpacity = 0.55
}

/// 未回答の予定の、週表示の縦の帯。破線にする。
struct DashedBar: View {
    let color: Color

    var body: some View {
        GeometryReader { geometry in
            Path { path in
                path.move(to: CGPoint(x: geometry.size.width / 2, y: 0))
                path.addLine(to: CGPoint(x: geometry.size.width / 2, y: geometry.size.height))
            }
            .stroke(color, style: StrokeStyle(lineWidth: geometry.size.width, dash: [4, 3]))
        }
        .frame(width: 3)
    }
}
