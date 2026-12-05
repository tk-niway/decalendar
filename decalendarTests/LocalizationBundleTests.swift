import Foundation
import Testing
@testable import decalendar

/// ビルドしたアプリのリソース(`.lproj`)の確認。
struct LocalizationBundleTests {
    private static let codes = ["ja", "en", "zh-Hans", "zh-Hant"]

    @Test("開発の地域は en(4 つのどれにも当たらない macOS で英語にするため)")
    func developmentLocalization() {
        #expect(Bundle.main.developmentLocalization == "en")
    }

    @Test("4 つの言語の `.lproj` がある")
    func localizations() {
        for code in Self.codes {
            #expect(Bundle.main.localizations.contains(code), "\(code)")
        }
    }

    @Test("各言語の InfoPlist.strings に、カレンダーへのアクセスの文がある")
    func infoPlistStrings() throws {
        for code in Self.codes {
            let bundle = try lproj(code)
            let value = bundle.localizedString(
                forKey: "NSCalendarsFullAccessUsageDescription", value: "(none)", table: "InfoPlist")
            #expect(value != "(none)" && !value.isEmpty, "\(code)")
        }
    }

    @Test("4 つの言語の `.lproj` に Localizable.strings がある(ja がないと、日本語の環境で英語の訳が出る)")
    func localizableStrings() throws {
        for code in Self.codes {
            let url = try #require(Bundle.main.url(forResource: "Localizable", withExtension: "strings",
                                                   subdirectory: nil, localization: code), "\(code)")
            #expect(FileManager.default.fileExists(atPath: url.path))
        }
    }

    @Test("意味のキーは、ja.lproj で日本語の文になる")
    func semanticKeysInJapanese() throws {
        let bundle = try lproj("ja")
        #expect(String(localized: "menu.quit", defaultValue: "終了", bundle: bundle) == "終了")
        #expect(String(localized: "settings.pane.calendars", defaultValue: "カレンダー", bundle: bundle) == "カレンダー")
        let english = try lproj("en")
        #expect(String(localized: "menu.quit", defaultValue: "終了", bundle: english) == "Quit")
        #expect(String(localized: "settings.pane.calendars", defaultValue: "カレンダー", bundle: english) == "Calendars")
    }

    private func lproj(_ code: String) throws -> Bundle {
        let url = try #require(Bundle.main.url(forResource: code, withExtension: "lproj"), "\(code).lproj")
        return try #require(Bundle(url: url))
    }
}
