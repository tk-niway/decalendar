import Foundation

/// `DateUtil.calendar` が返す `Calendar` を使い回すための入れ物。画面を使わない値型。
/// タイムゾーンが同じ間は同じ `Calendar` を返し、変わったときだけ作り直す。
struct CalendarCache {
    private var cached: Calendar?

    /// `Calendar` を作った回数(テスト用)。
    private(set) var buildCount = 0

    /// `timeZone` の `Calendar`。保持しているものとタイムゾーンが同じならそれを返し、違えば作り直して保持する。
    mutating func calendar(for timeZone: TimeZone) -> Calendar {
        if let cached, cached.timeZone == timeZone { return cached }
        let calendar = Self.make(timeZone: timeZone)
        cached = calendar
        buildCount += 1
        return calendar
    }

    /// グレゴリオ暦、`ja_JP`、日曜始まりの `Calendar`。
    static func make(timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "ja_JP")
        calendar.timeZone = timeZone
        calendar.firstWeekday = 1
        return calendar
    }
}
