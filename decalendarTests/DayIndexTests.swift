import Foundation
import Testing
@testable import decalendar

/// 日ごとの予定と祝日名の索引。
struct DayIndexTests {
    private let calendar = TestDate.calendar

    private func day(_ d: Int, month: Int = 11) -> Date {
        TestDate.make(2026, month, d)
    }

    /// 11 月 1 日 〜 12 月 1 日(終わりを含まない)。
    private var range: DateInterval {
        DateInterval(start: day(1), end: TestDate.make(2026, 12, 1))
    }

    private func makeIndex(
        _ events: [CalendarEvent],
        holidays: [DayIndex.HolidaySource] = [],
        range: DateInterval? = nil
    ) -> DayIndex {
        DayIndex(events: events, holidays: holidays, range: range ?? self.range, calendar: calendar)
    }

    private func titles(_ events: [CalendarEvent]) -> [String] {
        events.map(\.title)
    }

    // MARK: - 予定

    @Test("並び順は、終日が先、次に開始時刻、同じならタイトル")
    func ordering() {
        let events = [
            makeEvent("c", TestDate.make(2026, 11, 10, 10), TestDate.make(2026, 11, 10, 11)),
            makeEvent("b", TestDate.make(2026, 11, 10, 9), TestDate.make(2026, 11, 10, 10)),
            makeEvent("a2", TestDate.make(2026, 11, 10, 9), TestDate.make(2026, 11, 10, 10)),
            makeEvent("z", day(10), day(11), allDay: true),
            makeEvent("a1", day(10), day(11), allDay: true),
        ]
        let index = makeIndex(events)
        #expect(titles(index.events(on: day(10), hiddenCalendarIDs: [])) == ["a1", "z", "a2", "b", "c"])
    }

    @Test("日またぎの予定は、含まれる各日に入る")
    func multiDayEvent() {
        let event = makeEvent("泊まり", TestDate.make(2026, 11, 10, 20), TestDate.make(2026, 11, 12, 9))
        let index = makeIndex([event])
        #expect(titles(index.events(on: day(9), hiddenCalendarIDs: [])).isEmpty)
        #expect(titles(index.events(on: day(10), hiddenCalendarIDs: [])) == ["泊まり"])
        #expect(titles(index.events(on: day(11), hiddenCalendarIDs: [])) == ["泊まり"])
        #expect(titles(index.events(on: day(12), hiddenCalendarIDs: [])) == ["泊まり"])
        #expect(titles(index.events(on: day(13), hiddenCalendarIDs: [])).isEmpty)
    }

    @Test("終了がちょうど 0 時の予定は、その 0 時の日に入らない")
    func endingAtMidnight() {
        let event = makeEvent("夜", TestDate.make(2026, 11, 10, 22), day(11))
        let index = makeIndex([event])
        #expect(titles(index.events(on: day(10), hiddenCalendarIDs: [])) == ["夜"])
        #expect(titles(index.events(on: day(11), hiddenCalendarIDs: [])).isEmpty)
    }

    @Test("終日の予定は、終了日(翌日の 0 時)の日に入らない")
    func allDayEndsAtNextMidnight() {
        let event = makeEvent("終日", day(10), day(12), allDay: true)
        let index = makeIndex([event])
        #expect(titles(index.events(on: day(10), hiddenCalendarIDs: [])) == ["終日"])
        #expect(titles(index.events(on: day(11), hiddenCalendarIDs: [])) == ["終日"])
        #expect(titles(index.events(on: day(12), hiddenCalendarIDs: [])).isEmpty)
    }

    @Test("開始と終了が同じ時刻の予定は、その日に入る")
    func zeroLengthEvent() {
        let event = makeEvent("点", TestDate.make(2026, 11, 10, 10), TestDate.make(2026, 11, 10, 10))
        let index = makeIndex([event])
        #expect(titles(index.events(on: day(10), hiddenCalendarIDs: [])) == ["点"])
        #expect(titles(index.events(on: day(11), hiddenCalendarIDs: [])).isEmpty)
    }

    @Test("期間の外の日は空。期間の端の予定は、期間の中の日にだけ入る")
    func outsideRange() {
        let early = makeEvent("前", TestDate.make(2026, 10, 30, 10), TestDate.make(2026, 11, 2, 10))
        let late = makeEvent("後", TestDate.make(2026, 11, 29, 10), TestDate.make(2026, 12, 3, 10))
        let index = makeIndex([early, late])
        #expect(titles(index.events(on: day(31, month: 10), hiddenCalendarIDs: [])).isEmpty)
        #expect(titles(index.events(on: day(1), hiddenCalendarIDs: [])) == ["前"])
        #expect(titles(index.events(on: day(2), hiddenCalendarIDs: [])) == ["前"])
        #expect(titles(index.events(on: day(30), hiddenCalendarIDs: [])) == ["後"])
        #expect(titles(index.events(on: day(1, month: 12), hiddenCalendarIDs: [])).isEmpty)
    }

    @Test("予定が 0 件、空の索引では、どの日も空")
    func emptyIndex() {
        let none = makeIndex([])
        let empty = DayIndex(calendar: calendar)
        for target in [none, empty] {
            #expect(target.events(on: day(10), hiddenCalendarIDs: []).isEmpty)
            #expect(target.holidayName(on: day(10), hiddenCalendarIDs: []) == nil)
        }
    }

    @Test("非表示のカレンダーを除く。表示先ごとに別の集合を渡せて、索引は同じ")
    func hiddenCalendars() {
        let events = [
            makeEvent("仕事", at(9), at(10), calendarID: "work"),
            makeEvent("家庭", at(11), at(12), calendarID: "home"),
        ]
        let index = makeIndex(events)
        let today = TestDate.today(0)
        #expect(titles(index.events(on: today, hiddenCalendarIDs: [])) == ["仕事", "家庭"])
        #expect(titles(index.events(on: today, hiddenCalendarIDs: ["work"])) == ["家庭"])
        #expect(titles(index.events(on: today, hiddenCalendarIDs: ["home"])) == ["仕事"])
        #expect(titles(index.events(on: today, hiddenCalendarIDs: ["work", "home"])).isEmpty)
    }

    @Test("引く日付は、日の途中の時刻でもよい")
    func lookupWithTimeOfDay() {
        let index = makeIndex([makeEvent("a", at(9), at(10))])
        #expect(titles(index.events(on: at(23, 59), hiddenCalendarIDs: [])) == ["a"])
    }

    // MARK: - 祝日

    @Test("祝日名は、祝日カレンダーの並び順で「・」でつなぎ、同じ名前は 1 つにまとめる")
    func holidayNames() {
        let holidays = [
            DayIndex.HolidaySource(calendarID: "jp", titles: [day(23): "勤労感謝の日"]),
            DayIndex.HolidaySource(calendarID: "other", titles: [day(23): "勤労感謝の日", day(24): "記念日"]),
            DayIndex.HolidaySource(calendarID: "third", titles: [day(23): "祭"]),
        ]
        let index = makeIndex([], holidays: holidays)
        #expect(index.holidayName(on: day(23), hiddenCalendarIDs: []) == "勤労感謝の日・祭")
        #expect(index.holidayName(on: day(24), hiddenCalendarIDs: []) == "記念日")
        #expect(index.holidayName(on: day(25), hiddenCalendarIDs: []) == nil)
    }

    @Test("1 つのカレンダーの中で「・」でつないだ祝日名も、重複を除く")
    func holidayNamesJoinedInsideCalendar() {
        let holidays = [
            DayIndex.HolidaySource(calendarID: "a", titles: [day(3): "文化の日・振替"]),
            DayIndex.HolidaySource(calendarID: "b", titles: [day(3): "振替・祭"]),
        ]
        let index = makeIndex([], holidays: holidays)
        #expect(index.holidayName(on: day(3), hiddenCalendarIDs: []) == "文化の日・振替・祭")
    }

    @Test("非表示の祝日カレンダーを除く")
    func hiddenHolidayCalendars() {
        let holidays = [
            DayIndex.HolidaySource(calendarID: "a", titles: [day(3): "文化の日"]),
            DayIndex.HolidaySource(calendarID: "b", titles: [day(3): "祭"]),
        ]
        let index = makeIndex([], holidays: holidays)
        #expect(index.holidayName(on: day(3), hiddenCalendarIDs: ["a"]) == "祭")
        #expect(index.holidayName(on: day(3), hiddenCalendarIDs: ["b"]) == "文化の日")
        #expect(index.holidayName(on: day(3), hiddenCalendarIDs: ["a", "b"]) == nil)
    }

    @Test("複数日にまたがる祝日は、祝日カレンダーが日ごとに持つ名前をそのまま引ける")
    func multiDayHoliday() {
        let titles = [day(3): "連休", day(4): "連休", day(5): "連休"]
        let index = makeIndex([], holidays: [DayIndex.HolidaySource(calendarID: "a", titles: titles)])
        for d in 3...5 {
            #expect(index.holidayName(on: day(d), hiddenCalendarIDs: []) == "連休")
        }
        #expect(index.holidayName(on: day(6), hiddenCalendarIDs: []) == nil)
    }

    @Test("祝日カレンダーの並び順に従う")
    func holidayOrderFollowsSources() {
        let a = DayIndex.HolidaySource(calendarID: "a", titles: [day(3): "あ"])
        let b = DayIndex.HolidaySource(calendarID: "b", titles: [day(3): "い"])
        #expect(makeIndex([], holidays: [a, b]).holidayName(on: day(3), hiddenCalendarIDs: []) == "あ・い")
        #expect(makeIndex([], holidays: [b, a]).holidayName(on: day(3), hiddenCalendarIDs: []) == "い・あ")
    }

    // MARK: - 基準の実装との突き合わせ

    /// 索引を使う前の `AppModel.events(on:for:)` の絞り込みと並べ替え。
    /// 長さ 0 の予定は、開始の日に出す(0:00 ちょうどでも、その日に入る)。
    private func referenceEvents(_ events: [CalendarEvent], on day: Date, hidden: Set<String>) -> [CalendarEvent] {
        let start = calendar.startOfDay(for: day)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        return events
            .filter {
                let eventEnd = $0.endDate > $0.startDate ? $0.endDate : $0.startDate.addingTimeInterval(1)
                return !hidden.contains($0.calendarID) && $0.startDate < end && eventEnd > start
            }
            .sorted { lhs, rhs in
                if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
                if lhs.startDate != rhs.startDate { return lhs.startDate < rhs.startDate }
                return lhs.title < rhs.title
            }
    }

    @Test("境界の予定を混ぜた 100 件で、全日の結果が基準の実装と一致する")
    func matchesReferenceImplementation() {
        // 乱数に頼らず、決まった規則で境界の予定を混ぜる。
        let hours = [0, 0, 1, 9, 12, 23]
        let lengths: [TimeInterval] = [0, 60, 3600, 86_400 - 60, 86_400, 86_400 + 3600, 3 * 86_400, 10 * 86_400]
        var events: [CalendarEvent] = []
        for i in 0..<100 {
            let startDay = 1 + (i * 7) % 28
            let start = TestDate.make(2026, 11, startDay, hours[i % hours.count], (i % 3) * 30)
            let length = lengths[i % lengths.count]
            let allDay = i % 5 == 0
            let eventStart = allDay ? TestDate.make(2026, 11, startDay) : start
            let eventEnd = allDay
                ? calendar.date(byAdding: .day, value: 1 + i % 3, to: eventStart)!
                : eventStart.addingTimeInterval(length)
            events.append(makeEvent("e\(i % 17)", eventStart, eventEnd, allDay: allDay, calendarID: i % 4 == 0 ? "home" : "work"))
        }
        // 期間の開始より前に始まって期間の中まで続く予定と、期間の終わりをまたぐ予定。
        events.append(makeEvent("前から", TestDate.make(2026, 10, 28, 10), TestDate.make(2026, 11, 3, 10), calendarID: "work"))
        events.append(makeEvent("前から終日", TestDate.make(2026, 10, 29), TestDate.make(2026, 11, 3), allDay: true, calendarID: "home"))
        events.append(makeEvent("後まで", TestDate.make(2026, 11, 29, 10), TestDate.make(2026, 12, 5, 10), calendarID: "work"))
        events.append(makeEvent("後まで終日", TestDate.make(2026, 11, 30), TestDate.make(2026, 12, 4), allDay: true, calendarID: "home"))
        // 期間の中に収まる日だけを比べる。期間の外の日は、索引が持たない(画面も引かない)。
        let index = makeIndex(events)
        for hidden in [Set<String>(), ["home"], ["work"]] as [Set<String>] {
            for d in 1...30 {
                let expected = referenceEvents(events, on: day(d), hidden: hidden)
                let actual = index.events(on: day(d), hiddenCalendarIDs: hidden)
                #expect(actual.map(\.id) == expected.map(\.id), "11/\(d) hidden=\(hidden)")
            }
        }
    }

    // MARK: - 0 時に夏時間が始まるタイムゾーン

    @Test("0 時に夏時間が始まる日をまたぐ予定も、前日・当日・翌日・翌々日のすべてで引ける")
    func multiDayEventAcrossMidnightDaylightSavingStart() throws {
        var santiago = Calendar(identifier: .gregorian)
        santiago.timeZone = try #require(TimeZone(identifier: "America/Santiago"))
        // 2026 年 9 月の夏時間の開始。0 時が飛び、その日の最初の時刻は 1 時になる。
        let search = try #require(santiago.date(from: DateComponents(year: 2026, month: 8, day: 1)))
        let transition = try #require(santiago.timeZone.nextDaylightSavingTimeTransition(after: search))
        let switchDay = santiago.startOfDay(for: transition)
        #expect(santiago.component(.hour, from: switchDay) != 0, "切り替わり日に 0 時がないこと")

        func shifted(_ days: Int) -> Date {
            santiago.startOfDay(for: santiago.date(byAdding: .day, value: days, to: switchDay)!)
        }
        func time(_ days: Int, hour: Int) -> Date {
            santiago.date(bySettingHour: hour, minute: 0, second: 0, of: shifted(days))!
        }

        let allDay = makeEvent("終日", shifted(-1), shifted(3), allDay: true)
        let timed = makeEvent("時刻付き", time(-1, hour: 10), time(2, hour: 10))
        let range = DateInterval(start: shifted(-5), end: shifted(10))
        let index = DayIndex(events: [allDay, timed], holidays: [], range: range, calendar: santiago)

        for offset in -1...2 {
            let found = titles(index.events(on: shifted(offset), hiddenCalendarIDs: []))
            #expect(found.contains("終日"), "終日 offset=\(offset)")
            #expect(found.contains("時刻付き"), "時刻付き offset=\(offset)")
        }
        #expect(titles(index.events(on: shifted(3), hiddenCalendarIDs: [])).isEmpty)
        #expect(titles(index.events(on: shifted(-2), hiddenCalendarIDs: [])).isEmpty)
    }
}

// MARK: - 期間が複数のとき、長さ 0 の予定

extension DayIndexTests {
    private func makeIndex(_ events: [CalendarEvent], ranges: [DateInterval]) -> DayIndex {
        DayIndex(events: events, holidays: [], ranges: ranges, calendar: calendar)
    }

    /// 11/1〜11/8 と 11/20〜11/28(終わりを含まない)。間の日は読み込まない。
    private var twoRanges: [DateInterval] {
        [
            DateInterval(start: day(1), end: day(8)),
            DateInterval(start: day(20), end: day(28)),
        ]
    }

    @Test("期間が 2 つのとき、間の日には入れない")
    func skipsDaysBetweenRanges() {
        let event = makeEvent("長い", TestDate.make(2026, 11, 5, 10), TestDate.make(2026, 11, 22, 10))
        let index = makeIndex([event], ranges: twoRanges)
        for d in 1...30 {
            let expected = (5...7).contains(d) || (20...22).contains(d)
            #expect(titles(index.events(on: day(d), hiddenCalendarIDs: [])) == (expected ? ["長い"] : []), "11/\(d)")
        }
    }

    @Test("2 つの期間にまたがる予定は、両方の期間の日に 1 回ずつ入る")
    func eventAcrossTwoRanges() {
        let event = makeEvent("またぐ", TestDate.make(2026, 11, 7, 20), TestDate.make(2026, 11, 20, 9))
        let index = makeIndex([event], ranges: twoRanges)
        #expect(index.events(on: day(7), hiddenCalendarIDs: []).count == 1)
        #expect(index.events(on: day(8), hiddenCalendarIDs: []).isEmpty)
        #expect(index.events(on: day(19), hiddenCalendarIDs: []).isEmpty)
        #expect(index.events(on: day(20), hiddenCalendarIDs: []).count == 1)
    }

    @Test("重なる期間を渡しても、同じ日に 2 回入れない")
    func overlappingRangesDoNotDuplicate() {
        let overlapping = [
            DateInterval(start: day(1), end: day(10)),
            DateInterval(start: day(5), end: day(15)),
        ]
        let event = makeEvent("重なり", TestDate.make(2026, 11, 8, 10), TestDate.make(2026, 11, 12, 10))
        let index = makeIndex([event], ranges: overlapping)
        for d in 8...12 {
            #expect(index.events(on: day(d), hiddenCalendarIDs: []).count == 1, "11/\(d)")
        }
    }

    @Test("開始と終了が 0:00 の長さ 0 の予定は、その日に出る。翌日には出ない")
    func zeroLengthAtMidnight() {
        let event = makeEvent("0 時の点", day(10), day(10))
        let index = makeIndex([event])
        #expect(titles(index.events(on: day(10), hiddenCalendarIDs: [])) == ["0 時の点"])
        #expect(index.events(on: day(9), hiddenCalendarIDs: []).isEmpty)
        #expect(index.events(on: day(11), hiddenCalendarIDs: []).isEmpty)
    }

    @Test("期間の先頭の日の 0:00 の長さ 0 の予定も、その日に出る")
    func zeroLengthAtRangeStart() {
        let event = makeEvent("先頭の点", day(1), day(1))
        let index = makeIndex([event])
        #expect(titles(index.events(on: day(1), hiddenCalendarIDs: [])) == ["先頭の点"])
    }
}
