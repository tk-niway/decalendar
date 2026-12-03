import CoreGraphics
import Foundation
import Testing
@testable import decalendar

/// 壁紙表示のボタンの設定を、ウインドウ管理に伝えること。
struct AppModelDesktopButtonsTests {
    private let windowFrame = CGRect(x: 100, y: 100, width: 1200, height: 800)

    private struct Fixture {
        let model: AppModel
        let window: FakeWindowController
        let defaults: UserDefaults
        let suiteName: String

        func cleanUp() {
            defaults.removePersistentDomain(forName: suiteName)
        }
    }

    /// 書き込み先が独立した設定と、偽のウインドウ管理でモデルを作る。
    private func makeFixture() -> Fixture {
        let suiteName = "decalendar.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let window = FakeWindowController(frame: windowFrame)
        let model = AppModel(settings: AppSettings(defaults: defaults), windowController: window)
        return Fixture(model: model, window: window, defaults: defaults, suiteName: suiteName)
    }

    @Test("syncDesktopButtons は、設定の値をウインドウ管理に渡す")
    func syncDesktopButtonsPassesSetting() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.syncDesktopButtons()
        #expect(f.window.showsDesktopButtons == [true])
        f.model.settings.showDesktopButtons = false
        f.model.syncDesktopButtons()
        #expect(f.window.showsDesktopButtons.last == false)
    }

    @Test("最前面表示の開始と終了では、ボタンの設定を渡さない")
    func peekDoesNotCallDesktopButtons() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.beginPeek()
        f.model.endInteraction()
        #expect(f.window.showsDesktopButtons.isEmpty)
    }
}
