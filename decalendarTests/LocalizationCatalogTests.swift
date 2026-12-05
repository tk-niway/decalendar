import Foundation
import Testing

/// 文字列カタログ(`Localizable.xcstrings` と `InfoPlist.xcstrings`)の確認。
struct LocalizationCatalogTests {
    private static let languages = ["ja", "en", "zh-Hans", "zh-Hant"]

    private static var root: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }

    private struct Entry {
        let key: String
        let json: [String: Any]
        var shouldTranslate: Bool { json["shouldTranslate"] as? Bool != false }
        var isStale: Bool { json["extractionState"] as? String == "stale" }
        var localizations: [String: Any] { json["localizations"] as? [String: Any] ?? [:] }
    }

    private static func load(_ name: String) throws -> [Entry] {
        let url = root.appendingPathComponent("decalendar").appendingPathComponent(name)
        let data = try Data(contentsOf: url)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(object["sourceLanguage"] as? String == "ja", "\(name) の原文の言語は ja")
        let strings = try #require(object["strings"] as? [String: Any])
        return strings.keys.sorted().compactMap { key in
            (strings[key] as? [String: Any]).map { Entry(key: key, json: $0) }
        }
    }

    /// 言語ごとの値(複数形は、すべての形)。訳されていない(state が translated でない、値がない)ものがあれば nil を含む。
    private static func values(_ entry: Entry, language: String) -> [String?] {
        guard let localization = entry.localizations[language] as? [String: Any] else { return [nil] }
        if let unit = localization["stringUnit"] as? [String: Any] { return [translated(unit)] }
        if let variations = localization["variations"] as? [String: Any] {
            var result: [String?] = []
            for (_, forms) in variations {
                for (_, form) in (forms as? [String: Any] ?? [:]) {
                    let unit = (form as? [String: Any])?["stringUnit"] as? [String: Any]
                    result.append(unit.flatMap { translated($0) })
                }
            }
            return result.isEmpty ? [nil] : result
        }
        return [nil]
    }

    private static func translated(_ unit: [String: Any]) -> String? {
        guard unit["state"] as? String == "translated", let value = unit["value"] as? String else { return nil }
        return value
    }

    private nonisolated static let catalogs = ["Localizable.xcstrings", "InfoPlist.xcstrings"]

    // MARK: - 網羅

    @Test("すべてのキーで、4 言語が translated である", arguments: catalogs)
    func allLanguagesTranslated(name: String) throws {
        var problems: [String] = []
        for entry in try Self.load(name) where entry.shouldTranslate {
            for language in Self.languages where Self.values(entry, language: language).contains(where: { $0 == nil }) {
                problems.append("\(entry.key) [\(language)]")
            }
        }
        #expect(problems.isEmpty, Comment(rawValue: "訳のないキー:\n" + problems.joined(separator: "\n")))
    }

    @Test("stale のキーがない", arguments: catalogs)
    func noStaleKeys(name: String) throws {
        let stale = try Self.load(name).filter(\.isStale).map(\.key)
        #expect(stale.isEmpty, "stale: \(stale)")
    }

    @Test("ja の値は、キーと同じ(意味のキーは除く)", arguments: ["Localizable.xcstrings"])
    func japaneseValueEqualsKey(name: String) throws {
        var problems: [String] = []
        for entry in try Self.load(name) where entry.shouldTranslate {
            if Self.isSemanticKey(entry.key) { continue }
            // 位置の指定(%1$@)は、同じ並びのときは % に直して比べる。
            if Self.values(entry, language: "ja").map({ $0.map { Self.removingPositions($0) } }) != [entry.key] { problems.append(entry.key) }
        }
        #expect(problems.isEmpty, Comment(rawValue: "ja の値がキーと違う:\n" + problems.joined(separator: "\n")))
    }

    private static func removingPositions(_ text: String) -> String {
        text.replacingOccurrences(of: #"%\d+\$"#, with: "%", options: .regularExpression)
    }

    /// 意味のキー(英小文字と `.` だけ。例: `menu.quit`)。
    private static func isSemanticKey(_ key: String) -> Bool {
        !key.isEmpty && key.allSatisfy { ($0 >= "a" && $0 <= "z") || $0 == "." }
    }

    // MARK: - 書式指定子

    /// 書式指定子の種類(`%lld` と `%d` は同じ種類にする)の並び。
    private static func specifiers(_ text: String) -> [String] {
        let pattern = #"%(?:\d+\$)?[-+ #0]*\d*(?:\.\d+)?(ll|l|h|hh|q|z|t|j)?([@dDiuUxXoOfFeEgGaAcCsSp])"#
        let regex = try! NSRegularExpression(pattern: pattern)
        var result: [String] = []
        let nsText = text as NSString
        var searchStart = 0
        // `%%` は書式指定子ではない。
        while searchStart < nsText.length {
            let range = NSRange(location: searchStart, length: nsText.length - searchStart)
            guard let match = regex.firstMatch(in: text, range: range) else { break }
            if match.range.location > 0, nsText.substring(with: NSRange(location: match.range.location - 1, length: 1)) == "%" {
                searchStart = match.range.location + 1
                continue
            }
            var kind = nsText.substring(with: match.range(at: 2))
            if kind == "D" || kind == "i" { kind = "d" }
            result.append(kind)
            searchStart = match.range.location + match.range.length
        }
        return result
    }

    @Test("訳の書式指定子は、キーと数と種類が同じ(位置の指定は並べ替えてよい)")
    func formatSpecifiersMatch() throws {
        var problems: [String] = []
        for entry in try Self.load("Localizable.xcstrings") where entry.shouldTranslate {
            let expected = Self.isSemanticKey(entry.key)
                ? Self.specifiers((Self.values(entry, language: "ja").first ?? nil) ?? "").sorted()
                : Self.specifiers(entry.key).sorted()
            for language in Self.languages {
                for case let value? in Self.values(entry, language: language)
                where Self.specifiers(value).sorted() != expected {
                    problems.append("\(entry.key) [\(language)] \(value)")
                }
            }
        }
        #expect(problems.isEmpty, Comment(rawValue: "書式指定子が合わない:\n" + problems.joined(separator: "\n")))
    }

    @Test("複数の引数がある訳は、位置の指定(%1$@ など)を使う", arguments: ["Localizable.xcstrings"])
    func multipleArgumentsArePositional(name: String) throws {
        var problems: [String] = []
        for entry in try Self.load(name) where entry.shouldTranslate && !Self.isSemanticKey(entry.key) {
            guard Self.specifiers(entry.key).count >= 2 else { continue }
            for language in ["en", "zh-Hans", "zh-Hant"] {
                for case let value? in Self.values(entry, language: language) where !value.contains("$") {
                    problems.append("\(entry.key) [\(language)] \(value)")
                }
            }
        }
        #expect(problems.isEmpty, Comment(rawValue: "位置の指定がない:\n" + problems.joined(separator: "\n")))
    }

    // MARK: - 中国語の句読点

    @Test("中国語の訳は、句読点とかっこが全角(, ? : ! ; ( ) がない)。書式指定子、時刻、日時の例の中は除く", arguments: ["Localizable.xcstrings", "InfoPlist.xcstrings"])
    func chinesePunctuationIsFullWidth(name: String) throws {
        let ignored = [
            #"%(\d+\$)?[-+ 0#]*\d*(\.\d+)?(ll|l|h)?[@dsfuxXc]"#,
            #"\d{4}-\d{2}-\d{2}T[\d:+\-]+"#,
            #"\d:\d"#,
            #"https?://\S+"#,
        ]
        var problems: [String] = []
        for entry in try Self.load(name) where entry.shouldTranslate {
            for language in ["zh-Hans", "zh-Hant"] {
                for case var value? in Self.values(entry, language: language) {
                    for pattern in ignored {
                        value = value.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
                    }
                    if value.contains(where: { ",?:!;()".contains($0) }) {
                        problems.append("\(entry.key) [\(language)] \(value)")
                    }
                }
            }
        }
        #expect(problems.isEmpty, Comment(rawValue: "半角の句読点・かっこがある:\n" + problems.joined(separator: "\n")))
    }

    // MARK: - 文字の種類

    private static func hasJapanese(_ text: String) -> Bool {
        text.unicodeScalars.contains {
            switch $0.value {
            case 0x3000...0x303F, 0x3040...0x30FF, 0x4E00...0x9FFF, 0xFF00...0xFFEF: true
            default: false
            }
        }
    }

    private static func hasKana(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) }
    }

    @Test("英語の訳に日本語の文字がない", arguments: catalogs)
    func englishHasNoJapanese(name: String) throws {
        var problems: [String] = []
        for entry in try Self.load(name) where entry.shouldTranslate {
            for case let value? in Self.values(entry, language: "en") where Self.hasJapanese(value) {
                problems.append("\(entry.key): \(value)")
            }
        }
        #expect(problems.isEmpty, "\(problems)")
    }

    @Test("中国語の訳にかながない", arguments: catalogs)
    func chineseHasNoKana(name: String) throws {
        var problems: [String] = []
        for entry in try Self.load(name) where entry.shouldTranslate {
            for language in ["zh-Hans", "zh-Hant"] {
                for case let value? in Self.values(entry, language: language) where Self.hasKana(value) {
                    problems.append("\(entry.key) [\(language)]: \(value)")
                }
            }
        }
        #expect(problems.isEmpty, "\(problems)")
    }

    // MARK: - 長さ

    /// 設定画面の説明文(footer)のキー。1 行に収めるため、英語は 60 文字以内、中国語は 30 文字以内にする。
    static let footerKeys = [
        "どのアプリからでも、このキーで最前面に表示します。",
        "言語の変更は、アプリの再起動の後に反映されます。",
        "自動ダウンロードしたものは、次の終了時に入れます。",
        "0% では文字だけを壁紙の上に表示します。",
        "80〜160% の範囲で変えます。",
        "オフでも、最前面に表示したときは出ます。",
        "祝日は、日付の色と祝日名だけを切り替えます。",
        "表示するカレンダーは「カレンダー」で選びます。",
        "会議 URL は Zoom、Meet、Teams、Webex が対象です。",
        "今日から何日分の予定を表示するかを選びます。",
        "予定の内容が AI のサービスやほかのアプリに渡ります。",
        "読み取りは、予定を探すために常に許可します。",
        "この場所で登録します。移したら登録し直してください。",
    ]

    @Test("設定画面の説明文は、1 行に収まる長さである")
    func footerLengths() throws {
        let entries = Dictionary(uniqueKeysWithValues: try Self.load("Localizable.xcstrings").map { ($0.key, $0) })
        for key in Self.footerKeys {
            guard let entry = entries[key] else { continue }
            for case let value? in Self.values(entry, language: "en") {
                #expect(value.count <= 60, "英語 \(value.count) 文字: \(value)")
            }
            for language in ["zh-Hans", "zh-Hant"] {
                for case let value? in Self.values(entry, language: language) {
                    #expect(value.count <= 30, "\(language) \(value.count) 文字: \(value)")
                }
            }
        }
    }
}
