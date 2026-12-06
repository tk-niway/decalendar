import Foundation

/// ウインドウの配置を決める処理。画面を使わず、モニターの情報を引数で受け取る。
/// 座標は AppKit のスクリーン座標(Y は上向き)。
enum WindowPlacement {
    /// 接続しているモニター。
    struct Screen: Equatable {
        let displayID: Int
        let frame: CGRect
        /// メニューバーと Dock を除いた領域。
        let visibleFrame: CGRect
    }

    /// 保存した配置の UserDefaults のキー。
    enum DefaultsKeys {
        static let frame = "windowFrame"
        static let displayID = "windowDisplayID"
    }

    /// 帯の高さ(タイトルバー 36pt + 外側の余白 16pt)。
    static let dragBandHeight: CGFloat = 52
    /// 左右に残す帯の幅。
    static let minimumVisibleBandWidth: CGFloat = 100

    /// 保存した値と今のモニターから、表示する枠を決める。
    /// 保存がない、モニターがない、最小サイズより小さい、モニターと重ならないときは initialFrame。
    static func restoredFrame(
        savedFrame: String?,
        savedDisplayID: Int?,
        screens: [Screen],
        initialFrame: CGRect,
        minimumSize: CGSize
    ) -> CGRect {
        guard let savedFrame, let savedDisplayID,
              let screen = screens.first(where: { $0.displayID == savedDisplayID }) else {
            return initialFrame
        }
        // 読めない文字列は大きさ 0 になり、最小サイズの判定で外れる。
        let frame = NSRectFromString(savedFrame)
        guard frame.width >= minimumSize.width,
              frame.height >= minimumSize.height,
              screen.frame.intersects(frame) else {
            return initialFrame
        }
        return fitted(frame, on: screen, in: screens, minimumSize: minimumSize)
    }

    /// 保存した枠を、次のどちらかのときだけ、つながっているすべての画面の全面(メニューバーを除く)を囲む範囲の中へ収める。
    /// どちらでもなければ、そのまま返す。画面が 1 台なら、その画面の全面。
    /// - 移動の制限(帯の全体が画面の中、左右は帯のうち minimumVisibleBandWidth が画面の中)に反する(`screen` で判定する)
    /// - 幅か高さが、その範囲より大きい(複数の画面にまたがるように広げた枠は、大きすぎとしない)
    /// 収めるとき、範囲より大きければ minimumSize までの範囲で縮める(左上をそろえる)。それでも入らなければ、左上をそろえる。
    /// 帯を残して少し外に出した枠は、利用者が意図した配置なので動かさない。
    static func fitted(_ frame: CGRect, on screen: Screen, in screens: [Screen]? = nil, minimumSize: CGSize) -> CGRect {
        var all = screens ?? [screen]
        if !all.contains(screen) { all.append(screen) }
        let area = all
            .map { initialFrame(screenFrame: $0.frame, visibleFrame: $0.visibleFrame) }
            .dropFirst()
            .reduce(initialFrame(screenFrame: all[0].frame, visibleFrame: all[0].visibleFrame)) { $0.union($1) }
        // 移動の制限の範囲内なら、制限は値を変えずに返す。
        let withinDragRule = constrainedForDrag(frame, from: frame, isResize: false, screens: [screen], minimumSize: minimumSize) == frame
        let tooLarge = frame.width > area.width || frame.height > area.height
        if withinDragRule && !tooLarge { return frame }

        let width = max(min(frame.width, area.width), minimumSize.width)
        let height = max(min(frame.height, area.height), minimumSize.height)
        // 大きさが変わるときは、左端と上端を保つ。
        let minY = height == frame.height ? frame.minY : frame.maxY - height
        let x = width > area.width ? area.minX : min(max(frame.minX, area.minX), area.maxX - width)
        let y = height > area.height ? area.maxY - height : min(max(minY, area.minY), area.maxY - height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    /// メインディスプレイの全面(メニューバーを除く)。
    static func initialFrame(screenFrame: CGRect, visibleFrame: CGRect) -> CGRect {
        let menuBarHeight = screenFrame.maxY - visibleFrame.maxY
        var frame = screenFrame
        frame.size.height -= menuBarHeight
        return frame
    }

    /// 自前のドラッグで決めた枠を、帯が画面の中に残るように収める。
    /// current はドラッグを始めたときの枠(今のウインドウの枠)。
    /// isResize が false(移動)なら大きさを変えずにずらす。基準のモニターは、新しい枠との重なりがいちばん大きいもの。
    /// isResize が true(サイズ変更)なら、current と比べて動いた辺だけを収める。
    /// 基準のモニターは current で決める(ドラッグ中に基準が入れ替わって枠が飛ばないようにする)。
    /// - 上の辺: 上端をメニューバーの下端より上に出さず、帯の全体が Dock より上に残るようにする(下端は動かさない)。
    /// - 左の辺・右の辺: 帯のうち minimumVisibleBandWidth が visibleFrame の中に残るようにする。
    /// 収めた結果、幅と高さが minimumSize を割るときは、動かした辺とは反対の辺を動かさずに minimumSize に戻す。
    /// 基準のモニターは、重なりがどれもなければ screens の先頭(メインディスプレイ)。
    static func constrainedForDrag(
        _ frame: CGRect, from current: CGRect, isResize: Bool, screens: [Screen], minimumSize: CGSize
    ) -> CGRect {
        guard let base = screen(for: isResize ? current : frame, in: screens) else { return frame }
        let visible = base.visibleFrame
        let band = minimumVisibleBandWidth

        if !isResize {
            var result = frame
            // 上端はメニューバーの下端より上に出さず、帯の全体が Dock より上に残るようにする。
            let maxY = min(max(frame.maxY, visible.minY + dragBandHeight), visible.maxY)
            result.origin.y += maxY - frame.maxY
            // 左右は、帯のうち minimumVisibleBandWidth が visibleFrame の中に残るようにする。
            result.origin.x = min(max(frame.minX, visible.minX + band - frame.width), visible.maxX - band)
            return result
        }

        let movesTop = frame.maxY != current.maxY
        let movesLeft = frame.minX != current.minX
        let movesRight = frame.maxX != current.maxX
        var minX = frame.minX, maxX = frame.maxX
        var minY = frame.minY, maxY = frame.maxY

        if movesTop {
            maxY = min(max(maxY, visible.minY + dragBandHeight), visible.maxY)
            // 最小の高さを割るときは、下端を動かさずに上端を戻す。
            maxY = max(maxY, minY + minimumSize.height)
        }
        if movesLeft {
            minX = min(minX, visible.maxX - band)
            minX = min(minX, maxX - minimumSize.width)
        }
        if movesRight {
            maxX = max(maxX, visible.minX + band)
            maxX = max(maxX, minX + minimumSize.width)
        }
        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    /// 枠との重なりがいちばん大きいモニター。どれとも重ならなければ先頭。
    static func screen(for frame: CGRect, in screens: [Screen]) -> Screen? {
        var best: (screen: Screen, area: CGFloat)?
        for screen in screens {
            let overlap = screen.frame.intersection(frame)
            let area = overlap.isNull ? 0 : overlap.width * overlap.height
            if area > (best?.area ?? 0) { best = (screen, area) }
        }
        return best?.screen ?? screens.first
    }
}
