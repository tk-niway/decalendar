import Testing
@testable import decalendar

struct EventCalendarChoiceTests {
    private let work = makeCalendarInfo("work")
    private let home = makeCalendarInfo("home")
    private let readOnly = makeCalendarInfo("subscribed", writable: false)

    @Test("候補は、書き込めないものとメインで非表示のものを除き、順を保つ")
    func candidates() {
        let result = EventCalendarChoice.candidates(from: [home, readOnly, work], hiddenInMain: ["home"])
        #expect(result.map(\.id) == ["work"])
        let all = EventCalendarChoice.candidates(from: [home, readOnly, work], hiddenInMain: [])
        #expect(all.map(\.id) == ["home", "work"])
    }

    @Test("初期選択は、前回、既定、先頭の順")
    func initialSelection() {
        let list = [work, home]
        #expect(EventCalendarChoice.initialCalendarID(candidates: list, lastUsedID: "home", systemDefaultID: "work") == "home")
        #expect(EventCalendarChoice.initialCalendarID(candidates: list, lastUsedID: "gone", systemDefaultID: "home") == "home")
        #expect(EventCalendarChoice.initialCalendarID(candidates: list, lastUsedID: "gone", systemDefaultID: "gone") == "work")
        #expect(EventCalendarChoice.initialCalendarID(candidates: list, lastUsedID: nil, systemDefaultID: "home") == "home")
        #expect(EventCalendarChoice.initialCalendarID(candidates: [], lastUsedID: "home", systemDefaultID: "work") == nil)
    }

    @Test("選び直しは、選んでいるものが候補にあればそのまま")
    func reconcileKeeps() {
        let result = EventCalendarChoice.reconcile(selectedID: "home", candidates: [work, home], lastUsedID: "work", systemDefaultID: "work")
        #expect(result == "home")
    }

    @Test("選んでいるものが候補から消えたか nil なら、初期選択になる")
    func reconcileFallsBack() {
        let list = [work, home]
        #expect(EventCalendarChoice.reconcile(selectedID: "gone", candidates: list, lastUsedID: "home", systemDefaultID: "work") == "home")
        #expect(EventCalendarChoice.reconcile(selectedID: nil, candidates: list, lastUsedID: nil, systemDefaultID: "home") == "home")
    }

    @Test("候補が空なら nil")
    func reconcileEmpty() {
        #expect(EventCalendarChoice.reconcile(selectedID: "work", candidates: [], lastUsedID: nil, systemDefaultID: nil) == nil)
    }
}
