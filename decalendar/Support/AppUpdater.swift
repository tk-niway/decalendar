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
    @ObservationIgnored private let updaterDelegate = UpdaterDelegate()
    @ObservationIgnored private let controller: SPUStandardUpdaterController
    @ObservationIgnored private var observation: NSKeyValueObservation?

    init() {
        controller = SPUStandardUpdaterController(
            startingUpdater: false,
            updaterDelegate: updaterDelegate,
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

    /// 終了時にインストールするアップデートを持っているときの版(`CFBundleVersion` と同じ値)。なければ nil。
    /// 言語の変更で再起動するとき、入れ終わるのを待ってから開き直すために使う。
    var pendingInstallVersion: String? { updaterDelegate.pendingInstallVersion }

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

/// 終了時にインストールするアップデートの版を覚える。今のアップデートの動きは変えない(`false` を返す)。
private final class UpdaterDelegate: NSObject, SPUUpdaterDelegate {
    private(set) var pendingInstallVersion: String?

    func updater(
        _ updater: SPUUpdater,
        willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock immediateInstallHandler: @escaping () -> Void
    ) -> Bool {
        pendingInstallVersion = item.versionString
        return false
    }

    /// 更新の処理が失敗・中止したときは、終了時のインストールを待たない(待つと、再起動で開き直すまで時間がかかる)。
    /// 「新しい版がない」は失敗ではないので、そのまま残す。
    func updater(_ updater: SPUUpdater, didAbortWithError error: Error) {
        let nsError = error as NSError
        if nsError.domain == SUSparkleErrorDomain, nsError.code == Int(SUError.noUpdateError.rawValue) { return }
        pendingInstallVersion = nil
    }

    /// ダウンロードを取り消したとき。
    func userDidCancelDownload(_ updater: SPUUpdater) {
        pendingInstallVersion = nil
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
