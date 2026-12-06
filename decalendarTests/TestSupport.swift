import Foundation
import SwiftUI
@testable import decalendar

/// テストで使う日時。タイムゾーンは Asia/Tokyo に固定し、実行する Mac の設定に頼らない。
nonisolated enum TestDate {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        return calendar
    }()

    /// 年月日時分秒から日時を作る。
    static func make(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second))!
    }

    /// 基準日(2026 年 11 月 24 日(火))の時刻。
    static func today(_ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
        make(2026, 11, 24, hour, minute, second)
    }
}

/// 基準日の時刻を短く書くための関数。
nonisolated func at(_ hour: Int, _ minute: Int = 0, _ second: Int = 0) -> Date {
    TestDate.today(hour, minute, second)
}

/// テスト用の予定を作る。
func makeEvent(
    _ title: String,
    _ start: Date,
    _ end: Date,
    allDay: Bool = false,
    calendarID: String = "cal",
    meetingURL: URL? = nil,
    declined: Bool = false,
    id: String = UUID().uuidString,
    itemID: String? = nil,
    recurring: Bool = false,
    occurrenceDate: Date? = nil,
    location: String? = nil,
    notes: String? = nil,
    restriction: EditRestriction = .none,
    invitation: Bool = false,
    calendarTitle: String = "仕事",
    attendance: EventAttendance = .none
) -> CalendarEvent {
    CalendarEvent(
        id: id,
        title: title,
        startDate: start,
        endDate: end,
        isAllDay: allDay,
        color: .blue,
        calendarID: calendarID,
        meetingURL: meetingURL,
        isDeclined: declined,
        itemID: itemID,
        isRecurring: recurring,
        occurrenceDate: recurring ? (occurrenceDate ?? start) : nil,
        editableTitle: title,
        location: location,
        notes: notes,
        calendarTitle: calendarTitle,
        sourceTitle: "iCloud",
        editRestriction: restriction,
        isInvitation: invitation,
        attendance: attendance
    )
}

/// テスト用のカレンダーを作る。
func makeCalendarInfo(_ id: String, writable: Bool = true) -> CalendarInfo {
    CalendarInfo(id: id, title: id, sourceTitle: "iCloud", color: .blue, isWritable: writable)
}

/// 基準日(11/24)の終日予定。
func makeAllDayEvent(_ title: String, meetingURL: URL? = nil) -> CalendarEvent {
    makeEvent(title, TestDate.make(2026, 11, 24), TestDate.make(2026, 11, 25), allDay: true, meetingURL: meetingURL)
}

/// メニューバーの予定の選び方の設定を作る。書かない項目は既定値。
func makeOptions(
    hiddenCalendarIDs: Set<String> = [],
    leadMinutes: Int = 30,
    meetingOnly: Bool = false,
    showAllDay: Bool = false,
    hideTitle: Bool = false
) -> MenuBarEventOptions {
    MenuBarEventOptions(
        hiddenCalendarIDs: hiddenCalendarIDs,
        leadMinutes: leadMinutes,
        meetingOnly: meetingOnly,
        showAllDay: showAllDay,
        hideTitle: hideTitle
    )
}

/// `MenuBarEvent.pick` を、Asia/Tokyo の `Calendar` を渡して呼ぶ。
func pickMenuBarEvent(
    _ events: [CalendarEvent],
    now: Date,
    options: MenuBarEventOptions = makeOptions()
) -> MenuBarEvent? {
    MenuBarEvent.pick(from: events, now: now, options: options, calendar: TestDate.calendar)
}

/// `CalendarWriting` の偽物。呼ばれた操作を記録し、throw させたり `eventExists` の結果を決めたりできる。
final class FakeCalendarWriter: CalendarWriting {
    enum Call: Equatable {
        case create(EventValues, calendarID: String)
        case update(EventRef, EventValues, EventSpan)
        case delete(EventRef, EventSpan)
    }

    struct WriteFailure: Error {}

    private(set) var calls: [Call] = []
    var eventExistsResult = true
    var shouldThrow = false

    func eventExists(_ ref: EventRef) -> Bool { eventExistsResult }

    func createEvent(_ values: EventValues, calendarID: String) throws {
        if shouldThrow { throw WriteFailure() }
        calls.append(.create(values, calendarID: calendarID))
    }

    func updateEvent(_ ref: EventRef, with values: EventValues, span: EventSpan) throws {
        if shouldThrow { throw WriteFailure() }
        calls.append(.update(ref, values, span))
    }

    func deleteEvent(_ ref: EventRef, span: EventSpan) throws {
        if shouldThrow { throw WriteFailure() }
        calls.append(.delete(ref, span))
    }
}

/// `MCPCalendarSource` の偽物。呼ばれた書き込みを記録し、読み取りの結果を決められる。
final class FakeMCPCalendarSource: MCPCalendarSource {
    struct WriteFailure: Error, LocalizedError {
        var errorDescription: String? { "テスト用の失敗" }
    }

    var access: CalendarStore.Access = .granted
    /// `refreshAuthorization()` を呼んだときに切り替わるアクセスの状態。
    var accessAfterRefresh: CalendarStore.Access?
    var defaultCalendarID: String? = "work"
    var calendars: [MCPCalendar] = [
        MCPCalendar(id: "work", title: "仕事", account: "iCloud", writable: true, holiday: false),
        MCPCalendar(id: "home", title: "家庭", account: "iCloud", writable: true, holiday: false),
        MCPCalendar(id: "readonly", title: "照会", account: "iCloud", writable: false, holiday: false),
        MCPCalendar(id: "holiday", title: "日本の祝日", account: "Google", writable: false, holiday: true),
    ]
    var events: [CalendarEvent] = []
    var shouldThrow = false
    /// 変更の結果として返す予定の itemID(「これ以降すべて」で ID が変わる場合の再現)。
    var updatedItemID: String?

    private(set) var calls: [FakeCalendarWriter.Call] = []
    private(set) var refreshCount = 0
    private(set) var fetchCount = 0
    /// `CalendarEvent` に変換した回数(`list_events` が、返す分だけを変換することの確認用)。
    private(set) var conversionCount = 0

    func eventExists(_ ref: EventRef) -> Bool { true }

    func refreshAuthorization() {
        refreshCount += 1
        if let accessAfterRefresh { access = accessAfterRefresh }
    }

    func mcpCalendars() -> [MCPCalendar] { calendars }

    func mcpEvents(start: Date, end: Date, calendarIDs: [String]?) -> [MCPEventCandidate] {
        fetchCount += 1
        return events
            .filter { event in
                event.startDate < end && event.endDate > start && (calendarIDs?.contains(event.calendarID) ?? true)
            }
            .map { event in MCPEventCandidate(event, onMake: { [weak self] in self?.conversionCount += 1 }) }
    }

    func mcpEvent(id: MCPEventID) -> CalendarEvent? {
        events.first { MCPEventID.make(for: $0) == id }
    }

    func createEvent(_ values: EventValues, calendarID: String) throws {
        _ = try createEventForMCP(values, calendarID: calendarID)
    }

    func updateEvent(_ ref: EventRef, with values: EventValues, span: EventSpan) throws {
        _ = try updateEventForMCP(ref, with: values, span: span)
    }

    func deleteEvent(_ ref: EventRef, span: EventSpan) throws {
        if shouldThrow { throw WriteFailure() }
        calls.append(.delete(ref, span))
    }

    func createEventForMCP(_ values: EventValues, calendarID: String) throws -> CalendarEvent {
        if shouldThrow { throw WriteFailure() }
        calls.append(.create(values, calendarID: calendarID))
        return makeEvent(
            values.title, values.startDate, values.endDate, allDay: values.isAllDay,
            calendarID: calendarID, id: "new", itemID: "NEW", location: values.location, notes: values.notes
        )
    }

    func updateEventForMCP(_ ref: EventRef, with values: EventValues, span: EventSpan) throws -> CalendarEvent {
        if shouldThrow { throw WriteFailure() }
        calls.append(.update(ref, values, span))
        return makeEvent(
            values.title, values.startDate, values.endDate, allDay: values.isAllDay,
            calendarID: ref.calendarID, id: "updated", itemID: updatedItemID ?? ref.itemID,
            recurring: ref.isRecurring, occurrenceDate: ref.occurrenceDate,
            location: values.location, notes: values.notes
        )
    }
}

/// `DesktopWindowControlling` の偽物。渡された値を記録し、画面は使わない。
final class FakeWindowController: DesktopWindowControlling {
    /// `setFrame` で書き換わる。
    var frame: CGRect
    /// `endInteraction` に渡された keepingPlacement。
    private(set) var endInteractionCalls: [Bool] = []
    /// `endInteraction` が true のときに返す値(位置を保存できたか)。
    var savesPlacement = true
    private(set) var restoreFormKeyCount = 0
    /// `setShowsDesktopButtons` に渡された値。
    private(set) var showsDesktopButtons: [Bool] = []

    init(frame: CGRect) {
        self.frame = frame
    }

    func beginInteraction() {}

    func endInteraction(keepingPlacement: Bool) -> Bool {
        endInteractionCalls.append(keepingPlacement)
        return keepingPlacement && savesPlacement
    }

    /// `setFrame` の中で呼ぶ処理。枠の通知が同期で届く場合を再現する(`windowFrameDidChange` を呼ぶ)。
    var onSetFrame: ((CGRect) -> Void)?

    func setFrame(_ frame: CGRect) {
        self.frame = frame
        onSetFrame?(frame)
    }
    func screensDidChange() {}
    func syncEventPopover() {}
    /// `syncUsageGuide` が呼ばれた回数。
    private(set) var syncUsageGuideCount = 0
    func syncUsageGuide() { syncUsageGuideCount += 1 }
    func setPopoverAnchorRects(_ rects: [PopoverAnchor: CGRect]) {}
    func commitPopoverEditing(then action: @escaping () -> Void) { action() }
    func setFloatingControlAnchors(_ anchors: [FloatingControlID: CGRect]) {}
    func setShowsDesktopButtons(_ shows: Bool) { showsDesktopButtons.append(shows) }

    func restoreFormKeyIfNeeded() {
        restoreFormKeyCount += 1
    }
}

/// `HotKeyRegistering` の偽物。登録できないキーを指定でき、登録中のキーを持つ。
final class FakeHotKeyRegistrar: HotKeyRegistering {
    var onPress: (() -> Void)?
    /// 登録しようとすると失敗するキー(ほかのアプリが使っているキーの再現)。
    var unavailable: [HotKeyShortcut] = []
    /// 今登録しているキー。
    private(set) var registered: HotKeyShortcut?
    private(set) var unregisterCount = 0

    func register(_ shortcut: HotKeyShortcut?) throws(GlobalHotKey.RegistrationError) {
        registered = nil
        guard let shortcut else { return }
        if unavailable.contains(shortcut) { throw .alreadyInUse }
        registered = shortcut
    }

    func unregister() {
        unregisterCount += 1
        registered = nil
    }
}

/// `ChangeNotificationGate` の待ちの偽物。呼ばれた時間を記録し、終わらせるのはテストが決める。実際の時間は待たない。
final class ManualSleeper {
    /// `sleep` に渡された時間(呼ばれた順)。
    private(set) var durations: [Duration] = []
    private var waiters: [CheckedContinuation<Void, Never>] = []

    /// まだ終わっていない待ちの数。
    var pendingCount: Int { waiters.count }

    func sleep(_ duration: Duration) async throws {
        durations.append(duration)
        await withCheckedContinuation { waiters.append($0) }
    }

    /// 最も古い待ちを終わらせる。
    func finishOldest() {
        guard !waiters.isEmpty else { return }
        waiters.removeFirst().resume()
    }

    /// 最も新しい待ちを終わらせる。
    func finishNewest() {
        guard let waiter = waiters.popLast() else { return }
        waiter.resume()
    }
}

/// 手で進める時刻(秒)。
final class ManualClock {
    var seconds: TimeInterval = 100

    func now() -> TimeInterval { seconds }
}
