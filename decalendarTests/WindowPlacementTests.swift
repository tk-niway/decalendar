import CoreGraphics
import Foundation
import Testing
@testable import decalendar

struct WindowPlacementTests {
    private let minimumSize = CGSize(width: 640, height: 420)

    /// メインディスプレイ。メニューバー 25pt、Dock 70pt(下)。
    private let main = WindowPlacement.Screen(
        displayID: 1,
        frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
        visibleFrame: CGRect(x: 0, y: 70, width: 1440, height: 805)
    )
    /// 右隣の 2 枚目。メニューバー 25pt、Dock なし。
    private let second = WindowPlacement.Screen(
        displayID: 2,
        frame: CGRect(x: 1440, y: 0, width: 1920, height: 1080),
        visibleFrame: CGRect(x: 1440, y: 0, width: 1920, height: 1055)
    )
    private var screens: [WindowPlacement.Screen] { [main, second] }
    private var initial: CGRect { CGRect(x: 0, y: 0, width: 1440, height: 875) }

    private func restored(_ frame: CGRect?, displayID: Int?, screens: [WindowPlacement.Screen]? = nil) -> CGRect {
        WindowPlacement.restoredFrame(
            savedFrame: frame.map { NSStringFromRect($0) },
            savedDisplayID: displayID,
            screens: screens ?? self.screens,
            initialFrame: initial,
            minimumSize: minimumSize
        )
    }

    // MARK: - restoredFrame

    @Test("保存した値がないときは、初期状態の枠")
    func noSavedValue() {
        #expect(restored(nil, displayID: nil) == initial)
        #expect(restored(CGRect(x: 100, y: 100, width: 800, height: 600), displayID: nil) == initial)
        #expect(WindowPlacement.restoredFrame(
            savedFrame: nil, savedDisplayID: 1, screens: screens, initialFrame: initial, minimumSize: minimumSize
        ) == initial)
    }

    @Test("保存したモニターが今ないときは、初期状態の枠")
    func missingDisplay() {
        #expect(restored(CGRect(x: 100, y: 100, width: 800, height: 600), displayID: 9) == initial)
        #expect(restored(CGRect(x: 1500, y: 100, width: 800, height: 600), displayID: 2, screens: [main]) == initial)
    }

    @Test("保存した枠が最小サイズより小さいときは、初期状態の枠")
    func tooSmall() {
        #expect(restored(CGRect(x: 100, y: 100, width: 639, height: 600), displayID: 1) == initial)
        #expect(restored(CGRect(x: 100, y: 100, width: 800, height: 419), displayID: 1) == initial)
        #expect(restored(CGRect(x: 100, y: 100, width: 639, height: 419), displayID: 1) == initial)
    }

    @Test("保存した枠がモニターと重ならないときは、初期状態の枠")
    func outsideDisplay() {
        #expect(restored(CGRect(x: 5000, y: 100, width: 800, height: 600), displayID: 1) == initial)
    }

    @Test("保存した文字列が読めないときは、初期状態の枠")
    func unreadable() {
        let frame = WindowPlacement.restoredFrame(
            savedFrame: "でたらめ", savedDisplayID: 1, screens: screens, initialFrame: initial, minimumSize: minimumSize
        )
        #expect(frame == initial)
    }

    @Test("保存した値が正しく、モニターがあるときは、保存した枠")
    func validSaved() {
        let first = CGRect(x: 100, y: 100, width: 800, height: 600)
        #expect(restored(first, displayID: 1) == first)
        let onSecond = CGRect(x: 1600, y: 50, width: 1000, height: 700)
        #expect(restored(onSecond, displayID: 2) == onSecond)
        // ちょうど最小サイズ。
        let exact = CGRect(x: 0, y: 0, width: 640, height: 420)
        #expect(restored(exact, displayID: 1) == exact)
    }

    // MARK: - initialFrame

    @Test("初期状態は、モニターの全面からメニューバーの高さを引いた枠")
    func initialFrameExcludesMenuBar() {
        let frame = WindowPlacement.initialFrame(screenFrame: main.frame, visibleFrame: main.visibleFrame)
        #expect(frame == CGRect(x: 0, y: 0, width: 1440, height: 875))
    }

    @Test("メニューバーがないモニターの初期状態は、全面")
    func initialFrameWithoutMenuBar() {
        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let frame = WindowPlacement.initialFrame(screenFrame: screen, visibleFrame: screen)
        #expect(frame == screen)
    }

    // MARK: - constrainedForDrag

    /// from はドラッグを始めたときの枠。移動では使わない。
    private func constrained(_ frame: CGRect, from current: CGRect? = nil, isResize: Bool = false) -> CGRect {
        WindowPlacement.constrainedForDrag(
            frame, from: current ?? frame, isResize: isResize, screens: screens, minimumSize: minimumSize
        )
    }

    @Test("制限の中の枠は、そのまま")
    func insideIsUnchanged() {
        let frame = CGRect(x: 200, y: 200, width: 800, height: 500)
        #expect(constrained(frame) == frame)
        #expect(constrained(frame, from: frame, isResize: true) == frame)
        // 上端がちょうどメニューバーの下端。
        let atTop = CGRect(x: 0, y: 875 - 500, width: 800, height: 500)
        #expect(constrained(atTop) == atTop)
    }

    @Test("移動で上端がメニューバーの下端を超えるときは、大きさを変えずに下げる")
    func moveAboveMenuBar() {
        let result = constrained(CGRect(x: 200, y: 600, width: 800, height: 500))
        #expect(result == CGRect(x: 200, y: 375, width: 800, height: 500))
        #expect(result.maxY == main.visibleFrame.maxY)
    }

    @Test("上の辺のサイズ変更で上端が超えるときは、下端を変えずに上端をそろえる")
    func resizeAboveMenuBar() {
        let start = CGRect(x: 200, y: 300, width: 800, height: 500)
        let result = constrained(CGRect(x: 200, y: 300, width: 800, height: 700), from: start, isResize: true)
        #expect(result == CGRect(x: 200, y: 300, width: 800, height: 575))
        #expect(result.minY == 300)
        #expect(result.maxY == main.visibleFrame.maxY)
    }

    @Test("移動で帯が Dock の下に入るほど下げたときは、帯の全体が visibleFrame の下端より上に残る")
    func moveBelowDock() {
        let result = constrained(CGRect(x: 200, y: -600, width: 800, height: 500))
        #expect(result.size == CGSize(width: 800, height: 500))
        #expect(result.maxY == main.visibleFrame.minY + WindowPlacement.dragBandHeight)
    }

    @Test("左に外へ出したときは、帯のうち 100pt が visibleFrame に残る")
    func moveOffLeft() {
        let result = constrained(CGRect(x: -2000, y: 200, width: 800, height: 500))
        #expect(result.maxX == main.visibleFrame.minX + WindowPlacement.minimumVisibleBandWidth)
        #expect(result.size == CGSize(width: 800, height: 500))
    }

    @Test("右に外へ出したときは、帯のうち 100pt が visibleFrame に残る")
    func moveOffRight() {
        // 2 枚目を外した 1 枚だけの構成で、右の外へ出す。
        let moved = CGRect(x: 1400, y: 200, width: 800, height: 500)
        let result = WindowPlacement.constrainedForDrag(
            moved, from: moved, isResize: false, screens: [main], minimumSize: minimumSize
        )
        #expect(result.minX == main.visibleFrame.maxX - WindowPlacement.minimumVisibleBandWidth)
        #expect(result.size == CGSize(width: 800, height: 500))
    }

    @Test("2 枚のモニター: 枠の大部分が 2 枚目にあるときは、2 枚目のメニューバーの下端で止まる")
    func secondScreenMenuBar() {
        let result = constrained(CGRect(x: 1600, y: 800, width: 1000, height: 500))
        #expect(result.maxY == second.visibleFrame.maxY)
        #expect(result.origin.x == 1600)
    }

    @Test("どのモニターとも重ならない枠は、メインディスプレイを基準に収める")
    func nonOverlappingUsesMain() {
        let result = constrained(CGRect(x: 10000, y: 5000, width: 800, height: 500))
        #expect(result.maxY == main.visibleFrame.maxY)
        #expect(result.minX == main.visibleFrame.maxX - WindowPlacement.minimumVisibleBandWidth)
    }

    @Test("モニターがないときは、そのまま")
    func noScreens() {
        let frame = CGRect(x: 10, y: 10, width: 800, height: 500)
        #expect(WindowPlacement.constrainedForDrag(
            frame, from: frame, isResize: false, screens: [], minimumSize: minimumSize
        ) == frame)
    }

    // MARK: - サイズ変更での左右の制限

    @Test("画面の左端に寄せたウインドウの右の辺を左へ縮めても、帯のうち 100pt が残り、最小サイズを割らない")
    func shrinkRightEdgeAtLeft() {
        let start = CGRect(x: -700, y: 200, width: 800, height: 500)
        // 右の辺を大きく左へ(幅 100 になるところまで)。
        let result = constrained(CGRect(x: -700, y: 200, width: 100, height: 500), from: start, isResize: true)
        #expect(result.minX == -700)
        #expect(result.maxX >= main.visibleFrame.minX + WindowPlacement.minimumVisibleBandWidth)
        #expect(result.width >= minimumSize.width)
        #expect(result.maxX == main.visibleFrame.minX + WindowPlacement.minimumVisibleBandWidth)
    }

    @Test("画面の右端に寄せたウインドウの左の辺を右へ縮めても、帯のうち 100pt が残り、最小サイズを割らない")
    func shrinkLeftEdgeAtRight() {
        let start = CGRect(x: 1340, y: 200, width: 800, height: 500)
        // 右隣に別のモニターがない構成。
        let result = WindowPlacement.constrainedForDrag(
            CGRect(x: 2000, y: 200, width: 140, height: 500), from: start, isResize: true,
            screens: [main], minimumSize: minimumSize
        )
        #expect(result.maxX == 2140)
        #expect(result.minX <= main.visibleFrame.maxX - WindowPlacement.minimumVisibleBandWidth)
        #expect(result.width >= minimumSize.width)
    }

    @Test("サイズ変更でも、動かしていない辺は変えない")
    func resizeKeepsOtherEdges() {
        let start = CGRect(x: 200, y: 200, width: 800, height: 500)
        let result = constrained(CGRect(x: 200, y: 200, width: 900, height: 500), from: start, isResize: true)
        #expect(result == CGRect(x: 200, y: 200, width: 900, height: 500))
    }

    @Test("サイズ変更の結果が最小サイズを割るときは、反対の辺を動かさずに戻す")
    func resizeNeverBelowMinimum() {
        // 上の辺が、メニューバーの下端より下の、最小の高さを割る位置まで。
        let start = CGRect(x: 200, y: 700, width: 800, height: 420)
        let result = constrained(CGRect(x: 200, y: 700, width: 800, height: 600), from: start, isResize: true)
        #expect(result.minY == 700)
        #expect(result.height >= minimumSize.height)
    }

    // MARK: - サイズ変更の基準のモニター

    @Test("上下に並べたモニターで下の辺を大きく広げても、基準が入れ替わらず、上端は動かない")
    func baseScreenStaysDuringResize() {
        let top = WindowPlacement.Screen(
            displayID: 1,
            frame: CGRect(x: 0, y: 900, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 900, width: 1440, height: 875)
        )
        let bottom = WindowPlacement.Screen(
            displayID: 2,
            frame: CGRect(x: 0, y: 0, width: 1440, height: 900),
            visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 875)
        )
        // 上のモニターの中にあるウインドウ。下の辺を、下のモニターまで大きく広げる。
        let start = CGRect(x: 100, y: 1000, width: 800, height: 700)
        let dragged = CGRect(x: 100, y: -500, width: 800, height: 2200)
        let result = WindowPlacement.constrainedForDrag(
            dragged, from: start, isResize: true, screens: [top, bottom], minimumSize: minimumSize
        )
        #expect(result == dragged)
        #expect(result.maxY == start.maxY)
    }

    // MARK: - fitted

    @Test("移動の制限に反さず、画面より大きくない枠は動かさない(少し画面の外に出た枠を含む)")
    func fittedKeepsFrameWithinDragRule() {
        // 左に 600pt 出た 800pt 幅の枠。帯の 200pt が画面に残る。
        let partlyOut = CGRect(x: -600, y: 100, width: 800, height: 600)
        #expect(WindowPlacement.fitted(partlyOut, on: main, minimumSize: minimumSize) == partlyOut)
        #expect(restored(partlyOut, displayID: 1) == partlyOut)
        // 右に出て、帯が 100pt だけ残る枠。
        let rightEdge = CGRect(x: 1340, y: 100, width: 800, height: 600)
        #expect(WindowPlacement.fitted(rightEdge, on: main, minimumSize: minimumSize) == rightEdge)
    }

    @Test("帯が画面の外に出た枠を、画面の中へ収める(大きさは同じ)")
    func fittedMovesBandIntoScreen() {
        // 解像度を下げた後を想定。1440×900 の画面に、x=1400 の枠(帯が右の外にほぼ出ている)。
        let frame = CGRect(x: 1400, y: 100, width: 800, height: 600)
        let fitted = WindowPlacement.fitted(frame, on: main, minimumSize: minimumSize)
        #expect(fitted.size == frame.size)
        #expect(initial.contains(fitted))
    }

    @Test("上にはみ出した枠も、画面の中へ収める")
    func fittedMovesTopIntoScreen() {
        let frame = CGRect(x: 100, y: 600, width: 800, height: 600)
        let fitted = WindowPlacement.fitted(frame, on: main, minimumSize: minimumSize)
        #expect(fitted.size == frame.size)
        #expect(initial.contains(fitted))
    }

    @Test("画面より大きい枠は、制限に反していなくても、画面の大きさまで縮めて中に収める")
    func fittedShrinksOversizedFrame() {
        let frame = CGRect(x: 0, y: 0, width: 2000, height: 1200)
        #expect(WindowPlacement.fitted(frame, on: main, minimumSize: minimumSize) == initial)
        #expect(restored(frame, displayID: 1, screens: [main]) == initial)
    }

    @Test("最小の大きさより画面が小さいときは、最小の大きさで左上にそろえる")
    func fittedAlignsTopLeftWhenScreenIsSmallerThanMinimum() {
        let small = WindowPlacement.Screen(
            displayID: 3,
            frame: CGRect(x: 0, y: 0, width: 600, height: 425),
            visibleFrame: CGRect(x: 0, y: 0, width: 600, height: 400)
        )
        let area = WindowPlacement.initialFrame(screenFrame: small.frame, visibleFrame: small.visibleFrame)
        let fitted = WindowPlacement.fitted(CGRect(x: 0, y: 0, width: 800, height: 500), on: small, minimumSize: minimumSize)
        #expect(fitted.size == minimumSize)
        #expect(fitted.minX == area.minX)
        #expect(fitted.maxY == area.maxY)
    }

    @Test("2 台にまたがるように広げた枠は、動かさず、縮めない")
    func fittedKeepsFrameSpanningScreens() {
        let spanning = CGRect(x: 1000, y: 100, width: 1200, height: 600)
        #expect(WindowPlacement.fitted(spanning, on: main, in: screens, minimumSize: minimumSize) == spanning)
        #expect(restored(spanning, displayID: 1) == spanning)
        // 1 台の画面の幅(1440)より広い枠も、2 台の全面の中なら縮めない。
        let wide = CGRect(x: 0, y: 0, width: 3000, height: 800)
        #expect(restored(wide, displayID: 1) == wide)
    }

    @Test("すべての画面を囲む範囲より大きい枠は、その範囲まで縮める")
    func fittedShrinksToBoundsOfAllScreens() {
        let frame = CGRect(x: 0, y: 0, width: 4000, height: 1500)
        let result = restored(frame, displayID: 1)
        #expect(result == CGRect(x: 0, y: 0, width: 3360, height: 1055))
    }

    @Test("画面が 1 台のときは、その画面の全面で判定する(今までと同じ)")
    func fittedWithSingleScreenMatchesScreenArea() {
        let frame = CGRect(x: 0, y: 0, width: 2000, height: 1200)
        #expect(WindowPlacement.fitted(frame, on: main, in: [main], minimumSize: minimumSize) == initial)
        #expect(WindowPlacement.fitted(frame, on: main, minimumSize: minimumSize) == initial)
    }
}
