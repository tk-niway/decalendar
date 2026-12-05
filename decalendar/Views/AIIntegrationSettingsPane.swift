import AppKit
import SwiftUI

/// 設定画面の「AI 連携」(F12)。AI 連携のオン/オフ、AI に許可する操作、予定を作るカレンダー、AI クライアントへの登録。
struct AIIntegrationSettingsPane: View {
    let model: AppModel
    @Bindable var settings: AppSettings

    /// 押した後、「コピーしました」を出しているボタン。
    @State private var copiedClient: Client?
    @State private var copiedResetTask: Task<Void, Never>?
    /// Claude Desktop で開けなかったときの文。
    @State private var desktopMessage: String?
    @State private var isAddingToDesktop = false

    private enum Client {
        case claudeCode
        case chatGPT
    }

    init(model: AppModel) {
        self.model = model
        self.settings = model.settings
    }

    var body: some View {
        Form {
            accessSection
            enableSection
            permissionSection
            registrationSection
        }
        .formStyle(.grouped)
        .onDisappear {
            desktopMessage = nil
            copiedResetTask?.cancel()
        }
    }

    // MARK: - カレンダーへのアクセス

    @ViewBuilder
    private var accessSection: some View {
        switch model.store.access {
        case .granted:
            EmptyView()
        case .denied:
            Section {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("カレンダーへのアクセスが許可されていないため、AI は予定を読み書きできません。")
                    Spacer(minLength: 8)
                    Button("システム設定を開く") {
                        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                }
            }
        case .notDetermined:
            Section {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("カレンダーへのアクセスが許可されていないため、AI は予定を読み書きできません。")
                    Spacer(minLength: 8)
                    Button("カレンダーへのアクセスを許可") {
                        Task {
                            await model.store.requestAccessIfNeeded()
                            model.reloadEvents()
                        }
                    }
                }
            }
        }
    }

    // MARK: - 有効にする

    private var enableSection: some View {
        Section {
            Toggle("AI 連携を有効にする", isOn: $settings.aiIntegrationEnabled)
            switch model.mcpStatus {
            case .listening:
                EmptyView()
            case .otherInstance:
                Text("ほかの場所の \(MCPAppName.display) が AI 連携を受け持っています。AI からの操作には、そちらの設定が使われます。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            case .failed(let reason):
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("AI クライアントからの接続を受け付けられませんでした(\(reason))。\(MCPAppName.display) を再起動してください。")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            }
        } footer: {
            Text("予定の内容が AI のサービスやほかのアプリに渡ります。")
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - 許可する操作

    private var permissionSection: some View {
        Section {
            Toggle("予定の読み取り", isOn: .constant(true))
                .toggleStyle(.checkbox)
                .disabled(true)
            Toggle("予定の作成", isOn: $settings.aiCreateAllowed)
                .toggleStyle(.checkbox)
            Toggle("予定の変更", isOn: $settings.aiUpdateAllowed)
                .toggleStyle(.checkbox)
            Toggle("予定の削除", isOn: $settings.aiDeleteAllowed)
                .toggleStyle(.checkbox)
            calendarPicker
                .disabled(!settings.aiCreateAllowed || model.store.access != .granted)
            if showsUnavailableNote {
                Text("選んだカレンダーが使えないため、AI からの作成では macOS の既定のカレンダーを使います。")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("AI に許可する操作")
        } footer: {
            Text("読み取りは、予定を探すために常に許可します。")
                .foregroundStyle(.secondary)
        }
        .disabled(!settings.aiIntegrationEnabled)
    }

    /// 選んだカレンダーが使えないとき。アクセスがないときは、この判定をしない(アクセスなしの見え方を優先する)。
    private var showsUnavailableNote: Bool {
        model.store.access == .granted && model.mcpCalendarPickerState == .unavailable
    }

    private static let unavailableTag = "\u{0}unavailable"

    private var calendarPicker: some View {
        let state: MCPCalendarChoice.PickerState = model.store.access == .granted ? model.mcpCalendarPickerState : .systemDefault
        let selection = Binding<String>(
            get: {
                switch state {
                case .systemDefault: ""
                case .selected(let id): id
                case .unavailable: Self.unavailableTag
                }
            },
            set: { newValue in
                if newValue == Self.unavailableTag { return }
                settings.aiNewEventCalendarID = newValue.isEmpty ? nil : newValue
            }
        )
        return Picker("予定を作るカレンダー", selection: selection) {
            if state == .unavailable {
                Text("(使えないカレンダー)").tag(Self.unavailableTag)
            }
            Text("macOS の既定のカレンダー").tag("")
            Divider()
            ForEach(model.mcpWritableCalendars) { calendar in
                Text("\(Text(verbatim: "● ").foregroundStyle(calendar.color))\(calendar.title)(\(calendar.sourceTitle))")
                    .tag(calendar.id)
            }
        }
    }

    // MARK: - 登録

    private var registrationSection: some View {
        Section {
            if model.isRunningFromTemporaryLocation {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                    Text("\(MCPAppName.display) をアプリケーションフォルダに移してから登録してください。いまの場所は一時的なため、登録しても次の起動で使えなくなります。")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            }
            clientRow(
                name: "Claude Code",
                detail: String(localized: "ターミナルに貼り付けて実行します。"),
                buttonTitle: String(localized: "コマンドをコピー"),
                copied: copiedClient == .claudeCode
            ) {
                copy(MCPRegistration.claudeCodeCommand(helperPath: helperPath), for: .claudeCode)
            }
            VStack(alignment: .leading, spacing: 4) {
                clientRow(
                    name: "Claude Desktop",
                    detail: String(localized: "インストール画面で「インストール」を押します。"),
                    buttonTitle: String(localized: "Claude Desktop に追加"),
                    copied: false,
                    isBusy: isAddingToDesktop
                ) {
                    addToClaudeDesktop()
                }
                if let desktopMessage {
                    Text(desktopMessage)
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            }
            clientRow(
                name: "ChatGPT",
                detail: String(localized: "プラグイン → MCP → 追加 → STDIO に貼ります。"),
                buttonTitle: String(localized: "コマンドをコピー"),
                copied: copiedClient == .chatGPT
            ) {
                copy(MCPRegistration.chatGPTCommand(helperPath: helperPath), for: .chatGPT)
            }
        } header: {
            Text("AI クライアントに登録")
        } footer: {
            VStack(alignment: .leading, spacing: 2) {
                Text("この場所で登録します。移したら登録し直してください。")
                Text(Bundle.main.bundleURL.path)
                    .textSelection(.enabled)
            }
            .foregroundStyle(.secondary)
        }
    }

    private func clientRow(
        name: String,
        detail: String,
        buttonTitle: String,
        copied: Bool,
        isBusy: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                Text(detail)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(action: action) {
                if copied {
                    Label("コピーしました", systemImage: "checkmark")
                } else {
                    Text(buttonTitle)
                }
            }
            .disabled(isBusy)
        }
    }

    // MARK: - 操作

    private var helperPath: String {
        model.mcpHelperPath ?? Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/decalendar-mcp").path
    }

    private func copy(_ text: String, for client: Client) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedClient = client
        copiedResetTask?.cancel()
        copiedResetTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            copiedClient = nil
        }
    }

    private func addToClaudeDesktop() {
        desktopMessage = nil
        isAddingToDesktop = true
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
        let path = helperPath
        Task {
            let outcome = await ClaudeDesktopExtension.addToClaudeDesktop(helperPath: path, version: version)
            isAddingToDesktop = false
            switch outcome {
            case .opened:
                desktopMessage = nil
            case .revealedInFinder:
                desktopMessage = String(localized: "Claude Desktop で開けませんでした。Finder で表示したファイルを Claude Desktop で開いてください。")
            case .creationFailed:
                desktopMessage = String(localized: "拡張機能のファイルを作れませんでした")
            }
        }
    }
}
