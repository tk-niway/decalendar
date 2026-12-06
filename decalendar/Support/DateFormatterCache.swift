import Foundation

/// `DateUtil` の書式を使い回すための入れ物。画面を使わない値型。
/// タイムゾーンが同じ間は同じ `DateFormatter` を返し、変わったら全部を捨てて作り直す。
struct DateFormatterCache {
    private var formatters: [String: DateFormatter] = [:]
    private var timeZone: TimeZone?

    /// `DateFormatter` を作った回数(テスト用)。
    private(set) var buildCount = 0

    /// `pattern` と `language` の書式。`calendar` のタイムゾーンを `formatter.timeZone` にも入れる。
    mutating func formatter(_ pattern: String, language: AppLanguage, calendar: Calendar) -> DateFormatter {
        if calendar.timeZone != timeZone {
            formatters = [:]
            timeZone = calendar.timeZone
        }
        let key = "\(language.code)|\(pattern)"
        if let cached = formatters[key] { return cached }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = DateStyle.for(language).locale
        formatter.dateFormat = pattern
        formatters[key] = formatter
        buildCount += 1
        return formatter
    }
}
