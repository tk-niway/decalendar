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
