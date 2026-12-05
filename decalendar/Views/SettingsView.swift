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
        case .general: String(localized: "一般")
        case .appearance: String(localized: "外観")
        case .calendars: String(localized: "settings.pane.calendars", defaultValue: "カレンダー", comment: "設定画面のサイドメニュー")
        case .menuBar: String(localized: "メニューバー")
        case .upcoming: String(localized: "今後の予定")
        case .ai: String(localized: "AI 連携")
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
    /// 言語の設定(保存してある値)。「一般」を表示したときと、設定のウインドウが前面に来たときに読み直す。
    @State private var languageSetting = LanguagePreference().setting
    /// 再起動の後の言語が、いまの表示の言語と違うか(「再起動」ボタンを出すか)。
    @State private var needsRestart = Self.restartIsNeeded()
    /// 入力中の予定があるときの、破棄の確認。
    @State private var showsDiscardAlert = false

    var body: some View {
        Form {
            languageSection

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
                Text("どのアプリからでも、このキーで最前面に表示します。")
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
                    Text("自動ダウンロードしたものは、次の終了時に入れます。")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear { reloadLanguage() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            reloadLanguage()
        }
        .alert("変更を破棄しますか?", isPresented: $showsDiscardAlert) {
            Button("編集を続ける", role: .cancel) {}
            Button("破棄して再起動", role: .destructive) { restart() }
        } message: {
            Text("入力中の予定は保存されずに、アプリを再起動します。")
        }
    }

    // MARK: 言語

    private var languageSection: some View {
        Section {
            LabeledContent("言語") {
                HStack {
                    if needsRestart {
                        Button("再起動") { requestRestart() }
                    }
                    Picker("言語", selection: languageBinding) {
                        Text("システムと同じ").tag(LanguageSetting.system)
                        Divider()
                        // 言語の名前は、その言語で書く(訳さない)。
                        Text(verbatim: "日本語").tag(LanguageSetting.language(.ja))  // l10n:keep
                        Text(verbatim: "English").tag(LanguageSetting.language(.en))
                        Text(verbatim: "简体中文").tag(LanguageSetting.language(.zhHans))  // l10n:keep
                        Text(verbatim: "繁體中文").tag(LanguageSetting.language(.zhHant))  // l10n:keep
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                }
            }
        } footer: {
            VStack(alignment: .leading, spacing: 2) {
                Text("言語の変更は、アプリの再起動の後に反映されます。")
                if model.relaunchFailed {
                    Text("再起動できませんでした。アプリを終了して、もう一度起動してください。")
                        .foregroundStyle(.red)
                }
            }
            .foregroundStyle(.secondary)
        }
    }

    /// 選ぶとすぐに保存する(画面の言語は、再起動するまで変えない)。
    private var languageBinding: Binding<LanguageSetting> {
        Binding(
            get: { languageSetting },
            set: { newValue in
                LanguagePreference().set(newValue)
                reloadLanguage()
            }
        )
    }

    private func reloadLanguage() {
        languageSetting = LanguagePreference().setting
        needsRestart = Self.restartIsNeeded()
    }

    private static func restartIsNeeded() -> Bool {
        LanguagePreference().languageAfterRestart(globalPreferredLanguages: LanguagePreference.globalPreferredLanguages())
            != AppLanguage.current
    }

    /// 入力中の予定があるときは、確認を出してから再起動する。
    private func requestRestart() {
        if model.editor.hasUnsavedDraft {
            showsDiscardAlert = true
        } else {
            restart()
        }
    }

    private func restart() {
        // 4 つのどれにも当たらない値だけを消す(システム設定が書いた地域付きの値などは、書き直さない)。
        LanguagePreference().removeUnsupportedValue()
        model.restartForLanguageChange(waitForVersion: updater.pendingInstallVersion)
    }

    private static var appVersion: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return String(localized: "\(version)(\(build))")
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
                Text("0% では文字だけを壁紙の上に表示します。")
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
                Text("80〜160% の範囲で変えます。")
                    .foregroundStyle(.secondary)
            }

            Section {
                Toggle("壁紙表示でボタンを表示", isOn: $settings.showDesktopButtons)
            } footer: {
                Text("オフでも、最前面に表示したときは出ます。")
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
                        Text(verbatim: CalendarVisibilitySections.footer)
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
                Text("表示するカレンダーは「カレンダー」で選びます。")
                    .foregroundStyle(.secondary)
            }

            Section {
                Picker("表示を始める時間", selection: $settings.menuBarLeadMinutes) {
                    ForEach(AppSettings.menuBarLeadMinutesChoices, id: \.self) { minutes in
                        Text(minutes == 0 ? String(localized: "常に表示") : String(localized: "開始の \(minutes) 分前"))
                            .tag(minutes)
                    }
                }
                Toggle("会議 URL がある予定だけ表示", isOn: $settings.menuBarMeetingOnly)
                Toggle("終日の予定を表示", isOn: $settings.menuBarShowAllDay)
                Toggle("タイトルを隠す", isOn: $settings.menuBarHideTitle)
            } footer: {
                Text("会議 URL は Zoom、Meet、Teams、Webex が対象です。")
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
                Text("今日から何日分の予定を表示するかを選びます。")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
    }
}
