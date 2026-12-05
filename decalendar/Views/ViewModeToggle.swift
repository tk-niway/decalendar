import SwiftUI

/// メインカレンダーの表示の切り替え(「M」月表示、「W」週表示)。
/// カレンダー本体(配置の基準)とボタン用の小さなウインドウの両方で、同じこのビューを描く。
struct MainViewModeToggle: View {
    let model: AppModel

    var body: some View {
        ViewModeToggle(
            selection: model.settings.displayMode,
            showsShortcuts: model.isPeeking,
            onSelect: { model.setDisplayMode($0) }
        )
    }
}

/// 「M」「W」を 1 つのカプセルにつなげた切り替えのボタン。
struct ViewModeToggle: View {
    let selection: DisplayMode
    /// ヘルプに ⌘1 / ⌘2 を併記するか(最前面表示中)。
    var showsShortcuts = false
    let onSelect: (DisplayMode) -> Void

    @Environment(\.fontScale) private var scale

    var body: some View {
        SegmentCapsule {
            segment("M", mode: .month, help: showsShortcuts ? String(localized: "月表示(⌘1)") : String(localized: "月表示"), label: String(localized: "月表示"))
            SegmentSeparator(height: 26 * scale)
            segment("W", mode: .week, help: showsShortcuts ? String(localized: "週表示(⌘2)") : String(localized: "週表示"), label: String(localized: "週表示"))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("表示の切り替え")
    }

    private func segment(_ text: String, mode: DisplayMode, help: String, label: String) -> some View {
        let isSelected = selection == mode
        return Button {
            if !isSelected { onSelect(mode) }
        } label: {
            Text(text)
        }
        .buttonStyle(SegmentButtonStyle(isSelected: isSelected))
        .help(help)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
