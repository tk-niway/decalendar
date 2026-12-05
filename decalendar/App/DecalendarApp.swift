import SwiftUI

@main
struct DecalendarApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent(model: appDelegate.model, updater: appDelegate.updater)
                .environment(\.locale, AppLanguage.current.screenLocale)
        } label: {
            MenuBarLabel(model: appDelegate.model)
        }

        Settings {
            SettingsView(model: appDelegate.model, updater: appDelegate.updater)
                .environment(\.locale, AppLanguage.current.screenLocale)
        }
    }
}
