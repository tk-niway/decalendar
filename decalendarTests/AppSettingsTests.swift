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

    // MARK: - 壁紙表示のボタン(F3)

    @Test("壁紙表示でボタンを表示するかの初期値は、オン")
    func showDesktopButtonsDefaultsToTrue() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        #expect(AppSettings(defaults: defaults).showDesktopButtons)
    }

    @Test("壁紙表示でボタンを表示するかは、作り直した設定でも読める")
    func showDesktopButtonsPersists() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = AppSettings(defaults: defaults)
        settings.showDesktopButtons = false
        #expect(!AppSettings(defaults: defaults).showDesktopButtons)
        settings.showDesktopButtons = true
        #expect(AppSettings(defaults: defaults).showDesktopButtons)
    }

    @Test("壁紙表示でボタンを表示するかは、キー showDesktopButtons に Bool で保存する")
    func showDesktopButtonsKey() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        AppSettings(defaults: defaults).showDesktopButtons = false
        #expect(defaults.object(forKey: "showDesktopButtons") as? Bool == false)
    }

    // MARK: - AI 連携(F12)

    @Test("AI 連携の初期値は、すべてオフで、カレンダーはなし(macOS の既定)")
    func aiDefaults() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }

        let settings = AppSettings(defaults: defaults)
        #expect(!settings.aiIntegrationEnabled)
        #expect(!settings.aiCreateAllowed)
        #expect(!settings.aiUpdateAllowed)
        #expect(!settings.aiDeleteAllowed)
        #expect(settings.aiNewEventCalendarID == nil)
        for permission in [MCPWritePermission.create, .update, .delete] {
            #expect(!settings.isAIWriteAllowed(permission))
        }
    }

    @Test("AI 連携の設定は、作り直した設定でも読める")
    func aiPersists() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }

        let settings = AppSettings(defaults: defaults)
        settings.aiIntegrationEnabled = true
        settings.aiCreateAllowed = true
        settings.aiDeleteAllowed = true
        settings.aiNewEventCalendarID = "home"

        let reloaded = AppSettings(defaults: defaults)
        #expect(reloaded.aiIntegrationEnabled)
        #expect(reloaded.aiCreateAllowed)
        #expect(!reloaded.aiUpdateAllowed)
        #expect(reloaded.aiDeleteAllowed)
        #expect(reloaded.aiNewEventCalendarID == "home")
        #expect(reloaded.isAIWriteAllowed(.create))
        #expect(!reloaded.isAIWriteAllowed(.update))
        #expect(reloaded.isAIWriteAllowed(.delete))

        settings.aiNewEventCalendarID = nil
        #expect(AppSettings(defaults: defaults).aiNewEventCalendarID == nil)
        #expect(defaults.object(forKey: "aiNewEventCalendarID") == nil)
    }

    @Test("AI 連携をオフにしても、許可とカレンダーの選択は消えない")
    func aiOffKeepsChoices() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }

        let settings = AppSettings(defaults: defaults)
        settings.aiIntegrationEnabled = true
        settings.aiUpdateAllowed = true
        settings.aiNewEventCalendarID = "work"
        settings.aiIntegrationEnabled = false

        let reloaded = AppSettings(defaults: defaults)
        #expect(!reloaded.aiIntegrationEnabled)
        #expect(reloaded.aiUpdateAllowed)
        #expect(reloaded.aiNewEventCalendarID == "work")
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

    // MARK: - 使い方の案内(新しく入れた人の判定)

    @Test("何も保存していなければ true。まだ書かず、saveUsageGuidePendingIfNeeded で書く")
    func usageGuidePendingForNewInstall() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = AppSettings(defaults: defaults)
        #expect(settings.usageGuidePending)
        #expect(defaults.object(forKey: "usageGuidePending") == nil)
        settings.saveUsageGuidePendingIfNeeded()
        #expect(defaults.object(forKey: "usageGuidePending") as? Bool == true)
    }

    @Test("以前の設定のキーが 1 つでもあれば false")
    func usageGuidePendingFalseForStoredKeys() {
        for key in AppSettings.storedKeys {
            let (defaults, name) = makeDefaults()
            defer { defaults.removePersistentDomain(forName: name) }
            defaults.set("x", forKey: key)
            #expect(!AppSettings(defaults: defaults).usageGuidePending, "\(key)")
        }
    }

    @Test("配置のキーと Sparkle のキーが 1 つでもあれば false")
    func usageGuidePendingFalseForOtherKeys() {
        for key in ["windowFrame", "windowDisplayID", "SUEnableAutomaticChecks", "SUAutomaticallyUpdate", "SUHasLaunchedBefore"] {
            let (defaults, name) = makeDefaults()
            defer { defaults.removePersistentDomain(forName: name) }
            defaults.set(true, forKey: key)
            #expect(!AppSettings(defaults: defaults).usageGuidePending, "\(key)")
        }
    }

    @Test("displayLanguage と AppleLanguages だけがあるときは true")
    func usageGuidePendingIgnoresLanguageKeys() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set("ja", forKey: "displayLanguage")
        defaults.set(["ja"], forKey: "AppleLanguages")
        #expect(AppSettings(defaults: defaults).usageGuidePending)
    }

    @Test("保存した値(true / false)は、ほかのキーにかかわらずその値")
    func storedUsageGuidePendingWins() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        defaults.set(false, forKey: "usageGuidePending")
        #expect(!AppSettings(defaults: defaults).usageGuidePending)

        defaults.set(true, forKey: "usageGuidePending")
        defaults.set("week", forKey: "displayMode")
        defaults.set(true, forKey: "SUHasLaunchedBefore")
        let settings = AppSettings(defaults: defaults)
        #expect(settings.usageGuidePending)
        // 保存済みなので、保存の呼び出しは何も変えない。
        settings.saveUsageGuidePendingIfNeeded()
        #expect(defaults.object(forKey: "usageGuidePending") as? Bool == true)
    }

    @Test("usageGuidePending を変えると保存され、作り直した設定でも読める")
    func usageGuidePendingPersists() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = AppSettings(defaults: defaults)
        settings.usageGuidePending = false
        #expect(!AppSettings(defaults: defaults).usageGuidePending)
        settings.usageGuidePending = true
        #expect(AppSettings(defaults: defaults).usageGuidePending)
    }

    @Test("設定のすべての項目を変えると、保存されるキーは storedKeys と usageGuidePending に含まれる")
    func storedKeysCoverEverySetting() {
        let (defaults, name) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = AppSettings(defaults: defaults)
        settings.displayMode = .week
        settings.hiddenCalendarIDs = ["a"]
        settings.subHiddenCalendarIDs = ["b"]
        settings.menuBarHiddenCalendarIDs = ["c"]
        settings.menuBarEventEnabled = false
        settings.menuBarLeadMinutes = 10
        settings.menuBarMeetingOnly = true
        settings.menuBarShowAllDay = true
        settings.menuBarHideTitle = true
        settings.upcomingDays = 3
        settings.backgroundOpacity = 0.5
        settings.sidebarWidth = 300
        settings.fontScale = 1.2
        settings.showDesktopButtons = false
        settings.hotKey = nil
        settings.hotKey = HotKeyShortcut(keyCode: 8, modifierFlags: 0, keyLabel: "C")
        settings.lastCreatedEventCalendarID = "x"
        settings.aiIntegrationEnabled = true
        settings.aiCreateAllowed = true
        settings.aiUpdateAllowed = true
        settings.aiDeleteAllowed = true
        settings.aiNewEventCalendarID = "y"
        settings.usageGuidePending = false

        let written = Set(defaults.persistentDomain(forName: name)?.keys.map { $0 } ?? [])
        let allowed = Set(AppSettings.storedKeys).union(["usageGuidePending"])
        #expect(written.subtracting(allowed).isEmpty)
        // storedKeys のキーは、すべて実際に書かれるもの(綴りの間違いを見つける)。
        #expect(Set(AppSettings.storedKeys).subtracting(written).isEmpty)
    }
}
