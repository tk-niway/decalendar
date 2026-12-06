import Foundation
import Testing
@testable import decalendar

/// 変更通知のまとめと、自分の書き込みの通知の扱い。時間は偽物に差し替え、実際には待たない。
struct ChangeNotificationGateTests {
    private final class Fixture {
        let sleeper: ManualSleeper
        let clock: ManualClock
        let gate: ChangeNotificationGate
        private(set) var fireCount = 0

        init() {
            let sleeper = ManualSleeper()
            let clock = ManualClock()
            self.sleeper = sleeper
            self.clock = clock
            gate = ChangeNotificationGate(now: { clock.now() }, sleep: { try await sleeper.sleep($0) })
            gate.onFire = { [unowned self] in fireCount += 1 }
        }

        /// 終わらせた待ちの後始末(待ちの続きが走る機会)を与える。
        func settle() async {
            for _ in 0..<20 { await Task.yield() }
        }
    }

    @Test("待つ時間は 0.2 秒")
    func debounceDuration() async {
        let f = Fixture()
        f.gate.notificationArrived()
        await f.settle()
        #expect(f.sleeper.durations == [.milliseconds(200)])
    }

    @Test("待ちが終わると 1 回読み直す")
    func firesOnceAfterWait() async {
        let f = Fixture()
        f.gate.notificationArrived()
        await f.settle()
        #expect(f.fireCount == 0)
        let task = f.gate.pendingTask
        f.sleeper.finishNewest()
        await task?.value
        #expect(f.fireCount == 1)
    }

    @Test("待ちの途中でもう 1 件届くと、前の待ちが終わっても読み直さず、最後の待ちが終わったときに 1 回だけ読み直す")
    func laterNotificationRestartsWait() async {
        let f = Fixture()
        f.gate.notificationArrived()
        await f.settle()
        f.gate.notificationArrived()
        await f.settle()
        #expect(f.sleeper.durations.count == 2)
        f.sleeper.finishOldest()
        await f.settle()
        #expect(f.fireCount == 0)
        let task = f.gate.pendingTask
        f.sleeper.finishNewest()
        await task?.value
        #expect(f.fireCount == 1)
    }

    @Test("3 件続けて届いても 1 回")
    func threeNotificationsFireOnce() async {
        let f = Fixture()
        f.gate.notificationArrived()
        await f.settle()
        f.gate.notificationArrived()
        await f.settle()
        f.gate.notificationArrived()
        await f.settle()
        f.sleeper.finishOldest()
        f.sleeper.finishOldest()
        await f.settle()
        #expect(f.fireCount == 0)
        let task = f.gate.pendingTask
        f.sleeper.finishNewest()
        await task?.value
        #expect(f.fireCount == 1)
    }

    @Test("読み直しを行うと、待っていた読み直しが取り消される")
    func reloadPerformedCancelsPending() async {
        let f = Fixture()
        f.gate.notificationArrived()
        await f.settle()
        f.gate.reloadPerformed()
        #expect(f.gate.pendingTask == nil)
        f.sleeper.finishOldest()
        await f.settle()
        #expect(f.fireCount == 0)
    }

    @Test("自分の書き込みの後の最初の通知は読み直さず、2 件目は待ちに入る")
    func firstNotificationAfterOwnWriteIsSkipped() async {
        let f = Fixture()
        f.gate.ownWriteCommitted()
        f.gate.notificationArrived()
        await f.settle()
        #expect(f.sleeper.durations.isEmpty)
        #expect(f.gate.pendingTask == nil)
        f.gate.notificationArrived()
        await f.settle()
        #expect(f.sleeper.durations.count == 1)
        let task = f.gate.pendingTask
        f.sleeper.finishNewest()
        await task?.value
        #expect(f.fireCount == 1)
    }

    @Test("権利の期限(0.5 秒)が過ぎた後の通知は、待ちに入る")
    func expiredRightIsDiscarded() async {
        let f = Fixture()
        f.gate.ownWriteCommitted()
        f.clock.seconds += 0.5
        f.gate.notificationArrived()
        await f.settle()
        #expect(f.sleeper.durations.count == 1)
    }

    @Test("期限の内なら、権利は使える")
    func rightIsValidWithinWindow() async {
        let f = Fixture()
        f.gate.ownWriteCommitted()
        f.clock.seconds += 0.4
        f.gate.notificationArrived()
        #expect(f.gate.pendingTask == nil)
    }

    @Test("書き込みを 2 回続けたとき、権利は 2 件で、3 件目の通知は待ちに入る")
    func twoWritesGiveTwoRights() async {
        let f = Fixture()
        f.gate.ownWriteCommitted()
        f.gate.ownWriteCommitted()
        f.gate.notificationArrived()
        await f.settle()
        f.gate.notificationArrived()
        await f.settle()
        #expect(f.sleeper.durations.isEmpty)
        f.gate.notificationArrived()
        await f.settle()
        #expect(f.sleeper.durations.count == 1)
    }

    @Test("待ちが終わる前に権利ができても、その待ちは取り消されない")
    func ownWriteDoesNotCancelPending() async {
        let f = Fixture()
        f.gate.notificationArrived()
        await f.settle()
        f.gate.ownWriteCommitted()
        let task = f.gate.pendingTask
        f.sleeper.finishNewest()
        await task?.value
        #expect(f.fireCount == 1)
    }
}
