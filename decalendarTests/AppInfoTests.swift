import Foundation
import Testing
@testable import decalendar

/// アプリの情報(Info.plist)の確認。
struct AppInfoTests {
    @Test("著作権表示は「© 2026 WOUBE LLC」")
    func copyright() {
        // テストのホストはアプリなので、アプリの Info.plist を読める。
        let copyright = Bundle.main.object(forInfoDictionaryKey: "NSHumanReadableCopyright") as? String
        #expect(copyright == "© 2026 WOUBE LLC")
    }
}
