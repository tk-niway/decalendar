import Foundation

/// 祝日カレンダーの判定と、出勤日の予定の判定。
///
/// 各国の祝日カレンダー(iCloud の「祝日カレンダー」、Google の祝日カレンダーなど)は、名前も言語も国ごとに違う。
/// EventKit からは、名前と「書き込めるか」しか分からない(カレンダーの種類を表す値や、予定の種類を表す値は読めない)ので、
/// 名前の語で判定する。語の一覧を持つので、文言の走査(`LocalizationSourceScanTests`)の対象外にする。
/// 言語や地域を変えても判定が変わらないように、大文字と小文字の区別は `locale` に左右されない比較で行う。
enum HolidayCalendarRule {
    /// 書き込めない祝日カレンダーの名前に含まれる語。
    /// 例: `US Holidays`、`Holidays in China`、`中国大陆节假日`、`台灣節日`、`香港節慶假日`、`公眾假期`。
    private static let readOnlyHolidayWords = ["holiday", "假日", "节日", "節日", "假期"]

    /// 祝日カレンダーか。
    /// - 名前に「祝日」を含む、または `holiday` と `japan` の両方を含む(書き込めるかは問わない。日本の祝日カレンダー)。
    /// - 書き込めない(購読のカレンダー)で、名前に祝日を表す語を含む(各国の祝日カレンダー)。
    static func isHolidayCalendar(title: String, isWritable: Bool) -> Bool {
        if title.contains("祝日") { return true }
        if containsIgnoringCase(title, "holiday"), containsIgnoringCase(title, "japan") { return true }
        guard !isWritable else { return false }
        return readOnlyHolidayWords.contains { containsIgnoringCase(title, $0) }
    }

    /// 祝日ではなく出勤日を表す予定か(祝日カレンダーの中の予定のタイトルで判定する)。
    /// iCloud の中国本土のカレンダーでは、出勤日が `春节（班）` の形、休みの期間が `春节（休）` の形で入る。
    /// Google の台湾のカレンダーでは `農曆春節補班`、英語では `Special Working Day`。
    static func isWorkday(title: String) -> Bool {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if title.hasSuffix("（班）") || title.hasSuffix("(班)") { return true }
        if title.contains("补班") || title.contains("補班") || title.contains("上班") { return true }
        if title == "班" { return true }
        return ["working day", "workday", "work day"].contains { containsIgnoringCase(title, $0) }
    }

    private static func containsIgnoringCase(_ text: String, _ word: String) -> Bool {
        text.range(of: word, options: .caseInsensitive) != nil
    }
}
