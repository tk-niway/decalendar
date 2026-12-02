import ServiceManagement
import SwiftUI

/// 設定画面(仕様書 5 章)。左のサイドメニューで項目を切り替える。
struct SettingsView: View {
    let model: AppModel
    let updater: AppUpdater
    @State private var selection: SettingsPane = .general

    var body: some View {
        NavigationSplitView {
            List(SettingsPane.allCases, selection: $selection) { pane in
                Label(pane.title, systemImage: pane.systemImage)
                    .tag(pane)
            }
            .navigationSplitViewColumnWidth(180)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            detail
                .navigationTitle(selection.title)
        }
        .frame(width: 680, height: 480)
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case .general:
            GeneralSettingsPane(model: model, updater: updater)
        case .appearance:
            AppearanceSettingsPane(settings: model.settings)
        case .calendars:
            CalendarSettingsPane(model: model)
        case .menuBar:
            MenuBarSettingsPane(settings: model.settings)
        case .upcoming:
            UpcomingSettingsPane(settings: model.settings)
        case .ai:
            AIIntegrationSettingsPane(model: model)
        }
    }
}

private enum SettingsPane: String, CaseIterable, Identifiable {
    case general
    case appearance
    case calendars
    case menuBar
    case upcoming
    case ai

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "一般"
        case .appearance: "外観"
        case .calendars: "カレンダー"
        case .menuBar: "メニューバー"
        case .upcoming: "今後の予定"
        case .ai: "AI 連携"
        }
    }

    var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .calendars: "calendar"
        case .menuBar: "menubar.rectangle"
        case .upcoming: "list.bullet"
        case .ai: "sparkles"
        }
    }
}

// MARK: - 一般

private struct GeneralSettingsPane: View {
    let model: AppModel
    @Bindable var updater: AppUpdater
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Form {
            Section {
                Toggle("ログイン時に起動", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        updateLaunchAtLogin(enabled)
                    }
            }

            Section {
                LabeledContent("最前面に表示") {
                    HotKeyRecorder(model: model)
                }
            } header: {
                Text("ホットキー")
            } footer: {
                Text("どのアプリを使っていても、このキーでカレンダーを最前面に表示します。表示中は日付のクリックや今後の予定のスクロールができます。もう一度押すか、Esc キーかほかの場所のクリックで元に戻ります。")
                    .foregroundStyle(.secondary)
            }

            if updater.isAvailable {
                Section {
                    Toggle("アップデートを自動的に確認", isOn: $updater.automaticallyChecksForUpdates)
                    Toggle("アップデートを自動的にダウンロードしてインストール", isOn: $updater.automaticallyDownloadsUpdates)
                        .disabled(!updater.automaticallyChecksForUpdates)
                    LabeledContent("バージョン \(Self.appVersion)") {
                        Button("今すぐ確認") {
                            updater.checkForUpdates()
                        }
                        .disabled(!updater.canCheckForUpdates)
                    }
                } header: {
                    Text("アップデート")
                } footer: {
                    Text("自動ダウンロードをオンにすると、新しいバージョンは次にアプリを終了したときにインストールされます。")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(version)(\(build))"
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // 失敗した場合は実際の状態に戻す。
        }
        let actual = SMAppService.mainApp.status == .enabled
        if actual != launchAtLogin { launchAtLogin = actual }
    }
}

// MARK: - 外観

private struct AppearanceSettingsPane: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Form {
            Section {
                LabeledContent("背景の不透明度") {
                    HStack {
                        Slider(value: $settings.backgroundOpacity, in: 0...1)
                            .frame(width: 200)
                        Text(percent(settings.backgroundOpacity))
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                }
            } footer: {
                Text("0% にすると背景を表示せず、文字だけを壁紙の上に表示します。")
                    .foregroundStyle(.secondary)
            }

            Section {
                LabeledContent("文字の大きさ") {
                    HStack {
                        Slider(value: $settings.fontScale, in: AppSettings.fontScaleRange, step: 0.1)
                            .frame(width: 200)
                        Text(percent(settings.fontScale))
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                    }
                }
                Button("標準の大きさに戻す") {
                    settings.fontScale = 1
                }
                .disabled(settings.fontScale == 1)
            } footer: {
                Text("デスクトップのカレンダーの文字の大きさを 80〜160% の範囲で変えます。")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }

    private func percent(_ value: Double) -> String {
        "\(Int((value * 100).rounded()))%"
    }
}

// MARK: - カレンダー

private struct CalendarSettingsPane: View {
    let model: AppModel

    var body: some View {
        Form {
            switch model.store.access {
            case .granted:
                if model.store.calendars.isEmpty && model.store.holidayCalendars.isEmpty {
                    Section("表示するカレンダー") {
                        Text("カレンダーがありません")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    CalendarVisibilitySections(
                        calendars: model.store.calendars,
                        holidayCalendars: model.store.holidayCalendars,
                        settings: model.settings
                    )
                    Section {
                    } footer: {
                        Text(CalendarVisibilitySections.footer)
                            .foregroundStyle(.secondary)
                    }
                }
            case .notDetermined:
                Section("表示するカレンダー") {
                    Button("カレンダーへのアクセスを許可") {
                        Task {
                            await model.store.requestAccessIfNeeded()
                            model.reloadEvents()
                        }
                    }
                }
            case .denied:
                Section("表示するカレンダー") {
                    Text("カレンダーへのアクセスが許可されていないため、予定を表示できません。システム設定の「プライバシーとセキュリティ」>「カレンダー」で decalendar を許可してください。")
                        .foregroundStyle(.secondary)
                    Button("システム設定を開く") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - メニューバー

private struct MenuBarSettingsPane: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Toggle("次の予定を表示", isOn: $settings.menuBarEventEnabled)
            } footer: {
                Text("メニューバーのアイコンの右に、次の予定または進行中の予定を表示します。進行中は残り時間を表示します。表示するカレンダーは「カレンダー」の「メニューバー」の列で選びます。")
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("表示を始める時間", selection: $settings.menuBarLeadMinutes) {
                    ForEach(AppSettings.menuBarLeadMinutesChoices, id: \.self) { minutes in
                        Text(minutes == 0 ? "常に表示" : "開始の \(minutes) 分前")
                            .tag(minutes)
                    }
                }
                Toggle("会議 URL がある予定だけ表示", isOn: $settings.menuBarMeetingOnly)
                Toggle("終日の予定を表示", isOn: $settings.menuBarShowAllDay)
                Toggle("タイトルを隠す", isOn: $settings.menuBarHideTitle)
            } footer: {
                Text("""
                    会議 URL は Zoom、Google Meet、Microsoft Teams、Webex が対象です。会議 URL がある予定を表示している間は、メニューの先頭に「会議に参加」が出ます。
                    終日の予定は、時刻のある予定を表示していないときだけ表示します。
                    「タイトルを隠す」をオンにすると、「5分後」「あと25分」のように時間だけを表示します(画面共有時など)。
                    """)
                    .foregroundStyle(.secondary)
            }
            .disabled(!settings.menuBarEventEnabled)
        }
        .formStyle(.grouped)
    }
}

// MARK: - 今後の予定

private struct UpcomingSettingsPane: View {
    @Bindable var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Stepper(value: $settings.upcomingDays, in: AppSettings.upcomingDaysRange) {
                    Text("表示日数:\(settings.upcomingDays) 日")
                }
            } footer: {
                Text("サブカレンダーの「今後の予定」に、今日から何日分の予定を表示するかを 1〜14 日で選びます。")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
