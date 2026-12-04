import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    let updater = AppUpdater()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // ユニットテストのホストとして起動したときは、ウインドウの表示、ホットキーの登録、
        // カレンダーへのアクセスの要求を行わない。
        guard !Self.isRunningUnitTests else { return }
        model.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.stopMCP()
    }

    /// ユニットテストのホストとして起動されたか(テストの実行時に Xcode が設定する環境変数で判定する)。
    private static var isRunningUnitTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}
