import Foundation
import Observation
import Testing
@testable import decalendar

/// 毎分の更新で、`today` だけを読む画面が描き直されないこと(`today` は日付が変わったときにだけ変わる)。
struct AppModelTodayTests {
    /// `withObservationTracking` の `onChange` から値を立てるための入れ物。
    nonisolated private final class Flag: @unchecked Sendable {
        var isSet = false
    }

    private struct Fixture {
        let model: AppModel
        let defaults: UserDefaults
        let suiteName: String

        func cleanUp() {
            defaults.removePersistentDomain(forName: suiteName)
        }
    }

    /// 書き込み先が独立した設定と、偽のウインドウ管理でモデルを作り、基準日(11/24)の朝にそろえる。
    private func makeFixture() -> Fixture {
        let suiteName = "decalendar.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let window = FakeWindowController(frame: CGRect(x: 0, y: 0, width: 1200, height: 800))
        let model = AppModel(
            settings: AppSettings(defaults: defaults),
            windowController: window,
            store: CalendarStore(observesStoreChanges: false)
        )
        model.tick(at: at(9))
        return Fixture(model: model, defaults: defaults, suiteName: suiteName)
    }

    @Test("言語の変更の再起動: 開き直せなければ終了せず、relaunchFailed が立つ。開き直せれば終了する")
    func restartForLanguageChangePaths() {
        struct Failure: Error {}
        let f = makeFixture()
        defer { f.cleanUp() }
        var terminated = 0
        var versions: [String?] = []
        f.model.terminateHandler = { terminated += 1 }

        f.model.relaunchHandler = { _ in throw Failure() }
        f.model.restartForLanguageChange(waitForVersion: "9")
        #expect(f.model.relaunchFailed)
        #expect(terminated == 0)

        f.model.relaunchHandler = { versions.append($0) }
        f.model.restartForLanguageChange(waitForVersion: "9")
        #expect(!f.model.relaunchFailed)
        #expect(terminated == 1)
        #expect(versions == ["9"])
    }

    @Test("同じ日の別の時刻の更新では、today の追跡は呼ばれず、now の追跡は呼ばれる")
    func sameDayTickChangesNowOnly() {
        let f = makeFixture()
        defer { f.cleanUp() }
        let todayChanged = Flag()
        let nowChanged = Flag()
        withObservationTracking { _ = f.model.today } onChange: { todayChanged.isSet = true }
        withObservationTracking { _ = f.model.now } onChange: { nowChanged.isSet = true }

        f.model.tick(at: at(9, 1))

        #expect(!todayChanged.isSet)
        #expect(nowChanged.isSet)
        #expect(f.model.now == at(9, 1))
    }

    @Test("翌日の更新では、today の追跡が呼ばれ、today が翌日の 0 時になる")
    func nextDayTickChangesToday() {
        let f = makeFixture()
        defer { f.cleanUp() }
        let todayChanged = Flag()
        withObservationTracking { _ = f.model.today } onChange: { todayChanged.isSet = true }

        f.model.tick(at: TestDate.make(2026, 11, 25, 0, 0, 5))

        #expect(todayChanged.isSet)
        #expect(f.model.today == TestDate.make(2026, 11, 25))
    }

    @Test("同じ日の更新を繰り返しても、today の値は変わらない")
    func repeatedSameDayTicksKeepToday() {
        let f = makeFixture()
        defer { f.cleanUp() }
        let expected = TestDate.make(2026, 11, 24)
        #expect(f.model.today == expected)
        for minute in 1...5 {
            f.model.tick(at: at(9, minute))
            #expect(f.model.today == expected)
        }
    }
}
