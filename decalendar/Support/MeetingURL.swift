import Foundation

/// 予定から会議 URL を探す(F9)。
/// EventKit には会議 URL 専用の項目がないため、URL 欄、場所、メモの文字列から探す。
enum MeetingURL {
    /// 渡した文字列を順に調べ、最初に見つかった会議 URL を返す。
    static func find(in texts: [String?]) -> URL? {
        for case let text? in texts {
            if let url = find(in: text) { return url }
        }
        return nil
    }

    /// 文字列の中で最初に現れる会議 URL。
    static func find(in text: String) -> URL? {
        for match in text.matches(of: #/https://[A-Za-z0-9\-._~:/?#@!$&()*+,;=%\[\]]+/#) {
            // URL に使える半角文字だけを拾う(日本語の文が空白なしで続いても URL に含めない)。
            // 文末の句読点や閉じかっこが付いてくることがあるので落とす。
            let candidate = String(match.output).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?)]"))
            guard let url = URL(string: candidate), isMeeting(url) else { continue }
            return url
        }
        return nil
    }

    /// Zoom、Google Meet、Microsoft Teams、Webex の `https` の URL か。
    static func isMeeting(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https", let host = url.host()?.lowercased() else { return false }
        // ホストだけの URL(サービスのトップページ)は会議ではない。
        guard url.path().count > 1 else { return false }
        return hosts.contains { host == $0 || host.hasSuffix(".\($0)") }
    }

    private static let hosts = [
        "zoom.us",
        "zoom.com",
        "meet.google.com",
        "teams.microsoft.com",
        "teams.live.com",
        "webex.com",
    ]
}
