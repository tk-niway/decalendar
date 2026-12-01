import Foundation

/// 標準のカレンダーアプリで予定を開く URL の組み立て。
///
/// Apple が公式に説明していない `ical://ekevent/...` の形を使う。
/// - 形 1: `ical://ekevent/<識別子>?method=show&options=more`
/// - 形 2: `ical://ekevent/<日時>/<識別子>?method=show&options=more`(日時は `yyyyMMdd'T'HHmmss'Z'`)
enum CalendarAppLink {
    enum Style: Hashable {
        /// 日時を付ける(繰り返しの予定で、選んだ回を指定できる)。日時がなければ形 1 になる。
        case dated
        /// 日時を付けない。
        case plain
    }

    /// 予定を開く URL。
    /// - Parameters:
    ///   - itemID: `calendarItemIdentifier`。空なら nil。
    ///   - occurrenceDate: 回の元の開始日時(なければ開始日時)。nil なら形 1。
    ///   - isAllDay: 終日の予定は、現地の日時に `Z` を付ける。時刻付きは UTC。
    ///   - timeZone: 終日の予定の日時に使うタイムゾーン。
    static func eventURL(
        itemID: String,
        occurrenceDate: Date?,
        isAllDay: Bool,
        style: Style = .dated,
        timeZone: TimeZone = .current
    ) -> URL? {
        guard !itemID.isEmpty else { return nil }
        var path = "ekevent/"
        if style == .dated, let occurrenceDate {
            path += timestamp(occurrenceDate, timeZone: isAllDay ? timeZone : TimeZone(secondsFromGMT: 0)!) + "/"
        }
        path += encode(itemID)
        return URL(string: "ical://\(path)?method=show&options=more")
    }

    /// `yyyyMMdd'T'HHmmss'Z'`。
    static func timestamp(_ date: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(format: "%04d%02d%02dT%02d%02d%02dZ", c.year ?? 0, c.month ?? 0, c.day ?? 0, c.hour ?? 0, c.minute ?? 0, c.second ?? 0)
    }

    /// パスの 1 区間として使える形にする。`/`、`?`、`#` なども含め、ASCII の英数字と `-._~` 以外をエンコードする。
    private static func encode(_ value: String) -> String {
        // `CharacterSet.alphanumerics` は日本語などの Unicode 文字を含むので使わず、ASCII だけを明示する。
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
