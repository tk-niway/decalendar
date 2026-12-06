import Foundation
import Testing

/// ソースの走査。日本語の文字列リテラルが、訳される形(`String(localized:)` か、SwiftUI の部品にリテラルを直接渡す形)に
/// なっているかを調べる。標準の仕組みでも、`String` を渡すと黙って訳されないため、漏れをここで見つける。
struct LocalizationSourceScanTests {
    // MARK: - 走査の対象

    /// 走査するフォルダ(リポジトリの直下から)。
    static let directories = ["decalendar", "MCPShared", "decalendar-mcp"]

    /// 走査しないファイル(日本語のパターンや語の一覧を持つ)。
    static let excludedFiles: Set<String> = [
        "decalendar/Support/DateStyle.swift",
        "decalendar/Support/HolidayCalendarRule.swift",
    ]

    /// 走査しないフォルダ。
    static let excludedPrefixes: [String] = []

    static var repositoryRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
    }

    // MARK: - 実ファイルの走査

    @Test("日本語の文字列リテラルは、すべて訳される形になっている")
    func sourcesAreLocalized() throws {
        var violations: [String] = []
        for file in try Self.swiftFiles() {
            let source = try String(contentsOf: file.url, encoding: .utf8)
            for violation in LocalizationScanner.violations(in: source) {
                violations.append("\(file.relativePath):\(violation.line): \(violation.body)")
            }
        }
        #expect(violations.isEmpty, Comment(rawValue: "訳されない日本語のリテラル:\n" + violations.joined(separator: "\n")))
    }

    /// 同じキーを 2 か所以上で使うものは、訳し分けがいらないと人が確かめたもの(下の一覧)だけにする。
    /// 失敗したら、訳し分けがいるかを見て、いるなら片方を意味のキー(`String(localized: "menu.quit", defaultValue: "終了")`)にし、
    /// いらないなら一覧に足す。
    @Test("同じキーを使う所は、確かめた一覧にある")
    func sharedKeysAreReviewed() throws {
        var uses: [String: Set<String>] = [:]
        for file in try Self.swiftFiles() {
            let source = try String(contentsOf: file.url, encoding: .utf8)
            for literal in LocalizationScanner.keyLiterals(in: source) {
                uses[literal.key, default: []].insert("\(file.relativePath):\(literal.line)")
            }
        }
        let unreviewed = uses.filter { $0.value.count >= 2 && !Self.reviewedSharedKeys.contains($0.key) }
        let report = unreviewed.sorted { $0.key < $1.key }
            .map { "\($0.key)  ← \($0.value.sorted().joined(separator: ", "))" }.joined(separator: "\n")
        #expect(unreviewed.isEmpty, Comment(rawValue: "確かめていない共通のキー:\n" + report))
    }

    /// 同じ日本語を同じ訳でよいと確かめたキー。
    static let reviewedSharedKeys: Set<String> = [
        "%@ はほかのアプリで使われているため設定できません。",
        "この予定のみ",
        "これ以降すべて",
        "その他",
        "カレンダーで開く",
        "カレンダーへのアクセスが許可されていないため、AI は予定を読み書きできません。",
        "カレンダーへのアクセスを許可",
        "キャンセル",
        "コマンドをコピー",
        "システム設定を開く",
        "メニューバー",
        "主催者",
        "予定はありません",
        "今後の予定",
        "今月",
        "削除",
        "前の月",
        "参加者 %@ 人",
        "壁紙に戻す",
        "壁紙表示でボタンを表示",
        "最前面に表示",
        "次の月",
        "祝日",
        "自分",
        "表示するカレンダー",
        "変更を破棄しますか?",
        "編集を続ける",
        "言語",
        "予定が見つかりません",
        "カレンダーが見つかりません",
    ]

    private static func swiftFiles() throws -> [(url: URL, relativePath: String)] {
        let root = repositoryRoot
        var result: [(URL, String)] = []
        for directory in directories {
            let base = root.appendingPathComponent(directory)
            guard let enumerator = FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil) else { continue }
            for case let url as URL in enumerator where url.pathExtension == "swift" {
                let relative = String(url.path.dropFirst(root.path.count + 1))
                if excludedFiles.contains(relative) || excludedPrefixes.contains(where: relative.hasPrefix) { continue }
                result.append((url, relative))
            }
        }
        return result.sorted { $0.1 < $1.1 }
    }

    // MARK: - 走査そのものの確認

    @Test("走査の判定: 訳される形は通り、String になる形は失敗する", arguments: [
        (#"Text("日本")"#, 0),
        (#"Button("日本") { }"#, 0),
        (#".help("日本")"#, 0),
        (#"String(localized: "日本")"#, 0),
        (#"String(localized: "menu.quit", defaultValue: "終了")"#, 0),
        (#"String(localized: "menu.quit", defaultValue: "終了", comment: "メニュー")"#, 0),
        (#"let a = "日本""#, 1),
        (#"String(localized: "a") + "日本""#, 1),
        (#"Text("日本" + s)"#, 1),
        (#"Text(flag ? "あ" : "い")"#, 2),
        (#"x ? "\(a)（\(b)）" : y"#, 1),
        (#"String(localized: "x\("日本")")"#, 1),
        (#"// "日本""#, 0),
        (#"/* "日本" */ let a = 1"#, 0),
        ("Text(\"\"\"\n日本\n\"\"\")", 0),
        ("let a = \"\"\"\n日本\n\"\"\"", 1),
        (##"let a = #"日本\#(x)"#"##, 1),
        (#"let a = "日本" // l10n:keep"#, 0),
        ("// l10n:keep\nlet a = \"日本\"", 0),
        (#"Text("\(x)")"#, 0),
        (#"let a = "abc""#, 0),
        (#"Text(verbatim: "日本")"#, 1),
        (#"MyText("日本")"#, 1),
        (#"ContextText("日本")"#, 1),
        (#"foo.Text("日本")"#, 0),
        (#"x_Text("日本")"#, 1),
        (#"Text("\(Text(verbatim: "● ").foregroundStyle(c))\(t)（\(s)）")"#, 0),
        (#"let a = "（" + x"#, 1),
    ] as [(String, Int)])
    func scannerBehavior(source: String, expectedViolations: Int) {
        let found = LocalizationScanner.violations(in: source)
        #expect(found.count == expectedViolations, "\(source) → \(found.map(\.body))")
    }

    @Test("走査: 行番号と本文を返す")
    func scannerReportsLocation() {
        let found = LocalizationScanner.violations(in: "let a = 1\nlet b = \"日本\"\n")
        #expect(found.count == 1)
        #expect(found.first?.line == 2)
        #expect(found.first?.body == "日本")
    }

    @Test("キーの取り出し: 補間は %@ にそろえる。defaultValue と comment はキーにしない")
    func keyExtraction() {
        let keys = LocalizationScanner.keyLiterals(
            in: #"Text("日本\(a)語"); String(localized: "menu.quit", defaultValue: "終了", comment: "メニュー")"#)
        #expect(keys.map(\.key) == ["日本%@語"])
    }
}

/// 小さな字句の読み取り(Swift の文字列リテラルとコメントだけを見分ける)。
enum LocalizationScanner {
    struct Literal {
        let line: Int
        /// 補間を除いた本文。
        let body: String
        /// 補間を `%@` にした本文。
        let key: String
        /// 直前のコード(空白を除く。直前のリテラルは U+0001)。
        let before: String
        /// 直前のコード(空白を残す)。識別子の途中かを見るために使う。
        let rawBefore: String
        /// 直後の最初の文字(空白を除く)。
        let after: Character?
        /// 同じ行か直前の行に `// l10n:keep` がある。
        let isKept: Bool
    }

    struct Violation {
        let line: Int
        let body: String
    }

    /// 訳される所の始まり。
    static let translatedStarts = [
        "String(localized:",
        "Text(", "Button(", "Toggle(", "Label(", "Section(", "Picker(", "LabeledContent(", "TextField(",
        "Menu(", "Link(", "Stepper(",
        ".help(", ".navigationTitle(", ".accessibilityLabel(", ".accessibilityValue(", ".accessibilityHint(",
        ".alert(", ".confirmationDialog(",
        "defaultValue:", "comment:",
    ]

    static func violations(in source: String) -> [Violation] {
        literals(in: source).compactMap { literal in
            guard containsJapanese(literal.body), !literal.isKept else { return nil }
            let startsOK = translatedStarts.contains { start in
                guard literal.before.hasSuffix(start) else { return false }
                // 識別子の途中(`MyText(`、`ContextText(` など)は、訳される始まりではない。
                guard let first = start.first, first.isLetter else { return true }
                // 空白を残した直前のコードで、始まりの 1 文字目の前の文字を見る(始まりの中の空白は読み飛ばす)。
                var raw = Array(literal.rawBefore)
                for expected in start.reversed() {
                    while let last = raw.last, last.isWhitespace { raw.removeLast() }
                    guard raw.last == expected else { return true }
                    raw.removeLast()
                }
                guard let previous = raw.last else { return true }
                return !(previous.isLetter || previous.isNumber || previous == "_")
            }
            let endsOK = literal.after == ")" || literal.after == ","
            return startsOK && endsOK ? nil : Violation(line: literal.line, body: literal.body)
        }
    }

    /// 訳のキーになるリテラル(日本語を含み、訳される形で、defaultValue と comment ではないもの)。
    static func keyLiterals(in source: String) -> [Literal] {
        literals(in: source).filter { literal in
            containsJapanese(literal.body) && !literal.isKept
                && !literal.before.hasSuffix("defaultValue:") && !literal.before.hasSuffix("comment:")
                && !literal.before.hasSuffix("Text(verbatim:")
        }
    }

    static func containsJapanese(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            switch scalar.value {
            case 0x3000...0x303F, 0x3040...0x30FF, 0x4E00...0x9FFF, 0xFF00...0xFFEF: true
            default: false
            }
        }
    }

    // MARK: 字句の読み取り

    static func literals(in source: String) -> [Literal] {
        var reader = Reader(chars: Array(source))
        reader.readCode(untilClosingParen: false)
        return reader.literals
    }

    private struct Reader {
        let chars: [Character]
        var index = 0
        var line = 1
        var code = ""
        var rawCode = ""
        var literals: [Literal] = []
        /// `l10n:keep` のコメントがあった行。
        var keepLines: Set<Int> = []

        init(chars: [Character]) { self.chars = chars }

        /// コードを読む。`untilClosingParen` が true なら、深さ 0 の `)` の手前まで(補間の中)。
        mutating func readCode(untilClosingParen: Bool) {
            var depth = 0
            while index < chars.count {
                let c = chars[index]
                if c == "\n" { line += 1; index += 1; continue }
                if c == "/", peek(1) == "/" { skipLineComment(); continue }
                if c == "/", peek(1) == "*" { skipBlockComment(); continue }
                if c == "\"" || c == "#" {
                    if let hashes = rawStringHashes(), hashes.isString {
                        readString(hashes: hashes.count)
                        continue
                    }
                }
                if untilClosingParen {
                    if c == "(" { depth += 1 }
                    if c == ")" {
                        if depth == 0 { return }
                        depth -= 1
                    }
                }
                if !c.isWhitespace { code.append(c) }
                rawCode.append(c)
                index += 1
            }
        }

        /// `"` か `#"` の始まりなら、`#` の数を返す。
        private func rawStringHashes() -> (count: Int, isString: Bool)? {
            var i = index
            var count = 0
            while i < chars.count, chars[i] == "#" { count += 1; i += 1 }
            if i < chars.count, chars[i] == "\"" { return (count, true) }
            return nil
        }

        private func peek(_ offset: Int) -> Character? {
            index + offset < chars.count ? chars[index + offset] : nil
        }

        private mutating func skipLineComment() {
            let start = index
            while index < chars.count, chars[index] != "\n" { index += 1 }
            if String(chars[start..<index]).contains("l10n:keep") { keepLines.insert(line) }
        }

        private mutating func skipBlockComment() {
            index += 2
            var depth = 1
            while index < chars.count, depth > 0 {
                if chars[index] == "\n" { line += 1 }
                if chars[index] == "/", peek(1) == "*" { depth += 1; index += 2; continue }
                if chars[index] == "*", peek(1) == "/" { depth -= 1; index += 2; continue }
                index += 1
            }
        }

        private mutating func readString(hashes: Int) {
            let startLine = line
            let before = String(code.suffix(80))
            let rawBefore = String(rawCode.suffix(160))
            index += hashes
            var quotes = 1
            if peek(0) == "\"", peek(1) == "\"", peek(2) == "\"" { quotes = 3 }
            index += quotes
            let terminator = String(repeating: "\"", count: quotes) + String(repeating: "#", count: hashes)
            let escape = "\\" + String(repeating: "#", count: hashes)
            var body = ""
            var key = ""
            while index < chars.count {
                if hasPrefix(terminator) { index += terminator.count; break }
                if hasPrefix(escape) {
                    let escapeLength = escape.count
                    if peek(escapeLength) == "(" {
                        index += escapeLength + 1
                        let savedCode = code
                        let savedRaw = rawCode
                        code = ""
                        rawCode = ""
                        readCode(untilClosingParen: true)
                        code = savedCode
                        rawCode = savedRaw
                        index += 1  // `)`
                        key += "%@"
                        continue
                    }
                    // 通常のエスケープ(`\n`、`\"` など)は、エスケープされた文字を本文に入れる。
                    if let next = peek(escapeLength) {
                        body.append(next); key.append(next)
                        if next == "\n" { line += 1 }
                    }
                    index += escapeLength + 1
                    continue
                }
                let c = chars[index]
                if c == "\n" { line += 1 }
                body.append(c); key.append(c)
                index += 1
            }
            let after = nextNonWhitespace()
            let kept = keepLines.contains(startLine) || keepLines.contains(startLine - 1) || hasKeepComment(onLine: startLine)
            literals.append(Literal(line: startLine, body: body, key: key, before: before, rawBefore: rawBefore, after: after, isKept: kept))
            code.append("\u{1}")
            rawCode.append("\u{1}")
        }

        private func hasPrefix(_ s: String) -> Bool {
            let target = Array(s)
            guard index + target.count <= chars.count else { return false }
            for (offset, c) in target.enumerated() where chars[index + offset] != c { return false }
            return true
        }

        private func nextNonWhitespace() -> Character? {
            var i = index
            while i < chars.count {
                if !chars[i].isWhitespace { return chars[i] }
                i += 1
            }
            return nil
        }

        /// リテラルの後ろ(同じ行の終わりまで)に `// l10n:keep` があるか。
        private func hasKeepComment(onLine line: Int) -> Bool {
            var i = index
            while i < chars.count, chars[i] != "\n" {
                if chars[i] == "/", i + 1 < chars.count, chars[i + 1] == "/" {
                    var j = i
                    while j < chars.count, chars[j] != "\n" { j += 1 }
                    return String(chars[i..<j]).contains("l10n:keep")
                }
                i += 1
            }
            return false
        }
    }
}
