import SwiftUI

/// デスクトップのカレンダーで使う文字の種類。設定の倍率(fontScale)を掛けた大きさで表示する。
/// macOS の標準の文字サイズ(title2 = 17pt など)を基準にしている。
enum AppFont {
    case title2, title3, headline, subheadline, callout, caption, caption2

    var baseSize: CGFloat {
        switch self {
        case .title2: 17
        case .title3: 15
        case .headline: 13
        case .subheadline: 11
        case .callout: 12
        case .caption: 10
        case .caption2: 10
        }
    }

    var defaultWeight: Font.Weight {
        switch self {
        case .headline: .semibold
        default: .regular
        }
    }

    func font(scale: CGFloat, weight: Font.Weight? = nil) -> Font {
        .system(size: baseSize * scale, weight: weight ?? defaultWeight)
    }
}

extension EnvironmentValues {
    /// 文字の大きさの倍率。RootView で設定から渡す。
    @Entry var fontScale: CGFloat = 1
}

extension View {
    /// 倍率を反映した文字の大きさにする。
    func appFont(_ style: AppFont, weight: Font.Weight? = nil) -> some View {
        modifier(AppFontModifier(style: style, weight: weight))
    }
}

private struct AppFontModifier: ViewModifier {
    let style: AppFont
    let weight: Font.Weight?
    @Environment(\.fontScale) private var scale

    func body(content: Content) -> some View {
        content.font(style.font(scale: scale, weight: weight))
    }
}
