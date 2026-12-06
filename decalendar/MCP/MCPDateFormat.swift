import Foundation

/// AI 連携(F12)の日時の解釈と書き出し。システムの暦(和暦など)と書式の設定には左右されない。
enum MCPDateFormat {
    /// 受け付けた日時。
    enum Parsed: Equatable {
        /// 日付の形。その日の 0:00(この Mac のタイムゾーン)。
        case day(Date)
        /// 日時の形。
        case dateTime(Date)

        var date: Date {
            switch self {
            case .day(let date), .dateTime(let date): date
            }
        }

        var isDay: Bool {
            if case .day = self { true } else { false }
        }
    }

    // MARK: - 解釈

    private static let dayPattern = #/^(\d{4})-(\d{2})-(\d{2})$/#
    private static let dateTimePattern =
        #/^(\d{4})-(\d{2})-(\d{2})[Tt ](\d{2}):(\d{2})(?::(\d{2})(?:[.,]\d+)?)?(Z|z|[+-]\d{2}:?\d{2})?$/#

    /// 日付か日時を読む。タイムゾーンを省いた日時は、`timeZone`(この Mac のタイムゾーン)の時刻とする。
    /// - Parameter field: 失敗の文に入れる項目名。
    static func parse(_ text: String, field: String, timeZone: TimeZone = .current) throws -> Parsed {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let invalid = MCPFailure(MCPMessages.invalidFormat(field))

        var local = gregorian(timeZone)
        if let match = trimmed.wholeMatch(of: dayPattern) {
            guard let year = Int(match.1), let month = Int(match.2), let day = Int(match.3),
                  let date = makeDate(year: year, month: month, day: day, hour: 0, minute: 0, second: 0, calendar: &local)
            else { throw invalid }
            return .day(date)
        }

        guard let match = trimmed.wholeMatch(of: dateTimePattern),
              let year = Int(match.1), let month = Int(match.2), let day = Int(match.3),
              let hour = Int(match.4), let minute = Int(match.5)
        else { throw invalid }
        let second = match.6.flatMap { Int($0) } ?? 0
        guard (0...23).contains(hour), (0...59).contains(minute), (0...59).contains(second) else { throw invalid }

        if let zone = match.7 {
            guard let offset = offsetSeconds(String(zone)) else { throw invalid }
            var utc = gregorian(TimeZone(identifier: "UTC")!)
            guard let base = makeDate(year: year, month: month, day: day, hour: hour, minute: minute, second: second, calendar: &utc)
            else { throw invalid }
            return .dateTime(base.addingTimeInterval(-TimeInterval(offset)))
        }

        // 日付が実在するかを先に確かめる。
        guard makeDate(year: year, month: month, day: day, hour: 0, minute: 0, second: 0, calendar: &local) != nil else {
            throw invalid
        }
        guard let date = localDate(year: year, month: month, day: day, hour: hour, minute: minute, second: second, calendar: local) else {
            throw MCPFailure(MCPMessages.nonexistentLocalTime(trimmed))
        }
        return .dateTime(date)
    }

    private static func gregorian(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = Locale(identifier: "en_US_POSIX")
        return calendar
    }

    /// 年月日時分秒から日時を作る。存在しない日付(2 月 30 日など)は nil。
    private static func makeDate(
        year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int, calendar: inout Calendar
    ) -> Date? {
        let parts = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second)
        guard let date = calendar.date(from: parts) else { return nil }
        let check = calendar.dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        return date
    }

    /// この Mac のタイムゾーンの時刻から日時を作る。
    /// 存在しない時刻(夏時間で進める側)は nil。2 回ある時刻(戻す側)は先の方にする。
    private static func localDate(
        year: Int, month: Int, day: Int, hour: Int, minute: Int, second: Int, calendar: Calendar
    ) -> Date? {
        let dayStart = calendar.date(from: DateComponents(year: year, month: month, day: day))
        guard let dayStart else { return nil }
        let matching = DateComponents(hour: hour, minute: minute, second: second)
        guard let date = calendar.nextDate(
            after: dayStart.addingTimeInterval(-1),
            matching: matching,
            matchingPolicy: .strict,
            repeatedTimePolicy: .first,
            direction: .forward
        ) else { return nil }
        // 存在しない時刻だと、別の日や別の時刻が返る。
        let check = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        guard check.year == year, check.month == month, check.day == day,
              check.hour == hour, check.minute == minute, check.second == second
        else { return nil }
        return date
    }

    /// `Z`、`+09:00`、`+0900` を、UTC からの秒数にする。
    private static func offsetSeconds(_ text: String) -> Int? {
        if text == "Z" || text == "z" { return 0 }
        let sign = text.hasPrefix("-") ? -1 : 1
        let digits = text.dropFirst().filter { $0 != ":" }
        guard digits.count == 4, let hours = Int(digits.prefix(2)), let minutes = Int(digits.suffix(2)),
              (0...23).contains(hours), (0...59).contains(minutes)
        else { return nil }
        return sign * (hours * 3600 + minutes * 60)
    }

    // MARK: - 書き出し

    /// 時刻付き: `2026-12-03T15:00:00+09:00`(UTC では `Z`)。
    static func string(from date: Date, timeZone: TimeZone = .current) -> String {
        formatter("yyyy-MM-dd'T'HH:mm:ssXXXXX", timeZone: timeZone).string(from: date)
    }

    /// 日付: `2026-12-03`。
    static func dayString(from date: Date, timeZone: TimeZone = .current) -> String {
        formatter("yyyy-MM-dd", timeZone: timeZone).string(from: date)
    }

    /// 書式とタイムゾーンごとの `DateFormatter`。
    private static var formatters: [String: DateFormatter] = [:]
    /// `DateFormatter` を作った回数(テスト用)。
    private(set) static var formatterBuildCount = 0

    private static func formatter(_ format: String, timeZone: TimeZone) -> DateFormatter {
        let key = "\(format)|\(timeZone.identifier)"
        if let cached = formatters[key] { return cached }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = gregorian(timeZone)
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        formatters[key] = formatter
        formatterBuildCount += 1
        return formatter
    }
}
