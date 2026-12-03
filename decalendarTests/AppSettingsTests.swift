import Foundation
import Testing
@testable import decalendar

struct AppSettingsTests {
    /// テストごとに独立した UserDefaults を作る。
    private func makeDefaults() -> (UserDefaults, String) {
        let name = "decalendar.tests.\(UUID().uuidString)"
        return (UserDefaults(suiteName: name)!, name)
    }

    @Test("前回の作成で使ったカレンダーは、作り直した設定でも読める")
    func lastCreatedCalendarPersists() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }

        #expect(AppSettings(defaults: defaults).lastCreatedEventCalendarID == nil)

        let settings = AppSettings(defaults: defaults)
        settings.lastCreatedEventCalendarID = "work"
        #expect(AppSettings(defaults: defaults).lastCreatedEventCalendarID == "work")
    }

    @Test("nil にすると消える")
    func lastCreatedCalendarCleared() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }

        let settings = AppSettings(defaults: defaults)
        settings.lastCreatedEventCalendarID = "work"
        settings.lastCreatedEventCalendarID = nil
        #expect(AppSettings(defaults: defaults).lastCreatedEventCalendarID == nil)
        #expect(defaults.object(forKey: "lastCreatedEventCalendarID") == nil)
    }

    @Test("表示の切り替えは、作り直した設定でも読める")
    func displayModePersists() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }

        #expect(AppSettings(defaults: defaults).displayMode == .month)

        let settings = AppSettings(defaults: defaults)
        settings.displayMode = .week
        #expect(AppSettings(defaults: defaults).displayMode == .week)

        settings.displayMode = .month
        #expect(AppSettings(defaults: defaults).displayMode == .month)
    }
}
