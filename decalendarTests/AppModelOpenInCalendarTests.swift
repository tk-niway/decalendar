import Foundation
import Testing
@testable import decalendar

/// `CalendarAppOpening` の偽物。開く操作の途中で、テストが差し込む処理を呼べる。
private final class FakeOpener: CalendarAppOpening {
    struct Failure: Error {}

    var eventFails = false
    var appFails = false
    /// 予定を開く操作の途中(失敗または成功の前)に呼ぶ。
    var duringOpen: (() async -> Void)?
    private(set) var openedEvents: [URL] = []
    private(set) var openAppOnlyCount = 0

    func openEvent(_ url: URL) async throws {
        openedEvents.append(url)
        await duringOpen?()
        if eventFails { throw Failure() }
    }

    func openAppOnly() async throws {
        openAppOnlyCount += 1
        if appFails { throw Failure() }
    }
}

struct AppModelOpenInCalendarTests {
    private let day = TestDate.make(2026, 11, 24)

    private func event(_ id: String) -> CalendarEvent {
        makeEvent("予定\(id)", at(10), at(11), id: id, itemID: id)
    }

    /// 最前面表示にして、予定の詳細を出したモデルと偽物を作る。
    private func makeModel(showing shown: CalendarEvent) -> (AppModel, FakeOpener) {
        let model = AppModel()
        let opener = FakeOpener()
        model.calendarOpener = opener
        model.beginPeek()
        model.editor.showDetail(shown, anchor: .mainEvent(id: shown.id, day: day))
        return (model, opener)
    }

    @Test("開けたら壁紙表示に戻る")
    func successEndsInteraction() async {
        let target = event("a")
        let (model, opener) = makeModel(showing: target)
        await model.openInCalendar(target)
        #expect(opener.openedEvents.count == 1)
        #expect(!model.isInteractive)
    }

    @Test("予定もアプリも開けなければ、詳細に文言が出て、詳細は閉じない")
    func failureShowsMessage() async {
        let target = event("a")
        let (model, opener) = makeModel(showing: target)
        opener.eventFails = true
        opener.appFails = true
        await model.openInCalendar(target)
        #expect(model.isPeeking)
        #expect(model.editor.errorMessage == EventEditor.openCalendarFailedMessage)
        if case .detail(let shown) = model.editor.presentation?.content {
            #expect(shown.occurrenceKey == target.occurrenceKey)
        } else {
            Issue.record("詳細が閉じている")
        }
    }

    @Test("最前面表示でないときは、何も開かない")
    func notPeekingDoesNothing() async {
        let target = event("a")
        let (model, opener) = makeModel(showing: target)
        model.endInteraction()
        await model.openInCalendar(target)
        #expect(opener.openedEvents.isEmpty)
        #expect(opener.openAppOnlyCount == 0)
    }

    @Test("開く処理を待っている間にもう一度押されても、開くのは 1 回")
    func secondCallWhileOpeningIsIgnored() async {
        let target = event("a")
        let (model, opener) = makeModel(showing: target)
        opener.duringOpen = { await model.openInCalendar(target) }
        await model.openInCalendar(target)
        #expect(opener.openedEvents.count == 1)
        #expect(!model.isInteractive)
    }

    @Test("処理が終われば、次は開ける")
    func canOpenAgainAfterFinish() async {
        let target = event("a")
        let (model, opener) = makeModel(showing: target)
        opener.eventFails = true
        opener.appFails = true
        await model.openInCalendar(target)
        await model.openInCalendar(target)
        #expect(opener.openedEvents.count == 2)
    }

    @Test("待っている間に別の予定の詳細に変わっていたら、失敗の文言は出さない")
    func failureIgnoredWhenDetailChanged() async {
        let target = event("a")
        let other = event("b")
        let (model, opener) = makeModel(showing: target)
        opener.eventFails = true
        opener.appFails = true
        opener.duringOpen = {
            model.editor.showDetail(other, anchor: .mainEvent(id: other.id, day: self.day))
        }
        await model.openInCalendar(target)
        #expect(model.editor.errorMessage == nil)
    }
}
