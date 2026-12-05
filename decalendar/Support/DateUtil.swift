import Foundation

/// 日付の計算と表示用の書式。週の開始は日曜で固定する。
enum DateUtil {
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

    /// 言語とパターンごとの `DateFormatter` を使い回す。
    private static var formatters: [String: DateFormatter] = [:]

    private static func formatter(_ pattern: String, _ language: AppLanguage) -> DateFormatter {
        let key = "\(language.code)|\(pattern)"
        if let cached = formatters[key] { return cached }
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = DateStyle.for(language).locale
        formatter.dateFormat = pattern
        formatters[key] = formatter
        return formatter
    }

    /// 例: 2026年11月、December 2026。`compact` はミニカレンダー用(英語は Dec 2026)。
    static func monthTitle(_ date: Date, compact: Bool = false, language: AppLanguage = .current) -> String {
        let style = DateStyle.for(language)
        return formatter(compact ? style.compactMonthTitle : style.monthTitle, language).string(from: date)
    }

    /// 例: 2026年11月22日 〜 11月28日、Nov 22 – Nov 28, 2026(年をまたぐときは Dec 28, 2025 – Jan 3, 2026)
    static func weekTitle(_ days: [Date], language: AppLanguage = .current) -> String {
        guard let first = days.first, let last = days.last else { return "" }
        let style = DateStyle.for(language)
        let monthDay = formatter(style.monthDay, language)
        if let suffix = style.weekTitleYearSuffix {
            // 年は最初の日の年を 1 回だけ出す。
            let year = calendar.component(.year, from: first)
            return "\(year)\(suffix)\(monthDay.string(from: first))\(style.weekTitleSeparator)\(monthDay.string(from: last))"
        }
        let withYear = formatter(style.monthDayYear ?? style.monthDay, language)
        let sameYear = calendar.component(.year, from: first) == calendar.component(.year, from: last)
        let start = sameYear ? monthDay.string(from: first) : withYear.string(from: first)
        return "\(start)\(style.weekTitleSeparator)\(withYear.string(from: last))"
    }

    /// 週の見出しの幅を測るための、いちばん長くなりそうな見出しの候補(月・日が 2 桁のとき)。
    /// 日本語・中国語は 1 つ。英語は月の名前の幅が違うので、12 か月分と年をまたぐ形。
    static func weekTitleWidthSamples(language: AppLanguage = .current) -> [String] {
        func day(_ year: Int, _ month: Int) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: 28)) ?? Date()
        }
        switch language {
        case .en:
            let same = (1...12).map { weekTitle([day(2026, $0), day(2026, $0)], language: language) }
            return same + [weekTitle([day(2026, 12), day(2027, 12)], language: language)]
        default:
            return [weekTitle([day(2026, 12), day(2026, 12)], language: language)]
        }
    }

    /// 例: 11月24日(月)、Mon, Nov 24、11月24日 周一
    static func dayHeader(_ date: Date, language: AppLanguage = .current) -> String {
        let style = DateStyle.for(language)
        let monthDay = formatter(style.monthDay, language).string(from: date)
        return style.composeDayHeader(monthDay, style.headerWeekdays[weekday(date) - 1])
    }

    /// 曜日の記号(日〜土)。メインの見出しは `.short`、ミニカレンダーは `.narrow`。
    static func weekdaySymbols(_ style: WeekdayStyle = .short, language: AppLanguage = .current) -> [String] {
        let dateStyle = DateStyle.for(language)
        return style == .short ? dateStyle.weekdays : dateStyle.narrowWeekdays
    }

    /// 週表示の列の曜日。例: (月)、Mon、周一、週一
    static func weekColumnWeekday(_ date: Date, language: AppLanguage = .current) -> String {
        DateStyle.for(language).weekColumnWeekdays[weekday(date) - 1]
    }

    /// 例: 9:30
    static func time(_ date: Date, language: AppLanguage = .current) -> String {
        formatter("H:mm", language).string(from: date)
    }

    /// 例: 9:00〜10:00(英語・中国語は 9:00–10:00)
    static func timeRange(_ start: Date, _ end: Date, language: AppLanguage = .current) -> String {
        let separator = DateStyle.for(language).rangeSeparator
        return "\(time(start, language: language))\(separator)\(time(end, language: language))"
    }
}
