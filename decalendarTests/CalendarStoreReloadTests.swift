import Foundation
import Testing
@testable import decalendar

/// `CalendarStore` の読み直しの回数。カレンダーへのアクセスの有無に関わらず、`onEventsReload` が読み直しごとに呼ばれることで数える。
struct CalendarStoreReloadTests {
    private struct WriteFailure: Error {}

    private final class Fixture {
        let sleeper: ManualSleeper
        let clock: ManualClock
        let gate: ChangeNotificationGate
        let store: CalendarStore
        private(set) var reloadCount = 0

        /// 待ちの作業が走り出す機会を与える。
        func settle() async {
            for _ in 0..<20 { await Task.yield() }
        }

        init() {
            let sleeper = ManualSleeper()
            let clock = ManualClock()
            self.sleeper = sleeper
            self.clock = clock
            gate = ChangeNotificationGate(now: { clock.now() }, sleep: { try await sleeper.sleep($0) })
            store = CalendarStore(changeGate: gate, observesStoreChanges: false)
            store.onEventsReload = { [unowned self] in reloadCount += 1 }
        }
    }

    private let range = DateInterval(start: TestDate.make(2026, 11, 1), end: TestDate.make(2026, 12, 1))
    private let otherRange = DateInterval(start: TestDate.make(2026, 12, 1), end: TestDate.make(2027, 1, 1))

    // MARK: - 期間が同じなら読み直さない

    @Test("初回は読む")
    func firstLoadReloads() async {
        let f = Fixture()
        f.store.reloadIfNeeded(ranges: [range])
        #expect(f.reloadCount == 1)
        #expect(f.store.lastRanges == [range])
    }

    @Test("同じ期間は読まない。読まなかったときは onEventsReload も呼ばない")
    func sameRangeDoesNotReload() async {
        let f = Fixture()
        f.store.reloadIfNeeded(ranges: [range])
        f.store.reloadIfNeeded(ranges: [range])
        f.store.reloadIfNeeded(ranges: [range])
        #expect(f.reloadCount == 1)
    }

    @Test("期間が違えば読む")
    func differentRangeReloads() async {
        let f = Fixture()
        f.store.reloadIfNeeded(ranges: [range])
        f.store.reloadIfNeeded(ranges: [otherRange])
        #expect(f.reloadCount == 2)
        #expect(f.store.lastRanges == [otherRange])
    }

    @Test("期間の配列が同じなら読まない。1 つでも違えば読む")
    func rangesCompareAsArray() async {
        let f = Fixture()
        f.store.reloadIfNeeded(ranges: [range, otherRange])
        f.store.reloadIfNeeded(ranges: [range, otherRange])
        #expect(f.reloadCount == 1)
        let third = DateInterval(start: TestDate.make(2027, 3, 1), end: TestDate.make(2027, 4, 1))
        f.store.reloadIfNeeded(ranges: [range, third])
        #expect(f.reloadCount == 2)
        #expect(f.store.lastRanges == [range, third])
    }

    @Test("force が true なら、同じ期間でも読む")
    func forceReloads() async {
        let f = Fixture()
        f.store.reloadIfNeeded(ranges: [range])
        f.store.reloadIfNeeded(ranges: [range], force: true)
        #expect(f.reloadCount == 2)
    }

    // MARK: - 書き込みと変更通知

    @Test("書き込みの成功の直後に、読み直しが 1 回")
    func commitReloadsOnce() async throws {
        let f = Fixture()
        f.store.reload(ranges: [range])
        let before = f.reloadCount
        try f.store.commit {}
        #expect(f.reloadCount == before + 1)
    }

    @Test("書き込みの直後に届く通知 1 件では、待ちを作らず、読み直しも増えない")
    func notificationAfterCommitIsIgnored() async throws {
        let f = Fixture()
        f.store.reload(ranges: [range])
        try f.store.commit {}
        let before = f.reloadCount
        f.store.storeDidChange()
        await f.settle()
        #expect(f.sleeper.durations.isEmpty)
        #expect(f.reloadCount == before)
    }

    @Test("もう一度通知が届くと(ほかのアプリの変更)、待ちの後に読み直しが 1 回増える")
    func secondNotificationReloadsAfterWait() async throws {
        let f = Fixture()
        f.store.reload(ranges: [range])
        try f.store.commit {}
        f.store.storeDidChange()
        await f.settle()
        let before = f.reloadCount
        f.store.storeDidChange()
        await f.settle()
        #expect(f.sleeper.durations.count == 1)
        #expect(f.reloadCount == before)
        let task = f.gate.pendingTask
        f.sleeper.finishNewest()
        await task?.value
        #expect(f.reloadCount == before + 1)
    }

    @Test("失敗する書き込みでは、読み直さず、権利も持たない(続く通知は読み直す)")
    func failedCommitKeepsNoRight() async {
        let f = Fixture()
        f.store.reload(ranges: [range])
        let before = f.reloadCount
        #expect(throws: WriteFailure.self) {
            try f.store.commit { throw WriteFailure() }
        }
        #expect(f.reloadCount == before)
        f.store.storeDidChange()
        await f.settle()
        #expect(f.sleeper.durations.count == 1)
        let task = f.gate.pendingTask
        f.sleeper.finishNewest()
        await task?.value
        #expect(f.reloadCount == before + 1)
    }

    @Test("読み直しを行うと、待っていた通知の読み直しは取り消される")
    func reloadCancelsPendingNotification() async {
        let f = Fixture()
        f.store.reload(ranges: [range])
        f.store.storeDidChange()
        await f.settle()
        f.store.reload(ranges: [otherRange])
        let before = f.reloadCount
        f.sleeper.finishNewest()
        for _ in 0..<20 { await Task.yield() }
        #expect(f.reloadCount == before)
    }
}
