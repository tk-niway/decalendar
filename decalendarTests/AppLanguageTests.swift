import Foundation
import Testing
@testable import decalendar

struct AppLanguageTests {
    @Test("優先する言語の順から、macOS と同じ規則で選ぶ", arguments: [
        (["ja-JP", "en-JP"], AppLanguage.ja),
        (["en-US"], .en),
        (["en-GB"], .en),
        (["en-JP", "ja-JP"], .en),
        (["fr-FR", "de-DE"], .en),
        (["fr"], .en),
        ([], .en),
        (["fr-FR", "zh-Hans-CN"], .zhHans),
        (["ko-KR", "ja-JP"], .ja),
        (["zh-Hant-TW"], .zhHant),
        (["zh-TW"], .zhHant),
        (["zh-HK"], .zhHant),
        (["zh-MO"], .zhHant),
        (["zh-Hant-HK"], .zhHant),
        (["zh"], .zhHans),
        (["zh-CN"], .zhHans),
        (["zh-SG"], .zhHans),
        (["zh-Hans-HK"], .zhHans),
        (["yue-Hant-HK"], .zhHant),
        (["yue-Hans-CN"], .zhHans),
        (["en_US"], .en),
        (["zh_TW"], .zhHant),
        (["zh_HK"], .zhHant),
        (["zh_CN"], .zhHans),
        (["zh_Hant_TW"], .zhHant),
        (["ja_JP"], .ja),
    ] as [([String], AppLanguage)])
    func resolve(preferred: [String], expected: AppLanguage) {
        #expect(AppLanguage.resolve(preferredLanguages: preferred) == expected)
    }

    @Test("`.lproj` の名前から言語を作る")
    func initLocalization() {
        #expect(AppLanguage(localization: "ja") == .ja)
        #expect(AppLanguage(localization: "en") == .en)
        #expect(AppLanguage(localization: "zh-Hans") == .zhHans)
        #expect(AppLanguage(localization: "zh-Hant") == .zhHant)
        #expect(AppLanguage(localization: "fr") == nil)
        #expect(AppLanguage(localization: "zh") == nil)
    }

    @Test("コードの一覧")
    func codes() {
        #expect(AppLanguage.allCodes == ["ja", "en", "zh-Hans", "zh-Hant"])
    }

    @Test("書式・画面・並び順の locale")
    func locales() {
        #expect(AppLanguage.ja.formattingLocale.identifier == "ja_JP")
        #expect(AppLanguage.en.formattingLocale.identifier == "en_US")
        #expect(AppLanguage.zhHans.formattingLocale.identifier == "zh_CN")
        #expect(AppLanguage.zhHant.formattingLocale.identifier == "zh_TW")
        #expect(AppLanguage.ja.screenLocale.identifier == "ja_JP@hours=h23")
        #expect(AppLanguage.en.screenLocale.identifier == "en_US@hours=h23")
        #expect(AppLanguage.zhHans.screenLocale.identifier == "zh_CN@hours=h23")
        #expect(AppLanguage.zhHant.screenLocale.identifier == "zh_TW@hours=h23")
        #expect(AppLanguage.ja.collationLocale.identifier == "ja_JP")
        #expect(AppLanguage.en.collationLocale.identifier == "en_US")
        #expect(AppLanguage.zhHans.collationLocale.identifier == "zh_CN")
        #expect(AppLanguage.zhHant.collationLocale.identifier == "zh_TW")
    }
}
