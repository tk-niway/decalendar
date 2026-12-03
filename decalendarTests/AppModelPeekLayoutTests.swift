import CoreGraphics
import Foundation
import Testing
@testable import decalendar

/// 最前面表示の間の配置(仮の配置、仮の幅)と、壁紙に戻すときの 2 通りの扱い。
struct AppModelPeekLayoutTests {
    private let windowFrame = CGRect(x: 100, y: 100, width: 1200, height: 800)

    /// 書き込み先が独立した設定と、偽のウインドウ管理でモデルを作る。
    private struct Fixture {
        let model: AppModel
        let window: FakeWindowController
        let defaults: UserDefaults
        let suiteName: String

        /// 同じ保存先から作り直した設定(終了して起動し直したときに読む値)。
        var reloadedSettings: AppSettings { AppSettings(defaults: defaults) }

        func cleanUp() {
            defaults.removePersistentDomain(forName: suiteName)
        }
    }

    private func makeFixture() -> Fixture {
        let suiteName = "decalendar.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let window = FakeWindowController(frame: windowFrame)
        let model = AppModel(settings: AppSettings(defaults: defaults), windowController: window)
        return Fixture(model: model, window: window, defaults: defaults, suiteName: suiteName)
    }

    private func formDraft() -> EventDraft {
        EventDraft(
            title: "下書き", isAllDay: false,
            start: TestDate.today(10), end: TestDate.today(11),
            calendarID: "work", location: "", notes: ""
        )
    }

    private func resumeDraft(_ model: AppModel) {
        model.editor.resume(canEdit: true, writer: FakeCalendarWriter(), events: [], reconcileCalendar: { $0 })
    }

    // MARK: - 壁紙表示中

    @Test("壁紙表示中は、幅も枠も変わらず、「変えた」にもならない")
    func desktopIgnoresLayoutChanges() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.setSidebarWidth(400)
        f.model.setWindowFrame(CGRect(x: 0, y: 0, width: 900, height: 600))
        #expect(f.model.sidebarWidth == 260)
        #expect(f.window.frame == windowFrame)
        #expect(!f.model.isPeekLayoutChanged)
        #expect(f.model.peekLayout == nil)
    }

    @Test("壁紙表示中の windowFrameDidChange は無視する")
    func desktopIgnoresFrameNotification() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.windowFrameDidChange(CGRect(x: 0, y: 0, width: 900, height: 600), byUser: true)
        #expect(f.model.peekLayout == nil)
        #expect(!f.model.isPeekLayoutChanged)
        // 次に最前面に出したときの基準にも影響しない。
        f.model.beginPeek()
        #expect(!f.model.isPeekLayoutChanged)
        #expect(f.model.peekLayout?.frame == windowFrame)
    }

    // MARK: - 仮の幅

    @Test("最前面表示で幅を変えると、画面の幅は仮の幅になり、設定の値は元のまま")
    func peekWidthIsTemporary() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.beginPeek()
        #expect(!f.model.isPeekLayoutChanged)
        f.model.setSidebarWidth(320)
        #expect(f.model.sidebarWidth == 320)
        #expect(f.model.settings.sidebarWidth == 260)
        #expect(f.model.isPeekLayoutChanged)
    }

    @Test("幅の上限は、今の枠の幅で決まる")
    func widthLimitFollowsFrame() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.beginPeek()
        f.model.setSidebarWidth(1000)
        #expect(f.model.sidebarWidth == 480)
        f.model.setSidebarWidth(50)
        #expect(f.model.sidebarWidth == 200)

        f.model.setWindowFrame(CGRect(x: 100, y: 100, width: 700, height: 800))
        f.model.setSidebarWidth(400)
        // 700 − 外側の余白 32 − 間 16 − メイン 360 = 292。
        #expect(f.model.sidebarWidth == 292)
    }

    // MARK: - 「変えた」の判定

    @Test("最前面表示で setWindowFrame すると「変えた」")
    func setWindowFrameIsChange() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.beginPeek()
        #expect(!f.model.isPeekLayoutChanged)
        f.model.setWindowFrame(windowFrame.offsetBy(dx: 50, dy: 0))
        #expect(f.window.frame == windowFrame.offsetBy(dx: 50, dy: 0))
        #expect(f.model.isPeekLayoutChanged)
    }

    @Test("自前のドラッグは、枠の通知が setFrame の中で同期に届いても、後で届いても「変えた」になる")
    func dragCountsWhateverNotificationTiming() {
        // 通知が届かない(非同期で、まだ届いていない)場合と、OS の通知(byUser: false)が同期で届く場合。
        for synchronous in [false, true] {
            let f = makeFixture()
            defer { f.cleanUp() }
            if synchronous {
                f.window.onSetFrame = { [unowned model = f.model] frame in
                    model.windowFrameDidChange(frame, byUser: false)
                }
            }
            f.model.beginPeek()
            f.model.setWindowFrame(windowFrame.offsetBy(dx: 50, dy: 0))
            #expect(f.model.isPeekLayoutChanged, "synchronous: \(synchronous)")
        }
    }

    @Test("枠が変わらないドラッグ(辺のクリックだけ)は、通知が同期でも「変えた」にならない")
    func clickWithoutMoveIsNotChange() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.window.onSetFrame = { [unowned model = f.model] frame in
            model.windowFrameDidChange(frame, byUser: false)
        }
        f.model.beginPeek()
        f.model.setWindowFrame(windowFrame)
        #expect(!f.model.isPeekLayoutChanged)
    }

    @Test("OS が枠を変えても「変えていない」。使う人の操作なら「変えた」")
    func frameNotificationByUser() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.beginPeek()
        f.model.windowFrameDidChange(windowFrame.offsetBy(dx: 300, dy: 0), byUser: false)
        #expect(!f.model.isPeekLayoutChanged)
        f.model.windowFrameDidChange(windowFrame.offsetBy(dx: 400, dy: 0), byUser: true)
        #expect(f.model.isPeekLayoutChanged)
    }

    @Test("最前面表示中の「位置とサイズを初期状態に戻す」で、幅を変えていなければ「変えた」は消える")
    func resetPlacementRebases() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.window.resetFrame = CGRect(x: 0, y: 0, width: 1440, height: 875)
        f.model.beginPeek()
        f.model.setWindowFrame(windowFrame.offsetBy(dx: 50, dy: 0))
        #expect(f.model.isPeekLayoutChanged)
        f.model.resetPlacement()
        #expect(f.window.frame == CGRect(x: 0, y: 0, width: 1440, height: 875))
        #expect(!f.model.isPeekLayoutChanged)
    }

    @Test("「位置とサイズを初期状態に戻す」でも、幅を変えていれば「変えた」のまま")
    func resetPlacementKeepsWidthChange() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.window.resetFrame = CGRect(x: 0, y: 0, width: 1440, height: 875)
        f.model.beginPeek()
        f.model.setSidebarWidth(320)
        f.model.resetPlacement()
        #expect(f.model.isPeekLayoutChanged)
    }

    // MARK: - ふつうに戻す

    @Test("endInteraction() で戻すと、保存せずに戻し、幅も元のまま")
    func endInteractionDiscards() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.beginPeek()
        f.model.setSidebarWidth(320)
        f.model.endInteraction()
        #expect(f.window.endInteractionCalls == [false])
        #expect(!f.model.isPeeking)
        #expect(f.model.peekLayout == nil)
        #expect(f.model.sidebarWidth == 260)
        #expect(f.model.settings.sidebarWidth == 260)
        #expect(f.reloadedSettings.sidebarWidth == 260)
    }

    @Test("finishInteraction() で戻したときも、保存しない")
    func finishInteractionDiscards() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.beginPeek()
        f.model.setSidebarWidth(320)
        f.model.finishInteraction()
        #expect(f.window.endInteractionCalls == [false])
        #expect(f.reloadedSettings.sidebarWidth == 260)
    }

    @Test("togglePeek() で戻したときも、保存しない")
    func togglePeekDiscards() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.togglePeek()
        #expect(f.model.isPeeking)
        f.model.setSidebarWidth(320)
        f.model.togglePeek()
        #expect(!f.model.isPeeking)
        #expect(f.window.endInteractionCalls == [false])
        #expect(f.reloadedSettings.sidebarWidth == 260)
    }

    @Test("壁紙表示中の endInteraction は、何もしない")
    func endInteractionWhileDesktop() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.endInteraction()
        f.model.endInteraction(keepingLayout: true)
        #expect(f.window.endInteractionCalls.isEmpty)
    }

    @Test("「カレンダーで開く」で戻ったときも、保存せず、仮の幅を捨てる")
    func openInCalendarDiscards() async {
        let f = makeFixture()
        defer { f.cleanUp() }
        let event = makeEvent("予定", at(10), at(11), id: "a", itemID: "a")
        f.model.calendarOpener = StubOpener()
        f.model.beginPeek()
        f.model.setSidebarWidth(320)
        await f.model.openInCalendar(event)
        #expect(!f.model.isPeeking)
        #expect(f.window.endInteractionCalls == [false])
        #expect(f.model.sidebarWidth == 260)
        #expect(f.reloadedSettings.sidebarWidth == 260)
    }

    @Test("終了を想定して何もしないままなら、作り直した設定には元の値が残る")
    func quitWhilePeeking() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.beginPeek()
        f.model.setSidebarWidth(320)
        f.model.setWindowFrame(windowFrame.offsetBy(dx: 50, dy: 0))
        #expect(f.reloadedSettings.sidebarWidth == 260)
    }

    @Test("もう一度最前面に出すと、前回の仮の幅は残っていない")
    func peekAgainStartsFromSaved() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.beginPeek()
        f.model.setSidebarWidth(320)
        f.model.endInteraction()
        f.model.beginPeek()
        #expect(f.model.sidebarWidth == 260)
        #expect(!f.model.isPeekLayoutChanged)
    }

    // MARK: - この配置で戻す

    @Test("endInteraction(keepingLayout: true) で、位置の保存を頼み、変えた幅を保存する")
    func keepLayoutSavesWidth() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.beginPeek()
        f.model.setSidebarWidth(320)
        f.model.endInteraction(keepingLayout: true)
        #expect(f.window.endInteractionCalls == [true])
        #expect(!f.model.isPeeking)
        #expect(f.model.settings.sidebarWidth == 320)
        #expect(f.model.sidebarWidth == 320)
        #expect(f.reloadedSettings.sidebarWidth == 320)
    }

    @Test("位置を保存できなかったときは、keepingLayout が true でも幅は保存しない")
    func keepLayoutWithoutSavedPlacement() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.window.savesPlacement = false
        f.model.beginPeek()
        f.model.setSidebarWidth(320)
        f.model.endInteraction(keepingLayout: true)
        #expect(f.window.endInteractionCalls == [true])
        #expect(f.model.settings.sidebarWidth == 260)
        #expect(f.reloadedSettings.sidebarWidth == 260)
    }

    @Test("フォームを開いたまま「この配置で戻す」と、フォームは下書きになり、次に開き直せる")
    func keepLayoutSuspendsForm() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.beginPeek()
        f.model.editor.openNew(formDraft(), anchor: .plusButton)
        let form = f.model.editor.form
        #expect(f.model.editor.isFormOpen)

        f.model.endInteraction(keepingLayout: true)
        #expect(!f.model.editor.isFormOpen)

        resumeDraft(f.model)
        #expect(f.model.editor.isFormOpen)
        #expect(f.model.editor.form == form)
    }

    // MARK: - ドラッグの終わり

    @Test("layoutDragDidEnd は、フォームを開いているときだけ、キーを戻す")
    func dragEndRestoresFormKey() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.beginPeek()
        f.model.layoutDragDidEnd()
        #expect(f.window.restoreFormKeyCount == 0)

        f.model.editor.openNew(formDraft(), anchor: .plusButton)
        f.model.layoutDragDidEnd()
        #expect(f.window.restoreFormKeyCount == 1)
    }
}

/// 標準のカレンダーアプリを開く操作の偽物。いつも成功する。
private final class StubOpener: CalendarAppOpening {
    func openEvent(_ url: URL) async throws {}
    func openAppOnly() async throws {}
}
