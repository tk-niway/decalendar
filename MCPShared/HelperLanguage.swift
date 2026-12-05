import Foundation

/// `decalendar-mcp` が AI に返す文の言語を選ぶ。
///
/// アプリは起動のたびに、そのときの表示の言語(`displayLanguage`)をアプリのドメインに書く。
/// ヘルパーは、文を作るたびにそれを読み、その言語の `.lproj` を明示して文を引く
/// (`Bundle.main` の言語は、アプリのドメインの `AppleLanguages` で決まる「次に起動したときの言語」なので使わない)。
nonisolated enum HelperLanguage {
    /// 設定を読む関数(キーを受け取って、値を返す)。
    typealias Reader = @Sendable (String) -> Any?

    /// 本番の読み方。`UserDefaults(suiteName:)` は、自分のバンドル ID を渡すと nil になるので、`CFPreferences` で読む。
    static func preferenceReader(domain: String) -> Reader {
        { key in
            CFPreferencesAppSynchronize(domain as CFString)
            return CFPreferencesCopyAppValue(key as CFString, domain as CFString)
        }
    }

    /// 設定の値(言語コード)。4 つのどれかのときだけ返す。
    static func preferenceValue(read: Reader) -> AppLanguage? {
        guard let text = read(LanguageDefaults.displayLanguageKey) as? String else { return nil }
        return AppLanguage(localization: text)
    }

    /// 文を引く Bundle。値がない、知らない値、`.lproj` がないときは、`main`(アプリ本体)。
    static func messageBundle(read: Reader, main: Bundle = .main) -> Bundle {
        guard let language = preferenceValue(read: read),
              let url = main.url(forResource: language.code, withExtension: "lproj"),
              let bundle = Bundle(url: url)
        else { return main }
        return bundle
    }
}
