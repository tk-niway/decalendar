import Foundation
import Testing
@testable import decalendar

nonisolated private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
    TestDate.make(year, month, day)
}

struct FocusDateTests {
    private let today = date(2026, 11, 24)

    private func moved(_ focus: Date, _ mode: DisplayMode, _ step: Int, today: Date? = nil) -> Date {
        FocusDate.moved(from: focus, mode: mode, step: step, today: today ?? self.today)
    }

    // MARK: - 月送り

    @Test("月送りで今日のある月に移ると今日になる")
    func monthMoveToTodayMonth() {
        #expect(moved(date(2026, 12, 1), .month, -1) == today)
        #expect(moved(date(2026, 10, 1), .month, 1) == today)
    }

    @Test("月送りで今日のない月に移ると 1 日になる")
    func monthMoveToOtherMonth() {
        #expect(moved(today, .month, 1) == date(2026, 12, 1))
        #expect(moved(today, .month, -1) == date(2026, 10, 1))
        #expect(moved(date(2027, 1, 31), .month, 1) == date(2027, 2, 1))
        #expect(moved(date(2026, 3, 31), .month, -1) == date(2026, 2, 1))
    }

    @Test("月送りの年またぎ")
    func monthMoveAcrossYear() {
        #expect(moved(date(2026, 12, 1), .month, 1) == date(2027, 1, 1))
        #expect(moved(date(2027, 1, 1), .month, -1) == date(2026, 12, 1))
        // 今日が翌年 1 月なら、そこでは今日。
        let januaryToday = date(2027, 1, 15)
        #expect(moved(date(2026, 12, 1), .month, 1, today: januaryToday) == januaryToday)
    }

    // MARK: - 週送り

    @Test("週送りは 7 日ずつ")
    func weekMove() {
        #expect(moved(date(2026, 11, 18), .week, 1) == date(2026, 11, 25))
        #expect(moved(date(2026, 11, 18), .week, -1) == date(2026, 11, 11))
        #expect(moved(date(2026, 12, 30), .week, 1) == date(2027, 1, 6))
        #expect(moved(date(2027, 1, 3), .week, -1) == date(2026, 12, 27))
    }

    @Test("週送りで今日の週に戻っても、今日に丸めない")
    func weekMoveBackToTodayWeek() {
        #expect(moved(date(2026, 12, 1), .week, -1) == date(2026, 11, 24))
        #expect(moved(date(2026, 11, 17), .week, 1) == date(2026, 11, 24))
        #expect(moved(date(2026, 12, 3), .week, -1) == date(2026, 11, 26))
    }

    // MARK: - 今日を表示しているか

    @Test("月表示で今日を表示しているか")
    func monthShowingToday() {
        #expect(FocusDate.isShowingToday(focus: date(2026, 11, 1), mode: .month, today: today))
        #expect(FocusDate.isShowingToday(focus: date(2026, 11, 30), mode: .month, today: today))
        #expect(!FocusDate.isShowingToday(focus: date(2026, 10, 31), mode: .month, today: today))
        #expect(!FocusDate.isShowingToday(focus: date(2026, 12, 1), mode: .month, today: today))
    }

    @Test("週表示で今日を表示しているか")
    func weekShowingToday() {
        // 今日(11/24)の週は 11/22(日)〜11/28(土)。
        for day in 22...28 {
            #expect(FocusDate.isShowingToday(focus: date(2026, 11, day), mode: .week, today: today))
        }
        #expect(!FocusDate.isShowingToday(focus: date(2026, 11, 21), mode: .week, today: today))
        #expect(!FocusDate.isShowingToday(focus: date(2026, 11, 29), mode: .week, today: today))
    }

    @Test("月の端の週でも今日を正しく判定する")
    func weekShowingTodayAtMonthEdge() {
        // 12/1(火)の週は 11/29〜12/5。今日が 11/30 のときは含む。
        let edgeToday = date(2026, 11, 30)
        #expect(FocusDate.isShowingToday(focus: date(2026, 12, 1), mode: .week, today: edgeToday))
        #expect(!FocusDate.isShowingToday(focus: date(2026, 12, 6), mode: .week, today: edgeToday))
    }

    // MARK: - 月表示から週表示

    @Test("基準の日が今日なら、今日の週")
    func monthToWeekToday() {
        #expect(FocusDate.firstDay(of: today, mode: .week) == date(2026, 11, 22))
    }

    @Test("ミニカレンダーで選んだ日の週")
    func monthToWeekSelectedDay() {
        #expect(FocusDate.firstDay(of: date(2026, 12, 16), mode: .week) == date(2026, 12, 13))
    }

    @Test("今日のない月は、1 日を含む週(前の月の日を含む)")
    func monthToWeekFirstOfMonth() {
        #expect(FocusDate.firstDay(of: date(2026, 12, 1), mode: .week) == date(2026, 11, 29))
    }

    // MARK: - 週表示から月表示

    @Test("基準の日を含む月になる")
    func weekToMonth() {
        // 週は 11/29〜12/5。
        #expect(FocusDate.firstDay(of: date(2026, 12, 2), mode: .month) == date(2026, 12, 1))
        #expect(FocusDate.firstDay(of: date(2026, 11, 30), mode: .month) == date(2026, 11, 1))
    }

    @Test("年をまたぐ週でも、基準の日がある方の月になる")
    func weekToMonthAcrossYear() {
        // 週は 12/27〜1/2。
        #expect(FocusDate.firstDay(of: date(2026, 12, 31), mode: .month) == date(2026, 12, 1))
        #expect(FocusDate.firstDay(of: date(2027, 1, 1), mode: .month) == date(2027, 1, 1))
    }

    // MARK: - 切り替えと月送りの組み合わせ

    @Test("切り替えても基準の日は変わらないので、往復しても表示する期間が同じ")
    func roundTrip() {
        let focus = date(2026, 12, 16)
        // 月 → 週 → 月: 基準の日を変えない限り、月の先頭は元の月のまま。
        #expect(FocusDate.firstDay(of: focus, mode: .week) == date(2026, 12, 13))
        #expect(FocusDate.firstDay(of: focus, mode: .month) == date(2026, 12, 1))
    }

    @Test("今日の月から次へ、前へで今日に戻る")
    func monthRoundTripReturnsToday() {
        let next = moved(today, .month, 1)
        #expect(next == date(2026, 12, 1))
        #expect(moved(next, .month, -1) == today)
    }

    @Test("月送りで今日のない月に移ってから週表示にすると、その月の 1 日の週")
    func moveThenWeek() {
        let next = moved(today, .month, 1)
        #expect(FocusDate.firstDay(of: next, mode: .week) == date(2026, 11, 29))
    }
}
