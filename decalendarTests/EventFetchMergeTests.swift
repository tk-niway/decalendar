import Testing
@testable import decalendar

/// 期間ごとに取った予定を 1 つにする。
struct EventFetchMergeTests {
    private struct Item: Equatable {
        let key: Int
        let label: String
    }

    private func merge(_ batches: [[Item]]) -> [Item] {
        EventFetchMerge.merge(batches) { $0.key }
    }

    @Test("期間が 1 つなら、そのまま返す(同じ期間の中の重複も残す)")
    func singleBatchIsUnchanged() {
        let batch = [Item(key: 1, label: "a"), Item(key: 1, label: "b"), Item(key: 2, label: "c")]
        #expect(merge([batch]) == batch)
        #expect(merge([]).isEmpty)
    }

    @Test("後の期間の、前に出たキーを除く")
    func laterBatchSkipsEarlierKeys() {
        let first = [Item(key: 1, label: "a"), Item(key: 2, label: "b")]
        let second = [Item(key: 2, label: "b2"), Item(key: 3, label: "c")]
        #expect(merge([first, second]) == [Item(key: 1, label: "a"), Item(key: 2, label: "b"), Item(key: 3, label: "c")])
    }

    @Test("順は、前の期間の順、後の期間の新しいものの順")
    func orderIsKept() {
        let first = [Item(key: 5, label: "5"), Item(key: 1, label: "1")]
        let second = [Item(key: 9, label: "9"), Item(key: 1, label: "x"), Item(key: 3, label: "3")]
        #expect(merge([first, second]).map(\.key) == [5, 1, 9, 3])
    }

    @Test("同じ期間の中の重複は、後の期間があっても残す")
    func duplicatesInsideBatchRemain() {
        let first = [Item(key: 1, label: "a"), Item(key: 1, label: "b")]
        let second = [Item(key: 2, label: "c"), Item(key: 2, label: "d")]
        #expect(merge([first, second]).map(\.label) == ["a", "b", "c", "d"])
    }
}
