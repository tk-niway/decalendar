import Foundation
import Testing
@testable import decalendar

/// `registeredHotKey`(案内の文に出す、今登録できているホットキー)が、登録の成功・失敗・消去で変わること。
struct AppModelHotKeyTests {
    private let saved = HotKeyShortcut.defaultShortcut
    private let other = HotKeyShortcut(keyCode: 8, modifierFlags: 0x80000, keyLabel: "C")

    private struct Fixture {
        let model: AppModel
        let registrar: FakeHotKeyRegistrar
        let defaults: UserDefaults
        let suiteName: String

        func cleanUp() { defaults.removePersistentDomain(forName: suiteName) }
    }

    private func makeFixture(unavailable: [HotKeyShortcut] = [], clearedHotKey: Bool = false) -> Fixture {
        let suiteName = "decalendar.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let settings = AppSettings(defaults: defaults)
        if clearedHotKey { settings.hotKey = nil }
        let registrar = FakeHotKeyRegistrar()
        registrar.unavailable = unavailable
        let model = AppModel(
            settings: settings,
            windowController: FakeWindowController(frame: CGRect(x: 0, y: 0, width: 800, height: 600)),
            hotKeyRegistrar: registrar
        )
        return Fixture(model: model, registrar: registrar, defaults: defaults, suiteName: suiteName)
    }

    // MARK: - 起動のときの登録

    @Test("registerSavedHotKey: 登録できれば、そのキー")
    func savedHotKeyRegisters() {
        let f = makeFixture()
        defer { f.cleanUp() }
        #expect(f.model.registeredHotKey == nil)
        f.model.registerSavedHotKey()
        #expect(f.model.registeredHotKey == saved)
        #expect(f.registrar.registered == saved)
        #expect(f.registrar.onPress != nil)
    }

    @Test("registerSavedHotKey: 使われているキーなら nil。エラーも出る")
    func savedHotKeyUnavailable() {
        let f = makeFixture(unavailable: [saved])
        defer { f.cleanUp() }
        f.model.registerSavedHotKey()
        #expect(f.model.registeredHotKey == nil)
        #expect(f.model.hotKeyError != nil)
    }

    @Test("registerSavedHotKey: 保存したキーが消去済みなら nil")
    func clearedHotKey() {
        let f = makeFixture(clearedHotKey: true)
        defer { f.cleanUp() }
        f.model.registerSavedHotKey()
        #expect(f.model.registeredHotKey == nil)
        #expect(f.registrar.registered == nil)
    }

    // MARK: - 設定画面での変更

    @Test("setHotKey: 成功すれば新しいキー")
    func setHotKeySucceeds() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.registerSavedHotKey()
        #expect(f.model.setHotKey(other))
        #expect(f.model.registeredHotKey == other)
        #expect(f.model.settings.hotKey == other)
    }

    @Test("setHotKey: 失敗すれば、登録し直した元のキーのまま")
    func setHotKeyFailsKeepsPrevious() {
        let f = makeFixture(unavailable: [HotKeyShortcut(keyCode: 8, modifierFlags: 0x80000, keyLabel: "C")])
        defer { f.cleanUp() }
        f.model.registerSavedHotKey()
        #expect(!f.model.setHotKey(other))
        #expect(f.model.registeredHotKey == saved)
        #expect(f.registrar.registered == saved)
        #expect(f.model.settings.hotKey == saved)
    }

    @Test("setHotKey: 失敗し、元のキーも登録できなければ nil")
    func setHotKeyFailsAndPreviousUnavailable() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.registerSavedHotKey()
        // 元のキーが、あとから使われるようになった。
        f.registrar.unavailable = [saved, other]
        #expect(!f.model.setHotKey(other))
        #expect(f.model.registeredHotKey == nil)
    }

    @Test("setHotKey(nil): 消去すると nil")
    func clearHotKey() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.registerSavedHotKey()
        #expect(f.model.setHotKey(nil))
        #expect(f.model.registeredHotKey == nil)
        #expect(f.model.settings.hotKey == nil)
    }

    @Test("setHotKeyRecording(true) では変わらず、false で登録し直した結果になる")
    func recordingKeepsRegisteredKey() {
        let f = makeFixture()
        defer { f.cleanUp() }
        f.model.registerSavedHotKey()
        f.model.setHotKeyRecording(true)
        #expect(f.registrar.registered == nil)
        #expect(f.model.registeredHotKey == saved)
        f.model.setHotKeyRecording(false)
        #expect(f.registrar.registered == saved)
        #expect(f.model.registeredHotKey == saved)

        // 入力の間に、元のキーが使えなくなった。
        f.model.setHotKeyRecording(true)
        f.registrar.unavailable = [saved]
        #expect(f.model.registeredHotKey == saved)
        f.model.setHotKeyRecording(false)
        #expect(f.model.registeredHotKey == nil)
    }
}
