import SwiftUI

/// メニューバーの表示。アイコンの右に、次の予定または進行中の予定を文字で出す(F9)。
struct MenuBarLabel: View {
    let model: AppModel

    var body: some View {
        Image(systemName: "calendar")
            .accessibilityLabel(Text(verbatim: "decalendar"))
        if let text = model.menuBarEvent?.text {
            Text(text)
        }
    }
}

/// メニューバーのメニュー(仕様書 4 章)。
struct MenuBarContent: View {
    let model: AppModel
    let updater: AppUpdater
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        if let joinTitle = model.menuBarEvent?.joinTitle {
            Button(joinTitle) {
                model.joinMenuBarMeeting()
            }

            Divider()
        }

        Button(peekTitle) {
            model.togglePeek()
        }
        Toggle("壁紙表示でボタンを表示", isOn: Binding(
            get: { model.settings.showDesktopButtons },
            set: { model.settings.showDesktopButtons = $0 }
        ))

        Divider()

        Button("設定…") {
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")

        Button(UsageGuideText.menuTitle) {
            model.startUsageGuide()
        }

        Button("decalendar について") {
            NSApp.activate()
            NSApp.orderFrontStandardAboutPanel(nil)
        }

        if updater.isAvailable {
            Button("アップデートを確認…") {
                updater.checkForUpdates()
            }
            .disabled(!updater.canCheckForUpdates)
        }

        Divider()

        Button(String(localized: "menu.quit", defaultValue: "終了", comment: "メニューバーのメニュー。アプリを終了する")) {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    /// 最前面表示の項目名。ホットキーがあれば併記する(例: 最前面に表示(⌥⇧Space))。
    private var peekTitle: String {
        let title = model.isPeeking ? String(localized: "壁紙に戻す") : String(localized: "最前面に表示")
        guard let hotKey = model.settings.hotKey else { return title }
        return String(localized: "\(title)(\(hotKey.displayString))")
    }
}
