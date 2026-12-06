import Foundation
import Testing
@testable import decalendar

private func zone(_ id: String) -> TimeZone { TimeZone(identifier: id)! }

/// UTC の日時。
private func utc(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0, _ s: Int = 0) -> Date {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone("UTC")
    return calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min, second: s))!
}

struct MCPDateFormatTests {
    // MARK: - 受け付ける形

    @Test("日付は、その日の 0:00(この Mac のタイムゾーン)")
    func day() throws {
        let parsed = try MCPDateFormat.parse("2026-12-03", field: "start", timeZone: zone("Asia/Tokyo"))
        #expect(parsed == .day(utc(2026, 12, 2, 15)))
    }

    @Test("タイムゾーン付きの日時", arguments: [
        "2026-12-03T15:00:00+09:00",
        "2026-12-03T06:00:00Z",
        "2026-12-03T15:00+0900",
        "2026-12-03 15:00:00+09:00",
        "2026-12-03T06:00:00.987Z",
        " 2026-12-03T06:00:00Z ",
    ])
    func withZone(text: String) throws {
        let parsed = try MCPDateFormat.parse(text, field: "start", timeZone: zone("America/New_York"))
        #expect(parsed == .dateTime(utc(2026, 12, 3, 6)))
    }

    @Test("タイムゾーンなしの日時は、この Mac のタイムゾーンの時刻", arguments: [
        "2026-12-03T15:00",
        "2026-12-03T15:00:00",
        "2026-12-03 15:00",
    ])
    func withoutZone(text: String) throws {
        let parsed = try MCPDateFormat.parse(text, field: "start", timeZone: zone("Asia/Tokyo"))
        #expect(parsed == .dateTime(utc(2026, 12, 3, 6)))
        let newYork = try MCPDateFormat.parse(text, field: "start", timeZone: zone("America/New_York"))
        #expect(newYork == .dateTime(utc(2026, 12, 3, 20)))
    }

    @Test("秒の小数は切り捨てる")
    func fraction() throws {
        let parsed = try MCPDateFormat.parse("2026-12-03T15:00:30.999+09:00", field: "end", timeZone: zone("UTC"))
        #expect(parsed == .dateTime(utc(2026, 12, 3, 6, 0, 30)))
    }

    // MARK: - 断る形

    @Test("存在しない日付と、違う形は断る", arguments: [
        "2026-02-30", "2026-13-01", "2026-12-32", "2026-12-03T24:00", "2026-12-03T10:60", "2026-12-03T10:00:60",
        "2026/12/03", "12/3", "明日", "", "2026-12-03T15", "2026-12-03T15:00:00+9", "2026-12-03T15:00+24:00",
        "2026-12-3", "20261203",
    ])
    func invalid(text: String) {
        #expect(throws: MCPFailure("start の形式が正しくありません。例: 2026-12-03T15:00:00+09:00")) {
            try MCPDateFormat.parse(text, field: "start", timeZone: zone("Asia/Tokyo"))
        }
    }

    @Test("項目名が文に入る")
    func fieldName() {
        #expect(throws: MCPFailure("end の形式が正しくありません。例: 2026-12-03T15:00:00+09:00")) {
            try MCPDateFormat.parse("x", field: "end")
        }
    }

    @Test("閏年の 2 月 29 日")
    func leapDay() throws {
        #expect(throws: MCPFailure.self) { try MCPDateFormat.parse("2027-02-29", field: "start", timeZone: zone("UTC")) }
        #expect(try MCPDateFormat.parse("2028-02-29", field: "start", timeZone: zone("UTC")) == .day(utc(2028, 2, 29)))
    }

    // MARK: - 夏時間

    @Test("夏時間で進める側の、存在しない時刻は断る")
    func nonexistent() {
        let message = "2026-03-08T02:30 はこの Mac のタイムゾーンでは存在しない時刻です(夏時間の切り替え)。タイムゾーン付きで指定してください"
        #expect(throws: MCPFailure(message)) {
            try MCPDateFormat.parse("2026-03-08T02:30", field: "start", timeZone: zone("America/New_York"))
        }
    }

    @Test("夏時間の直前・直後の時刻は受け付ける")
    func aroundSpringForward() throws {
        let before = try MCPDateFormat.parse("2026-03-08T01:59", field: "start", timeZone: zone("America/New_York"))
        #expect(before == .dateTime(utc(2026, 3, 8, 6, 59)))
        let after = try MCPDateFormat.parse("2026-03-08T03:00", field: "start", timeZone: zone("America/New_York"))
        #expect(after == .dateTime(utc(2026, 3, 8, 7, 0)))
    }

    @Test("夏時間で戻す側の、2 回ある時刻は先の方(夏時間の側)にする")
    func repeated() throws {
        let parsed = try MCPDateFormat.parse("2026-11-01T01:30", field: "start", timeZone: zone("America/New_York"))
        #expect(parsed == .dateTime(utc(2026, 11, 1, 5, 30)))  // -04:00
        let text = MCPDateFormat.string(from: parsed.date, timeZone: zone("America/New_York"))
        #expect(text == "2026-11-01T01:30:00-04:00")
    }

    @Test("夏時間のある日の 0 時")
    func midnightOnTransitionDay() throws {
        let parsed = try MCPDateFormat.parse("2026-03-08T00:00", field: "start", timeZone: zone("America/New_York"))
        #expect(parsed == .dateTime(utc(2026, 3, 8, 5)))
    }

    // MARK: - 書き出し

    @Test("時刻付きの書き出し")
    func format() {
        let date = utc(2026, 12, 3, 6)
        #expect(MCPDateFormat.string(from: date, timeZone: zone("Asia/Tokyo")) == "2026-12-03T15:00:00+09:00")
        #expect(MCPDateFormat.string(from: date, timeZone: zone("UTC")) == "2026-12-03T06:00:00Z")
        #expect(MCPDateFormat.string(from: date, timeZone: zone("America/New_York")) == "2026-12-03T01:00:00-05:00")
        #expect(MCPDateFormat.string(from: date, timeZone: zone("Asia/Kolkata")) == "2026-12-03T11:30:00+05:30")
    }

    @Test("日付の書き出し")
    func formatDay() {
        #expect(MCPDateFormat.dayString(from: utc(2026, 12, 2, 15), timeZone: zone("Asia/Tokyo")) == "2026-12-03")
    }

    @Test("書き出しは、システムの暦や 12 時間表記に左右されない")
    func formatIgnoresLocale() {
        // 暦(和暦)・数字・12 時間表記の設定が違っても、同じ書式になることを、書式の設定から確かめる。
        let date = utc(2026, 12, 3, 6)
        let text = MCPDateFormat.string(from: date, timeZone: zone("Asia/Tokyo"))
        #expect(text.range(of: #"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}[+-]\d{2}:\d{2}$"#, options: .regularExpression) != nil)
        #expect(text.hasPrefix("2026-"))
    }

    @Test("同じ書式とタイムゾーンでは、書式を作り直さない")
    func formatterIsReused() {
        let date = utc(2026, 12, 3, 6)
        _ = MCPDateFormat.string(from: date, timeZone: zone("Asia/Tokyo"))
        let before = MCPDateFormat.formatterBuildCount
        for _ in 0..<50 {
            _ = MCPDateFormat.string(from: date, timeZone: zone("Asia/Tokyo"))
        }
        #expect(MCPDateFormat.formatterBuildCount == before)
    }

    @Test("タイムゾーンが違えば別の結果になり、同じタイムゾーンなら何度でも同じ結果になる")
    func formatterPerTimeZone() {
        let date = utc(2026, 12, 3, 6)
        let expected = [
            ("Asia/Tokyo", "2026-12-03T15:00:00+09:00"),
            ("Pacific/Chatham", "2026-12-03T19:45:00+13:45"),
            ("America/New_York", "2026-12-03T01:00:00-05:00"),
            ("UTC", "2026-12-03T06:00:00Z"),
        ]
        // 順を入れ替えながら 2 周する(使い回した書式が、別のタイムゾーンの結果を返さないこと)。
        for (id, text) in expected + expected.reversed() {
            #expect(MCPDateFormat.string(from: date, timeZone: zone(id)) == text, "\(id)")
        }
    }
}
