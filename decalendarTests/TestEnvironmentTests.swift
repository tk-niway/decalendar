import Foundation
import Testing
@testable import decalendar

/// テストの実行環境の確認。
struct TestEnvironmentTests {
    @Test("タイムゾーンが Asia/Tokyo に固定されている(スキームの環境変数 TZ)")
    func timeZoneIsFixed() {
        #expect(DateUtil.calendar.timeZone.identifier == "Asia/Tokyo")
    }

    @Test("テストのホストの言語が ja に固定されている(スキームの TestAction の language)")
    func languageIsFixed() {
        #expect(Bundle.main.preferredLocalizations.first == "ja")
        #expect(AppLanguage.current == .ja)
    }
}
