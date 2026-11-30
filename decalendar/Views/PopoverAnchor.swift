import SwiftUI

/// ポップオーバーを出す位置の基準になる場所。
enum PopoverAnchor: Hashable {
    case monthCell(Date)
    case weekColumn(Date)
    /// 月表示・週表示の予定の行。
    case mainEvent(id: String, day: Date)
    /// 今後の予定一覧の行。
    case upcomingEvent(id: String, day: Date)
    /// 「他 N 件」。
    case more(Date)
    case plusButton
}

/// ポップオーバーの位置の基準になるビューの矩形(ウインドウ座標、左上原点)。
struct PopoverAnchorFramesKey: PreferenceKey {
    static let defaultValue: [PopoverAnchor: CGRect] = [:]

    static func reduce(value: inout [PopoverAnchor: CGRect], nextValue: () -> [PopoverAnchor: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// このビューの矩形を、ポップオーバーの位置の基準として出す。
    func popoverAnchor(_ anchor: PopoverAnchor) -> some View {
        background {
            GeometryReader { geometry in
                Color.clear.preference(key: PopoverAnchorFramesKey.self, value: [anchor: geometry.frame(in: .global)])
            }
        }
    }
}
