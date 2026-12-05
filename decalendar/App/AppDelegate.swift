import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = AppModel()
    let updater = AppUpdater()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // ユニットテストのホストとして起動したときは、ウインドウの表示、ホットキーの登録、
        // カレンダーへのアクセスの要求を行わない。
        guard !Self.isRunningUnitTests else { return }
        // 表示の言語を、`decalendar-mcp` が読めるように書く(`AppleLanguages` は設定を変えた時点で変わるので、
        // それを読むと再起動の前に切り替わってしまう)。4 つのどれにも当たらない `AppleLanguages` は消す。
        UserDefaults.standard.set(AppLanguage.current.code, forKey: LanguageDefaults.displayLanguageKey)
        LanguagePreference().removeUnsupportedValue()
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
