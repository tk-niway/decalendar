import Foundation
import Testing
@testable import decalendar

/// `Calendar` の使い回し。
struct CalendarCacheTests {
    private let tokyo = TimeZone(identifier: "Asia/Tokyo")!
    private let newYork = TimeZone(identifier: "America/New_York")!

    @Test("同じタイムゾーンで何度呼んでも、作るのは 1 回")
    func buildsOnceForSameTimeZone() {
        var cache = CalendarCache()
        for _ in 0..<100 {
            _ = cache.calendar(for: tokyo)
        }
        #expect(cache.buildCount == 1)
    }

    @Test("タイムゾーンが変わったら作り直し、グレゴリオ暦・ja_JP・日曜始まりのままタイムゾーンだけが変わる")
    func rebuildsWhenTimeZoneChanges() {
        var cache = CalendarCache()
        _ = cache.calendar(for: tokyo)
        let calendar = cache.calendar(for: newYork)
        #expect(cache.buildCount == 2)
        #expect(calendar.timeZone == newYork)
        #expect(calendar.identifier == .gregorian)
        #expect(calendar.locale?.identifier == "ja_JP")
        #expect(calendar.firstWeekday == 1)
    }

    @Test("元のタイムゾーンへ戻したときも、作り直す")
    func rebuildsWhenReturningToOriginalTimeZone() {
        var cache = CalendarCache()
        _ = cache.calendar(for: tokyo)
        _ = cache.calendar(for: newYork)
        let calendar = cache.calendar(for: tokyo)
        #expect(cache.buildCount == 3)
        #expect(calendar.timeZone == tokyo)
    }

    @Test("make は、渡したタイムゾーンの Calendar を作る")
    func makeUsesGivenTimeZone() {
        let calendar = CalendarCache.make(timeZone: newYork)
        #expect(calendar.timeZone == newYork)
        #expect(calendar.firstWeekday == 1)
    }
}
