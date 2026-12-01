import Foundation

/// 予定のメモの表示用の変換。Teams や Outlook の招待のように、メモが HTML で書かれていることがある。
enum NoteText {
    /// メモが HTML で書かれているか。タグらしいもの(`<a ...>`、`</p>`、`<br>` など)を含むとき。
    /// 「a < b」のような普通の文字は HTML とみなさない。
    static func isHTML(_ text: String) -> Bool {
        text.range(of: "</?[A-Za-z][A-Za-z0-9]*(\\s[^<>]*)?/?>", options: .regularExpression) != nil
    }

    /// 表示用の文字にする。HTML でなければそのまま返す。
    /// HTML のときは、タグを取り除き(リンクの URL は文字として残る)、`<br>` や段落の終わりなどを改行にし、
    /// 実体参照を戻し、連続する空行を詰め、前後の空白を除く。
    static func plain(_ text: String) -> String {
        guard isHTML(text) else { return text }
        var result = text.replacingOccurrences(of: "\r\n", with: "\n")
        // 本文でない部分は読み飛ばす。
        for tag in ["script", "style", "head"] {
            result = result.replacingOccurrences(
                of: "<\(tag)[^>]*>[\\s\\S]*?</\(tag)\\s*>", with: "", options: [.regularExpression, .caseInsensitive]
            )
        }
        // HTML の中の改行は空白と同じ。
        result = result.replacingOccurrences(of: "\\s*\n\\s*", with: " ", options: .regularExpression)
        result = result.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
        result = result.replacingOccurrences(
            of: "</(p|div|li|tr|h[1-6]|ul|ol|table|blockquote|pre)\\s*>", with: "\n", options: [.regularExpression, .caseInsensitive]
        )
        result = result.replacingOccurrences(of: "</?[A-Za-z!][^<>]*>", with: "", options: .regularExpression)
        result = decodeEntities(result)
        // 行末の空白を除き、空行は 1 つまでにする。
        result = result.replacingOccurrences(of: "[ \t]+\n", with: "\n", options: .regularExpression)
        result = result.replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static let namedEntities: [String: String] = [
        "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "ensp": " ", "emsp": " ",
        "copy": "©", "reg": "®", "hellip": "…", "ndash": "–", "mdash": "—",
    ]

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
