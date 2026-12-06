import CoreGraphics

/// 使い方の案内の吹き出しの置き場所。画面を使わず、モニターの情報を引数で受け取る。
/// 座標は AppKit のスクリーン座標(Y は上向き)。
enum UsageGuidePlacement {
    /// 吹き出しのウインドウの枠、その中の本体の枠、しっぽの位置。
    struct Result: Equatable {
        /// 吹き出しのウインドウの枠(影を描く余白とすべて含む)。
        let windowFrame: CGRect
        /// 角丸の吹き出し(本体)の枠。
        let bodyFrame: CGRect
        /// しっぽ(向きと、しっぽの先の本体の左端からの x)。しっぽがないときは nil。
        let tail: Tail?

        var tailX: CGFloat? { tail?.x }
    }

    /// しっぽの向き。up は本体の上の辺から上向き、down は下の辺から下向きに出す。
    enum TailDirection: Equatable {
        case up
        case down
    }

    struct Tail: Equatable {
        let direction: TailDirection
        /// しっぽの先の、本体の左端からの x。
        let x: CGFloat
    }

    /// 本体の幅(固定)。
    static let bodyWidth: CGFloat = 300
    /// 影と光(点滅)を描くための、本体の外側の余白。ウインドウの余白は `insets(tail:)` で取る。
    static let shadowInsets = EdgeInsets(top: 12, left: 12, bottom: 16, right: 12)
    /// しっぽの高さ。
    static let tailHeight: CGFloat = 8
    /// 本体の左端から、手順 4 のしっぽまでの距離。
    static let pinTailInset: CGFloat = 22
    /// 吹き出しの角の丸み。
    static let cornerRadius: CGFloat = 12
    /// しっぽの付け根の半幅。
    static let tailHalfWidth: CGFloat = 8
    /// しっぽを収める範囲: 本体の左右の端から、角の丸みにかからない距離。描画(`BubbleShape`)と計算で同じ値を使う。
    static let tailEdgeInset: CGFloat = cornerRadius + tailHalfWidth
    /// ピンの下端としっぽの先の間。
    static let tailGap: CGFloat = 4
    /// 外に置くとき、本体とカレンダーの間(下に置くとき、右・左に置くとき、上に置くとき)。
    /// 影の余白を広げても、本体の置き場所が変わらないように、本体からの距離で決める。
    static let bodyGapBelow: CGFloat = 12
    static let bodyGapSide: CGFloat = 14
    static let bodyGapAbove: CGFloat = 20
    /// 内側に置くとき、本体の下端からカレンダーの下の辺までの距離。
    static let insideBottomOffset: CGFloat = 40

    struct EdgeInsets: Equatable {
        let top: CGFloat
        let left: CGFloat
        let bottom: CGFloat
        let right: CGFloat
    }

    /// 本体の外側の、ウインドウの余白。ビューの余白と置き場所の計算は、ここから取る。
    /// しっぽがあるときは、しっぽ側の余白のかわりにしっぽの高さを使う(しっぽの先がウインドウの端になる)。
    static func insets(tail: TailDirection?) -> EdgeInsets {
        switch tail {
        case nil:
            return shadowInsets
        case .up:
            return EdgeInsets(top: tailHeight, left: shadowInsets.left, bottom: shadowInsets.bottom, right: shadowInsets.right)
        case .down:
            return EdgeInsets(top: shadowInsets.top, left: shadowInsets.left, bottom: tailHeight, right: shadowInsets.right)
        }
    }

    /// 本体の大きさから、ウインドウの大きさ(余白を足す)。
    static func windowSize(forBody bodySize: CGSize, tail: TailDirection? = nil) -> CGSize {
        let inset = insets(tail: tail)
        return CGSize(
            width: bodySize.width + inset.left + inset.right,
            height: bodySize.height + inset.top + inset.bottom
        )
    }

    /// 吹き出しを置く。
    /// - step: 今の手順。最前面表示中の手順 4 だけ、ピンの真下に置く。
    /// - isPeeking: 最前面表示中か。壁紙表示中は、カレンダーの見えている範囲の中央に置く。
    /// - bodySize: 吹き出しの本体の大きさ。
    /// - windowFrame: カレンダーのウインドウの枠。
    static func place(
        step: UsageGuideStep,
        isPeeking: Bool,
        bodySize: CGSize,
        windowFrame calendar: CGRect,
        screens: [WindowPlacement.Screen]
    ) -> Result {
        let size = windowSize(forBody: bodySize)
        if isPeeking, step == .pin {
            return placeNearPin(bodySize: bodySize, calendar: calendar, screens: screens)
        }
        guard let screen = WindowPlacement.screen(for: calendar, in: screens) else {
            return result(window: CGRect(origin: calendar.origin, size: size), bodySize: bodySize, tail: nil)
        }
        let visible = screen.visibleFrame
        if !isPeeking {
            // カレンダーの見えている範囲の中央。
            let overlap = calendar.intersection(visible)
            let area = overlap.isNull ? visible : overlap
            let body = CGRect(
                x: area.midX - bodySize.width / 2, y: area.midY - bodySize.height / 2,
                width: bodySize.width, height: bodySize.height
            )
            let window = fitted(expanded(body), in: visible)
            return result(window: window, bodySize: bodySize, tail: nil)
        }
        let window = outside(size: size, calendar: calendar, visible: visible)
            ?? inside(size: size, calendar: calendar, visible: visible)
        return result(window: window, bodySize: bodySize, tail: nil)
    }

    /// 吹き出しのウインドウの枠が、予定のポップオーバーの枠と重なっているか。
    /// 重なっている間は、吹き出しを薄くし、マウスを通す。
    static func isObstructed(guideWindowFrame: CGRect, popoverFrame: CGRect?) -> Bool {
        guard let popoverFrame else { return false }
        return isObstructed(guideWindowFrame: guideWindowFrame, by: [popoverFrame])
    }

    /// 吹き出しのウインドウの枠が、ほかのウインドウ(ポップオーバー、設定画面など)のどれかの枠と重なっているか。
    static func isObstructed(guideWindowFrame: CGRect, by frames: [CGRect]) -> Bool {
        frames.contains { frame in
            let overlap = guideWindowFrame.intersection(frame)
            return !overlap.isNull && overlap.width > 0 && overlap.height > 0
        }
    }

    // MARK: - 最前面表示

    /// 外に置く。下 → 右 → 左 → 上の順に、本体がカレンダーから(下 12pt、横 14pt、上 20pt)離れ、ウインドウの枠がモニターの中に収まる所を探す。
    /// 向きと直角の方向は、はみ出す分を画面の中へずらす。
    private static func outside(size: CGSize, calendar: CGRect, visible: CGRect) -> CGRect? {
        // ウインドウの枠とカレンダーの間は、本体との間から影の余白を引いた分。
        let gapBelow = bodyGapBelow - shadowInsets.top
        let gapSide = bodyGapSide - shadowInsets.right
        let gapAbove = bodyGapAbove - shadowInsets.bottom
        // 下と上: 本体の横の中央を、カレンダーの横の中央にそろえる。
        let centeredX = calendar.midX - size.width / 2
        // 右と左: 本体の上端を、タイトルバーの帯の下(カレンダーの上端から 52pt)にそろえる。
        let sideY = calendar.maxY - PeekTitleBarMetrics.bandHeight - size.height + shadowInsets.top
        let candidates: [CGRect] = [
            CGRect(x: centeredX, y: calendar.minY - gapBelow - size.height, width: size.width, height: size.height),
            CGRect(x: calendar.maxX + gapSide, y: sideY, width: size.width, height: size.height),
            CGRect(x: calendar.minX - gapSide - size.width, y: sideY, width: size.width, height: size.height),
            CGRect(x: centeredX, y: calendar.maxY + gapAbove, width: size.width, height: size.height),
        ]
        for (index, candidate) in candidates.enumerated() {
            let isVertical = index == 0 || index == 3
            let shifted = isVertical
                ? CGRect(x: shiftedIn(candidate.minX, length: size.width, lower: visible.minX, upper: visible.maxX),
                         y: candidate.minY, width: size.width, height: size.height)
                : CGRect(x: candidate.minX,
                         y: shiftedIn(candidate.minY, length: size.height, lower: visible.minY, upper: visible.maxY),
                         width: size.width, height: size.height)
            if visible.contains(shifted) { return shifted }
        }
        return nil
    }

    /// 内側の下の中央に置く。本体の下端は、カレンダーの下の辺から 40pt 上(ウインドウの枠の下端は 24pt 上)。
    /// 端と隅の当たり判定に重ならない。Dock にかかるときは、モニターの中へ上げる。
    private static func inside(size: CGSize, calendar: CGRect, visible: CGRect) -> CGRect {
        let frame = CGRect(
            x: calendar.midX - size.width / 2,
            y: calendar.minY + insideBottomOffset - shadowInsets.bottom,
            width: size.width, height: size.height
        )
        return fitted(frame, in: visible)
    }

    /// 手順 4: ピンの真下に置き、上向きのしっぽでピンを指す。
    /// 下に置けないとき(カレンダーを画面の下のほうへ動かした)は、ピンの上に置き、下向きのしっぽでピンを指す。
    /// どちらにも置けないときは、画面の中に収める(ピンの下)。
    /// ピンの中心を含むモニターを使う。どれにも含まれなければ、カレンダーの枠と重なりがいちばん大きいモニター。
    private static func placeNearPin(
        bodySize: CGSize, calendar: CGRect, screens: [WindowPlacement.Screen]
    ) -> Result {
        let offset = PeekTitleBarMetrics.pinCenter(inWindowOfSize: calendar.size)
        // ウインドウの左上から数えた位置を、スクリーン座標(Y 上向き)にする。
        let pin = CGPoint(x: calendar.minX + offset.x, y: calendar.maxY - offset.y)
        let containing = screens.first { $0.frame.contains(pin) }
        let screen = containing ?? WindowPlacement.screen(for: calendar, in: screens)
        let pinRadius = PeekTitleBarMetrics.pinDiameter / 2
        let bodyLeft = pin.x - pinTailInset

        // しっぽの先を、ピンの端から 4pt に置く。ここがウインドウの端(しっぽ側の余白は、しっぽの高さだけ)。
        var direction = TailDirection.up
        let size = windowSize(forBody: bodySize, tail: .up)
        var window = CGRect(
            x: bodyLeft - shadowInsets.left, y: pin.y - pinRadius - tailGap - size.height,
            width: size.width, height: size.height
        )
        if let screen {
            let visible = screen.visibleFrame
            if containing != nil, window.minY < visible.minY {
                let aboveSize = windowSize(forBody: bodySize, tail: .down)
                let above = CGRect(
                    x: window.minX, y: pin.y + pinRadius + tailGap, width: aboveSize.width, height: aboveSize.height
                )
                if above.maxY <= visible.maxY {
                    direction = .down
                    window = above
                }
            }
            window = fitted(window, in: visible)
        }
        let body = bodyFrame(in: window, bodySize: bodySize, tail: direction)
        // 画面の中に収めるためにずれても、ピンを指す(本体の角にかからない範囲で)。ピンが画面の外のときは、端に寄せる。
        let inset = tailEdgeInset
        let tailX = containing != nil ? min(max(pin.x - body.minX, inset), bodySize.width - inset) : inset
        return Result(windowFrame: window, bodyFrame: body, tail: Tail(direction: direction, x: tailX))
    }

    // MARK: - 共通

    private static func expanded(_ body: CGRect) -> CGRect {
        CGRect(
            x: body.minX - shadowInsets.left, y: body.minY - shadowInsets.bottom,
            width: body.width + shadowInsets.left + shadowInsets.right,
            height: body.height + shadowInsets.top + shadowInsets.bottom
        )
    }

    private static func bodyFrame(in window: CGRect, bodySize: CGSize, tail: TailDirection? = nil) -> CGRect {
        let inset = insets(tail: tail)
        return CGRect(
            x: window.minX + inset.left, y: window.minY + inset.bottom,
            width: bodySize.width, height: bodySize.height
        )
    }

    private static func result(window: CGRect, bodySize: CGSize, tail: Tail?) -> Result {
        Result(windowFrame: window, bodyFrame: bodyFrame(in: window, bodySize: bodySize, tail: tail?.direction), tail: tail)
    }

    /// 枠を、モニターの中へずらす。入りきらないときは、左と下をそろえる。
    private static func fitted(_ frame: CGRect, in visible: CGRect) -> CGRect {
        CGRect(
            x: shiftedIn(frame.minX, length: frame.width, lower: visible.minX, upper: visible.maxX),
            y: shiftedIn(frame.minY, length: frame.height, lower: visible.minY, upper: visible.maxY),
            width: frame.width, height: frame.height
        )
    }

    /// 範囲の中へずらした始点。入りきらないときは、範囲の始まり(下の端)にそろえる。
    private static func shiftedIn(_ origin: CGFloat, length: CGFloat, lower: CGFloat, upper: CGFloat) -> CGFloat {
        max(lower, min(origin, upper - length))
    }
}
