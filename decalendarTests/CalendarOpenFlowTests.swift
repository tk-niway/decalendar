import Foundation
import Testing
@testable import decalendar

/// `CalendarAppOpening` の偽物。呼ばれた操作を記録し、失敗させられる。
private final class FakeOpener: CalendarAppOpening {
    struct Failure: Error {}

    var eventFails = false
    var appFails = false
    private(set) var openedEvents: [URL] = []
    private(set) var openAppOnlyCount = 0

    func openEvent(_ url: URL) async throws {
        openedEvents.append(url)
        if eventFails { throw Failure() }
    }

    func openAppOnly() async throws {
        openAppOnlyCount += 1
        if appFails { throw Failure() }
    }
}

struct CalendarOpenFlowTests {
    private let link = URL(string: "ical://ekevent/ABC?method=show&options=more")!

    @Test("予定の URL が成功したら、アプリだけは開かない")
    func eventSucceeds() async {
        let opener = FakeOpener()
        let outcome = await CalendarOpenFlow.run(link: link, opener: opener)
        #expect(outcome == .openedEvent)
        #expect(opener.openedEvents == [link])
        #expect(opener.openAppOnlyCount == 0)
    }

    @Test("URL が nil ならアプリだけを開く")
    func nilLink() async {
        let opener = FakeOpener()
        let outcome = await CalendarOpenFlow.run(link: nil, opener: opener)
        #expect(outcome == .openedAppOnly)
        #expect(opener.openedEvents.isEmpty)
        #expect(opener.openAppOnlyCount == 1)
    }

    @Test("予定の URL が失敗したらアプリだけを開く")
    func eventFails() async {
        let opener = FakeOpener()
        opener.eventFails = true
        let outcome = await CalendarOpenFlow.run(link: link, opener: opener)
        #expect(outcome == .openedAppOnly)
        #expect(opener.openedEvents == [link])
        #expect(opener.openAppOnlyCount == 1)
    }

    @Test("どちらも失敗したら失敗")
    func bothFail() async {
        let opener = FakeOpener()
        opener.eventFails = true
        opener.appFails = true
        #expect(await CalendarOpenFlow.run(link: link, opener: opener) == .failed)
        #expect(await CalendarOpenFlow.run(link: nil, opener: opener) == .failed)
    }
}
