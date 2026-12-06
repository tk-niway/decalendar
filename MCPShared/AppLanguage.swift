import Foundation

/// 表示の言語。
nonisolated enum AppLanguage: String, CaseIterable, Sendable {
    case ja
    case en
    case zhHans = "zh-Hans"
    case zhHant = "zh-Hant"

    /// `.lproj` の名前と、`AppleLanguages` に書くコード(rawValue と同じ)。
    var code: String { rawValue }

    /// 4 つの言語のコード。
    static var allCodes: [String] { allCases.map(\.code) }

    /// `.lproj` の名前から。知らない名前は nil。
    init?(localization: String) {
        self.init(rawValue: localization)
    }

    /// 優先する言語の順から、macOS と同じ規則で選ぶ。当たらなければ .en。
    static func resolve(preferredLanguages: [String]) -> AppLanguage {
        // `en_US`、`zh_TW` のような `_` 区切りも、macOS と同じく `en-US`、`zh-TW` として扱う。
        let normalized = preferredLanguages.map { $0.replacingOccurrences(of: "_", with: "-") }
        let matched = Bundle.preferredLocalizations(from: allCodes, forPreferences: normalized)
        return matched.first.flatMap(AppLanguage.init(localization:)) ?? .en
    }
}

/// アプリとヘルパーで共有する設定のキー。
nonisolated enum LanguageDefaults {
    static let appBundleIdentifier = "jp.co.woube.decalendar"
    /// アプリが起動のたびに書く、表示の言語のコード。
    static let displayLanguageKey = "displayLanguage"
    static let appleLanguagesKey = "AppleLanguages"
}
