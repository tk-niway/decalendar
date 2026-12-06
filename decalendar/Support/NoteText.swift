import Foundation

/// 予定のメモの表示用の変換。Teams や Outlook の招待のように、メモが HTML で書かれていることがある。
enum NoteText {
    /// 変換した回数(テスト用)。
    private(set) static var conversionCount = 0

    /// メモが HTML で書かれているか。タグらしいもの(`<a ...>`、`</p>`、`<br>` など)を含むとき。
    /// 「a < b」のような普通の文字は HTML とみなさない。
    static func isHTML(_ text: String) -> Bool {
        text.range(of: "</?[A-Za-z][A-Za-z0-9]*(\\s[^<>]*)?/?>", options: .regularExpression) != nil
    }

    /// 表示用の文字にする。HTML でなければそのまま返す。
    /// HTML のときは、タグを取り除き(リンクの URL は文字として残る)、`<br>` や段落の終わりなどを改行にし、
    /// 実体参照を戻し、連続する空行を詰め、前後の空白を除く。
    /// 長いメモでも、時間は長さに比例する(正規表現で、長さの 2 乗の時間がかかる書き方を避ける)。
    static func plain(_ text: String) -> String {
        guard isHTML(text) else { return text }
        conversionCount += 1
        var result = text.replacingOccurrences(of: "\r\n", with: "\n")
        // 本文でない部分は読み飛ばす。
        for tag in ["script", "style", "head"] {
            result = removingBlocks(result, tag: tag)
        }
        // HTML の中の改行は空白と同じ。空白の並びの先頭からだけ照合する(並びの途中から何度も調べ直さないため)。
        result = result.replacingOccurrences(of: "(?<!\\s)\\s*\n\\s*", with: " ", options: .regularExpression)
        result = result.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
        result = result.replacingOccurrences(
            of: "</(p|div|li|tr|h[1-6]|ul|ol|table|blockquote|pre)\\s*>", with: "\n", options: [.regularExpression, .caseInsensitive]
        )
        result = result.replacingOccurrences(of: "</?[A-Za-z!][^<>]*>", with: "", options: .regularExpression)
        result = decodeEntities(result)
        // 行末の空白を除き、空行は 1 つまでにする。
        result = result.replacingOccurrences(of: "(?<![ \t])[ \t]+\n", with: "\n", options: .regularExpression)
        result = result.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static var lastInput: String?
    private static var lastOutput = ""

    /// `plain` の結果を、直前の 1 件だけ覚えておく。ポップオーバーの描き直しで変換し直さないため。
    static func cachedPlain(_ text: String) -> String {
        if text == lastInput { return lastOutput }
        let output = plain(text)
        lastInput = text
        lastOutput = output
        return output
    }

    private static let namedEntities: [String: String] = [
        "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "ensp": " ", "emsp": " ",
        "copy": "©", "reg": "®", "hellip": "…", "ndash": "–", "mdash": "—",
    ]

    /// `<tag ...>` から最初の `</tag>` までを除く。`<tag[^>]*>[\s\S]*?</tag\s*>`(大文字小文字は区別しない)を
    /// 前から順に置き換えるのと同じ結果になる。閉じタグのない開きタグが多くても、前へだけ進むので、時間は長さに比例する。
    private static func removingBlocks(_ text: String, tag: String) -> String {
        // タグ名は固定なので、正規表現は必ず作れる。
        let opening = try! NSRegularExpression(pattern: "<\(tag)", options: [.caseInsensitive])
        let closing = try! NSRegularExpression(pattern: "</\(tag)\\s*>", options: [.caseInsensitive])
        let source = text as NSString
        let length = source.length
        var result = ""
        var copied = 0
        var position = 0
        while position < length {
            // 開きタグの名前。その後の最初の `>` までが開きタグ。
            guard let open = opening.firstMatch(in: text, range: NSRange(location: position, length: length - position)) else { break }
            let nameEnd = open.range.location + open.range.length
            let greater = source.range(of: ">", range: NSRange(location: nameEnd, length: length - nameEnd))
            // `>` がなければ、後の開きタグにもないので、一致はない。
            guard greater.location != NSNotFound else { break }
            let bodyStart = greater.location + 1
            // 閉じタグがなければ、後の開きタグの後にもないので、一致はない。
            guard let close = closing.firstMatch(in: text, range: NSRange(location: bodyStart, length: length - bodyStart)) else { break }
            result += source.substring(with: NSRange(location: copied, length: open.range.location - copied))
            copied = close.range.location + close.range.length
            position = copied
        }
        return result + source.substring(from: copied)
    }

    /// `&amp;` `&lt;` `&#39;` `&#x27;` などを戻す。`&amp;` は最後に戻す(二重に戻さないため)。
    private static func decodeEntities(_ text: String) -> String {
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

    private static func decode(_ name: String) -> String? {
        if name == "amp" { return "&" }
        if let value = namedEntities[name] { return value }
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
}
