import SwiftUI

/// メインカレンダーの月送り・週送りのボタン。
/// カレンダー本体(配置の基準)とボタン用の小さなウインドウの両方で、同じこのビューを描く。
struct MainNavigationButtons: View {
    let model: AppModel

    var body: some View {
        let isMonth = model.settings.displayMode == .month
        NavigationButtons(
            previousHelp: isMonth ? "前の月" : "前の週",
            nextHelp: isMonth ? "次の月" : "次の週",
            todayHelp: isMonth ? "今月" : "今週",
            isTodayDisabled: model.isMainShowingToday,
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
            previousHelp: "前の月",
            nextHelp: "次の月",
            todayHelp: "今月",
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
    var todayHelp = "今日"
    var isTodayDisabled = false
    var compact = false
    let onPrevious: () -> Void
    let onToday: () -> Void
    let onNext: () -> Void

    @Environment(\.panelOpacity) private var panelOpacity
    @Environment(\.fontScale) private var scale

    var body: some View {
        let height = (compact ? 20 : 26) * scale

        HStack(spacing: 0) {
            segment("chevron.left", help: previousHelp, action: onPrevious)
            separator(height: height)
            segment("smallcircle.filled.circle", help: todayHelp, action: onToday)
                .disabled(isTodayDisabled)
            separator(height: height)
            segment("chevron.right", help: nextHelp, action: onNext)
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

    private func segment(_ systemImage: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
        }
        .buttonStyle(SegmentButtonStyle(compact: compact))
        .help(help)
    }

    private func separator(height: CGFloat) -> some View {
        Rectangle()
            .fill(Color.primary.opacity(0.2))
            .frame(width: 1, height: height * 0.55)
    }
}

/// セグメント 1 つ分のボタン。カーソルを乗せたときと押したときに、そのセグメントだけ少し濃くする。
private struct SegmentButtonStyle: ButtonStyle {
    var compact: Bool

    func makeBody(configuration: Configuration) -> some View {
        SegmentButton(configuration: configuration, compact: compact)
    }
}

private struct SegmentButton: View {
    let configuration: ButtonStyleConfiguration
    let compact: Bool

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.fontScale) private var scale
    @State private var isHovering = false

    var body: some View {
        let highlight = configuration.isPressed ? 0.22 : (isHovering && isEnabled ? 0.12 : 0)

        configuration.label
            .appFont(compact ? .caption : .callout, weight: .semibold)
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
