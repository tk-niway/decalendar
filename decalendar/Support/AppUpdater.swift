import AppKit
import Sparkle

/// Sparkle による自動アップデート。
///
/// 更新情報(appcast)の URL と署名の公開鍵は、Info.plist の SUFeedURL / SUPublicEDKey に
/// リリースビルドで入る(scripts/release.sh)。ローカルのビルドでは空なので、
/// そのときはアップデートを確認せず、メニューや設定にも項目を出さない。
@Observable
final class AppUpdater {
    /// アップデートの仕組みが使えるか(リリースビルドなら true)。
    let isAvailable: Bool
    /// いま「アップデートを確認」を押せるか(確認中は false)。
    private(set) var canCheckForUpdates = false

    @ObservationIgnored private let userDriverDelegate = UpdaterUserDriverDelegate()
    @ObservationIgnored private let controller: SPUStandardUpdaterController
    @ObservationIgnored private var observation: NSKeyValueObservation?

    init() {
        controller = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: nil,
            userDriverDelegate: userDriverDelegate
        )
        isAvailable = Self.isConfigured
        guard isAvailable else { return }

        controller.startUpdater()
        observation = controller.updater.observe(\.canCheckForUpdates, options: [.initial, .new]) { [weak self] updater, _ in
            let value = updater.canCheckForUpdates
            Task { @MainActor [weak self] in self?.canCheckForUpdates = value }
        }
    }

    /// 定期的に(1 日 1 回)アップデートを確認するか。
    var automaticallyChecksForUpdates: Bool {
        get {
            access(keyPath: \.automaticallyChecksForUpdates)
            return controller.updater.automaticallyChecksForUpdates
        }
        set {
            withMutation(keyPath: \.automaticallyChecksForUpdates) {
                controller.updater.automaticallyChecksForUpdates = newValue
            }
        }
    }

    /// 見つけたアップデートを自動でダウンロードし、終了時にインストールするか。
    var automaticallyDownloadsUpdates: Bool {
        get {
            access(keyPath: \.automaticallyDownloadsUpdates)
            return controller.updater.automaticallyDownloadsUpdates
        }
        set {
            withMutation(keyPath: \.automaticallyDownloadsUpdates) {
                controller.updater.automaticallyDownloadsUpdates = newValue
            }
        }
    }

    func checkForUpdates() {
        guard isAvailable else { return }
        NSApp.activate()
        controller.checkForUpdates(nil)
    }

    private static var isConfigured: Bool {
        let info = Bundle.main.infoDictionary ?? [:]
        let feedURL = info["SUFeedURL"] as? String ?? ""
        let publicKey = info["SUPublicEDKey"] as? String ?? ""
        return !feedURL.isEmpty && !publicKey.isEmpty
    }
}

/// decalendar は Dock に出ないメニューバーアプリなので、定期確認でアップデートが
/// 見つかったときは、アプリを前面に出してから Sparkle のウインドウを見せる。
private final class UpdaterUserDriverDelegate: NSObject, SPUStandardUserDriverDelegate {
    var supportsGentleScheduledUpdateReminders: Bool { true }

    func standardUserDriverWillHandleShowingUpdate(
        _ handleShowingUpdate: Bool,
        forUpdate update: SUAppcastItem,
        state: SPUUserUpdateState
    ) {
        if handleShowingUpdate {
            NSApp.activate()
        }
    }
}
