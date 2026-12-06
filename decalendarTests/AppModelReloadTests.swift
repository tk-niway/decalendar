import Foundation
import Testing
@testable import decalendar

/// 予定を読み直す回数(期間が同じなら読み直さない。日付が変わったときは 1 回だけ読み直す)。
struct AppModelReloadTests {
    private final class Fixture {
        let model: AppModel
        let defaults: UserDefaults
        let suiteName: String
        private(set) var reloadCount = 0

        init() {
            suiteName = "decalendar.tests.\(UUID().uuidString)"
            defaults = UserDefaults(suiteName: suiteName)!
            let window = FakeWindowController(frame: CGRect(x: 0, y: 0, width: 1200, height: 800))
            model = AppModel(
                settings: AppSettings(defaults: defaults),
                windowController: window,
                store: CalendarStore(observesStoreChanges: false)
            )
            // 基準日(11/24)の朝にそろえ、読み込み済みの状態にしてから数え始める。
            model.tick(at: at(9))
            model.reloadEvents()
            model.store.onEventsReload = { [unowned self] in reloadCount += 1 }
        }

        func cleanUp() {
            defaults.removePersistentDomain(forName: suiteName)
        }
    }

    // MARK: - 期間が同じなら読み直さない

    @Test("focusDate を同じ月の別の日にしても、読み直さない")
    func sameMonthFocusDoesNotReload() {
        let f = Fixture()
        defer { f.cleanUp() }
        f.model.focusDate = TestDate.make(2026, 11, 10)
        f.model.focusDate = TestDate.make(2026, 11, 3, 15)
        #expect(f.reloadCount == 0)
    }

    @Test("focusDate を別の月にすると、1 回読み直す")
    func otherMonthFocusReloadsOnce() {
        let f = Fixture()
        defer { f.cleanUp() }
        f.model.focusDate = TestDate.make(2026, 12, 10)
        #expect(f.reloadCount == 1)
    }

    @Test("週表示で、同じ月に収まる moveMain(by:) は読み直さず、月をまたぐと 1 回読み直す")
    func weekMoveReloadsOnlyAcrossMonths() {
        let f = Fixture()
        defer { f.cleanUp() }
        f.model.settings.displayMode = .week
        f.model.focusDate = TestDate.make(2026, 11, 10)
        #expect(f.reloadCount == 0)
        f.model.moveMain(by: 1)  // 11/17
        f.model.moveMain(by: -1)  // 11/10
        #expect(f.reloadCount == 0)
        f.model.focusDate = TestDate.make(2026, 11, 24)
        f.model.moveMain(by: 1)  // 12/1
        #expect(f.reloadCount == 1)
    }

    @Test("moveMini(by:) は 1 回読み直す")
    func moveMiniReloadsOnce() {
        let f = Fixture()
        defer { f.cleanUp() }
        f.model.moveMini(by: 1)
        #expect(f.reloadCount == 1)
    }

    // MARK: - 日付が変わったとき

    @Test("翌日の更新で、読み直しは 1 回。today、focusDate、miniMonthDate が翌日になる")
    func nextDayTickReloadsOnce() {
        let f = Fixture()
        defer { f.cleanUp() }
        let nextDay = TestDate.make(2026, 11, 25, 0, 0, 5)
        f.model.tick(at: nextDay)
        #expect(f.reloadCount == 1)
        #expect(f.model.today == TestDate.make(2026, 11, 25))
        #expect(DateUtil.isSameDay(f.model.focusDate, nextDay))
        #expect(DateUtil.isSameDay(f.model.miniMonthDate, nextDay))
    }

    @Test("同じ日の更新では、読み直さない")
    func sameDayTickDoesNotReload() {
        let f = Fixture()
        defer { f.cleanUp() }
        f.model.tick(at: at(9, 1))
        f.model.tick(at: at(23, 59))
        #expect(f.reloadCount == 0)
    }

    @Test("日付が同じでも、goToToday() は期間が同じなら 1 回読み直す")
    func goToTodayReloadsOnceWithSameRange() {
        let f = Fixture()
        defer { f.cleanUp() }
        let rangeBefore = f.model.store.lastRanges
        f.model.goToToday()
        #expect(f.model.store.lastRanges == rangeBefore)
        #expect(f.reloadCount == 1)
    }

    @Test("翌日の更新を続けて 2 回呼んでも、2 回目は読み直さない")
    func repeatedNextDayTickReloadsOnce() {
        let f = Fixture()
        defer { f.cleanUp() }
        f.model.tick(at: TestDate.make(2026, 11, 25, 0, 0, 5))
        f.model.tick(at: TestDate.make(2026, 11, 25, 0, 1))
        #expect(f.reloadCount == 1)
    }

    @Test("4 年を超えて離れた月へ送っても、読み直しは 1 回で、読み込む各期間は 4 年より短い")
    func farMonthReloadsOnceWithShortRanges() throws {
        let f = Fixture()
        defer { f.cleanUp() }
        f.model.focusDate = TestDate.make(2035, 6, 10)
        #expect(f.reloadCount == 1)
        let ranges = try #require(f.model.store.lastRanges)
        #expect(ranges.count == 2)
        for range in ranges {
            #expect(range.duration < 4 * 365 * 86_400)
        }
        #expect(ranges.contains { $0.contains(TestDate.make(2035, 6, 10)) })
    }

    // MARK: - スリープからの復帰

    @Test("同じ日のスリープからの復帰では、1 回読み直す")
    func wakeOnSameDayReloadsOnce() {
        let f = Fixture()
        defer { f.cleanUp() }
        f.model.tick(at: at(12), forceReload: true)
        #expect(f.reloadCount == 1)
    }

    @Test("翌日のスリープからの復帰でも、読み直しは 1 回")
    func wakeOnNextDayReloadsOnce() {
        let f = Fixture()
        defer { f.cleanUp() }
        f.model.tick(at: TestDate.make(2026, 11, 25, 0, 0, 5), forceReload: true)
        #expect(f.reloadCount == 1)
    }
}
