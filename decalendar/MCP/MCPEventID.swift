import Foundation

/// AI に渡す予定の ID(F12)。繰り返しの予定の回まで特定できる。
///
/// - 繰り返しでない予定: `e.<calendarItemIdentifier>`
/// - 繰り返しの予定の回: `r.<回の元の開始日時(UTC、yyyyMMdd'T'HHmmss'Z')>.<calendarItemIdentifier>`
enum MCPEventID: Hashable {
    case single(itemID: String)
    case occurrence(itemID: String, occurrenceDate: Date)

    var itemID: String {
        switch self {
        case .single(let itemID): itemID
        case .occurrence(let itemID, _): itemID
        }
    }

    /// 予定から ID を作る。繰り返しの予定で回の元の開始日時がなければ、開始日時を使う。
    static func make(for event: CalendarEvent) -> MCPEventID {
        make(itemID: event.itemID, isRecurring: event.isRecurring, occurrenceDate: event.occurrenceDate, startDate: event.startDate)
    }

    static func make(itemID: String, isRecurring: Bool, occurrenceDate: Date?, startDate: Date) -> MCPEventID {
        if isRecurring {
            return .occurrence(itemID: itemID, occurrenceDate: occurrenceDate ?? startDate)
        }
        return .single(itemID: itemID)
    }

    static func string(for event: CalendarEvent) -> String {
        make(for: event).string
    }

    // MARK: - 文字

    private static let dateLength = 16  // yyyyMMdd'T'HHmmss'Z'

    private static var utcCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    var string: String {
        switch self {
        case .single(let itemID):
            return "e.\(itemID)"
        case .occurrence(let itemID, let date):
            let parts = Self.utcCalendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
            let text = String(
                format: "%04d%02d%02dT%02d%02d%02dZ",
                parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0
            )
            return "r.\(text).\(itemID)"
        }
    }

    /// 文字から読む。形が違えば nil。
    init?(_ text: String) {
        if text.hasPrefix("e.") {
            let itemID = String(text.dropFirst(2))
            guard !itemID.isEmpty else { return nil }
            self = .single(itemID: itemID)
            return
        }
        guard text.hasPrefix("r.") else { return nil }
        let rest = text.dropFirst(2)
        guard rest.count > Self.dateLength + 1 else { return nil }
        let dateText = rest.prefix(Self.dateLength)
        let afterDate = rest.dropFirst(Self.dateLength)
        guard afterDate.first == "." else { return nil }
        let itemID = String(afterDate.dropFirst())
        guard !itemID.isEmpty, let date = Self.parseDate(String(dateText)) else { return nil }
        self = .occurrence(itemID: itemID, occurrenceDate: date)
    }

    private static func parseDate(_ text: String) -> Date? {
        let characters = Array(text)
        guard characters.count == dateLength, characters[8] == "T", characters[15] == "Z" else { return nil }
        func number(_ range: Range<Int>) -> Int? {
            let slice = characters[range]
            guard slice.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
            return Int(String(slice))
        }
        guard let year = number(0..<4), let month = number(4..<6), let day = number(6..<8),
              let hour = number(9..<11), let minute = number(11..<13), let second = number(13..<15)
        else { return nil }
        let parts = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second)
        let calendar = utcCalendar
        guard let date = calendar.date(from: parts) else { return nil }
        // 存在しない日付(2 月 30 日など)は、組み立て直すと値が変わる。
        let check = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        guard check.year == year, check.month == month, check.day == day,
              check.hour == hour, check.minute == minute, check.second == second
        else { return nil }
        return date
    }
}

/// 繰り返しの予定の回を、候補から選ぶ。
enum MCPOccurrenceMatch {
    /// `calendarItemIdentifier` が同じで、回の元の開始日時との差が 1 秒未満の候補のうち、差がいちばん小さいもの。
    /// (ID の日時は秒までなので、1 秒未満の差を同じ回とみなす。)
    static func pick(candidates: [CalendarEvent], itemID: String, occurrenceDate: Date) -> CalendarEvent? {
        var best: (event: CalendarEvent, difference: TimeInterval)?
        for candidate in candidates where candidate.itemID == itemID {
            guard let candidateDate = candidate.occurrenceDate else { continue }
            let difference = abs(candidateDate.timeIntervalSince(occurrenceDate))
            guard difference < 1 else { continue }
            if best == nil || difference < best!.difference {
                best = (candidate, difference)
            }
        }
        return best?.event
    }
}
