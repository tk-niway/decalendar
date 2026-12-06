import Foundation
import Testing
@testable import decalendar

struct NoteTextTests {
    @Test("タグを取り除き、リンクの URL は文字として残す")
    func linkKeepsURL() {
        let html = "<u><u><a href=\"https://teams.microsoft.com/l/meetup-join/x\">https://teams.microsoft.com/l/meetup-join/x</a></u></u>"
        #expect(NoteText.plain(html) == "https://teams.microsoft.com/l/meetup-join/x")
    }

    @Test("br と段落の終わりは改行になる", arguments: [
        ("1行目<br>2行目", "1行目\n2行目"),
        ("1行目<br/>2行目", "1行目\n2行目"),
        ("1行目<BR />2行目", "1行目\n2行目"),
        ("<p>1行目</p><p>2行目</p>", "1行目\n2行目"),
        ("<div>1行目</div><div>2行目</div>", "1行目\n2行目"),
        ("<ul><li>A</li><li>B</li></ul>", "A\nB"),
    ])
    func lineBreaks(html: String, expected: String) {
        #expect(NoteText.plain(html) == expected)
    }

    @Test("実体参照を戻す", arguments: [
        ("<b>a &amp; b</b>", "a & b"),
        ("<b>&lt;tag&gt;</b>", "<tag>"),
        ("<b>&quot;q&quot; &#39;s&#39; &#x27;h&#x27;</b>", "\"q\" 's' 'h'"),
        ("<b>a&nbsp;b</b>", "a b"),
        ("<b>&amp;lt;</b>", "&lt;"),          // 二重に戻さない
        ("<b>AT&T &unknown; x</b>", "AT&T &unknown; x"),
    ])
    func entities(html: String, expected: String) {
        #expect(NoteText.plain(html) == expected)
    }

    @Test("連続する空行は詰め、前後の空白は除く")
    func collapsesBlankLines() {
        #expect(NoteText.plain("<p>a</p><br><br><br><br><p>b</p>") == "a\n\nb")
        #expect(NoteText.plain("  <p> a </p>  ") == "a")
    }

    @Test("HTML の中のソースの改行は空白になる")
    func sourceNewlines() {
        #expect(NoteText.plain("<p>a\n   b</p>") == "a b")
    }

    @Test("HTML らしくない普通の文字は変えない", arguments: [
        "a < b",
        "a < b && c > d",
        "1 <2> 3",
        "  前後の空白もそのまま\n\n\n3 行",
        "A & B &amp; C",
        "",
    ])
    func plainTextUnchanged(text: String) {
        #expect(NoteText.isHTML(text) == false)
        #expect(NoteText.plain(text) == text)
    }

    @Test("タグだけなら空になる")
    func onlyTags() {
        #expect(NoteText.plain("<p></p><br>") == "")
    }
}

// MARK: - 長いメモの変換時間と、結果が変わっていないことの照合

/// 変更前の `NoteText.plain`(正規表現をそのまま使うもの)。今の実装と結果が同じことを照合するために写してある。
private func referencePlain(_ text: String) -> String {
    guard NoteText.isHTML(text) else { return text }
    var result = text.replacingOccurrences(of: "\r\n", with: "\n")
    for tag in ["script", "style", "head"] {
        result = result.replacingOccurrences(
            of: "<\(tag)[^>]*>[\\s\\S]*?</\(tag)\\s*>", with: "", options: [.regularExpression, .caseInsensitive]
        )
    }
    result = result.replacingOccurrences(of: "\\s*\n\\s*", with: " ", options: .regularExpression)
    result = result.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
    result = result.replacingOccurrences(
        of: "</(p|div|li|tr|h[1-6]|ul|ol|table|blockquote|pre)\\s*>", with: "\n", options: [.regularExpression, .caseInsensitive]
    )
    result = result.replacingOccurrences(of: "</?[A-Za-z!][^<>]*>", with: "", options: .regularExpression)
    result = referenceDecodeEntities(result)
    result = result.replacingOccurrences(of: "[ \t]+\n", with: "\n", options: .regularExpression)
    result = result.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
    return result.trimmingCharacters(in: .whitespacesAndNewlines)
}

private func referenceDecodeEntities(_ text: String) -> String {
    let named: [String: String] = [
        "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "ensp": " ", "emsp": " ",
        "copy": "©", "reg": "®", "hellip": "…", "ndash": "–", "mdash": "—",
    ]
    func decode(_ name: String) -> String? {
        if name == "amp" { return "&" }
        if let value = named[name] { return value }
        guard name.hasPrefix("#") else { return nil }
        let digits = name.dropFirst()
        let code: UInt32?
        if digits.hasPrefix("x") || digits.hasPrefix("X") {
            code = UInt32(digits.dropFirst(), radix: 16)
        } else {
            code = UInt32(digits)
        }
        return code.flatMap(Unicode.Scalar.init).map { String(Character($0)) }
    }
    guard text.contains("&") else { return text }
    var result = ""
    var rest = Substring(text)
    while let ampersand = rest.firstIndex(of: "&") {
        result += rest[..<ampersand]
        let afterAmpersand = rest[rest.index(after: ampersand)...]
        if let semicolon = afterAmpersand.prefix(10).firstIndex(of: ";"),
           let decoded = decode(String(afterAmpersand[..<semicolon])) {
            result += decoded
            rest = afterAmpersand[afterAmpersand.index(after: semicolon)...]
        } else {
            result += "&"
            rest = afterAmpersand
        }
    }
    return result + rest
}

/// 決まった種の乱数(`SystemRandomNumberGenerator` は毎回変わるので使わない)。
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

struct NoteTextPerformanceTests {
    /// 変換が走り(`conversionCount` が増え)、1 秒以内に終わること。
    private func expectFast(_ html: String, _ name: String) {
        #expect(NoteText.isHTML(html), "\(name): HTML として扱われる入力のはず")
        let before = NoteText.conversionCount
        let clock = ContinuousClock()
        let elapsed = clock.measure { _ = NoteText.plain(html) }
        #expect(NoteText.conversionCount == before + 1, "\(name): 変換が走るはず")
        #expect(elapsed < .seconds(1), "\(name): \(elapsed) かかった")
    }

    @Test("閉じタグのない script が 2 万個あっても、1 秒以内")
    func unclosedScripts() {
        expectFast("<p>" + String(repeating: "<script", count: 20_000), "script")
        expectFast("<p>" + String(repeating: "<script>", count: 20_000), "script>")
    }

    @Test("閉じタグのない style と head が各 2 万個あっても、1 秒以内")
    func unclosedStylesAndHeads() {
        expectFast("<p>" + String(repeating: "<style", count: 20_000) + String(repeating: "<head", count: 20_000), "style/head")
    }

    @Test("改行のない空白 10 万字でも、1 秒以内")
    func longWhitespace() {
        expectFast("<p>" + String(repeating: " ", count: 100_000), "空白")
    }

    @Test("行末に改行のないタブと空白 10 万字でも、1 秒以内")
    func longTabsAndSpaces() {
        expectFast("<p>" + String(repeating: "\t ", count: 50_000), "タブと空白")
    }

    @Test("> のない script の後に 10 万字あっても、1 秒以内")
    func scriptWithoutGreaterThan() {
        expectFast("<p><script" + String(repeating: "a", count: 100_000), "script の後")
    }

    @Test("閉じた script が 2 万個あっても、1 秒以内で、すべて除かれる")
    func manyClosedBlocks() {
        let html = "<p>" + String(repeating: "<script>x</script>", count: 20_000) + "本文</p>"
        expectFast(html, "閉じた script")
        #expect(NoteText.plain(html) == "本文")
    }

    @Test("cachedPlain は、同じ文の 2 回目は変換しない")
    func cachedPlainConvertsOnce() {
        let html = "<p>キャッシュの確認 \(UUID().uuidString)</p>"
        let before = NoteText.conversionCount
        let first = NoteText.cachedPlain(html)
        let second = NoteText.cachedPlain(html)
        #expect(first == second)
        #expect(NoteText.conversionCount == before + 1)
        // 違う文に替えると、変換し直す。
        _ = NoteText.cachedPlain("<p>別の文</p>")
        #expect(NoteText.conversionCount == before + 2)
    }

    @Test("HTML でない文は、そのまま返し、変換の回数に数えない")
    func plainTextNotCounted() {
        let before = NoteText.conversionCount
        #expect(NoteText.plain("a < b") == "a < b")
        #expect(NoteText.cachedPlain("a < b") == "a < b")
        #expect(NoteText.conversionCount == before)
    }
}

struct NoteTextEquivalenceTests {
    private static let handWritten: [String] = [
        "<p>a</p><script>alert(1)</script><p>b</p>",
        "<p>a</p><style>p { color: red }</style><p>b</p>",
        "<html><head><title>t</title></head><body><p>本文</p></body></html>",
        "<p>a</p><SCRIPT>x</SCRIPT><p>b</p>",
        "<p>a</p><Script type=\"text/javascript\">x</Script ><p>b</p>",
        "<p>a</p><script>閉じタグなし<p>b</p>",
        "<p>a</p><script>x</script ><p>b</p>",
        "<p>a</p><script>x</script\n><p>b</p>",
        "<p>a</p><script>x</script\t\t><p>b</p>",
        "<p>a</p><script>x</scripts><p>b</p>",
        "<p>a</p><scripts>x</script><p>b</p>",
        "<p>a</p><script><script>x</script>y</script><p>b</p>",
        "<p>a</p><script>1</script><script>2</script><style>3</style><p>b</p>",
        "<p>a</p><script x=1 <p>b</p> y>z</script><p>c</p>",
        "<p>a</p><script",
        "<p>a</p><script>x",
        "<p>1</p>\r\n<p>2</p>\r\n",
        "<p>a</p>\n \t \n<p>b</p>",
        "<p>全角\u{3000}\n\u{3000}空白</p>",
        "<p>NBSP\u{A0}\n\u{A0}x</p>",
        "<p>行区切り\u{2028}x</p>",
        "<p>a   \t  \n  b</p>",
        "<p>行末の空白   </p>\n\n\n\n<p>空行の連続\t \t</p>",
        "<p>a &amp; b &lt;c&gt; &#65; &#x42; &unknown; &</p>",
        "<p>😀 \n 👨‍👩‍👧 \n e\u{301} \n </p>",
        "<p>\u{1F600}   \n\u{1F600}</p>",
        "<br>\n<br/>\n<BR />x",
        "   <p>   前後   </p>   ",
    ]

    @Test("手で書いた例は、変更前の結果と同じ", arguments: handWritten)
    func handWrittenInputs(html: String) {
        #expect(NoteText.plain(html) == referencePlain(html), "入力: \(html.debugDescription)")
    }

    @Test("乱数で作った 2,000 通りは、変更前の結果と同じ")
    func randomInputs() {
        let parts = [
            "<p>", "<script>", "</script>", "<style ", "</STYLE >", "<head>", "</head\n>", "<br>", "</p>", ">", "<",
            " ", "\n", "\t", "\u{3000}", "\u{A0}", "a", "あ", "😀", "\r\n", "<SCRIPT", "&amp;", "</script\t>",
        ]
        var generator = SeededGenerator(seed: 20_261_206)
        for _ in 0..<2_000 {
            let count = Int.random(in: 0...60, using: &generator)
            var html = ""
            for _ in 0..<count { html += parts.randomElement(using: &generator)! }
            let actual = NoteText.plain(html)
            let expected = referencePlain(html)
            #expect(actual == expected, "入力: \(html.debugDescription)")
            if actual != expected { return }
        }
    }
}
