import CoreGraphics
import Testing
@testable import decalendar

/// 使い方の案内の進み方(画面なし)。
struct UsageGuideFlowTests {
    private let a = CGRect(x: 100, y: 100, width: 800, height: 600)

    private func started(peeking: Bool = false, frame: CGRect? = nil, pinVisible: Bool = false) -> UsageGuideFlow {
        var flow = UsageGuideFlow()
        flow.handle(.start(isPeeking: peeking, frame: frame ?? a, pinVisible: pinVisible))
        return flow
    }

    private func resized(_ frame: CGRect, by dw: CGFloat) -> CGRect {
        CGRect(x: frame.minX, y: frame.minY, width: frame.width + dw, height: frame.height)
    }

    private func moved(_ frame: CGRect, by dx: CGFloat) -> CGRect {
        CGRect(x: frame.minX + dx, y: frame.minY, width: frame.width, height: frame.height)
    }

    /// 手順 2 を済ませて、手順 3 にする。返す枠は大きさを変えた後の枠。
    private func atMove() -> (UsageGuideFlow, CGRect) {
        var flow = started(peeking: true)
        let b = resized(a, by: 100)
        flow.handle(.frameChanged(b, byUser: true, pinVisible: true))
        return (flow, b)
    }

    private func atPin() -> (UsageGuideFlow, CGRect) {
        var (flow, b) = atMove()
        let c = moved(b, by: 50)
        flow.handle(.frameChanged(c, byUser: true, pinVisible: true))
        return (flow, c)
    }

    // MARK: - 始まり

    @Test("壁紙表示で始めると手順 1、添える文なし。最前面表示で始めると手順 2")
    func start() {
        let wallpaper = started(peeking: false)
        #expect(wallpaper.step == .bringToFront)
        #expect(!wallpaper.showsRevertNote)
        #expect(wallpaper.isRunning)
        #expect(started(peeking: true).step == .resize)
    }

    @Test("手順 1 で最前面表示になると手順 2")
    func beginPeek() {
        var flow = started()
        flow.handle(.didBeginPeek(frame: a))
        #expect(flow.step == .resize)
    }

    // MARK: - 手順 2

    @Test("手順 2: 使う人が大きさを変えると手順 3")
    func resizeAdvances() {
        var flow = started(peeking: true)
        flow.handle(.frameChanged(resized(a, by: 100), byUser: true, pinVisible: true))
        #expect(flow.step == .move)
    }

    @Test("手順 2: 位置だけを変えても進まない")
    func moveDoesNotAdvanceResize() {
        var flow = started(peeking: true)
        flow.handle(.frameChanged(moved(a, by: 300), byUser: true, pinVisible: true))
        #expect(flow.step == .resize)
    }

    @Test("手順 2: 0.4pt の違いでは進まない。0.3pt を 2 回(合計 0.6pt)で進む")
    func resizeTolerance() {
        var flow = started(peeking: true)
        flow.handle(.frameChanged(resized(a, by: 0.4), byUser: true, pinVisible: false))
        #expect(flow.step == .resize)

        var twice = started(peeking: true)
        let first = resized(a, by: 0.3)
        twice.handle(.frameChanged(first, byUser: true, pinVisible: false))
        #expect(twice.step == .resize)
        twice.handle(.frameChanged(resized(first, by: 0.3), byUser: true, pinVisible: false))
        #expect(twice.step == .move)
    }

    @Test("手順 2: OS が大きさを変えても進まない。その後、使う人が 0.5pt 以上変えると進む")
    func systemResizeDoesNotAdvance() {
        var flow = started(peeking: true)
        let b = resized(a, by: 200)
        flow.handle(.frameChanged(b, byUser: false, pinVisible: false))
        #expect(flow.step == .resize)
        flow.handle(.frameChanged(resized(b, by: 0.4), byUser: true, pinVisible: false))
        #expect(flow.step == .resize)
        flow.handle(.frameChanged(resized(b, by: 0.5), byUser: true, pinVisible: false))
        #expect(flow.step == .move)
    }

    /// setWindowFrame の順(OS の before → 使う人の after)で、枠の通知が届く 3 通り。
    private enum Delivery: CaseIterable {
        case synchronous, later, none
    }

    private func drag(_ flow: inout UsageGuideFlow, from before: CGRect, to after: CGRect, delivery: Delivery, pinVisible: Bool) {
        if delivery == .synchronous {
            flow.handle(.frameChanged(after, byUser: false, pinVisible: pinVisible))
        }
        flow.handle(.frameChanged(before, byUser: false, pinVisible: pinVisible))
        flow.handle(.frameChanged(after, byUser: true, pinVisible: pinVisible))
        if delivery == .later {
            flow.handle(.frameChanged(after, byUser: false, pinVisible: pinVisible))
        }
    }

    @Test("手順 2・3: 枠の通知が同期で先に届いても、後で届いても、届かなくても、進み方が同じ")
    func deliveryOrderDoesNotMatter() {
        for delivery in Delivery.allCases {
            // 手順 2: 動かすだけでは進まず、大きさを変えると進む。
            var flow = started(peeking: true)
            drag(&flow, from: a, to: moved(a, by: 40), delivery: delivery, pinVisible: true)
            #expect(flow.step == .resize, "\(delivery)")
            drag(&flow, from: moved(a, by: 40), to: resized(moved(a, by: 40), by: 60), delivery: delivery, pinVisible: true)
            #expect(flow.step == .move, "\(delivery)")

            // 手順 3: 大きさを変えても進まず、動かすと進む。
            let c = resized(moved(a, by: 40), by: 60)
            drag(&flow, from: c, to: resized(c, by: 30), delivery: delivery, pinVisible: true)
            #expect(flow.step == .move, "\(delivery)")
            let d = resized(c, by: 30)
            drag(&flow, from: d, to: moved(d, by: 80), delivery: delivery, pinVisible: true)
            #expect(flow.step == .pin, "\(delivery)")
        }
    }

    @Test("前の枠の置き直し: 壁紙に戻って枠が元に戻っても、最前面に出して動かすだけでは進まない")
    func lastFrameResetOnBeginPeek() {
        var flow = started(peeking: true)
        let b = resized(a, by: 200)
        flow.handle(.frameChanged(b, byUser: true, pinVisible: true))
        #expect(flow.step == .move)
        // 壁紙に戻る。枠は A に戻るが、案内には届かない。
        flow.handle(.didEndPeek(byPin: false, keptLayout: false))
        #expect(flow.step == .bringToFront)
        flow.handle(.didBeginPeek(frame: a))
        #expect(flow.step == .resize)
        let moved = self.moved(a, by: 30)
        flow.handle(.frameChanged(a, byUser: false, pinVisible: false))
        flow.handle(.frameChanged(moved, byUser: true, pinVisible: true))
        #expect(flow.step == .resize)
    }

    @Test("最前面表示中の start での置き直し: スキップして壁紙に戻り、最前面に出し直して始めても、動かすだけでは進まない")
    func lastFrameResetOnStart() {
        var flow = started(peeking: true)
        flow.handle(.frameChanged(resized(a, by: 200), byUser: true, pinVisible: true))
        #expect(flow.step == .move)
        flow.handle(.skip)
        // 壁紙に戻って(枠は A)、最前面に出す。案内していないので、どちらも届かない。
        flow.handle(.didEndPeek(byPin: false, keptLayout: false))
        flow.handle(.didBeginPeek(frame: a))
        #expect(flow.step == nil)
        flow.handle(.start(isPeeking: true, frame: a, pinVisible: false))
        #expect(flow.step == .resize)
        flow.handle(.frameChanged(a, byUser: false, pinVisible: false))
        flow.handle(.frameChanged(moved(a, by: 30), byUser: true, pinVisible: true))
        #expect(flow.step == .resize)
    }

    // MARK: - 手順 3

    @Test("手順 3: 使う人が大きさを変えても進まない(左の辺のドラッグで位置も変わる場合を含む)。その後に動かすと手順 4")
    func moveStep() {
        var (flow, b) = atMove()
        // 右の辺。
        let c = resized(b, by: 40)
        flow.handle(.frameChanged(c, byUser: true, pinVisible: true))
        #expect(flow.step == .move)
        // 左の辺: 位置も大きさも変わる。
        let d = CGRect(x: c.minX - 60, y: c.minY, width: c.width + 60, height: c.height)
        flow.handle(.frameChanged(d, byUser: true, pinVisible: true))
        #expect(flow.step == .move)
        // OS が動かしても進まない。
        let e = moved(d, by: 500)
        flow.handle(.frameChanged(e, byUser: false, pinVisible: true))
        #expect(flow.step == .move)
        flow.handle(.frameChanged(moved(e, by: 50), byUser: true, pinVisible: true))
        #expect(flow.step == .pin)
    }

    @Test("手順 3: 大きさが 0.3pt だけ違う変化は、サイズ変更として扱い、進まない")
    func smallSizeChangeIsResize() {
        var (flow, b) = atMove()
        let c = CGRect(x: b.minX + 5, y: b.minY, width: b.width + 0.3, height: b.height)
        flow.handle(.frameChanged(c, byUser: true, pinVisible: true))
        #expect(flow.step == .move)
    }

    @Test("手順 3: 動かしたが、ピンが出ていないときは進まない。次にピンが出る移動で進む")
    func moveWithoutPin() {
        var (flow, b) = atMove()
        let c = moved(b, by: 40)
        flow.handle(.frameChanged(c, byUser: true, pinVisible: false))
        #expect(flow.step == .move)
        flow.handle(.frameChanged(moved(c, by: 40), byUser: true, pinVisible: true))
        #expect(flow.step == .pin)
    }

    @Test("手順 3: 0.3pt ずつ 2 回の移動(合計 0.6pt)で進む")
    func moveAccumulates() {
        var (flow, b) = atMove()
        let c = moved(b, by: 0.3)
        flow.handle(.frameChanged(c, byUser: true, pinVisible: true))
        #expect(flow.step == .move)
        flow.handle(.frameChanged(moved(c, by: 0.3), byUser: true, pinVisible: true))
        #expect(flow.step == .pin)
    }

    // MARK: - 手順 4

    @Test("手順 4: ピンが消えると手順 3 に戻る。その後、動かすと手順 4")
    func pinVanishes() {
        var (flow, _) = atPin()
        flow.handle(.frameChanged(a, byUser: true, pinVisible: false))
        #expect(flow.step == .move)
        flow.handle(.frameChanged(moved(a, by: 60), byUser: true, pinVisible: true))
        #expect(flow.step == .pin)

        var (other, d) = atPin()
        other.handle(.pinVisibilityChanged(false))
        #expect(other.step == .move)
        other.handle(.frameChanged(moved(d, by: 90), byUser: true, pinVisible: true))
        #expect(other.step == .pin)
    }

    @Test("手順 4: OS の変化でピンが消えても手順 3 に戻る")
    func pinVanishesBySystem() {
        var (flow, c) = atPin()
        flow.handle(.frameChanged(moved(c, by: 10), byUser: false, pinVisible: false))
        #expect(flow.step == .move)
    }

    @Test("手順 4: ピンで保存して戻ると手順 5。手順 5 で最前面に出して戻しても手順 5")
    func pinToDone() {
        var (flow, _) = atPin()
        flow.handle(.didEndPeek(byPin: true, keptLayout: true))
        #expect(flow.step == .done)
        flow.handle(.didBeginPeek(frame: a))
        flow.handle(.didEndPeek(byPin: false, keptLayout: false))
        #expect(flow.step == .done)
        flow.handle(.frameChanged(moved(a, by: 99), byUser: true, pinVisible: true))
        #expect(flow.step == .done)
    }

    // MARK: - 戻る

    @Test("手順 2・3・4: ピン以外で戻ると手順 1、添える文あり。最前面に出し直すと手順 2、添える文なし")
    func revertToStepOne() {
        let flows: [UsageGuideFlow] = [started(peeking: true), atMove().0, atPin().0]
        for var flow in flows {
            flow.handle(.didEndPeek(byPin: false, keptLayout: false))
            #expect(flow.step == .bringToFront)
            #expect(flow.showsRevertNote)
            flow.handle(.didBeginPeek(frame: a))
            #expect(flow.step == .resize)
            #expect(!flow.showsRevertNote)
        }
    }

    @Test("手順 2・3・4: ピンで戻ったが保存できなかったときは、手順 1、添える文なし")
    func pinWithoutSaving() {
        let flows: [UsageGuideFlow] = [started(peeking: true), atMove().0, atPin().0]
        for var flow in flows {
            flow.handle(.didEndPeek(byPin: true, keptLayout: false))
            #expect(flow.step == .bringToFront)
            #expect(!flow.showsRevertNote)
        }
    }

    @Test("手順 2・3: ピンで保存して戻ると手順 5")
    func pinFromEarlySteps() {
        for var flow in [started(peeking: true), atMove().0] {
            flow.handle(.didEndPeek(byPin: true, keptLayout: true))
            #expect(flow.step == .done)
        }
    }

    // MARK: - 終わり

    @Test("手順 1〜4 の skip、手順 5 の close で終わり、finished を返す。手順 1〜4 の close は何もしない")
    func finishing() {
        let flows: [UsageGuideFlow] = [started(), started(peeking: true), atMove().0, atPin().0]
        for var flow in flows {
            #expect(flow.handle(.close) == .none)
            #expect(flow.isRunning)
            #expect(flow.handle(.skip) == .finished)
            #expect(flow.step == nil)
        }
        var done = atPin().0
        done.handle(.didEndPeek(byPin: true, keptLayout: true))
        #expect(done.handle(.close) == .finished)
        #expect(done.step == nil)

        var doneSkipped = atPin().0
        doneSkipped.handle(.didEndPeek(byPin: true, keptLayout: true))
        #expect(doneSkipped.handle(.skip) == .finished)
    }

    @Test("案内の途中の start は最初からやり直す(添える文も消す)。終わった後の start でも始まる")
    func restart() {
        var flow = atMove().0
        flow.handle(.didEndPeek(byPin: false, keptLayout: false))
        #expect(flow.showsRevertNote)
        flow.handle(.start(isPeeking: false, frame: a, pinVisible: false))
        #expect(flow.step == .bringToFront)
        #expect(!flow.showsRevertNote)

        flow.handle(.skip)
        flow.handle(.start(isPeeking: true, frame: a, pinVisible: false))
        #expect(flow.step == .resize)
    }

    @Test("終わった後は、ほかの入力で何も変わらない")
    func inertAfterFinish() {
        var flow = started()
        flow.handle(.skip)
        let before = flow
        flow.handle(.didBeginPeek(frame: a))
        flow.handle(.frameChanged(resized(a, by: 100), byUser: true, pinVisible: true))
        flow.handle(.pinVisibilityChanged(true))
        flow.handle(.didEndPeek(byPin: true, keptLayout: true))
        #expect(flow.handle(.close) == .none)
        #expect(flow.handle(.skip) == .none)
        #expect(flow == before)
        #expect(flow.step == nil)
    }
}
