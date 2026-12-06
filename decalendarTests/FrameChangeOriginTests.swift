import CoreGraphics
import Foundation
import Testing
@testable import decalendar

struct FrameChangeOriginTests {
    private func isUser(
        live: Bool = false,
        own: Bool = false,
        screens: Bool = false,
        since: TimeInterval? = nil
    ) -> Bool {
        FrameChangeOrigin.isUserChange(
            isLiveResizing: live, isOwnChange: own, screensChanged: screens, sinceScreenChange: since
        )
    }

    @Test("どれにも当たらない変化(ほかのアプリの操作)は使う人の操作")
    func otherAppIsUser() {
        #expect(isUser())
    }

    @Test("ライブリサイズの途中は使う人の操作")
    func liveResizeIsUser() {
        #expect(isUser(live: true))
    }

    @Test("アプリ自身の変化は使う人の操作ではない")
    func ownChangeIsNotUser() {
        #expect(!isUser(own: true))
    }

    @Test("モニターの構成が違えば OS の変化")
    func screensChangedIsNotUser() {
        #expect(!isUser(screens: true))
    }

    @Test("構成の変化の通知から 3 秒以内は OS の変化、3 秒後は使う人の操作")
    func screenChangeWindow() {
        #expect(FrameChangeOrigin.screenChangeWindow == 3)
        #expect(!isUser(since: 0))
        #expect(!isUser(since: 1.5))
        #expect(!isUser(since: 2.9))
        #expect(!isUser(since: 3))
        #expect(isUser(since: 3.1))
        #expect(isUser(since: nil))
    }

    @Test("ライブリサイズの途中なら、ほかの条件があっても使う人の操作")
    func liveResizeWins() {
        #expect(isUser(live: true, own: true, screens: true, since: 0.1))
    }

    @Test("モニターの構成: 同じなら等しく、枠や表示番号、数が違えば異なる")
    func screenLayoutEquality() {
        let a = WindowPlacement.Screen(
            displayID: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080),
            visibleFrame: CGRect(x: 0, y: 0, width: 1920, height: 1050)
        )
        let aDock = WindowPlacement.Screen(
            displayID: 1, frame: a.frame, visibleFrame: CGRect(x: 0, y: 70, width: 1920, height: 1010)
        )
        let b = WindowPlacement.Screen(
            displayID: 2, frame: CGRect(x: 1920, y: 0, width: 1280, height: 720),
            visibleFrame: CGRect(x: 1920, y: 0, width: 1280, height: 720)
        )
        let bMoved = WindowPlacement.Screen(
            displayID: 2, frame: CGRect(x: -1280, y: 0, width: 1280, height: 720),
            visibleFrame: CGRect(x: -1280, y: 0, width: 1280, height: 720)
        )
        let bOtherID = WindowPlacement.Screen(displayID: 3, frame: b.frame, visibleFrame: b.visibleFrame)
        let base = FrameChangeOrigin.ScreenLayout(screens: [a, b])
        // Dock の位置(visibleFrame)の違いは、構成の違いとしない。
        #expect(base == FrameChangeOrigin.ScreenLayout(screens: [aDock, b]))
        #expect(base != FrameChangeOrigin.ScreenLayout(screens: [a, bMoved]))
        #expect(base != FrameChangeOrigin.ScreenLayout(screens: [a, bOtherID]))
        #expect(base != FrameChangeOrigin.ScreenLayout(screens: [a]))
    }

    // MARK: - FrameChangeTracker

    private let layoutA = FrameChangeOrigin.ScreenLayout(items: [
        .init(displayID: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080)),
    ])
    private let layoutB = FrameChangeOrigin.ScreenLayout(items: [
        .init(displayID: 1, frame: CGRect(x: 0, y: 0, width: 1920, height: 1080)),
        .init(displayID: 2, frame: CGRect(x: 1920, y: 0, width: 1280, height: 720)),
    ])

    @Test("アプリ自身の変更は入れ子にできる。すべて終えるまで、アプリ自身の変化。終えた数が多くても 0 より小さくならない")
    func ownChangeNesting() {
        var tracker = FrameChangeTracker(screenLayout: layoutA)
        #expect(!tracker.isOwnChange)
        tracker.beginOwnChange()
        tracker.beginOwnChange()
        #expect(tracker.isOwnChange)
        tracker.endOwnChange()
        #expect(tracker.isOwnChange)
        let r1 = tracker.isUserChange(isLiveResizing: false, layout: layoutA, uptime: 100)
        #expect(!r1)
        tracker.endOwnChange()
        #expect(!tracker.isOwnChange)
        let r2 = tracker.isUserChange(isLiveResizing: false, layout: layoutA, uptime: 100)
        #expect(r2)
        // 多く終えても、次の変更が数え損なわれない。
        tracker.endOwnChange()
        #expect(tracker.ownChangeDepth == 0)
        tracker.beginOwnChange()
        #expect(tracker.isOwnChange)
    }

    @Test("構成が違う通知は OS の変化で、構成を覚え直す。次の同じ構成の通知(通知を受けていなければ)は使う人の操作")
    func layoutChangeRemembered() {
        var tracker = FrameChangeTracker(screenLayout: layoutA)
        let r3 = tracker.isUserChange(isLiveResizing: false, layout: layoutB, uptime: 10)
        #expect(!r3)
        #expect(tracker.screenLayout == layoutB)
        let r4 = tracker.isUserChange(isLiveResizing: false, layout: layoutB, uptime: 10.1)
        #expect(r4)
    }

    @Test("構成の変化の通知を受けた後、3 秒の間は OS の変化。構成が同じでも、そのあいだに届いた枠の変化は使う人の操作ではない")
    func screenParametersWindow() {
        var tracker = FrameChangeTracker(screenLayout: layoutA)
        // 通知が先に届いた(構成を覚え直す)。その後、同じ構成で枠の変化が届く。
        tracker.screenParametersDidChange(layout: layoutB, uptime: 50)
        #expect(tracker.screenLayout == layoutB)
        let r5 = tracker.isUserChange(isLiveResizing: false, layout: layoutB, uptime: 51)
        #expect(!r5)
        let r6 = tracker.isUserChange(isLiveResizing: false, layout: layoutB, uptime: 52.9)
        #expect(!r6)
        let r7 = tracker.isUserChange(isLiveResizing: false, layout: layoutB, uptime: 53.5)
        #expect(r7)
    }

    @Test("枠の変化が先に届いて、構成の変化の通知が後に届いても、取りこぼさない")
    func frameBeforeScreenParameters() {
        var tracker = FrameChangeTracker(screenLayout: layoutA)
        // 枠の変化の時点で、構成はもう変わっている。
        let r8 = tracker.isUserChange(isLiveResizing: false, layout: layoutB, uptime: 20)
        #expect(!r8)
        // 通知が後から届く。構成は同じで、時刻が残る。
        tracker.screenParametersDidChange(layout: layoutB, uptime: 20.2)
        let r9 = tracker.isUserChange(isLiveResizing: false, layout: layoutB, uptime: 21)
        #expect(!r9)
        let r10 = tracker.isUserChange(isLiveResizing: false, layout: layoutB, uptime: 24)
        #expect(r10)
    }

    @Test("ライブリサイズの途中なら、構成が違っても使う人の操作。ただし構成は覚え直す")
    func liveResizeKeepsRemembering() {
        var tracker = FrameChangeTracker(screenLayout: layoutA)
        let r11 = tracker.isUserChange(isLiveResizing: true, layout: layoutB, uptime: 1)
        #expect(r11)
        #expect(tracker.screenLayout == layoutB)
    }
}
