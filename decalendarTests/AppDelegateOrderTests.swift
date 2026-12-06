import AppKit
import Testing
@testable import decalendar

/// `AppDelegate` の格納プロパティの宣言の順。
struct AppDelegateOrderTests {
    @Test("model は updater より先に宣言されている(設定の読み込みが Sparkle の開始より先になる)")
    @MainActor
    func modelIsDeclaredBeforeUpdater() throws {
        // テストのホストの `NSApp.delegate` は SwiftUI の中継役で、`AppDelegate` に変換できない。新しく作る。
        // 作ると `AppUpdater` も作られるが、更新の仕組みを始めるのは更新情報の URL があるときだけ(テストのビルドでは空)。
        let feedURL = Bundle.main.infoDictionary?["SUFeedURL"] as? String ?? ""
        try #require(feedURL.isEmpty, "更新情報の URL があるビルドでは、更新の仕組みが始まってしまうので、このテストは実行しない")
        let delegate = AppDelegate()
        let labels = Mirror(reflecting: delegate).children.compactMap(\.label)
        let model = try #require(labels.firstIndex(of: "model"))
        let updater = try #require(labels.firstIndex(of: "updater"))
        #expect(model < updater)
    }
}
