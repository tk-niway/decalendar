import Foundation
import Testing
@testable import decalendar

/// 予定を読み込む期間(メイン、ミニ、今後の予定)の決め方。
struct EventLoadRangesTests {
    private let today = TestDate.make(2026, 11, 24)

    private func make(focus: Date, mini: Date) -> [DateInterval] {
        EventLoadRanges.make(focusDate: focus, miniMonthDate: mini, today: today)
    }

    @Test("今月を表示しているとき、3 つの期間は 1 つにまとまる")
    func currentMonthIsOneRange() {
        let ranges = make(focus: today, mini: today)
        // 11 月のマス目は 11/1(日)〜12/5。末尾の翌日は 12/6。今後の予定は今日 + 15 日(12/9)まで。
        #expect(ranges == [DateInterval(start: TestDate.make(2026, 11, 1), end: TestDate.make(2026, 12, 9))])
    }

    @Test("4 年を超えて離れた月でも、メインの期間はその月のマス目だけ")
    func farMonthKeepsRangeShort() throws {
        let far = TestDate.make(2035, 6, 15)
        let ranges = make(focus: far, mini: today)
        #expect(ranges.count == 2)
        let main = try #require(ranges.first { $0.contains(far) })
        #expect(main.duration <= 42 * 86_400 + 3_600)
        let upcoming = try #require(ranges.first { $0.contains(today) })
        #expect(upcoming.start <= today)
        for range in ranges {
            #expect(range.duration < 4 * 365 * 86_400)
        }
    }

    @Test("ミニだけを遠くに送ると、ミニの期間が別になる")
    func farMiniMonthIsSeparate() throws {
        let far = TestDate.make(2030, 1, 10)
        let ranges = make(focus: today, mini: far)
        #expect(ranges.count == 2)
        let mini = try #require(ranges.first { $0.contains(far) })
        #expect(mini.duration <= 42 * 86_400 + 3_600)
        #expect(ranges.first?.start == TestDate.make(2026, 11, 1))
    }

    @Test("メインとミニが同じ遠い月なら、期間は 2 つ")
    func sameFarMonth() {
        let far = TestDate.make(2033, 3, 3)
        #expect(make(focus: far, mini: far).count == 2)
    }

    @Test("重なる・接する期間をまとめ、離れた期間はまとめない")
    func merged() {
        func range(_ start: Int, _ end: Int) -> DateInterval {
            DateInterval(start: TestDate.make(2026, 11, start), end: TestDate.make(2026, 11, end))
        }
        // 重なる。
        #expect(EventLoadRanges.merged([range(1, 10), range(5, 15)]) == [range(1, 15)])
        // 接する。
        #expect(EventLoadRanges.merged([range(1, 10), range(10, 15)]) == [range(1, 15)])
        // 離れている。
        #expect(EventLoadRanges.merged([range(1, 5), range(10, 15)]) == [range(1, 5), range(10, 15)])
        // 順が逆の入力。
        #expect(EventLoadRanges.merged([range(10, 15), range(1, 5)]) == [range(1, 5), range(10, 15)])
        // 含まれる期間。
        #expect(EventLoadRanges.merged([range(1, 20), range(5, 10)]) == [range(1, 20)])
        // 長さ 0 の期間も残る。
        #expect(EventLoadRanges.merged([range(3, 3), range(10, 15)]) == [range(3, 3), range(10, 15)])
        #expect(EventLoadRanges.merged([]).isEmpty)
    }
}
