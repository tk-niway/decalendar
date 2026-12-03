import Foundation
import Testing
@testable import decalendar

struct MenuBarEventTests {
    private let zoomURL = URL(string: "https://zoom.us/j/123")!

    // MARK: - 対象にする予定の絞り込み

    @Test("非表示のカレンダーの予定を除く")
    func excludesHiddenCalendars() {
        let events = [
            makeEvent("A", at(14), at(15), calendarID: "h"),
            makeEvent("B", at(14, 10), at(15)),
        ]
        let result = pickMenuBarEvent(events, now: at(13, 55), options: makeOptions(hiddenCalendarIDs: ["h"]))
        #expect(result?.text == "B 15分後")
    }

    @Test("辞退した予定を除く")
    func excludesDeclined() {
        let events = [
            makeEvent("A", at(14), at(15), declined: true),
            makeEvent("B", at(14, 10), at(15)),
        ]
        #expect(pickMenuBarEvent(events, now: at(13, 55))?.text == "B 15分後")
    }

    @Test("「会議 URL のみ」がオンなら、会議 URL がある予定だけ")
    func meetingOnly() {
        let events = [
            makeEvent("A", at(14), at(15)),
            makeEvent("B", at(14, 10), at(15), meetingURL: zoomURL),
        ]
        #expect(pickMenuBarEvent(events, now: at(13, 55), options: makeOptions(meetingOnly: true))?.text == "B 15分後")
        #expect(pickMenuBarEvent(events, now: at(13, 55), options: makeOptions(meetingOnly: false))?.text == "A 5分後")
    }

    @Test("終日予定は、設定がオフなら出さない")
    func excludesAllDayWhenOff() {
        #expect(pickMenuBarEvent([makeAllDayEvent("出張")], now: at(10)) == nil)
    }

    @Test("翌日の予定は出さない", arguments: [
        (at(23, 30), 0),   // 常に表示
        (at(23, 50), 60),  // 60 分前から
    ])
    func excludesTomorrow(now: Date, leadMinutes: Int) {
        let tomorrow = makeEvent("A", TestDate.make(2026, 11, 25, 0, 10), TestDate.make(2026, 11, 25, 1))
        #expect(pickMenuBarEvent([tomorrow], now: now, options: makeOptions(leadMinutes: leadMinutes)) == nil)
    }

    @Test("翌日 0:00 ちょうどに始まる予定は出さない", arguments: [
        0,    // 常に表示
        60,   // 60 分前から
    ])
    func excludesStartingAtMidnight(leadMinutes: Int) {
        let midnight = makeEvent("A", TestDate.make(2026, 11, 25, 0), TestDate.make(2026, 11, 25, 1))
        #expect(pickMenuBarEvent([midnight], now: at(23, 59), options: makeOptions(leadMinutes: leadMinutes)) == nil)
    }

    @Test("今日の 23:59 に始まる予定は出す")
    func includesStartingAtLastMinute() {
        let late = makeEvent("A", at(23, 59), TestDate.make(2026, 11, 25, 0, 30))
        let result = pickMenuBarEvent([late], now: at(23), options: makeOptions(leadMinutes: 0))
        #expect(result?.text == "A 59分後")
    }

    @Test("前日から続く進行中の予定は出す")
    func includesOngoingFromYesterday() {
        let night = makeEvent("夜勤", TestDate.make(2026, 11, 23, 22), at(10))
        #expect(pickMenuBarEvent([night], now: at(9))?.text == "夜勤 あと1時間")
    }

    @Test("終了した予定は出さない(終了時刻ちょうども含む)")
    func excludesEnded() {
        #expect(pickMenuBarEvent([makeEvent("A", at(12), at(13))], now: at(13)) == nil)
    }

    @Test("予定がなければ nil")
    func noEvents() {
        #expect(pickMenuBarEvent([], now: at(10)) == nil)
    }

    // MARK: - 表示する予定の決め方と優先順

    @Test("表示を始める時間に入った次の予定は、進行中の予定より優先")
    func upcomingBeatsOngoing() {
        let events = [makeEvent("会議A", at(13), at(15)), makeEvent("会議B", at(14), at(15))]
        #expect(pickMenuBarEvent(events, now: at(13, 40))?.text == "会議B 20分後")
    }

    @Test("次の予定が表示を始める時間の外なら、進行中の予定")
    func ongoingWhenUpcomingIsFar() {
        let events = [makeEvent("会議A", at(13), at(15)), makeEvent("会議B", at(14), at(15))]
        #expect(pickMenuBarEvent(events, now: at(13, 20))?.text == "会議A あと1時間40分")
    }

    @Test("表示を始める時間の境目(以内に含む)", arguments: [
        (at(13, 30, 0), "B 30分後"),
        (at(13, 29, 59), nil),
    ] as [(Date, String?)])
    func leadBoundary(now: Date, expected: String?) {
        #expect(pickMenuBarEvent([makeEvent("B", at(14), at(15))], now: now)?.text == expected)
    }

    @Test("「常に表示」なら、今日の残りの予定があるかぎり表示")
    func alwaysShow() {
        let result = pickMenuBarEvent([makeEvent("X", at(18), at(19))], now: at(9), options: makeOptions(leadMinutes: 0))
        #expect(result?.text == "X 18:00")
    }

    @Test("時刻付きの予定がなければ終日予定")
    func allDayWhenNoTimedEvent() {
        let result = pickMenuBarEvent([makeAllDayEvent("出張")], now: at(10), options: makeOptions(showAllDay: true))
        #expect(result?.text == "出張")
    }

    @Test("進行中の時刻付きの予定は、終日予定より優先")
    func timedBeatsAllDay() {
        let events = [makeAllDayEvent("出張"), makeEvent("A", at(9), at(11))]
        #expect(pickMenuBarEvent(events, now: at(10), options: makeOptions(showAllDay: true))?.text == "A あと1時間")
    }

    @Test("開始時刻になったら進行中")
    func startingNowIsOngoing() {
        #expect(pickMenuBarEvent([makeEvent("X", at(14), at(15))], now: at(14))?.text == "X あと1時間")
    }

    // MARK: - 同じ段階での並び順

    @Test("開始が早い順(渡した順に関係なく)")
    func earlierStartFirst() {
        let events = [makeEvent("L", at(14, 20), at(15)), makeEvent("E", at(14, 10), at(15))]
        #expect(pickMenuBarEvent(events, now: at(14))?.text == "E 10分後")
    }

    @Test("開始が同じなら終了が早い順")
    func earlierEndFirst() {
        let events = [makeEvent("A", at(14), at(16)), makeEvent("B", at(14), at(15))]
        #expect(pickMenuBarEvent(events, now: at(13, 50))?.text == "B 10分後")
    }

    @Test("開始と終了が同じならタイトル順")
    func titleOrder() {
        let events = [makeEvent("Beta", at(14), at(15)), makeEvent("Alpha", at(14), at(15))]
        #expect(pickMenuBarEvent(events, now: at(13, 50))?.text == "Alpha 10分後")
    }

    @Test("進行中が複数なら開始が早いもの")
    func ongoingEarliestStart() {
        let events = [makeEvent("B", at(13), at(14)), makeEvent("A", at(12), at(16))]
        #expect(pickMenuBarEvent(events, now: at(13, 30))?.text == "A あと2時間30分")
    }

    // MARK: - 表示の形式と分の切り上げ

    @Test("開始前の表示(X 14:00〜15:00、常に表示)", arguments: [
        (at(13, 1), "X 59分後"),        // 60 分未満は「N分後」
        (at(13, 0), "X 14:00"),         // 60 分以上は開始時刻
        (at(13, 59, 30), "X 1分後"),    // 30 秒は 1 分に切り上げ
        (at(13, 55, 59), "X 5分後"),    // 4 分 1 秒は 5 分に切り上げ
        (at(13, 0, 30), "X 14:00"),     // 59 分 30 秒は 60 分に切り上げてから判定する(現在の挙動)
    ])
    func upcomingFormat(now: Date, expected: String) {
        let result = pickMenuBarEvent([makeEvent("X", at(14), at(15))], now: now, options: makeOptions(leadMinutes: 0))
        #expect(result?.text == expected)
    }

    @Test("開始時刻の書式(時は 0 埋めなし、分は 2 桁)")
    func startTimeFormat() {
        let result = pickMenuBarEvent([makeEvent("X", at(9, 5), at(10))], now: at(7), options: makeOptions(leadMinutes: 0))
        #expect(result?.text == "X 9:05")
    }

    @Test("進行中の表示(X 13:00〜15:00)", arguments: [
        (at(14, 35), "X あと25分"),       // 残り 60 分未満は「あとN分」
        (at(14, 0), "X あと1時間"),       // ちょうど N 時間は「0分」を付けない
        (at(13, 40), "X あと1時間20分"),  // 「あとN時間M分」
        (at(13, 0), "X あと2時間"),       // 開始時刻ちょうどは進行中。ちょうど 2 時間
        (at(14, 59, 30), "X あと1分"),    // 30 秒は 1 分に切り上げ
        (at(14, 0, 30), "X あと1時間"),   // 59 分 30 秒は 60 分に切り上げ(現在の挙動)
    ])
    func ongoingFormat(now: Date, expected: String) {
        #expect(pickMenuBarEvent([makeEvent("X", at(13), at(15))], now: now)?.text == expected)
    }

    // MARK: - タイトルの切り詰め

    @Test("タイトルを全角 12 文字相当で切り詰める", arguments: [
        ("あいうえおかきくけこさし", "あいうえおかきくけこさし"),                    // 全角 12 文字は切らない
        ("あいうえおかきくけこさしす", "あいうえおかきくけこさし…"),                  // 超えたら切り、「…」を付ける
        (String(repeating: "a", count: 24), String(repeating: "a", count: 24)),   // 半角は全角の半分
        (String(repeating: "a", count: 25), String(repeating: "a", count: 24) + "…"),
        ("定例MTG定例MTG定例MTG", "定例MTG定例MTG定例MTG"),                       // 全角と半角の混在(幅 21)
        ("定例MTG定例MTG定例MTG定例", "定例MTG定例MTG定例MTG定…"),                  // 混在で超える(幅 25)
        ("", ""),
    ])
    func truncated(_ title: String, _ expected: String) {
        #expect(MenuBarEvent.truncated(title) == expected)
    }

    @Test("メニューバーの文字でも切り詰める")
    func truncatesInText() {
        let result = pickMenuBarEvent([makeEvent("あいうえおかきくけこさしす", at(14), at(15))], now: at(13, 55))
        #expect(result?.text == "あいうえおかきくけこさし… 5分後")
    }

    // MARK: - タイトルを隠す設定

    @Test("タイトルを隠すと、開始前は時間だけ")
    func hideTitleUpcoming() {
        let result = pickMenuBarEvent([makeEvent("X", at(14), at(15))], now: at(13, 55), options: makeOptions(hideTitle: true))
        #expect(result?.text == "5分後")
    }

    @Test("タイトルを隠すと、進行中は時間だけ")
    func hideTitleOngoing() {
        let result = pickMenuBarEvent([makeEvent("X", at(14), at(15))], now: at(14, 35), options: makeOptions(hideTitle: true))
        #expect(result?.text == "あと25分")
    }

    @Test("タイトルを隠すと、終日予定は出さない")
    func hideTitleExcludesAllDay() {
        let result = pickMenuBarEvent([makeAllDayEvent("出張")], now: at(10), options: makeOptions(showAllDay: true, hideTitle: true))
        #expect(result == nil)
    }

    @Test("タイトルを隠すと、「会議に参加」の項目名にもタイトルを出さない")
    func hideTitleInJoinTitle() {
        let result = pickMenuBarEvent(
            [makeEvent("X", at(14), at(15), meetingURL: zoomURL)],
            now: at(13, 55),
            options: makeOptions(hideTitle: true)
        )
        #expect(result?.joinTitle == "会議に参加")
    }

    // MARK: - 「会議に参加」の項目名

    @Test("会議 URL があれば、項目名と URL を返す")
    func joinTitleWithURL() {
        let result = pickMenuBarEvent([makeEvent("定例", at(14), at(15), meetingURL: zoomURL)], now: at(13, 55))
        #expect(result == MenuBarEvent(text: "定例 5分後", joinTitle: "会議に参加(定例)", meetingURL: zoomURL))
    }

    @Test("会議 URL がなければ、項目なし")
    func joinTitleWithoutURL() {
        let result = pickMenuBarEvent([makeEvent("定例", at(14), at(15))], now: at(13, 55))
        #expect(result?.text == "定例 5分後")
        #expect(result?.joinTitle == nil)
    }

    @Test("項目名のタイトルも切り詰める")
    func joinTitleIsTruncated() {
        let result = pickMenuBarEvent(
            [makeEvent("あいうえおかきくけこさしす", at(14), at(15), meetingURL: zoomURL)],
            now: at(13, 55)
        )
        #expect(result?.joinTitle == "会議に参加(あいうえおかきくけこさし…)")
    }

    @Test("終日予定でも項目を出す")
    func joinTitleForAllDay() {
        let result = pickMenuBarEvent([makeAllDayEvent("出張", meetingURL: zoomURL)], now: at(10), options: makeOptions(showAllDay: true))
        #expect(result?.joinTitle == "会議に参加(出張)")
    }

    // MARK: - 同じ会議のほかのカレンダーの分で不参加

    @Test("同じ会議のほかのカレンダーの分で不参加なら除く(並び順に関係なく)", arguments: [false, true])
    func declinedInOtherCalendarExcludesMeeting(reversed: Bool) {
        let events = [
            makeEvent("定例", at(14), at(15), calendarID: "A", declined: false, externalID: "uid-1"),
            makeEvent("定例", at(14), at(15), calendarID: "B", declined: true, externalID: "uid-1"),
        ]
        #expect(pickMenuBarEvent(reversed ? events.reversed() : events, now: at(13, 55)) == nil)
    }

    @Test("非表示のカレンダーの分で不参加でも、表示のカレンダーの分を除く")
    func declinedInHiddenCalendarExcludesVisibleMeeting() {
        let meeting = [
            makeEvent("定例", at(14), at(15), calendarID: "v", externalID: "uid-1"),
            makeEvent("定例", at(14), at(15), calendarID: "h", declined: true, externalID: "uid-1"),
        ]
        let options = makeOptions(hiddenCalendarIDs: ["h"])
        #expect(pickMenuBarEvent(meeting, now: at(13, 55), options: options) == nil)
        let other = makeEvent("C", at(14, 10), at(15))
        #expect(pickMenuBarEvent(meeting + [other], now: at(13, 55), options: options)?.text == "C 15分後")
    }

    @Test("同じ ID でも開始が違う回は、回ごとに判定する")
    func sameIDDifferentStartIsNotExcluded() {
        let events = [
            makeEvent("定例", at(14), at(15), calendarID: "A", declined: true, externalID: "uid-1"),
            makeEvent("定例", at(15), at(16), calendarID: "B", externalID: "uid-1"),
        ]
        let result = pickMenuBarEvent(events, now: at(14, 55), options: makeOptions(leadMinutes: 0))
        #expect(result?.text == "定例 5分後")
    }

    @Test("開始が同じでも ID が違う不参加の予定は、関係ない")
    func sameStartDifferentIDIsNotExcluded() {
        let events = [
            makeEvent("X", at(14), at(15), calendarID: "A", declined: true, externalID: "uid-1"),
            makeEvent("B", at(14), at(15), calendarID: "B", externalID: "uid-2"),
        ]
        #expect(pickMenuBarEvent(events, now: at(13, 55))?.text == "B 5分後")
    }

    @Test("ID がない予定どうしは、同じ会議とみなさない")
    func missingExternalIDIsNotMatched() {
        let events = [
            makeEvent("X", at(14), at(15), declined: true),
            makeEvent("B", at(14), at(15)),
        ]
        #expect(pickMenuBarEvent(events, now: at(13, 55))?.text == "B 5分後")
    }

    @Test("ID が空・空白だけの予定どうしは、同じ会議とみなさない", arguments: ["", "  "])
    func blankExternalIDIsNotMatched(blank: String) {
        let events = [
            makeEvent("X", at(14), at(15), declined: true, externalID: blank),
            makeEvent("B", at(14), at(15), externalID: blank),
        ]
        #expect(pickMenuBarEvent(events, now: at(13, 55))?.text == "B 5分後")
    }

    @Test("同じ会議のどの分も不参加でなければ、出す")
    func nonDeclinedOnlyMeetingIsKept() {
        let events = [
            makeEvent("定例", at(14), at(15), calendarID: "A", externalID: "uid-1"),
            makeEvent("定例", at(14), at(15), calendarID: "B", externalID: "uid-1"),
            makeEvent("定例", at(14), at(15), calendarID: "C", externalID: "uid-1"),
        ]
        #expect(pickMenuBarEvent(events, now: at(13, 55))?.text == "定例 5分後")
    }

    @Test("除いた会議には「会議に参加」の項目も出ない")
    func declinedMeetingHasNoJoinItem() {
        let events = [
            makeEvent("定例", at(14), at(15), calendarID: "A", meetingURL: zoomURL, externalID: "uid-1"),
            makeEvent("定例", at(14), at(15), calendarID: "B", declined: true, externalID: "uid-1"),
            makeEvent("C", at(14, 10), at(15)),
        ]
        let result = pickMenuBarEvent(events, now: at(13, 55))
        #expect(result?.text == "C 15分後")
        #expect(result?.joinTitle == nil)
    }

    // MARK: - 絞り込みが進行中の予定・終日予定にも効く

    /// 対象から外れる理由。
    nonisolated enum ExcludeReason: CaseIterable {
        case hiddenCalendar
        case declined
        case declinedElsewhere
        case noMeetingURL
    }

    /// 理由に合わせて、対象から外れる予定と設定を作る。
    private func makeExcluded(
        _ reason: ExcludeReason,
        title: String,
        start: Date,
        end: Date,
        allDay: Bool
    ) -> (events: [CalendarEvent], options: MenuBarEventOptions) {
        switch reason {
        case .hiddenCalendar:
            return (
                [makeEvent(title, start, end, allDay: allDay, calendarID: "h", meetingURL: zoomURL)],
                makeOptions(hiddenCalendarIDs: ["h"], showAllDay: true)
            )
        case .declined:
            return (
                [makeEvent(title, start, end, allDay: allDay, meetingURL: zoomURL, declined: true)],
                makeOptions(showAllDay: true)
            )
        case .declinedElsewhere:
            return (
                [
                    makeEvent(title, start, end, allDay: allDay, calendarID: "A", meetingURL: zoomURL, externalID: "uid-x"),
                    makeEvent(title, start, end, allDay: allDay, calendarID: "B", declined: true, externalID: "uid-x"),
                ],
                makeOptions(showAllDay: true)
            )
        case .noMeetingURL:
            return (
                [makeEvent(title, start, end, allDay: allDay)],
                makeOptions(meetingOnly: true, showAllDay: true)
            )
        }
    }

    @Test("対象から外れた進行中の予定は飛ばして、別の予定を出す", arguments: ExcludeReason.allCases)
    func skipsExcludedOngoing(reason: ExcludeReason) {
        let excluded = makeExcluded(reason, title: "A", start: at(13), end: at(15), allDay: false)
        let other = makeEvent("C", at(13, 10), at(16), meetingURL: zoomURL)
        let result = pickMenuBarEvent(excluded.events + [other], now: at(13, 30), options: excluded.options)
        #expect(result?.text == "C あと2時間30分")
    }

    @Test("対象から外れた進行中の予定しかなければ、何も出さない", arguments: ExcludeReason.allCases)
    func excludedOngoingOnly(reason: ExcludeReason) {
        let excluded = makeExcluded(reason, title: "A", start: at(13), end: at(15), allDay: false)
        #expect(pickMenuBarEvent(excluded.events, now: at(13, 30), options: excluded.options) == nil)
    }

    @Test("対象から外れた終日予定は飛ばして、別の終日予定を出す", arguments: ExcludeReason.allCases)
    func skipsExcludedAllDay(reason: ExcludeReason) {
        let excluded = makeExcluded(
            reason, title: "出張A", start: TestDate.make(2026, 11, 24), end: TestDate.make(2026, 11, 25), allDay: true
        )
        let other = makeAllDayEvent("出張B", meetingURL: zoomURL)
        let result = pickMenuBarEvent(excluded.events + [other], now: at(10), options: excluded.options)
        #expect(result?.text == "出張B")
    }

    @Test("対象から外れた終日予定しかなければ、何も出さない", arguments: ExcludeReason.allCases)
    func excludedAllDayOnly(reason: ExcludeReason) {
        let excluded = makeExcluded(
            reason, title: "出張A", start: TestDate.make(2026, 11, 24), end: TestDate.make(2026, 11, 25), allDay: true
        )
        #expect(pickMenuBarEvent(excluded.events, now: at(10), options: excluded.options) == nil)
    }
}
