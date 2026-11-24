import ServiceManagement
import SwiftUI

/// 設定画面(仕様書 5 章)。左のサイドメニューで項目を切り替える。
struct SettingsView: View {
    let model: AppModel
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
            GeneralSettingsPane(model: model)
        case .appearance:
            AppearanceSettingsPane(settings: model.settings)
        case .calendars:
            CalendarSettingsPane(model: model)
        case .upcoming:
            UpcomingSettingsPane(settings: model.settings)
        }
    }
}

private enum SettingsPane: String, CaseIterable, Identifiable {
    case general
    case appearance
    case calendars
    case upcoming

    var id: Self { self }

    var title: String {
        switch self {
        case .general: "一般"
        case .appearance: "外観"
        case .calendars: "カレンダー"
        case .upcoming: "今後の予定"
        }
    }

    var systemImage: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .calendars: "calendar"
        case .upcoming: "list.bullet"
        }
    }
}

// MARK: - 一般

private struct GeneralSettingsPane: View {
    let model: AppModel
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
        }
        .formStyle(.grouped)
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
                if model.store.calendars.isEmpty {
                    Section("表示するカレンダー") {
                        Text("カレンダーがありません")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ForEach(groupedCalendars, id: \.source) { group in
                        Section(group.source) {
                            ForEach(group.calendars) { calendar in
                                Toggle(isOn: visibilityBinding(calendar.id)) {
                                    HStack(spacing: 8) {
                                        Circle()
                                            .fill(calendar.color)
                                            .frame(width: 10, height: 10)
                                        Text(calendar.title)
                                    }
                                }
                            }
                        }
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

    private var groupedCalendars: [(source: String, calendars: [CalendarInfo])] {
        let groups = Dictionary(grouping: model.store.calendars, by: \.sourceTitle)
        return groups.keys.sorted().map { ($0, groups[$0] ?? []) }
    }

    private func visibilityBinding(_ id: String) -> Binding<Bool> {
        Binding(
            get: { model.settings.isCalendarVisible(id) },
            set: { model.settings.setCalendar(id, visible: $0) }
        )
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
