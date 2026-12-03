import Foundation

/// 最前面表示の間の配置。最前面に出したときの配置(基準)と、今の配置を持つ。画面を使わない。
struct PeekLayoutSession: Equatable {
    /// これ未満の違いは、変えていないとみなす。
    static let tolerance: CGFloat = 0.5

    private(set) var baselineFrame: CGRect
    let baselineSidebarWidth: Double
    private(set) var frame: CGRect
    var sidebarWidth: Double
    /// 使う人が枠を変えたことがあるか。
    private(set) var isFrameEditedByUser = false

    /// 基準と今を同じ値で始める。
    init(frame: CGRect, sidebarWidth: Double) {
        baselineFrame = frame
        baselineSidebarWidth = sidebarWidth
        self.frame = frame
        self.sidebarWidth = sidebarWidth
    }

    /// 使う人の操作(自前のドラッグ、OS の端のサイズ変更)で枠が変わった。
    /// 今の枠との違いが tolerance 未満なら何もしない(辺をクリックしただけでは「変えた」にしない)。
    mutating func userDidChangeFrame(_ frame: CGRect) {
        guard !Self.isSame(frame, self.frame) else { return }
        self.frame = frame
        isFrameEditedByUser = true
    }

    /// OS が枠を変えた(モニターの抜き差しなど)。今の枠だけを更新し、「変えた」には数えない。
    mutating func systemDidChangeFrame(_ frame: CGRect) {
        self.frame = frame
    }

    /// 「位置とサイズを初期状態に戻す」の後。枠の基準と今の枠を frame にし、使う人が枠を変えた印を消す。
    mutating func rebaseFrame(to frame: CGRect) {
        baselineFrame = frame
        self.frame = frame
        isFrameEditedByUser = false
    }

    /// 幅が基準と違う、または使う人が枠を変えていて今の枠が基準と違う。
    var isChanged: Bool {
        if abs(sidebarWidth - baselineSidebarWidth) >= Double(Self.tolerance) { return true }
        return isFrameEditedByUser && !Self.isSame(frame, baselineFrame)
    }

    private static func isSame(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        abs(lhs.minX - rhs.minX) < tolerance
            && abs(lhs.minY - rhs.minY) < tolerance
            && abs(lhs.width - rhs.width) < tolerance
            && abs(lhs.height - rhs.height) < tolerance
    }
}

enum PeekLayout {
    /// メインカレンダーに確保する幅。
    static let mainMinimumWidth: Double = 360

    /// サブカレンダーの幅を、設定の範囲(200〜480pt)と、メインカレンダーの幅を確保できる範囲に収める。
    /// available は、ウインドウの幅から外側の余白(左右)、間、メインの最小幅を引いた値。
    /// available が下限より小さいときは下限にする(メインの幅より下限を優先する)。
    static func clampedSidebarWidth(_ width: Double, available: Double) -> Double {
        let range = AppSettings.sidebarWidthRange
        let upper = max(range.lowerBound, min(range.upperBound, available))
        return min(max(width, range.lowerBound), upper)
    }

    /// タイトルバーの案内。hotKey はホットキーの表示名(なければ nil)。
    /// 変えたときは、壁紙に戻ると元の配置に戻ることが分かる文言にする。
    static func hint(hotKey: String?, isChanged: Bool) -> String {
        let destination = isChanged ? "元の配置に戻る" : "壁紙に戻る"
        if let hotKey {
            return "\(hotKey) または Esc で\(destination)"
        }
        return "Esc で\(destination)"
    }
}
