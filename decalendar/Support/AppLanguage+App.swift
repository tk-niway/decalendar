import Foundation

extension AppLanguage {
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
