import AppKit
import CoreGraphics
import Testing
@testable import decalendar

/// 使い方の案内の吹き出しの置き場所(画面なし)。重なりの確認は、本体ではなくウインドウの枠で行う。
struct UsageGuidePlacementTests {
    private let body = CGSize(width: 300, height: 150)
    /// メニューバー 25pt、Dock 70pt(下)のモニター。
    private let main = WindowPlacement.Screen(
        displayID: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 0, y: 70, width: 1440, height: 805)
    )
    private let right = WindowPlacement.Screen(
        displayID: 2, frame: CGRect(x: 1440, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 1440, y: 70, width: 1440, height: 805)
    )

    private func place(
        _ step: UsageGuideStep, peeking: Bool = true, calendar: CGRect, screens: [WindowPlacement.Screen]? = nil
    ) -> UsageGuidePlacement.Result {
        UsageGuidePlacement.place(
            step: step, isPeeking: peeking, bodySize: body, windowFrame: calendar, screens: screens ?? [main]
        )
    }

    /// 面積のある重なりがあるか(辺が接するだけは重ならない)。
    private func overlaps(_ a: CGRect, _ b: CGRect) -> Bool {
        UsageGuidePlacement.isObstructed(guideWindowFrame: a, popoverFrame: b)
    }

    /// カレンダーの、つかむ場所(帯、端、隅)。
    private func grabAreas(_ cal: CGRect) -> [CGRect] {
        let edge: CGFloat = 16
        let corner: CGFloat = 32
        return [
            CGRect(x: cal.minX, y: cal.maxY - 52, width: cal.width, height: 52),
            CGRect(x: cal.minX, y: cal.minY, width: edge, height: cal.height),
            CGRect(x: cal.maxX - edge, y: cal.minY, width: edge, height: cal.height),
            CGRect(x: cal.minX, y: cal.minY, width: cal.width, height: edge),
            CGRect(x: cal.minX, y: cal.minY, width: corner, height: corner),
            CGRect(x: cal.maxX - corner, y: cal.minY, width: corner, height: corner),
        ]
    }

    // MARK: - 壁紙表示

    @Test("壁紙表示: 本体がカレンダーの見えている範囲の中央にある")
    func wallpaperCentered() {
        let cal = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let r = place(.bringToFront, peeking: false, calendar: cal)
        #expect(r.bodyFrame.midX == 720)
        // 見えている範囲は y が 70〜875(Dock を除く)なので、中央は 472.5。
        #expect(r.bodyFrame.midY == 472.5)
        #expect(r.tailX == nil)
        #expect(r.bodyFrame.size == body)
        #expect(r.windowFrame.size == UsageGuidePlacement.windowSize(forBody: body))
    }

    @Test("壁紙表示: カレンダーが画面からはみ出していても、ウインドウの枠が visibleFrame に収まる")
    func wallpaperFitsVisibleFrame() {
        for cal in [
            CGRect(x: 1400, y: 800, width: 400, height: 300),
            CGRect(x: -300, y: -200, width: 1000, height: 700),
            CGRect(x: 1200, y: 60, width: 640, height: 420),
        ] {
            let r = place(.done, peeking: false, calendar: cal)
            #expect(main.visibleFrame.contains(r.windowFrame), "\(cal)")
        }
    }

    // MARK: - 最前面表示(手順 2、3)

    @Test("最前面表示・全面: 内側の下の中央に置き、帯・端・隅と重ならず、Dock を除いた範囲に収まる")
    func peekFullScreenInside() {
        let cal = CGRect(x: 0, y: 0, width: 1440, height: 875)
        for step in [UsageGuideStep.resize, .move] {
            let r = place(step, calendar: cal)
            #expect(main.visibleFrame.contains(r.windowFrame))
            #expect(r.bodyFrame.midX == 720)
            #expect(r.tailX == nil)
            for area in grabAreas(cal) { #expect(!overlaps(r.windowFrame, area), "\(area)") }
        }
    }

    @Test("最前面表示・最小の大きさ(640×420)で、外に置けないときも、内側の下の中央で重ならない")
    func peekMinimumSizeInside() {
        let screen = WindowPlacement.Screen(
            displayID: 1, frame: CGRect(x: 0, y: 0, width: 640, height: 445), visibleFrame: CGRect(x: 0, y: 0, width: 640, height: 420)
        )
        let cal = CGRect(x: 0, y: 0, width: 640, height: 420)
        let r = place(.resize, calendar: cal, screens: [screen])
        #expect(screen.visibleFrame.contains(r.windowFrame))
        #expect(r.bodyFrame.midX == 320)
        // 本体の下端は、カレンダーの下の辺から 40pt 上。
        #expect(r.bodyFrame.minY == 40)
        for area in grabAreas(cal) { #expect(!overlaps(r.windowFrame, area), "\(area)") }
    }

    @Test("最前面表示・小さい配置: 下に置ける → 下。下にない → 右、左、上の順。本体は下 12pt、横 14pt、上 20pt 離れる")
    func peekOutsideOrder() {
        let cases: [(cal: CGRect, name: String)] = [
            (CGRect(x: 200, y: 300, width: 800, height: 500), "bottom"),
            (CGRect(x: 200, y: 100, width: 800, height: 700), "right"),
            (CGRect(x: 600, y: 100, width: 800, height: 700), "left"),
            (CGRect(x: 50, y: 100, width: 1340, height: 500), "top"),
        ]
        for (cal, name) in cases {
            let r = place(.resize, calendar: cal)
            #expect(main.visibleFrame.contains(r.windowFrame), "\(name)")
            #expect(!overlaps(r.windowFrame, cal), "\(name): カレンダーと重ならない")
            // 影の余白の広さによらず、本体の置き場所は同じ。
            switch name {
            case "bottom":
                #expect(r.bodyFrame.maxY == cal.minY - 12)
                #expect(r.bodyFrame.midX == cal.midX)
            case "right":
                #expect(r.bodyFrame.minX == cal.maxX + 14)
                #expect(r.bodyFrame.maxY == cal.maxY - 52)
            case "left":
                #expect(r.bodyFrame.maxX == cal.minX - 14)
                #expect(r.bodyFrame.maxY == cal.maxY - 52)
            default:
                #expect(r.bodyFrame.minY == cal.maxY + 20)
                #expect(r.bodyFrame.midX == cal.midX)
            }
        }
    }

    @Test("最前面表示・下に置くとき、はみ出す分は画面の中へずらす")
    func peekOutsideShiftsIntoScreen() {
        let cal = CGRect(x: 1300, y: 300, width: 140, height: 500)
        let r = place(.resize, calendar: cal)
        #expect(main.visibleFrame.contains(r.windowFrame))
        #expect(!overlaps(r.windowFrame, cal))
    }

    @Test("手順 5 で最前面に出したときも、手順 2〜3 と同じ決まり(しっぽなし)")
    func doneWhilePeeking() {
        let full = CGRect(x: 0, y: 0, width: 1440, height: 875)
        #expect(place(.done, calendar: full) == place(.resize, calendar: full))
        let small = CGRect(x: 200, y: 300, width: 800, height: 500)
        #expect(place(.done, calendar: small) == place(.move, calendar: small))
        #expect(place(.done, calendar: small).tailX == nil)
    }

    // MARK: - 手順 4

    /// アプリ名「decalendar」(13pt semibold)の幅。タイトルバーの文字と同じ字体で測る。
    private var nameWidth: CGFloat {
        NSAttributedString(
            string: "decalendar", attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold)]
        ).size().width
    }

    /// ピンの中心の、ウインドウの左からの距離。左の余白 22 + 閉じるボタン 12 + 間 10 + アプリ名 + 間 8 + ピンの半径 10。
    private var pinOffsetX: CGFloat { 22 + 12 + 10 + nameWidth + 8 + 10 }

    @Test("手順 4: しっぽの先がピンの中心の真下 14pt。閉じるボタン、ピン、左上の隅、左の辺と重ならない")
    func pinPlacement() {
        let cal = CGRect(x: 300, y: 200, width: 800, height: 600)
        let r = place(.pin, calendar: cal)
        let pin = CGPoint(x: cal.minX + pinOffsetX, y: cal.maxY - 25)
        // しっぽの先(ウインドウの上端)は、ピンの下端(半径 10)から 4pt 下。
        #expect(pin.y - r.windowFrame.maxY == 14)
        #expect(r.tailX == 22)
        #expect(r.bodyFrame.minX == pin.x - 22)
        #expect(r.windowFrame.minX == r.bodyFrame.minX - 12)
        // 本体の上端は、しっぽの高さ 8pt の下(ウインドウの上から 39 + 8)。上の余白は、影の余白(12pt)ではなくしっぽの高さ。
        #expect(r.bodyFrame.maxY == cal.maxY - 47)
        #expect(r.windowFrame.height == r.bodyFrame.height + 8 + 16)
        #expect(r.tail?.direction == .up)
        // 本体の左端から tailX の所が、ピンの真下。
        #expect(r.bodyFrame.minX + (r.tailX ?? 0) == pin.x)

        let closeButton = CGRect(x: cal.minX + 22, y: cal.maxY - 31, width: 12, height: 12)
        let pinButton = CGRect(x: pin.x - 10, y: pin.y - 10, width: 20, height: 20)
        let corner = CGRect(x: cal.minX, y: cal.maxY - 32, width: 32, height: 32)
        let leftEdge = CGRect(x: cal.minX, y: cal.minY, width: 16, height: cal.height)
        for area in [closeButton, pinButton, corner, leftEdge] {
            #expect(!overlaps(r.windowFrame, area), "\(area)")
        }
    }

    @Test("手順 4: ピンが画面の外のときは、ウインドウの枠が画面の中に収まり、しっぽは本体の端からしっぽを収める範囲の分(20pt)")
    func pinOffScreen() {
        let cal = CGRect(x: -2000, y: 200, width: 800, height: 600)
        let r = place(.pin, calendar: cal)
        #expect(main.visibleFrame.contains(r.windowFrame))
        #expect(r.tailX == 20)
        #expect(r.tailX == UsageGuidePlacement.tailEdgeInset)
        #expect(r.tail?.direction == .up)
    }

    @Test("しっぽを収める範囲は、角の丸み 12pt + しっぽの半幅 8pt = 20pt(描画と計算で同じ定数)")
    func tailEdgeInset() {
        #expect(UsageGuidePlacement.cornerRadius == 12)
        #expect(UsageGuidePlacement.tailHalfWidth == 8)
        #expect(UsageGuidePlacement.tailEdgeInset == 20)
        // 画面の右端で、吹き出しが左へずれてピンが本体の右端に近すぎるときは、範囲の端(右から 20pt)で止まる。
        let cal = CGRect(x: 1290, y: 200, width: 640, height: 420)
        #expect(main.frame.contains(pinPoint(cal)))
        let r = place(.pin, calendar: cal)
        #expect(r.tailX == body.width - UsageGuidePlacement.tailEdgeInset)
    }

    // MARK: - 手順 4: 下に置けないとき

    private func pinPoint(_ cal: CGRect) -> CGPoint {
        CGPoint(x: cal.minX + pinOffsetX, y: cal.maxY - 25)
    }

    /// ピンのボタンと閉じるボタンの枠。
    private func pinAreas(_ cal: CGRect) -> [CGRect] {
        let pin = pinPoint(cal)
        return [
            CGRect(x: cal.minX + 22, y: cal.maxY - 31, width: 12, height: 12),
            CGRect(x: pin.x - 10, y: pin.y - 10, width: 20, height: 20),
        ]
    }

    @Test("手順 4: 下に置けるときは下(上向きのしっぽ)。下に置けないが上に置けるときは上(下向きのしっぽ)")
    func pinBelowOrAbove() {
        // 下に置ける(カレンダーが上のほう)。
        let upper = CGRect(x: 300, y: 200, width: 800, height: 600)
        let below = place(.pin, calendar: upper)
        #expect(below.tail?.direction == .up)
        #expect(below.windowFrame.maxY < pinPoint(upper).y)

        // カレンダーを画面の下のほうへ動かした: 下に置くと visibleFrame の下(y 70)を出る。
        let lower = CGRect(x: 300, y: -150, width: 800, height: 420)
        let pin = pinPoint(lower)
        #expect(pin.y == 245)
        let above = place(.pin, calendar: lower)
        #expect(above.tail?.direction == .down)
        #expect(main.visibleFrame.contains(above.windowFrame))
        // しっぽの先(ウインドウの下端)は、ピンの上端(半径 10)から 4pt 上。
        #expect(above.windowFrame.minY - pin.y == 14)
        // しっぽの高さ 8pt の上に本体がある。
        #expect(above.bodyFrame.minY == above.windowFrame.minY + 8)
        #expect(above.windowFrame.height == above.bodyFrame.height + 12 + 8)
        // 本体の左端から tailX の所が、ピンの真上。
        #expect(above.tailX == 22)
        #expect(above.bodyFrame.minX + (above.tailX ?? 0) == pin.x)
        // ピンと閉じるボタンに、ウインドウの枠が重ならない。
        for area in pinAreas(lower) { #expect(!overlaps(above.windowFrame, area), "\(area)") }
    }

    @Test("手順 4: 下に置けないとき、ウインドウの枠の下の端がピンの上にとどまる(押し上げられてピンを覆わない)")
    func pinAboveDoesNotCoverButtons() {
        // カレンダーの位置を少しずつ下げる。どの位置でも、ウインドウの枠はピンと閉じるボタンに重ならない。
        for y in stride(from: CGFloat(300), through: -300, by: -20) {
            let cal = CGRect(x: 300, y: y, width: 800, height: 420)
            let r = place(.pin, calendar: cal)
            #expect(main.visibleFrame.contains(r.windowFrame), "y=\(y)")
            for area in pinAreas(cal) { #expect(!overlaps(r.windowFrame, area), "y=\(y) \(area)") }
        }
    }

    @Test("手順 4: 下にも上にも置けないときは、今までどおり画面の中に収める(上向きのしっぽ)")
    func pinNeitherBelowNorAbove() {
        let small = WindowPlacement.Screen(
            displayID: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 300),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 300)
        )
        // ピンは y = 150。下に置くには 14 + 174 = 188、上に置くには 14 + 170 = 184 が足りない(150 ずつしかない)。
        let cal = CGRect(x: 300, y: -245, width: 800, height: 420)
        #expect(pinPoint(cal).y == 150)
        let r = place(.pin, calendar: cal, screens: [small])
        #expect(r.tail?.direction == .up)
        #expect(small.visibleFrame.contains(r.windowFrame))
        #expect(r.windowFrame.minY == 0)
    }

    @Test("ウインドウの余白は 1 つの関数から取る: しっぽの有無・向きで、ウインドウの大きさと本体の位置が決まる")
    func insetsAreShared() {
        let none = UsageGuidePlacement.insets(tail: nil)
        let up = UsageGuidePlacement.insets(tail: .up)
        let down = UsageGuidePlacement.insets(tail: .down)
        #expect(none == UsageGuidePlacement.shadowInsets)
        // しっぽ側の余白は、しっぽの高さ。そのほかは影の余白。
        #expect(up.top == UsageGuidePlacement.tailHeight && up.bottom == none.bottom)
        #expect(down.bottom == UsageGuidePlacement.tailHeight && down.top == none.top)
        #expect(up.left == none.left && up.right == none.right && down.left == none.left && down.right == none.right)
        for tail in [nil, UsageGuidePlacement.TailDirection.up, .down] {
            let i = UsageGuidePlacement.insets(tail: tail)
            let size = UsageGuidePlacement.windowSize(forBody: body, tail: tail)
            #expect(size.width == body.width + i.left + i.right)
            #expect(size.height == body.height + i.top + i.bottom)
        }

        // 置き場所の結果(ウインドウの枠と本体の枠の関係)も、同じ余白から決まる。
        let results: [(UsageGuidePlacement.Result, UsageGuidePlacement.TailDirection?)] = [
            (place(.resize, calendar: CGRect(x: 200, y: 300, width: 800, height: 500)), nil),
            (place(.pin, calendar: CGRect(x: 300, y: 200, width: 800, height: 600)), .up),
            (place(.pin, calendar: CGRect(x: 300, y: -150, width: 800, height: 420)), .down),
        ]
        for (r, direction) in results {
            let i = UsageGuidePlacement.insets(tail: direction)
            #expect(r.tail?.direction == direction)
            #expect(r.windowFrame.size == UsageGuidePlacement.windowSize(forBody: body, tail: direction))
            #expect(r.bodyFrame.minX - r.windowFrame.minX == i.left)
            #expect(r.windowFrame.maxX - r.bodyFrame.maxX == i.right)
            #expect(r.bodyFrame.minY - r.windowFrame.minY == i.bottom)
            #expect(r.windowFrame.maxY - r.bodyFrame.maxY == i.top)
        }
    }

    @Test("手順 4・2 台のモニター: 重なりの大きいのは右でも、ピンのある左のモニターに置く")
    func pinUsesMonitorOfPin() {
        let cal = CGRect(x: 1300, y: 100, width: 1200, height: 700)
        let screens = [main, right]
        let leftOverlap = main.frame.intersection(cal).width
        let rightOverlap = right.frame.intersection(cal).width
        #expect(rightOverlap > leftOverlap)
        let r = place(.pin, calendar: cal, screens: screens)
        #expect(main.visibleFrame.contains(r.windowFrame))
        #expect(r.tailX != nil)
    }

    // MARK: - 2 台のモニター

    @Test("2 台のモニター(手順 2・3): 重なりの大きいモニターに置く。カレンダーが移ると、置き場所も移る")
    func followsMonitor() {
        let screens = [main, right]
        let onRight = place(.resize, calendar: CGRect(x: 1500, y: 100, width: 800, height: 700), screens: screens)
        #expect(right.visibleFrame.contains(onRight.windowFrame))
        let onLeft = place(.resize, calendar: CGRect(x: 100, y: 100, width: 800, height: 700), screens: screens)
        #expect(main.visibleFrame.contains(onLeft.windowFrame))
    }

    // MARK: - ポップオーバーとの重なり

    @Test("isObstructed: ポップオーバーの枠と重なるときだけ true。ポップオーバーがなければ false")
    func obstruction() {
        let guide = CGRect(x: 100, y: 100, width: 320, height: 174)
        #expect(UsageGuidePlacement.isObstructed(guideWindowFrame: guide, popoverFrame: CGRect(x: 400, y: 200, width: 100, height: 100)))
        #expect(!UsageGuidePlacement.isObstructed(guideWindowFrame: guide, popoverFrame: CGRect(x: 421, y: 100, width: 100, height: 100)))
        #expect(!UsageGuidePlacement.isObstructed(guideWindowFrame: guide, popoverFrame: CGRect(x: 420, y: 100, width: 100, height: 100)))
        #expect(!UsageGuidePlacement.isObstructed(guideWindowFrame: guide, popoverFrame: nil))
    }

    @Test("isObstructed(by:): ほかのウインドウのどれか 1 つと重なれば true。なければ、辺が接するだけでは false")
    func obstructionByOtherWindows() {
        let guide = CGRect(x: 100, y: 100, width: 320, height: 174)
        let far = CGRect(x: 800, y: 800, width: 100, height: 100)
        let near = CGRect(x: 400, y: 200, width: 300, height: 300)
        #expect(!UsageGuidePlacement.isObstructed(guideWindowFrame: guide, by: []))
        #expect(!UsageGuidePlacement.isObstructed(guideWindowFrame: guide, by: [far]))
        #expect(UsageGuidePlacement.isObstructed(guideWindowFrame: guide, by: [far, near]))
        #expect(!UsageGuidePlacement.isObstructed(guideWindowFrame: guide, by: [CGRect(x: 420, y: 100, width: 100, height: 100)]))
    }

    // MARK: - タイトルバーの寸法

    @Test("PeekTitleBarMetrics.pinCenter は、アプリ名の幅を含めた x と、y = 25")
    func pinCenter() {
        let center = PeekTitleBarMetrics.pinCenter(inWindowOfSize: CGSize(width: 800, height: 600))
        #expect(center.x == pinOffsetX)
        #expect(center.y == 25)
        // アプリ名の幅が入っている(名前なしなら 62)。
        #expect(nameWidth > 40)
        #expect(center.x > 62 + 40)
    }

    @Test("影の余白を広げても、手順 2〜3 の内側の置き場所(本体の下端が下の辺から 40pt)は同じ")
    func insideBodyPositionIndependentOfInsets() {
        // Dock のない画面いっぱいの配置(外に置けない)。
        let screen = WindowPlacement.Screen(
            displayID: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875)
        )
        let cal = CGRect(x: 0, y: 0, width: 1440, height: 875)
        let r = place(.resize, calendar: cal, screens: [screen])
        #expect(r.bodyFrame.minY == 40)
        #expect(r.windowFrame.minY == 40 - UsageGuidePlacement.shadowInsets.bottom)
    }
}
