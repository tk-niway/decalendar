import CoreGraphics
import Foundation
import Observation
import Testing
@testable import decalendar

/// `AppModel` を通した、使い方の案内の進み方。
struct AppModelUsageGuideTests {
    private let a = CGRect(x: 100, y: 100, width: 1200, height: 800)

    private struct Fixture {
        let model: AppModel
        let window: FakeWindowController
        let defaults: UserDefaults
        let suiteName: String

        /// 同じ保存先から作り直した設定(終了して起動し直したときに読む値)。
        var reloadedSettings: AppSettings { AppSettings(defaults: defaults) }

        func cleanUp() { defaults.removePersistentDomain(forName: suiteName) }
    }

    /// pending が nil なら、何も保存していない状態(初めての起動)。そのときは、`start()` と同じく判定を保存する。
    private func makeFixture(pending: Bool? = nil) -> Fixture {
        let suiteName = "decalendar.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        if let pending { defaults.set(pending, forKey: "usageGuidePending") }
        let settings = AppSettings(defaults: defaults)
        settings.saveUsageGuidePendingIfNeeded()
        let window = FakeWindowController(frame: a)
        let model = AppModel(settings: settings, windowController: window, hotKeyRegistrar: FakeHotKeyRegistrar())
        return Fixture(model: model, window: window, defaults: defaults, suiteName: suiteName)
    }

    private func resized(_ frame: CGRect, by dw: CGFloat) -> CGRect {
        CGRect(x: frame.minX, y: frame.minY, width: frame.width + dw, height: frame.height)
    }

    private func moved(_ frame: CGRect, by dx: CGFloat) -> CGRect {
        CGRect(x: frame.minX + dx, y: frame.minY, width: frame.width, height: frame.height)
    }

    /// 最前面表示で手順 2 から始める。
    private func startPeeking(_ f: Fixture) {
        f.model.beginPeek()
        f.model.startUsageGuide()
    }

    // MARK: - 始まり

    @Test("startUsageGuide: 壁紙表示なら手順 1、最前面表示中なら手順 2。吹き出しを合わせる")
    func start() {
        let f = makeFixture()
        defer { f.cleanUp() }
        #expect(f.model.usageGuide.step == nil)
        let before = f.window.syncUsageGuideCount
        f.model.startUsageGuide()
        #expect(f.model.usageGuide.step == .bringToFront)
        #expect(f.window.syncUsageGuideCount > before)

        let g = makeFixture()
        defer { g.cleanUp() }
        g.model.beginPeek()
        g.model.startUsageGuide()
        #expect(g.model.usageGuide.step == .resize)
    }

    @Test("手順 1 で最前面に出すと手順 2")
    func beginPeekAdvances() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.startUsageGuide()
        f.model.beginPeek()
        #expect(f.model.usageGuide.step == .resize)
    }

    // MARK: - 案内をしていないとき

    private final class Flag: @unchecked Sendable {
        var value = false
    }

    @Test("案内をしていないときは、枠や幅の変化で案内に入力を渡さず(変更の通知を出さず)、吹き出しも合わせない")
    func idleDoesNothing() {
        let f = makeFixture(pending: false)
        defer { f.cleanUp() }
        f.model.beginPeek()
        let flag = Flag()
        withObservationTracking { _ = f.model.usageGuide } onChange: { flag.value = true }
        let before = f.window.syncUsageGuideCount
        f.model.setWindowFrame(moved(a, by: 40))
        f.model.windowFrameDidChange(moved(a, by: 80), byUser: true)
        f.model.windowFrameDidChange(moved(a, by: 90), byUser: false)
        f.model.setSidebarWidth(300)
        #expect(!flag.value)
        #expect(f.window.syncUsageGuideCount == before)
        #expect(f.model.usageGuide.step == nil)
    }

    @Test("案内を始めると吹き出しを合わせ、スキップして終えるときも合わせる")
    func syncOnStartAndFinish() {
        let f = makeFixture(pending: false)
        defer { f.cleanUp() }
        f.model.beginPeek()
        let idle = f.window.syncUsageGuideCount
        f.model.startUsageGuide()
        #expect(f.window.syncUsageGuideCount == idle + 1)
        f.model.skipUsageGuide()
        #expect(f.model.usageGuide.step == nil)
        #expect(f.window.syncUsageGuideCount == idle + 2)
        // 終えた後は、また何もしない。
        f.model.skipUsageGuide()
        #expect(f.window.syncUsageGuideCount == idle + 2)
    }

    // MARK: - 一通り

    @Test("一通り: 大きさ → 動かす → ピンで保存 → 手順 5 → 閉じる。次の起動では出ない")
    func fullFlow() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.startUsageGuide()
        f.model.beginPeek()
        #expect(f.model.usageGuide.step == .resize)

        let b = resized(a, by: -100)
        f.model.setWindowFrame(b)
        #expect(f.model.usageGuide.step == .move)
        f.model.setWindowFrame(moved(b, by: 60))
        #expect(f.model.usageGuide.step == .pin)

        f.model.finishInteractionKeepingLayout()
        #expect(f.model.usageGuide.step == .done)
        #expect(f.window.endInteractionCalls == [true])
        #expect(f.reloadedSettings.usageGuidePending)

        f.model.closeUsageGuide()
        #expect(f.model.usageGuide.step == nil)
        #expect(!f.reloadedSettings.usageGuidePending)
    }

    @Test("枠の通知が setFrame の中で同期に届く偽物でも、同じく進む")
    func synchronousNotification() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.window.onSetFrame = { [weak model = f.model] frame in
            model?.windowFrameDidChange(frame, byUser: false)
        }
        f.model.startUsageGuide()
        f.model.beginPeek()
        // 動かすだけでは進まない。
        f.model.setWindowFrame(moved(a, by: 40))
        #expect(f.model.usageGuide.step == .resize)
        let b = resized(moved(a, by: 40), by: -100)
        f.model.setWindowFrame(b)
        #expect(f.model.usageGuide.step == .move)
        f.model.setWindowFrame(resized(b, by: 30))
        #expect(f.model.usageGuide.step == .move)
        f.model.setWindowFrame(moved(resized(b, by: 30), by: 50))
        #expect(f.model.usageGuide.step == .pin)
    }

    @Test("windowFrameDidChange(byUser: false) だけでは進まない。byUser: true(OS の端のサイズ変更)では進む")
    func osFrameNotifications() {
        let f = makeFixture()
        defer { f.cleanUp() }
        startPeeking(f)
        f.model.windowFrameDidChange(resized(a, by: -200), byUser: false)
        #expect(f.model.usageGuide.step == .resize)
        f.model.windowFrameDidChange(resized(a, by: -300), byUser: true)
        #expect(f.model.usageGuide.step == .move)
    }

    // MARK: - 前の枠の置き直し

    @Test("手順 2 で大きくして壁紙に戻り(枠は元の A)、最前面に出して動かすだけでは、手順 3 へ進まない")
    func resetOnBeginPeek() {
        let f = makeFixture()
        defer { f.cleanUp() }
        startPeeking(f)
        f.model.setWindowFrame(resized(a, by: 200))
        #expect(f.model.usageGuide.step == .move)
        f.model.finishInteraction()
        f.window.frame = a
        #expect(f.model.usageGuide.step == .bringToFront)

        f.model.beginPeek()
        #expect(f.model.usageGuide.step == .resize)
        f.model.setWindowFrame(moved(a, by: 30))
        #expect(f.model.usageGuide.step == .resize)
    }

    @Test("スキップして壁紙に戻り、最前面に出し、メニューから始めても、動かすだけでは進まない")
    func resetOnStartWhilePeeking() {
        let f = makeFixture()
        defer { f.cleanUp() }
        startPeeking(f)
        f.model.setWindowFrame(resized(a, by: 200))
        #expect(f.model.usageGuide.step == .move)
        f.model.skipUsageGuide()
        f.model.finishInteraction()
        f.window.frame = a
        f.model.beginPeek()
        f.model.startUsageGuide()
        #expect(f.model.usageGuide.step == .resize)
        f.model.setWindowFrame(moved(a, by: 30))
        #expect(f.model.usageGuide.step == .resize)
    }

    // MARK: - 戻る

    @Test("手順 3 で壁紙に戻ると手順 1、添える文あり。最前面に出し直すと手順 2、添える文なし")
    func revert() {
        let f = makeFixture()
        defer { f.cleanUp() }
        startPeeking(f)
        f.model.setWindowFrame(resized(a, by: 200))
        #expect(f.model.usageGuide.step == .move)
        f.model.finishInteraction()
        #expect(f.model.usageGuide.step == .bringToFront)
        #expect(f.model.usageGuide.showsRevertNote)
        f.model.togglePeek()
        #expect(f.model.usageGuide.step == .resize)
        #expect(!f.model.usageGuide.showsRevertNote)
    }

    @Test("手順 4 で、位置を保存できないピンを押すと、手順 1、添える文なし")
    func pinWithoutSaving() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.window.savesPlacement = false
        startPeeking(f)
        let b = resized(a, by: -100)
        f.model.setWindowFrame(b)
        f.model.setWindowFrame(moved(b, by: 60))
        #expect(f.model.usageGuide.step == .pin)
        f.model.finishInteractionKeepingLayout()
        #expect(f.model.usageGuide.step == .bringToFront)
        #expect(!f.model.usageGuide.showsRevertNote)
    }

    @Test("手順 4 で、最前面に出したときの枠と幅に戻すと手順 3")
    func pinVanishes() {
        let f = makeFixture()
        defer { f.cleanUp() }
        startPeeking(f)
        let b = resized(a, by: -100)
        f.model.setWindowFrame(b)
        f.model.setWindowFrame(moved(b, by: 60))
        #expect(f.model.usageGuide.step == .pin)
        f.model.setWindowFrame(a)
        #expect(!f.model.isPeekLayoutChanged)
        #expect(f.model.usageGuide.step == .move)
    }

    @Test("仕切りの幅だけを変えてピンが出ても、手順 2 のまま。幅を戻してピンが消えても、手順 4 から 3 に戻る")
    func sidebarWidthAffectsPin() {
        let f = makeFixture()
        defer { f.cleanUp() }
        startPeeking(f)
        f.model.setSidebarWidth(400)
        #expect(f.model.isPeekLayoutChanged)
        #expect(f.model.usageGuide.step == .resize)

        let b = resized(a, by: -100)
        f.model.setWindowFrame(b)
        f.model.setWindowFrame(moved(b, by: 60))
        #expect(f.model.usageGuide.step == .pin)
        // 幅を戻し、さらに枠も戻して、ピンを消す。
        f.model.setSidebarWidth(260)
        #expect(f.model.usageGuide.step == .pin)
        f.model.setWindowFrame(a)
        #expect(f.model.usageGuide.step == .move)
    }

    // MARK: - スキップ

    @Test("手順 3 でスキップすると終わり。最前面表示のまま、枠も配置もそのままで、自動で出す印が消える")
    func skip() {
        let f = makeFixture()
        defer { f.cleanUp() }
        startPeeking(f)
        let b = resized(a, by: -100)
        f.model.setWindowFrame(b)
        #expect(f.model.usageGuide.step == .move)
        f.model.skipUsageGuide()
        #expect(f.model.usageGuide.step == nil)
        #expect(f.model.isPeeking)
        #expect(f.window.endInteractionCalls.isEmpty)
        #expect(f.window.frame == b)
        #expect(f.model.isPeekLayoutChanged)
        #expect(!f.reloadedSettings.usageGuidePending)
    }

    // MARK: - 自動の開始

    @Test("startUsageGuideIfPending: pending で案内していなければ始める(壁紙表示なら手順 1、最前面表示中なら手順 2)")
    func startIfPending() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.startUsageGuideIfPending()
        #expect(f.model.usageGuide.step == .bringToFront)

        let g = makeFixture()
        defer { g.cleanUp() }
        g.model.beginPeek()
        g.model.startUsageGuideIfPending()
        #expect(g.model.usageGuide.step == .resize)
    }

    @Test("startUsageGuideIfPending: pending が false なら始めない")
    func doesNotStartWhenNotPending() {
        let f = makeFixture(pending: false)
        defer { f.cleanUp() }
        f.model.startUsageGuideIfPending()
        #expect(f.model.usageGuide.step == nil)
        #expect(f.window.syncUsageGuideCount == 0)
    }

    @Test("startUsageGuideIfPending: メニューから始めた案内の途中なら、何もしない")
    func doesNotRestartRunningGuide() {
        let f = makeFixture()
        defer { f.cleanUp() }
        startPeeking(f)
        f.model.setWindowFrame(resized(a, by: -100))
        #expect(f.model.usageGuide.step == .move)
        f.model.startUsageGuideIfPending()
        #expect(f.model.usageGuide.step == .move)
    }

    @Test("startUsageGuideIfPending: メニューから始めて終えた後は、始めない")
    func doesNotStartAfterFinishing() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.startUsageGuide()
        f.model.skipUsageGuide()
        f.model.startUsageGuideIfPending()
        #expect(f.model.usageGuide.step == nil)
    }

    // MARK: - 終了をまたぐ

    @Test("途中で終わらずに設定を作り直すと、pending は true のまま。メニューから始めた案内(false)では false のまま")
    func pendingAcrossRestart() {
        let f = makeFixture()
        defer { f.cleanUp() }
        startPeeking(f)
        f.model.setWindowFrame(resized(a, by: -100))
        #expect(f.model.usageGuide.step == .move)
        #expect(f.reloadedSettings.usageGuidePending)

        let g = makeFixture(pending: false)
        defer { g.cleanUp() }
        g.model.startUsageGuide()
        #expect(g.model.usageGuide.step == .bringToFront)
        #expect(!g.reloadedSettings.usageGuidePending)
    }

    @Test("メニューから案内を始めても、pending は変えない。最初からやり直す")
    func menuStartKeepsPending() {
        let f = makeFixture()
        defer { f.cleanUp() }
        startPeeking(f)
        f.model.setWindowFrame(resized(a, by: -100))
        #expect(f.model.usageGuide.step == .move)
        f.model.startUsageGuide()
        #expect(f.model.usageGuide.step == .resize)
        #expect(f.model.settings.usageGuidePending)
    }
}
