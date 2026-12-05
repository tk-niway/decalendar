import SwiftUI

/// メインカレンダーの月送り・週送りのボタン。
/// カレンダー本体(配置の基準)とボタン用の小さなウインドウの両方で、同じこのビューを描く。
struct MainNavigationButtons: View {
    let model: AppModel

    var body: some View {
        let isMonth = model.settings.displayMode == .month
        NavigationButtons(
            previousHelp: isMonth ? String(localized: "前の月") : String(localized: "前の週"),
            nextHelp: isMonth ? String(localized: "次の月") : String(localized: "次の週"),
            todayHelp: isMonth ? String(localized: "今月") : String(localized: "今週"),
            isTodayDisabled: FocusDate.isShowingToday(
                focus: model.focusDate, mode: model.settings.displayMode, today: model.today
            ),
            onPrevious: { model.moveMain(by: -1) },
            onToday: { model.goToTodayInMain() },
            onNext: { model.moveMain(by: 1) }
        )
    }
}

/// ミニカレンダーの月送りのボタン。
struct MiniNavigationButtons: View {
    let model: AppModel

    var body: some View {
        NavigationButtons(
            previousHelp: String(localized: "前の月"),
            nextHelp: String(localized: "次の月"),
            todayHelp: String(localized: "今月"),
            isTodayDisabled: model.isMiniShowingToday,
            compact: true,
            onPrevious: { model.moveMini(by: -1) },
            onToday: { model.goToTodayInMini() },
            onNext: { model.moveMini(by: 1) }
        )
    }
}

/// 「<」「今日」「>」を 1 つのカプセルにつなげた月送りのボタン。
struct NavigationButtons: View {
    let previousHelp: String
    let nextHelp: String
    var todayHelp = String(localized: "今日")
    var isTodayDisabled = false
    var compact = false
    let onPrevious: () -> Void
    let onToday: () -> Void
    let onNext: () -> Void

    @Environment(\.fontScale) private var scale

    var body: some View {
        let height = (compact ? 20 : 26) * scale

        SegmentCapsule(compact: compact) {
            segment("chevron.left", help: previousHelp, action: onPrevious)
            SegmentSeparator(height: height)
            segment("smallcircle.filled.circle", help: todayHelp, action: onToday)
                .disabled(isTodayDisabled)
            SegmentSeparator(height: height)
            segment("chevron.right", help: nextHelp, action: onNext)
        }
    }

    private func segment(_ systemImage: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
        }
        .buttonStyle(SegmentButtonStyle(compact: compact))
        .help(help)
    }
}

/// セグメントを 1 つのカプセルにつなげる枠。月送りのボタンと表示の切り替えのボタンで共通に使う。
struct SegmentCapsule<Content: View>: View {
    var compact = false
    @ViewBuilder let content: Content

    @Environment(\.panelOpacity) private var panelOpacity
    @Environment(\.fontScale) private var scale

    var body: some View {
        let height = (compact ? 20 : 26) * scale

        HStack(spacing: 0) {
            content
        }
        .frame(height: height)
        // カレンダーの背景と同じく透けるように、塗りは背景の不透明度に合わせて薄くする。
        .background(Color.primary.opacity(0.10 * max(panelOpacity, 0.3)), in: .capsule)
        .clipShape(.capsule)
        // 背景が薄くても形が分かるように、細い縁取りを付ける。
        .overlay {
            Capsule().strokeBorder(Color.primary.opacity(0.25), lineWidth: 1)
        }
        .focusable(false)
    }
}

/// セグメントの間の区切り線。
struct SegmentSeparator: View {
    let height: CGFloat

    var body: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.2))
            .frame(width: 1, height: height * 0.55)
    }
}

/// セグメント 1 つ分のボタン。カーソルを乗せたときと押したときに、そのセグメントだけ少し濃くする。
/// `isSelected` を渡すと、選択中の状態を持つセグメントとして描く(選択中は常に同じ濃さ)。
struct SegmentButtonStyle: ButtonStyle {
    var compact = false
    var isSelected: Bool?

    func makeBody(configuration: Configuration) -> some View {
        SegmentButton(configuration: configuration, compact: compact, isSelected: isSelected)
    }
}

struct SegmentButton: View {
    let configuration: ButtonStyleConfiguration
    let compact: Bool
    let isSelected: Bool?

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.fontScale) private var scale
    @State private var isHovering = false

    var body: some View {
        let selected = isSelected == true
        let highlight = selected ? 0.18 : (configuration.isPressed ? 0.22 : (isHovering && isEnabled ? 0.12 : 0))
        let textOpacity = isSelected == false ? 0.65 : 1

        configuration.label
            .appFont(compact ? .caption : .callout, weight: .semibold)
            .opacity(textOpacity)
            .frame(width: (compact ? 24 : 32) * scale)
            .frame(maxHeight: .infinity)
            .background(Color.primary.opacity(highlight))
            .contentShape(Rectangle())
            .opacity(isEnabled ? 1 : 0.35)
            .onHover { isHovering = $0 }
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

extension EnvironmentValues {
    /// パネル背景の不透明度。ボタンの塗りの濃さに使う。
    @Entry var panelOpacity: Double = 1
}
