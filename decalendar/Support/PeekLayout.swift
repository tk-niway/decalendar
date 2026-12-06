import AppKit
import Foundation

/// 枠の比較。これ未満の違いは、変えていないとみなす。
enum FrameTolerance {
    static let tolerance: CGFloat = 0.5

    /// 位置も大きさも、許容差の中で同じか。
    static func isSame(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        !originDiffers(lhs, rhs) && !sizeDiffers(lhs, rhs)
    }

    /// 大きさが、許容差以上に違うか。
    static func sizeDiffers(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        abs(lhs.width - rhs.width) >= tolerance || abs(lhs.height - rhs.height) >= tolerance
    }

    /// 位置(左下の点)が、許容差以上に違うか。
    static func originDiffers(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        abs(lhs.minX - rhs.minX) >= tolerance || abs(lhs.minY - rhs.minY) >= tolerance
    }
}

/// 最前面表示中のタイトルバーの寸法。タイトルバーの描画と、使い方の案内の置き場所が共有する。
enum PeekTitleBarMetrics {
    /// タイトルバーの高さ。
    static let height: CGFloat = 36
    /// 左右の余白。
    static let horizontalPadding: CGFloat = 22
    /// 上の余白。
    static let topPadding: CGFloat = 14
    /// 閉じるボタンの直径。
    static let closeButtonDiameter: CGFloat = 12
    /// ピンのボタン(「この配置で壁紙に戻す」)の直径。
    static let pinDiameter: CGFloat = 20
    /// ピンのボタンの中の絵の大きさ。
    static let pinSymbolSize: CGFloat = 10
    /// アプリ名の文字の大きさ(semibold)。
    static let nameFontSize: CGFloat = 13
    /// 閉じるボタンとアプリ名の間。
    static let closeToNameSpacing: CGFloat = 10
    /// アプリ名とピンのボタンの間。
    static let nameToPinSpacing: CGFloat = 8
    /// 帯の高さ(タイトルバー + 外側の余白 16pt)。
    static let bandHeight: CGFloat = 52
    /// タイトルバーに出すアプリ名。翻訳しない。
    static let appName = "decalendar"

    /// アプリ名の幅。タイトルバーの文字と同じ字体で測る(言語で変わらない)。
    static let nameWidth: CGFloat = {
        let font = NSFont.systemFont(ofSize: nameFontSize, weight: .semibold)
        return NSAttributedString(string: appName, attributes: [.font: font]).size().width
    }()

    /// ウインドウの左上から、ピンのボタンの中心までの距離(右へ、下へ)。
    /// 左の余白、閉じるボタン、間、アプリ名、間、ピンの半径の順に数える。上は、上の余白と中身の高さの半分。
    static func pinCenter(inWindowOfSize size: CGSize) -> CGPoint {
        CGPoint(
            x: horizontalPadding + closeButtonDiameter + closeToNameSpacing + nameWidth
                + nameToPinSpacing + pinDiameter / 2,
            y: topPadding + (height - topPadding) / 2
        )
    }
}

/// 最前面表示の間の配置。最前面に出したときの配置(基準)と、今の配置を持つ。画面を使わない。
struct PeekLayoutSession: Equatable {
    /// これ未満の違いは、変えていないとみなす。
    static let tolerance: CGFloat = FrameTolerance.tolerance

    let baselineFrame: CGRect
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

    /// 幅が基準と違う、または使う人が枠を変えていて今の枠が基準と違う。
    var isChanged: Bool {
        if abs(sidebarWidth - baselineSidebarWidth) >= Double(Self.tolerance) { return true }
        return isFrameEditedByUser && !Self.isSame(frame, baselineFrame)
    }

    private static func isSame(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        FrameTolerance.isSame(lhs, rhs)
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
        if let hotKey {
            return isChanged
                ? String(localized: "\(hotKey) または Esc で元の配置に戻る")
                : String(localized: "\(hotKey) または Esc で壁紙に戻る")
        }
        return isChanged ? String(localized: "Esc で元の配置に戻る") : String(localized: "Esc で壁紙に戻る")
    }
}
