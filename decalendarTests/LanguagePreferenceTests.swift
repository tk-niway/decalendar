import Foundation
import Testing
@testable import decalendar

/// 言語の設定の読み書き。本物のアプリのドメイン(jp.co.woube.decalendar)は書き換えず、一時のドメインを使う。
struct LanguagePreferenceTests {
    /// 一時のドメインを作って、`body` を実行し、最後に消す。
    private func withPreference(_ body: (LanguagePreference, UserDefaults, String) throws -> Void) rethrows {
        let domain = "jp.co.woube.decalendar.test.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        try body(LanguagePreference(defaults: defaults, domain: domain), defaults, domain)
    }

    private let key = LanguageDefaults.appleLanguagesKey

    // MARK: - 読む

    @Test("値がないときは、システムと同じ")
    func noValue() {
        withPreference { preference, _, _ in
            #expect(preference.setting == .system)
        }
    }

    @Test("保存してある値から、言語を選ぶ", arguments: [
        (["ja"], LanguageSetting.language(.ja)),
        (["ja-JP"], .language(.ja)),
        (["en"], .language(.en)),
        (["en-GB"], .language(.en)),
        (["zh-Hans"], .language(.zhHans)),
        (["zh-Hant-TW"], .language(.zhHant)),
        (["zh-HK"], .language(.zhHant)),
        (["zh-CN"], .language(.zhHans)),
        (["fr", "ja"], .language(.ja)),
        (["yue-Hant-HK"], .language(.zhHant)),
        (["en_US"], .language(.en)),
        (["zh_TW"], .language(.zhHant)),
        (["zh_CN"], .language(.zhHans)),
        (["zh_Hant_HK"], .language(.zhHant)),
        (["ja_JP"], .language(.ja)),
        (["fr_FR", "zh_TW"], .language(.zhHant)),
        (["fr"], .system),
        (["fr", "de"], .system),
        ([], .system),
    ] as [([String], LanguageSetting)])
    func readArray(languages: [String], expected: LanguageSetting) {
        withPreference { preference, defaults, _ in
            defaults.set(languages, forKey: key)
            #expect(preference.setting == expected)
        }
    }

    @Test("引数のドメイン(-AppleLanguages)は、設定として読まない")
    func argumentDomainIsNotASetting() {
        // テストのホストは `-AppleLanguages (ja)` を引数で受け取っている(スキームの TestAction)。
        // 引数の値は UserDefaults から見えるが、アプリのドメインには保存されていないので、設定にはならない。
        withPreference { preference, defaults, _ in
            #expect(defaults.stringArray(forKey: key) == ["ja"])
            #expect(preference.setting == .system)
            preference.removeUnsupportedValue()
            #expect(defaults.stringArray(forKey: key) == ["ja"])
        }
    }

    // MARK: - 書く

    @Test("言語を選ぶと [コード] を書く", arguments: AppLanguage.allCases)
    func writeLanguage(language: AppLanguage) {
        withPreference { preference, defaults, domain in
            preference.set(.language(language))
            #expect(defaults.persistentDomain(forName: domain)?[key] as? [String] == [language.code])
            #expect(preference.setting == .language(language))
        }
    }

    @Test("システムと同じを選ぶと、値を消す")
    func writeSystem() {
        withPreference { preference, defaults, domain in
            preference.set(.language(.en))
            preference.set(.system)
            #expect(defaults.persistentDomain(forName: domain)?[key] == nil)
            #expect(preference.setting == .system)
        }
    }

    @Test("言語の一覧は、システムと同じ + 4 つ")
    func allCases() {
        #expect(LanguageSetting.allCases == [.system, .language(.ja), .language(.en), .language(.zhHans), .language(.zhHant)])
    }

    // MARK: - 4 つのどれにも当たらない値を消す

    @Test("4 つのどれにも当たらない値は消し、当たる値は残す")
    func removeUnsupportedValue() {
        withPreference { preference, defaults, domain in
            func stored() -> Any? { defaults.persistentDomain(forName: domain)?[key] }

            defaults.set(["fr"], forKey: key)
            preference.removeUnsupportedValue()
            #expect(stored() == nil)

            defaults.set(["fr", "ja"], forKey: key)
            preference.removeUnsupportedValue()
            #expect(stored() as? [String] == ["fr", "ja"])

            defaults.set(["en"], forKey: key)
            preference.removeUnsupportedValue()
            #expect(stored() as? [String] == ["en"])

            // システム設定が書く地域付きの値、`_` 区切りの値は、書き直さず消さない。
            for value in [["zh-Hant-HK"], ["en-GB"], ["en_US"], ["zh_TW"]] {
                defaults.set(value, forKey: key)
                preference.removeUnsupportedValue()
                #expect(stored() as? [String] == value)
            }

            // 配列でない値は、UserDefaults が `AppleLanguages` に書くことを受け付けないので、ここでは作れない。
            defaults.set([""], forKey: key)
            preference.removeUnsupportedValue()
            #expect(stored() == nil)

            preference.removeUnsupportedValue()  // 値がなくても何も起きない
            #expect(stored() == nil)
        }
    }

    // MARK: - 再起動の後の言語

    @Test("特定の言語を選んでいるときは、その言語")
    func afterRestartSpecific() {
        withPreference { preference, _, _ in
            preference.set(.language(.zhHant))
            #expect(preference.languageAfterRestart(globalPreferredLanguages: ["ja-JP"]) == .zhHant)
        }
    }

    @Test("システムと同じのときは、全体の優先する言語で決める", arguments: [
        (["ja-JP", "en-JP"], AppLanguage.ja),
        (["fr-FR", "de-DE"], .en),
        (["zh-HK", "en"], .zhHant),
        (["fr-FR", "zh-Hans-CN"], .zhHans),
        ([], .en),
    ] as [([String], AppLanguage)])
    func afterRestartSystem(global: [String], expected: AppLanguage) {
        withPreference { preference, _, _ in
            #expect(preference.languageAfterRestart(globalPreferredLanguages: global) == expected)
        }
    }

    @Test("全体の優先する言語は、空でなければ読める")
    func globalPreferredLanguages() {
        // macOS の優先する言語は、少なくとも 1 つある。
        #expect(!LanguagePreference.globalPreferredLanguages().isEmpty)
    }
}
