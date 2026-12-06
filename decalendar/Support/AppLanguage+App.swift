import Foundation

nonisolated extension AppLanguage {
    /// 起動時に macOS が決めた表示の言語(Bundle.main の言語)。
    static let current: AppLanguage = {
        Bundle.main.preferredLocalizations.first.flatMap(AppLanguage.init(localization:)) ?? .en
    }()

    /// 書式の locale(ja_JP / en_US / zh_CN / zh_TW)。
    var formattingLocale: Locale {
        switch self {
        case .ja: Locale(identifier: "ja_JP")
        case .en: Locale(identifier: "en_US")
        case .zhHans: Locale(identifier: "zh_CN")
        case .zhHant: Locale(identifier: "zh_TW")
        }
    }

    /// 画面の環境の locale(24 時間表記。ja_JP@hours=h23 など)。
    var screenLocale: Locale {
        Locale(identifier: formattingLocale.identifier + "@hours=h23")
    }

    /// 名前の並び順の locale(日本語は ja_JP、ほかは formattingLocale)。
    var collationLocale: Locale {
        switch self {
        case .ja: Locale(identifier: "ja_JP")
        default: formattingLocale
        }
    }
}

nonisolated extension AppLanguage {
    /// カレンダーの一覧とアカウントの並び。日本語は今と同じ(`String` の `<`)、
    /// ほかの言語は、その言語の辞書順(`compare` の locale)。
    static func listPrecedes(_ lhs: String, _ rhs: String, language: AppLanguage = .current) -> Bool {
        guard language != .ja else { return lhs < rhs }
        return lhs.compare(rhs, options: [], range: nil, locale: language.collationLocale) == .orderedAscending
    }

    /// カレンダーの一覧の並び(アカウント → 名前)。
    static func calendarListPrecedes(
        _ lhs: (source: String, title: String), _ rhs: (source: String, title: String), language: AppLanguage = .current
    ) -> Bool {
        if lhs.source != rhs.source { return listPrecedes(lhs.source, rhs.source, language: language) }
        return listPrecedes(lhs.title, rhs.title, language: language)
    }
}

/// 設定画面の「言語」の値。
enum LanguageSetting: Hashable, CaseIterable {
    /// システムと同じ(`AppleLanguages` を持たない)。
    case system
    case language(AppLanguage)

    static let allCases: [LanguageSetting] = [
        .system, .language(.ja), .language(.en), .language(.zhHans), .language(.zhHant),
    ]
}

/// 言語の設定の読み書き。保存先は、アプリのドメインの `AppleLanguages`
/// (システム設定の「言語と地域」→「アプリケーション」でアプリごとに選ぶ言語と同じ所)。
struct LanguagePreference {
    let defaults: UserDefaults
    let domain: String

    init(
        defaults: UserDefaults = .standard,
        domain: String = Bundle.main.bundleIdentifier ?? LanguageDefaults.appBundleIdentifier
    ) {
        self.defaults = defaults
        self.domain = domain
    }

    /// 保存してある値。引数(Xcode のスキームの「App Language」が渡す `-AppleLanguages`)は設定として読まないため、
    /// アプリのドメインに保存された値だけを見る。
    private var storedValue: Any? {
        defaults.persistentDomain(forName: domain)?[LanguageDefaults.appleLanguagesKey]
    }

    /// 保存してある配列。配列でない、空のときは nil。
    private var storedLanguages: [String]? {
        guard let languages = storedValue as? [String], !languages.isEmpty else { return nil }
        return languages
    }

    /// 配列のどれかが 4 つの言語(言語コードが ja、en、zh、yue)に当たるか。
    private static func matchesSupported(_ languages: [String]) -> Bool {
        languages.contains { language in
            let code = language.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map { $0.lowercased() } ?? ""
            return ["ja", "en", "zh", "yue"].contains(code)
        }
    }

    /// 言語の設定。値がない、4 つのどれにも当たらない、壊れている(配列でない、空)ときは「システムと同じ」。
    /// 当たるときは、macOS と同じ規則で選んだ言語(例: `["fr", "ja"]` は日本語)。
    var setting: LanguageSetting {
        guard let languages = storedLanguages, Self.matchesSupported(languages) else { return .system }
        return .language(AppLanguage.resolve(preferredLanguages: languages))
    }

    /// 保存する。「システムと同じ」は、値を消す。
    func set(_ setting: LanguageSetting) {
        switch setting {
        case .system:
            defaults.removeObject(forKey: LanguageDefaults.appleLanguagesKey)
        case .language(let language):
            defaults.set([language.code], forKey: LanguageDefaults.appleLanguagesKey)
        }
    }

    /// 4 つのどれにも当たらない値(`["fr"]` など)が残っていれば消す。起動時に呼ぶ。
    /// 4 つのどれかを含む値(`["fr", "ja"]` など)は、macOS と同じく当たった言語として扱うので消さない。
    func removeUnsupportedValue() {
        guard storedValue != nil, setting == .system else { return }
        defaults.removeObject(forKey: LanguageDefaults.appleLanguagesKey)
    }

    /// 再起動の後の言語。「システムと同じ」のときは、全体の優先する言語で決める。
    func languageAfterRestart(globalPreferredLanguages: [String]) -> AppLanguage {
        switch setting {
        case .language(let language): language
        case .system: AppLanguage.resolve(preferredLanguages: globalPreferredLanguages)
        }
    }

    /// 全体(アプリのドメインを除く)の優先する言語。`Locale.preferredLanguages` は、
    /// アプリのドメインの値に変わってしまうので使わない。
    static func globalPreferredLanguages() -> [String] {
        let value = CFPreferencesCopyValue(
            LanguageDefaults.appleLanguagesKey as CFString,
            kCFPreferencesAnyApplication,
            kCFPreferencesCurrentUser,
            kCFPreferencesAnyHost
        )
        return value as? [String] ?? []
    }
}
