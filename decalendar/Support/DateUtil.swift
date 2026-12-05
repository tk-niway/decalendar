import Foundation

/// 日付の計算と表示用の書式。週の開始は日曜で固定する。
enum DateUtil {
    static let weekdaySymbols = ["日", "月", "火", "水", "木", "金", "土"]

    /// 作った `Calendar` を使い回す。タイムゾーンが変わったら、次の呼び出しで作り直す。
    private static var calendarCache = CalendarCache()

    static var calendar: Calendar {
        calendarCache.calendar(for: TimeZone.current)
    }

    /// `calendar` を作った回数(テスト用)。
    static var calendarBuildCount: Int { calendarCache.buildCount }

    static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    static func addDays(_ date: Date, _ days: Int) -> Date {
        calendar.date(byAdding: .day, value: days, to: date) ?? date
    }

    static func addMonths(_ date: Date, _ months: Int) -> Date {
        calendar.date(byAdding: .month, value: months, to: date) ?? date
    }

    static func isSameDay(_ lhs: Date, _ rhs: Date) -> Bool {
        calendar.isDate(lhs, inSameDayAs: rhs)
    }

    static func isSameMonth(_ lhs: Date, _ rhs: Date) -> Bool {
        calendar.isDate(lhs, equalTo: rhs, toGranularity: .month)
    }

    static func day(_ date: Date) -> Int {
        calendar.component(.day, from: date)
    }

    /// 1 = 日曜 … 7 = 土曜
    static func weekday(_ date: Date) -> Int {
        calendar.component(.weekday, from: date)
    }

    static func startOfMonth(_ date: Date) -> Date {
        let components = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: components) ?? startOfDay(date)
    }

    /// 指定日を含む週(日曜始まり)の 7 日間。
    static func weekDays(containing date: Date) -> [Date] {
        let day = startOfDay(date)
        let start = addDays(day, -(weekday(day) - 1))
        return (0..<7).map { addDays(start, $0) }
    }

    /// 指定日を含む月の表示用マス目。前後の月の日付を含め、7 の倍数(4〜6 週分)になる。
    static func monthGrid(containing date: Date) -> [Date] {
        let first = startOfMonth(date)
        let daysInMonth = calendar.range(of: .day, in: .month, for: first)?.count ?? 30
        let leading = weekday(first) - 1
        let weeks = Int((Double(leading + daysInMonth) / 7).rounded(.up))
        let gridStart = addDays(first, -leading)
        return (0..<(weeks * 7)).map { addDays(gridStart, $0) }
    }

    // MARK: - 書式

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: "ja_JP")
        formatter.dateFormat = format
        return formatter
    }

    private static let monthTitleFormatter = formatter("y年M月")
    private static let monthDayFormatter = formatter("M月d日")
    private static let dayHeaderFormatter = formatter("M月d日(E)")
    private static let timeFormatter = formatter("H:mm")

    /// 例: 2026年11月
    static func monthTitle(_ date: Date) -> String {
        monthTitleFormatter.string(from: date)
    }

    /// 例: 2026年11月22日 〜 11月28日
    static func weekTitle(_ days: [Date]) -> String {
        guard let first = days.first, let last = days.last else { return "" }
        let year = calendar.component(.year, from: first)
        return "\(year)年\(monthDayFormatter.string(from: first)) 〜 \(monthDayFormatter.string(from: last))"
    }

    /// 例: 11月24日(月)
    static func dayHeader(_ date: Date) -> String {
        dayHeaderFormatter.string(from: date)
    }

    /// 例: 9:30
    static func time(_ date: Date) -> String {
        timeFormatter.string(from: date)
    }
}
