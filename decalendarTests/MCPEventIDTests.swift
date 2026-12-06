import Foundation
import Testing
@testable import decalendar

struct MCPEventIDTests {
    @Test("繰り返しでない予定の ID")
    func single() {
        let event = makeEvent("会議", at(10), at(11), itemID: "ABC-123")
        #expect(MCPEventID.string(for: event) == "e.ABC-123")
        #expect(MCPEventID("e.ABC-123") == .single(itemID: "ABC-123"))
    }

    @Test("繰り返しの予定の回の ID は、回の元の開始日時(UTC)を含む")
    func occurrence() {
        // 2026-11-24 10:00 JST = 2026-11-24 01:00 UTC
        let event = makeEvent("定例", at(10), at(11), itemID: "ABC", recurring: true, occurrenceDate: at(10))
        #expect(MCPEventID.string(for: event) == "r.20261124T010000Z.ABC")
        #expect(MCPEventID("r.20261124T010000Z.ABC") == .occurrence(itemID: "ABC", occurrenceDate: at(10)))
    }

    @Test("ほかで動かした回でも、ID は回の元の開始日時を使う")
    func movedOccurrence() {
        let event = makeEvent("定例", at(15), at(16), itemID: "ABC", recurring: true, occurrenceDate: at(10))
        #expect(MCPEventID.string(for: event) == "r.20261124T010000Z.ABC")
    }

    @Test("calendarItemIdentifier に . や @ や : を含んでも分けられる", arguments: [
        "a.b.c", "x@y.com", "UUID:1234:ABCD", ".", "r.20261124T010000Z.x", "e.e.e",
    ])
    func awkwardIdentifiers(itemID: String) {
        let single = makeEvent("会議", at(10), at(11), itemID: itemID)
        #expect(MCPEventID(MCPEventID.string(for: single)) == .single(itemID: itemID))
        let recurring = makeEvent("定例", at(10), at(11), itemID: itemID, recurring: true, occurrenceDate: at(10))
        #expect(MCPEventID(MCPEventID.string(for: recurring)) == .occurrence(itemID: itemID, occurrenceDate: at(10)))
    }

    @Test("壊れた ID は読めない", arguments: [
        "", "e.", "x.ABC", "ABC", "r.", "r.20261124T010000Z", "r.20261124T010000Z.", "r.20261124T010000ZABC",
        "r.2026112AT010000Z.ABC", "r.20261324T010000Z.ABC", "r.20260230T010000Z.ABC", "r.20261124T250000Z.ABC",
        "r.20261124 010000Z.ABC", "r.20261124T010000X.ABC", "e",
    ])
    func broken(text: String) {
        #expect(MCPEventID(text) == nil)
    }

    // MARK: - 回の選び方

    private func occurrence(_ itemID: String, _ occurrence: Date) -> CalendarEvent {
        makeEvent("定例", occurrence, occurrence.addingTimeInterval(3600), itemID: itemID, recurring: true, occurrenceDate: occurrence)
    }

    @Test("同じ識別子で、1 秒未満の差の回を選ぶ")
    func pickWithin() {
        let candidates = [occurrence("A", at(10, 0, 0).addingTimeInterval(0.6))]
        #expect(MCPOccurrenceMatch.pick(candidates: candidates, itemID: "A", occurrenceDate: at(10)) != nil)
    }

    @Test("1 秒以上の差は選ばない")
    func pickTooFar() {
        #expect(MCPOccurrenceMatch.pick(candidates: [occurrence("A", at(10, 0, 1))], itemID: "A", occurrenceDate: at(10)) == nil)
        #expect(MCPOccurrenceMatch.pick(candidates: [occurrence("A", at(9, 59, 59))], itemID: "A", occurrenceDate: at(10)) == nil)
    }

    @Test("ほかの識別子は選ばない")
    func pickOtherItem() {
        #expect(MCPOccurrenceMatch.pick(candidates: [occurrence("B", at(10))], itemID: "A", occurrenceDate: at(10)) == nil)
    }

    @Test("候補が複数なら、差の小さい方")
    func pickClosest() {
        let far = occurrence("A", at(10).addingTimeInterval(0.9))
        let near = occurrence("A", at(10).addingTimeInterval(0.2))
        let picked = MCPOccurrenceMatch.pick(candidates: [far, near], itemID: "A", occurrenceDate: at(10))
        #expect(picked?.occurrenceDate == near.occurrenceDate)
    }

    @Test("候補なし")
    func pickNone() {
        #expect(MCPOccurrenceMatch.pick(candidates: [], itemID: "A", occurrenceDate: at(10)) == nil)
    }

    @Test("make(itemID:isRecurring:occurrenceDate:startDate:) と make(for:) が同じ ID を作る")
    func makeFromPartsMatchesMakeFromEvent() {
        let recurring = makeEvent("定例", at(15), at(16), itemID: "ABC", recurring: true, occurrenceDate: at(10))
        let single = makeEvent("会議", at(10), at(11), itemID: "XYZ")
        for event in [recurring, single] {
            #expect(
                MCPEventID.make(
                    itemID: event.itemID, isRecurring: event.isRecurring, occurrenceDate: event.occurrenceDate, startDate: event.startDate
                ) == MCPEventID.make(for: event)
            )
        }
        // 繰り返しで、回の元の日時がなければ、開始日時を使う。
        #expect(
            MCPEventID.make(itemID: "ABC", isRecurring: true, occurrenceDate: nil, startDate: at(10))
                == .occurrence(itemID: "ABC", occurrenceDate: at(10))
        )
        // 繰り返しでなければ、回の日時があっても使わない。
        #expect(
            MCPEventID.make(itemID: "XYZ", isRecurring: false, occurrenceDate: at(9), startDate: at(10)) == .single(itemID: "XYZ")
        )
    }
}
