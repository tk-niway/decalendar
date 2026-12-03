import CoreGraphics
import Foundation
import Testing
@testable import decalendar

struct PeekLayoutTests {
    private let base = CGRect(x: 100, y: 100, width: 1000, height: 700)

    private func session() -> PeekLayoutSession {
        PeekLayoutSession(frame: base, sidebarWidth: 260)
    }

    // MARK: - PeekLayoutSession

    @Test("作った直後は「変えていない」")
    func initiallyUnchanged() {
        let session = session()
        #expect(!session.isChanged)
        #expect(!session.isFrameEditedByUser)
        #expect(session.frame == base)
        #expect(session.baselineFrame == base)
    }

    @Test("使う人が枠の位置だけを変えると「変えた」")
    func userMoves() {
        var session = session()
        session.userDidChangeFrame(base.offsetBy(dx: 40, dy: 0))
        #expect(session.isChanged)
    }

    @Test("使う人が枠の大きさだけを変えると「変えた」")
    func userResizes() {
        var session = session()
        var resized = base
        resized.size.width += 80
        session.userDidChangeFrame(resized)
        #expect(session.isChanged)
    }

    @Test("幅だけを変えても「変えた」")
    func widthChange() {
        var session = session()
        session.sidebarWidth = 300
        #expect(session.isChanged)
        #expect(!session.isFrameEditedByUser)
    }

    @Test("枠が変わらないユーザー操作(辺をクリックしただけなど)では「変えた」の印を付けない")
    func unchangedUserFrameIsIgnored() {
        var session = session()
        session.userDidChangeFrame(base)
        session.userDidChangeFrame(base.offsetBy(dx: 0.3, dy: 0))
        #expect(!session.isFrameEditedByUser)
        // その後に OS が動かしても、ボタンは出ない。
        session.systemDidChangeFrame(base.offsetBy(dx: 500, dy: 0))
        #expect(!session.isChanged)
    }

    @Test("OS が枠を変えただけなら「変えていない」")
    func systemChangeIsNotCounted() {
        var session = session()
        session.systemDidChangeFrame(base.offsetBy(dx: 500, dy: 300))
        #expect(!session.isChanged)
        #expect(session.frame == base.offsetBy(dx: 500, dy: 300))
    }

    @Test("使う人が変えた後に OS が動かしても、「変えた」のまま")
    func systemChangeAfterUserChange() {
        var session = session()
        session.userDidChangeFrame(base.offsetBy(dx: 40, dy: 0))
        session.systemDidChangeFrame(base.offsetBy(dx: 90, dy: 0))
        #expect(session.isChanged)
    }

    @Test("0.5pt 未満の違いは「変えていない」、0.5pt 以上は「変えた」")
    func tolerance() {
        var small = session()
        small.userDidChangeFrame(CGRect(x: 100.4, y: 100.4, width: 1000.4, height: 700.4))
        #expect(!small.isChanged)

        var edge = session()
        edge.userDidChangeFrame(base.offsetBy(dx: 0.5, dy: 0))
        #expect(edge.isChanged)

        var width = session()
        width.sidebarWidth = 260.4
        #expect(!width.isChanged)
        width.sidebarWidth = 260.5
        #expect(width.isChanged)
    }

    @Test("変えた後に基準と同じ値に戻すと「変えていない」")
    func returnToBaseline() {
        var session = session()
        session.userDidChangeFrame(base.offsetBy(dx: 40, dy: 40))
        #expect(session.isChanged)
        session.userDidChangeFrame(base)
        #expect(!session.isChanged)
        session.sidebarWidth = 300
        #expect(session.isChanged)
        session.sidebarWidth = 260
        #expect(!session.isChanged)
    }

    @Test("rebaseFrame の後は、幅を変えていなければ「変えていない」")
    func rebaseWithoutWidthChange() {
        var session = session()
        session.userDidChangeFrame(base.offsetBy(dx: 40, dy: 40))
        let initial = CGRect(x: 0, y: 0, width: 1440, height: 875)
        session.rebaseFrame(to: initial)
        #expect(!session.isChanged)
        #expect(!session.isFrameEditedByUser)
        #expect(session.baselineFrame == initial)
        #expect(session.frame == initial)
    }

    @Test("rebaseFrame の後も、幅を変えていれば「変えた」のまま")
    func rebaseWithWidthChange() {
        var session = session()
        session.sidebarWidth = 300
        session.rebaseFrame(to: CGRect(x: 0, y: 0, width: 1440, height: 875))
        #expect(session.isChanged)
        #expect(!session.isFrameEditedByUser)
    }

    // MARK: - clampedSidebarWidth

    @Test("200 未満は 200、480 を超えると 480、範囲内はそのまま")
    func clampToRange() {
        #expect(PeekLayout.clampedSidebarWidth(100, available: 1000) == 200)
        #expect(PeekLayout.clampedSidebarWidth(600, available: 1000) == 480)
        #expect(PeekLayout.clampedSidebarWidth(300, available: 1000) == 300)
        #expect(PeekLayout.clampedSidebarWidth(200, available: 1000) == 200)
        #expect(PeekLayout.clampedSidebarWidth(480, available: 1000) == 480)
    }

    @Test("available が 200〜480 の間なら、上限は available")
    func availableLimitsUpper() {
        #expect(PeekLayout.clampedSidebarWidth(450, available: 292) == 292)
        #expect(PeekLayout.clampedSidebarWidth(250, available: 292) == 250)
        #expect(PeekLayout.clampedSidebarWidth(100, available: 292) == 200)
    }

    @Test("available が 200 未満なら 200(メインの幅より下限を優先する)")
    func availableBelowLowerBound() {
        #expect(PeekLayout.clampedSidebarWidth(300, available: 150) == 200)
        #expect(PeekLayout.clampedSidebarWidth(100, available: -50) == 200)
    }

    // MARK: - hint

    @Test("ホットキーがあるとき、変えていなければ壁紙に戻る")
    func hintWithHotKeyUnchanged() {
        #expect(PeekLayout.hint(hotKey: "⌥⇧Space", isChanged: false) == "⌥⇧Space または Esc で壁紙に戻る")
    }

    @Test("ホットキーがあるとき、変えたら元の配置に戻る")
    func hintWithHotKeyChanged() {
        #expect(PeekLayout.hint(hotKey: "⌥⇧Space", isChanged: true) == "⌥⇧Space または Esc で元の配置に戻る")
    }

    @Test("ホットキーがないとき、変えていなければ壁紙に戻る")
    func hintWithoutHotKeyUnchanged() {
        #expect(PeekLayout.hint(hotKey: nil, isChanged: false) == "Esc で壁紙に戻る")
    }

    @Test("ホットキーがないとき、変えたら元の配置に戻る")
    func hintWithoutHotKeyChanged() {
        #expect(PeekLayout.hint(hotKey: nil, isChanged: true) == "Esc で元の配置に戻る")
    }
}
