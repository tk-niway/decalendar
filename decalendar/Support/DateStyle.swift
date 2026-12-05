import Foundation

enum WeekdayStyle {
    /// 日 月 火 … / Sun Mon Tue … / 日 一 二 …
    case short
    /// ミニカレンダー用。英語だけ 1 文字(S M T …)。
    case narrow
}

/// 日付の書式を、表示の言語ごとに固定で持つ。
///
/// OS の既定の書式やテンプレートに任せると、日本語の今の形(`12月5日(土)`)と 24 時間表記を保てず、
/// 地域(例: en-GB)で形が揺れるため、パターンはここに固定する。日本語のパターンもこのファイルに集める。
struct DateStyle {
    /// 書式の locale(ja_JP など)。
    let locale: Locale
    /// 月の見出し(メイン)。
    let monthTitle: String
    /// 月の見出し(ミニカレンダー)。
    let compactMonthTitle: String
    /// 月と日。
    let monthDay: String
    /// 月と日と年(英語だけ。週の見出しの年をまたぐときと終わりの日)。
    let monthDayYear: String?
    /// 曜日の記号(日〜土)。値は DateFormatter の出力と同じだが、OS の版で変わらないようにコードに固定する。
    let weekdays: [String]
    let narrowWeekdays: [String]
    /// 日付の見出しの曜日(`E` の出力。日本語は括弧の中、英語は `Sat`、中国語は `周六` / `週六`)。
    let headerWeekdays: [String]
    /// 週表示の列の曜日。
    let weekColumnWeekdays: [String]
    /// 時刻の範囲の記号(`9:00〜10:00` / `9:00–10:00`)。
    let rangeSeparator: String
    /// 週の見出しの、月日の間の記号(前後の空白を含む)。
    let weekTitleSeparator: String
    /// 週の見出しで、最初の日の年を 1 回だけ前に出す言語(日本語・中国語)の「年」。英語は nil。
    let weekTitleYearSuffix: String?
    /// 日付と曜日を 1 つの見出しにする。
    let composeDayHeader: @Sendable (_ monthDay: String, _ weekday: String) -> String

    static func `for`(_ language: AppLanguage) -> DateStyle {
        switch language {
        case .ja: ja
        case .en: en
        case .zhHans: zhHans
        case .zhHant: zhHant
        }
    }

    private static let ja = DateStyle(
        locale: Locale(identifier: "ja_JP"),
        monthTitle: "y年M月",
        compactMonthTitle: "y年M月",
        monthDay: "M月d日",
        monthDayYear: nil,
        weekdays: ["日", "月", "火", "水", "木", "金", "土"],
        narrowWeekdays: ["日", "月", "火", "水", "木", "金", "土"],
        headerWeekdays: ["日", "月", "火", "水", "木", "金", "土"],
        weekColumnWeekdays: ["(日)", "(月)", "(火)", "(水)", "(木)", "(金)", "(土)"],
        rangeSeparator: "〜",
        weekTitleSeparator: " 〜 ",
        weekTitleYearSuffix: "年",
        composeDayHeader: { "\($0)(\($1))" }
    )

    private static let en = DateStyle(
        locale: Locale(identifier: "en_US"),
        monthTitle: "MMMM y",
        compactMonthTitle: "MMM y",
        monthDay: "MMM d",
        monthDayYear: "MMM d, y",
        weekdays: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"],
        narrowWeekdays: ["S", "M", "T", "W", "T", "F", "S"],
        headerWeekdays: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"],
        weekColumnWeekdays: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"],
        rangeSeparator: "–",
        weekTitleSeparator: " – ",
        weekTitleYearSuffix: nil,
        composeDayHeader: { "\($1), \($0)" }
    )

    private static let zhHans = DateStyle(
        locale: Locale(identifier: "zh_CN"),
        monthTitle: "y年M月",
        compactMonthTitle: "y年M月",
        monthDay: "M月d日",
        monthDayYear: nil,
        weekdays: ["日", "一", "二", "三", "四", "五", "六"],
        narrowWeekdays: ["日", "一", "二", "三", "四", "五", "六"],
        headerWeekdays: ["周日", "周一", "周二", "周三", "周四", "周五", "周六"],
        weekColumnWeekdays: ["周日", "周一", "周二", "周三", "周四", "周五", "周六"],
        rangeSeparator: "–",
        weekTitleSeparator: " – ",
        weekTitleYearSuffix: "年",
        composeDayHeader: { "\($0) \($1)" }
    )

    private static let zhHant = DateStyle(
        locale: Locale(identifier: "zh_TW"),
        monthTitle: "y年M月",
        compactMonthTitle: "y年M月",
        monthDay: "M月d日",
        monthDayYear: nil,
        weekdays: ["日", "一", "二", "三", "四", "五", "六"],
        narrowWeekdays: ["日", "一", "二", "三", "四", "五", "六"],
        headerWeekdays: ["週日", "週一", "週二", "週三", "週四", "週五", "週六"],
        weekColumnWeekdays: ["週日", "週一", "週二", "週三", "週四", "週五", "週六"],
        rangeSeparator: "–",
        weekTitleSeparator: " – ",
        weekTitleYearSuffix: "年",
        composeDayHeader: { "\($0) \($1)" }
    )
}
