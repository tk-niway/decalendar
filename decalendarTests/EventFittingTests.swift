import CoreGraphics
import Testing
@testable import decalendar

struct EventFittingTests {
    private typealias Case = (count: Int, height: CGFloat, shown: Int, hidden: Int)

    /// 1 時間ずつずれた予定を n 件作る。
    private func makeEvents(_ count: Int) -> [CalendarEvent] {
        (0..<count).map { makeEvent("E\($0)", at(9 + $0), at(10 + $0)) }
    }

    @Test("行の高さ 18、「他 N 件」の行の高さ 18(月表示と同じ形)", arguments: [
        (0, 100, 0, 0),   // 0 件
        (2, 100, 2, 0),   // 余裕をもって収まる
        (3, 54, 3, 0),    // ちょうど収まる(最後の予定のあとは「他 N 件」の分を空けない)
        (4, 54, 2, 2),    // 収まらないときは最後の 1 行を「他 N 件」に使う
        (10, 90, 4, 6),   // 5 行分の高さ: 4 件 +「他 6 件」
        (2, 18, 0, 2),    // 1 行分しかなければ「他 2 件」だけ
        (1, 18, 1, 0),    // 1 件がちょうど収まる
        (1, 17, 0, 1),    // 1 行に満たない
        (1, 0, 0, 1),     // 高さが 0
    ] as [Case])
    func uniformHeight(count: Int, height: CGFloat, shown: Int, hidden: Int) {
        let events = makeEvents(count)
        let result = EventFitting.fit(events, availableHeight: height, moreLineHeight: 18, height: { _ in 18 })
        #expect(result.shown.count == shown)
        #expect(result.hiddenCount == hidden)
        // 表示するのは、渡した順の先頭から。
        #expect(result.shown.map(\.id) == events.prefix(shown).map(\.id))
    }

    @Test("行の高さが予定によって違う(週表示と同じ形。終日 24、時刻付き 42、「他 N 件」20)")
    func variableHeight() {
        let events = [
            makeEvent("終日", at(0), at(0), allDay: true),
            makeEvent("A", at(9), at(10)),
            makeEvent("B", at(11), at(12)),
        ]
        let height: (CalendarEvent) -> CGFloat = { $0.isAllDay ? 24 : 42 }

        let tight = EventFitting.fit(events, availableHeight: 90, moreLineHeight: 20, height: height)
        #expect(tight.shown.map(\.title) == ["終日", "A"])
        #expect(tight.hiddenCount == 1)

        let roomy = EventFitting.fit(events, availableHeight: 108, moreLineHeight: 20, height: height)
        #expect(roomy.shown.count == 3)
        #expect(roomy.hiddenCount == 0)
    }
}
