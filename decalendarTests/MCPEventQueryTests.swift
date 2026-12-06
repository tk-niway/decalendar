import Foundation
import Testing
@testable import decalendar

private let calendar = TestDate.calendar

private func event(
    _ title: String,
    _ start: Date,
    _ end: Date? = nil,
    allDay: Bool = false,
    itemID: String? = nil,
    location: String? = nil,
    notes: String? = nil
) -> CalendarEvent {
    makeEvent(title, start, end ?? start.addingTimeInterval(3600), allDay: allDay, itemID: itemID ?? title, location: location, notes: notes)
}

struct MCPEventQueryTests {
    // MARK: - 期間

    @Test("日付の end はその日を含む(翌日の 0:00)")
    func dateEndIsInclusive() throws {
        let period = try MCPEventQuery.period(start: "2026-12-01", end: "2026-12-07", calendar: calendar)
        #expect(period.start == TestDate.make(2026, 12, 1))
        #expect(period.end == TestDate.make(2026, 12, 8))
    }

    @Test("日時の end はその時刻を含まない")
    func dateTimeEndIsExclusive() throws {
        let period = try MCPEventQuery.period(start: "2026-12-01T09:00:00+09:00", end: "2026-12-01T18:00:00+09:00", calendar: calendar)
        #expect(period.start == TestDate.make(2026, 12, 1, 9))
        #expect(period.end == TestDate.make(2026, 12, 1, 18))
    }

    @Test("366 日の境目")
    func maxPeriod() throws {
        // 2026-01-01 から 366 日後の 0:00 は 2027-01-02。
        _ = try MCPEventQuery.period(start: "2026-01-01", end: "2027-01-01", calendar: calendar)
        _ = try MCPEventQuery.period(start: "2026-01-01T00:00:00+09:00", end: "2027-01-02T00:00:00+09:00", calendar: calendar)
        #expect(throws: MCPFailure("期間は 366 日以内にしてください")) {
            try MCPEventQuery.period(start: "2026-01-01", end: "2027-01-02", calendar: calendar)
        }
        #expect(throws: MCPFailure("期間は 366 日以内にしてください")) {
            try MCPEventQuery.period(start: "2026-01-01T00:00:00+09:00", end: "2027-01-02T00:00:01+09:00", calendar: calendar)
        }
    }

    @Test("逆の期間と空の期間は断る")
    func invertedPeriod() {
        #expect(throws: MCPFailure("期間の終了は開始より後にしてください")) {
            try MCPEventQuery.period(start: "2026-12-05T10:00:00+09:00", end: "2026-12-05T09:00:00+09:00", calendar: calendar)
        }
        #expect(throws: MCPFailure("期間の終了は開始より後にしてください")) {
            try MCPEventQuery.period(start: "2026-12-05T10:00:00+09:00", end: "2026-12-05T10:00:00+09:00", calendar: calendar)
        }
        // 日付なら、同じ日でも 1 日分になる。
        #expect(throws: Never.self) { try MCPEventQuery.period(start: "2026-12-05", end: "2026-12-05", calendar: calendar) }
        #expect(throws: MCPFailure("期間の終了は開始より後にしてください")) {
            try MCPEventQuery.period(start: "2026-12-05", end: "2026-12-04", calendar: calendar)
        }
    }

    @Test("日時の形が違う")
    func invalidDates() {
        #expect(throws: MCPFailure.self) { try MCPEventQuery.period(start: "あした", end: "2026-12-05", calendar: calendar) }
        #expect(throws: MCPFailure("end の形式が正しくありません。例: 2026-12-03T15:00:00+09:00")) {
            try MCPEventQuery.period(start: "2026-12-01", end: "x", calendar: calendar)
        }
    }

    // MARK: - キーワード

    @Test("タイトル、場所、メモのどれかに合う")
    func keywordFields() {
        let events = [
            event("定例会議", at(9)),
            event("昼食", at(12), location: "会議室 A"),
            event("面談", at(14), notes: "資料: 会議の議事録"),
            event("ランニング", at(18)),
        ]
        #expect(MCPEventQuery.filter(events, keyword: "会議").map(\.editableTitle) == ["定例会議", "昼食", "面談"])
    }

    @Test("キーワードの前後の空白は除き、空なら絞り込まない")
    func keywordBlank() {
        let events = [event("A", at(9)), event("B", at(10))]
        #expect(MCPEventQuery.filter(events, keyword: nil).count == 2)
        #expect(MCPEventQuery.filter(events, keyword: "").count == 2)
        #expect(MCPEventQuery.filter(events, keyword: "  \n ").count == 2)
        #expect(MCPEventQuery.filter(events, keyword: "  A ").map(\.editableTitle) == ["A"])
    }

    @Test("大文字小文字と全角半角は区別しない")
    func keywordWidthAndCase() {
        let events = [event("ＭＴＧ 定例", at(9)), event("Sync", at(10)), event("ｍｔｇ", at(11))]
        #expect(MCPEventQuery.filter(events, keyword: "mtg").map(\.editableTitle) == ["ＭＴＧ 定例", "ｍｔｇ"])
        #expect(MCPEventQuery.filter(events, keyword: "SYNC").map(\.editableTitle) == ["Sync"])
        #expect(MCPEventQuery.filter([event("ｱｲｳ", at(9))], keyword: "アイウ").count == 1)
    }

    @Test("濁点・半濁点は区別する")
    func keywordDiacritics() {
        let events = [event("がいぶ", at(9)), event("かいぎ", at(10))]
        #expect(MCPEventQuery.filter(events, keyword: "かい").map(\.editableTitle) == ["かいぎ"])
        #expect(MCPEventQuery.filter(events, keyword: "がい").map(\.editableTitle) == ["がいぶ"])
    }

    @Test("HTML のメモは文字にしてから比べる")
    func keywordHTMLNotes() {
        let html = "<html><body><p>参加リンク</p><a href=\"https://example.com/x\">議題</a></body></html>"
        let events = [event("A", at(9), notes: html), event("B", at(10), notes: "なし")]
        #expect(MCPEventQuery.filter(events, keyword: "議題").map(\.editableTitle) == ["A"])
        // タグの名前や属性には合わない。
        #expect(MCPEventQuery.filter(events, keyword: "href").isEmpty)
        #expect(MCPEventQuery.filter(events, keyword: "body").isEmpty)
    }

    @Test("タイトルが空の予定は、「(タイトルなし)」では探せない")
    func keywordUntitled() {
        let untitled = makeEvent("(タイトルなし)", at(9), at(10), id: "x", itemID: "x")
        // makeEvent は editableTitle にも同じ値を入れるので、空のタイトルは直接作る。
        let blank = CalendarEvent(
            id: "y", title: "(タイトルなし)", startDate: at(9), endDate: at(10), isAllDay: false, color: .blue, calendarID: "cal",
            itemID: "y", editableTitle: ""
        )
        #expect(MCPEventQuery.filter([untitled, blank], keyword: "タイトルなし").map(\.itemID) == ["x"])
    }

    // MARK: - 並び順

    @Test("開始の早い順 → 終日を先 → 終了の早い順 → タイトル → ID")
    func order() {
        let events = [
            event("c", at(10), at(12), itemID: "3"),
            event("終日", at(0), at(23, 59, 59), allDay: true, itemID: "2"),
            event("b", at(10), at(11), itemID: "1"),
            event("早い", at(8), at(9), itemID: "0"),
            event("終日の同じ開始", at(10), at(10, 30), allDay: true, itemID: "9"),
            event("a", at(10), at(11), itemID: "5"),
            event("a", at(10), at(11), itemID: "4"),
        ]
        let sorted = MCPEventQuery.sorted(events).map(\.itemID)
        #expect(sorted == ["2", "0", "9", "4", "5", "1", "3"])
    }

    @Test("タイトルは日本語の辞書順")
    func titleOrder() {
        let events = [event("う", at(9), itemID: "3"), event("あ", at(9), itemID: "1"), event("い", at(9), itemID: "2")]
        #expect(MCPEventQuery.sorted(events).map(\.editableTitle) == ["あ", "い", "う"])
    }

    // MARK: - ページ分け

    private func manyEvents(_ count: Int) -> [CalendarEvent] {
        (0..<count).map { index in
            event("予定\(index)", at(0).addingTimeInterval(Double(index) * 60), itemID: "id\(index)")
        }
    }

    @Test("100 件ちょうどでは続きがない")
    func exactlyOnePage() throws {
        let sorted = MCPEventQuery.sorted(manyEvents(100))
        let page = try MCPEventQuery.page(of: sorted, cursor: nil, fingerprint: "f")
        #expect(page.events.count == 100)
        #expect(page.totalCount == 100)
        #expect(page.nextCursor == nil)
    }

    @Test("101 件では 100 件と続き 1 件")
    func justOverOnePage() throws {
        let sorted = MCPEventQuery.sorted(manyEvents(101))
        let first = try MCPEventQuery.page(of: sorted, cursor: nil, fingerprint: "f")
        #expect(first.events.count == 100)
        #expect(first.totalCount == 101)
        let cursor = try #require(first.nextCursor)
        let second = try MCPEventQuery.page(of: sorted, cursor: cursor, fingerprint: "f")
        #expect(second.events.count == 1)
        #expect(second.events.first?.itemID == "id100")
        #expect(second.nextCursor == nil)
    }

    @Test("続きを最後まで取れて、重複も抜けもない")
    func followCursors() throws {
        let sorted = MCPEventQuery.sorted(manyEvents(250))
        var ids: [String] = []
        var cursor: String?
        var pages = 0
        repeat {
            let page = try MCPEventQuery.page(of: sorted, cursor: cursor, fingerprint: "f")
            ids += page.events.map(\.itemID)
            cursor = page.nextCursor
            pages += 1
        } while cursor != nil
        #expect(pages == 3)
        #expect(ids == sorted.map(\.itemID))
    }

    @Test("同じ開始の予定が境目をまたいでも、重複も抜けもない")
    func cursorWithSameStart() throws {
        let events = (0..<30).map { event("同時\($0)", at(9), itemID: "s\($0)") }
        let sorted = MCPEventQuery.sorted(events)
        var ids: [String] = []
        var cursor: String?
        repeat {
            let page = try MCPEventQuery.page(of: sorted, cursor: cursor, fingerprint: "f", limit: 7)
            ids += page.events.map(\.itemID)
            cursor = page.nextCursor
        } while cursor != nil
        #expect(ids == sorted.map(\.itemID))
    }

    @Test("小数の秒を持つ予定がページの境目に来ても、重複も抜けもない")
    func cursorWithFractionalSeconds() throws {
        // Date の内部表現(2001-01-01 からの秒)で、2 進数で丸めが出る小数の秒。
        let base = 800_000_000.1234567
        let events = (0..<40).map { index -> CalendarEvent in
            let start = Date(timeIntervalSinceReferenceDate: base + Double(index / 3) * 0.1000001 + 1e-7)
            return event("端数\(index)", start, start.addingTimeInterval(1800.3333333), itemID: "f\(index)")
        }
        let sorted = MCPEventQuery.sorted(events)
        for limit in [1, 2, 3, 5, 7, 13] {
            var ids: [String] = []
            var cursor: String?
            repeat {
                let page = try MCPEventQuery.page(of: sorted, cursor: cursor, fingerprint: "f", limit: limit)
                ids += page.events.map(\.itemID)
                cursor = page.nextCursor
            } while cursor != nil
            #expect(ids == sorted.map(\.itemID), "limit \(limit)")
        }
    }

    @Test("条件が違う・壊れている cursor は断る")
    func invalidCursor() throws {
        let sorted = MCPEventQuery.sorted(manyEvents(150))
        let cursor = try #require(try MCPEventQuery.page(of: sorted, cursor: nil, fingerprint: "f").nextCursor)
        let message = "cursor が正しくありません。最初から list_events を呼び直してください"
        #expect(throws: MCPFailure(message)) { try MCPEventQuery.page(of: sorted, cursor: cursor, fingerprint: "other") }
        #expect(throws: MCPFailure(message)) { try MCPEventQuery.page(of: sorted, cursor: "xxx", fingerprint: "f") }
        #expect(throws: MCPFailure(message)) { try MCPEventQuery.page(of: sorted, cursor: "", fingerprint: "f") }
        #expect(throws: MCPFailure(message)) { try MCPEventQuery.page(of: sorted, cursor: "e30", fingerprint: "f") }
    }

    @Test("条件の印は、期間・カレンダー・キーワードで変わる")
    func fingerprint() {
        let period = DateInterval(start: at(0), end: at(23))
        let base = MCPEventQuery.fingerprint(period: period, calendarIDs: ["a", "b"], keyword: "x")
        #expect(base == MCPEventQuery.fingerprint(period: period, calendarIDs: ["b", "a"], keyword: " x "))
        #expect(base != MCPEventQuery.fingerprint(period: period, calendarIDs: ["a"], keyword: "x"))
        #expect(base != MCPEventQuery.fingerprint(period: period, calendarIDs: ["a", "b"], keyword: "y"))
        #expect(base != MCPEventQuery.fingerprint(period: DateInterval(start: at(1), end: at(23)), calendarIDs: ["a", "b"], keyword: "x"))
        #expect(base != MCPEventQuery.fingerprint(period: period, calendarIDs: nil, keyword: "x"))
    }

    @Test("100 件の出力の大きさを測る(Claude Code でそのまま会話に入る 50,000 文字より小さい)")
    func outputSize() {
        // 繰り返しの予定の ID(約 50 文字)、長めのタイトル、場所、招待付きの、重い側の予定。
        let events = (0..<100).map { index in
            makeEvent(
                "四半期の事業計画レビューと来期の目標のすり合わせ \(index)",
                at(9).addingTimeInterval(Double(index) * 3600),
                at(10).addingTimeInterval(Double(index) * 3600),
                calendarID: "5F0A2C1E-9B3D-4E7F-8A21-6C4D0E9B1F37",
                itemID: "7A1E3C55-0B2D-4F6A-9C8E-1D2B3A4C5D6E:abc",
                recurring: true,
                location: "本社 12 階 大会議室 A(オンラインあり)",
                invitation: true
            )
        }
        let items = JSONValue.array(events.map { MCPEventJSON.listItem($0, calendar: calendar) })
        let length = items.compactString().count
        print("MCP list_events 100 items: \(length) characters")
        #expect(length < 50_000)
    }

    // MARK: - 候補

    @Test("候補と CalendarEvent で、並び順のキーと ID が同じ")
    func candidateSortKeyMatchesEvent() {
        let events = [
            event("会議", at(10), at(11), itemID: "A"),
            event("終日", at(0), at(23, 59, 59), allDay: true, itemID: "B"),
            makeEvent("定例", at(9), at(10), itemID: "R", recurring: true, occurrenceDate: at(8)),
        ]
        for event in events {
            let candidate = MCPEventCandidate(event)
            #expect(candidate.sortKey == MCPEventQuery.SortKey(event))
            #expect(candidate.editableTitle == event.editableTitle)
            #expect(candidate.makeEvent() == event)
        }
    }

    @Test("候補でも、絞り込み・並べ替え・ページ分けは CalendarEvent と同じ結果")
    func candidatesBehaveLikeEvents() throws {
        let events = [
            event("c", at(11), itemID: "3", notes: "議題"),
            event("a", at(9), itemID: "1"),
            event("b", at(10), itemID: "2", location: "議題室"),
        ]
        let candidates = events.map { MCPEventCandidate($0) }
        let viaCandidates = MCPEventQuery.sorted(MCPEventQuery.filter(candidates, keyword: "議題")).compactMap { $0.makeEvent() }
        let viaEvents = MCPEventQuery.sorted(MCPEventQuery.filter(events, keyword: "議題"))
        #expect(viaCandidates == viaEvents)
        let page = try MCPEventQuery.page(of: MCPEventQuery.sorted(candidates), cursor: nil, fingerprint: "f", limit: 2)
        #expect(page.events.count == 2)
        #expect(page.totalCount == 3)
        #expect(page.nextCursor != nil)
    }
}
