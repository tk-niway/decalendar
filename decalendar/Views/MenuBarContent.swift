import SwiftUI

/// メニューバーの表示。アイコンの右に、次の予定または進行中の予定を文字で出す(F9)。
struct MenuBarLabel: View {
    let model: AppModel

    var body: some View {
        Image(systemName: "calendar")
            .accessibilityLabel("decalendar")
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

        Toggle("月表示", isOn: modeBinding(.month))
        Toggle("週表示", isOn: modeBinding(.week))

        Divider()

        Button(isMonth ? "前の月" : "前の週") {
            model.moveMain(by: -1)
        }
        Button(isMonth ? "次の月" : "次の週") {
            model.moveMain(by: 1)
        }
        Button("今日に戻る") {
            model.goToToday()
        }
        .disabled(model.isShowingToday)

        Divider()

        Button(peekTitle) {
            model.togglePeek()
        }
        Button("配置を調整") {
            model.beginAdjusting()
        }
        Button("位置とサイズを初期状態に戻す") {
            model.resetPlacement()
        }

        Divider()

        Button("設定…") {
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",")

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

        Button("終了") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q")
    }

    /// 最前面表示の項目名。ホットキーがあれば併記する(例: 最前面に表示(⌥⇧Space))。
    private var peekTitle: String {
        let title = model.isInteractive ? "壁紙に戻す" : "最前面に表示"
        guard let hotKey = model.settings.hotKey else { return title }
        return "\(title)(\(hotKey.displayString))"
    }

    private var isMonth: Bool {
        model.settings.displayMode == .month
    }

    private func modeBinding(_ mode: DisplayMode) -> Binding<Bool> {
        Binding(
            get: { model.settings.displayMode == mode },
            set: { isOn in
                if isOn { model.settings.displayMode = mode }
            }
        )
    }
}
