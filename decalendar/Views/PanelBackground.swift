import SwiftUI

extension View {
    /// メイン・サブカレンダーのパネル背景(Liquid Glass)。不透明度は設定で変えられる。
    func panelBackground(opacity: Double) -> some View {
        modifier(PanelBackground(opacity: opacity))
    }
}

private struct PanelBackground: ViewModifier {
    let opacity: Double
    private let shape = RoundedRectangle(cornerRadius: 20)

    func body(content: Content) -> some View {
        content
            // 背景が薄いときは、壁紙の上でも文字が読めるように影を付ける。
            .shadow(color: .black.opacity(0.6 * (1 - opacity)), radius: 2, y: 1)
            .background {
                shape
                    .fill(.clear)
                    .glassEffect(.regular, in: shape)
                    .opacity(opacity)
            }
    }
}
