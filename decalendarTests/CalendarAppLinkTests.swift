import Foundation
import Testing
@testable import decalendar

struct CalendarAppLinkTests {
    private let tokyo = TimeZone(identifier: "Asia/Tokyo")!

    private func url(
        _ id: String = "ABC-123",
        occurrence: Date? = TestDate.make(2026, 12, 3, 15, 30),
        allDay: Bool = false,
        style: CalendarAppLink.Style = .dated
    ) -> String? {
        CalendarAppLink.eventURL(itemID: id, occurrenceDate: occurrence, isAllDay: allDay, style: style, timeZone: tokyo)?.absoluteString
    }

    @Test("形 1: 日時なし")
    func plainForm() {
        #expect(url(style: .plain) == "ical://ekevent/ABC-123?method=show&options=more")
    }

    @Test("形 2: 時刻付きの予定は UTC の日時")
    func datedTimed() {
        // 日本時間の 15:30 は UTC の 06:30。
        #expect(url() == "ical://ekevent/20261203T063000Z/ABC-123?method=show&options=more")
    }

    @Test("形 2: 終日の予定は現地の壁時計の日時に Z を付ける")
    func datedAllDay() {
        let day = TestDate.make(2026, 12, 3)
        #expect(url(occurrence: day, allDay: true) == "ical://ekevent/20261203T000000Z/ABC-123?method=show&options=more")
    }

    @Test("日時は、実行する Mac のタイムゾーンでなく、引数のタイムゾーンで決まる")
    func timeZoneArgument() {
        let day = TestDate.make(2026, 12, 3)
        let newYork = TimeZone(identifier: "America/New_York")!
        let result = CalendarAppLink.eventURL(itemID: "X", occurrenceDate: day, isAllDay: true, timeZone: newYork)?.absoluteString
        // 日本時間の 12/3 0:00 は、ニューヨークでは 12/2 10:00。
        #expect(result == "ical://ekevent/20261202T100000Z/X?method=show&options=more")
    }

    @Test("日時がなければ形 1 になる")
    func nilOccurrence() {
        #expect(url(occurrence: nil) == "ical://ekevent/ABC-123?method=show&options=more")
    }

    @Test("識別子の / ? # 空白 日本語がエンコードされ、URL が壊れない")
    func encodesIdentifier() {
        let result = url("a/b?c#d e日", style: .plain)
        #expect(result == "ical://ekevent/a%2Fb%3Fc%23d%20e%E6%97%A5?method=show&options=more")
        let parsed = URL(string: result ?? "")
        #expect(parsed?.host == "ekevent")
        #expect(parsed?.query == "method=show&options=more")
    }

    @Test("日本語などの ASCII 以外の文字は % でエンコードされる(URL の自動エンコードに頼らない)")
    func encodesNonASCII() {
        let result = url("予定ABC-1_é", style: .plain)
        #expect(result == "ical://ekevent/%E4%BA%88%E5%AE%9AABC-1_%C3%A9?method=show&options=more")
        #expect(result?.unicodeScalars.allSatisfy(\.isASCII) == true)
    }

    @Test("ASCII の英数字と -._~ はそのまま")
    func keepsUnreserved() {
        #expect(url("aZ09-._~", style: .plain) == "ical://ekevent/aZ09-._~?method=show&options=more")
    }

    @Test("空の識別子は nil")
    func emptyIdentifier() {
        #expect(url("") == nil)
    }
}
