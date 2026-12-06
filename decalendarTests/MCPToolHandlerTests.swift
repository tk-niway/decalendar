import Foundation
import Testing
@testable import decalendar

/// 独立した UserDefaults の設定と偽のカレンダーで、`MCPToolHandler` を動かす。
private final class Fixture {
    let settings: AppSettings
    let source = FakeMCPCalendarSource()
    let handler: MCPToolHandler
    private let defaults: UserDefaults
    private let suite: String

    init(enabled: Bool = true, create: Bool = false, update: Bool = false, delete: Bool = false) {
        suite = "decalendar.tests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)!
        settings = AppSettings(defaults: defaults)
        settings.aiIntegrationEnabled = enabled
        settings.aiCreateAllowed = create
        settings.aiUpdateAllowed = update
        settings.aiDeleteAllowed = delete
        handler = MCPToolHandler(settings: settings, source: source, calendar: { TestDate.calendar })
    }

    deinit { defaults.removePersistentDomain(forName: suite) }

    @discardableResult
    func call(_ tool: MCPToolName, _ arguments: JSONValue? = nil) -> MCPBridgeResponse {
        handler.handle(MCPBridgeRequest(id: 7, tool: tool.rawValue, arguments: arguments))
    }
}

private extension MCPBridgeResponse {
    var json: JSONValue { result ?? .null }
}

private let editable = makeEvent(
    "定例", TestDate.make(2026, 12, 3, 15), TestDate.make(2026, 12, 3, 16), calendarID: "work", itemID: "E1", location: "A"
)
private let recurring = makeEvent(
    "週次", TestDate.make(2026, 12, 3, 10), TestDate.make(2026, 12, 3, 11), calendarID: "work", itemID: "R1",
    recurring: true, occurrenceDate: TestDate.make(2026, 12, 3, 10)
)
private let recurringID = "r.20261203T010000Z.R1"
private let readOnlyEvent = makeEvent("祝賀", TestDate.make(2026, 12, 4, 9), TestDate.make(2026, 12, 4, 10), calendarID: "readonly", itemID: "RO", restriction: .readOnlyCalendar)
private let invitation = makeEvent("招待", TestDate.make(2026, 12, 4, 9), TestDate.make(2026, 12, 4, 10), calendarID: "work", itemID: "INV", restriction: .invitation, invitation: true)

private let allTools = MCPToolName.allCases

@MainActor
struct MCPToolHandlerTests {
    // MARK: - 判定の順

    @Test("AI 連携がオフなら、6 つのツールすべてがオフの文で断られ、書き込まない", arguments: allTools)
    func integrationOff(tool: MCPToolName) {
        let fixture = Fixture(enabled: false, create: true, update: true, delete: true)
        fixture.source.events = [editable]
        let response = fixture.call(tool, ["event_id": "e.E1", "start": "2026-12-03", "end": "2026-12-03", "title": "x"])
        #expect(response.isError)
        #expect(response.message == "Decalendar の AI 連携がオフになっています。Decalendar の設定 → AI 連携 でオンにしてください")
        #expect(fixture.source.calls.isEmpty)
        #expect(fixture.source.fetchCount == 0)
    }

    @Test("オンで作成だけ許可: 作成はでき、変更・削除はそれぞれの文で断る")
    func onlyCreateAllowed() {
        let fixture = Fixture(create: true)
        fixture.source.events = [editable]
        let created = fixture.call(.createEvent, ["title": "新規", "start": "2026-12-05T10:00", "end": "2026-12-05T11:00"])
        #expect(!created.isError)

        let update = fixture.call(.updateEvent, ["event_id": "e.E1", "title": "x"])
        #expect(update.message == "Decalendar の設定で、AI からの予定の変更が許可されていません。設定 → AI 連携 で許可してください")
        let delete = fixture.call(.deleteEvent, ["event_id": "e.E1"])
        #expect(delete.message == "Decalendar の設定で、AI からの予定の削除が許可されていません。設定 → AI 連携 で許可してください")
        #expect(fixture.source.calls.count == 1)
    }

    @Test("読み取りは、書き込みを許可していなくてもできる")
    func readsAlwaysAllowed() {
        let fixture = Fixture()
        fixture.source.events = [editable]
        #expect(!fixture.call(.listCalendars).isError)
        #expect(!fixture.call(.listEvents, ["start": "2026-12-03", "end": "2026-12-03"]).isError)
        #expect(!fixture.call(.getEvent, ["event_id": "e.E1"]).isError)
    }

    @Test("書き込みの許可がない操作は、アクセスの状態より先に断る")
    func permissionBeforeAccess() {
        let fixture = Fixture()
        fixture.source.access = .denied
        #expect(fixture.call(.createEvent, [:]).message?.contains("許可されていません。設定 → AI 連携") == true)
    }

    @Test("カレンダーへのアクセスがない(拒否・未決定)ときは、アクセスの文", arguments: [CalendarStore.Access.denied, .notDetermined])
    func noAccess(access: CalendarStore.Access) {
        let fixture = Fixture(create: true, update: true, delete: true)
        fixture.source.access = access
        for tool in allTools {
            let response = fixture.call(tool, ["event_id": "e.E1"])
            #expect(response.message == "Decalendar にカレンダーへのアクセスが許可されていません。システム設定 → プライバシーとセキュリティ → カレンダー で許可してください")
        }
        #expect(fixture.source.calls.isEmpty)
        #expect(fixture.source.refreshCount == allTools.count)
    }

    @Test("アクセスの状態は、要求のたびに確かめ直す")
    func accessRefreshed() {
        let fixture = Fixture()
        fixture.source.access = .denied
        fixture.source.accessAfterRefresh = .granted
        #expect(!fixture.call(.listCalendars).isError)
    }

    @Test("版が違う要求と、知らないツールは断る")
    func versionAndUnknown() {
        let fixture = Fixture()
        let old = fixture.handler.handle(MCPBridgeRequest(v: 99, id: 1, tool: "list_calendars"))
        #expect(old.message == "Decalendar と decalendar-mcp の版が合いません。AI クライアントを再起動してください")
        #expect(old.id == 1)
        let unknown = fixture.handler.handle(MCPBridgeRequest(id: 2, tool: "drop_table"))
        #expect(unknown.message == "知らない操作です: drop_table")
    }

    @Test("返事は要求の id と同じ")
    func responseID() {
        #expect(Fixture().call(.listCalendars).id == 7)
    }

    // MARK: - list_calendars

    @Test("カレンダーの一覧: 作成先に印が付く")
    func listCalendars() {
        let fixture = Fixture()
        let response = fixture.call(.listCalendars)
        let items = response.json["calendars"]?.arrayValue ?? []
        #expect(items.map { $0["id"]?.stringValue } == ["work", "home", "readonly", "holiday"])
        #expect(items.map { $0["default_for_new_events"] == true } == [true, false, false, false])
        #expect(items[2]["writable"] == false)
        #expect(items[3]["holiday"] == true)

        fixture.settings.aiNewEventCalendarID = "home"
        let changed = fixture.call(.listCalendars).json["calendars"]?.arrayValue ?? []
        #expect(changed.map { $0["default_for_new_events"] == true } == [false, true, false, false])

        fixture.settings.aiNewEventCalendarID = "readonly"  // 使えない → macOS の既定
        let fallback = fixture.call(.listCalendars).json["calendars"]?.arrayValue ?? []
        #expect(fallback.map { $0["default_for_new_events"] == true } == [true, false, false, false])
    }

    // MARK: - list_events

    @Test("予定の一覧: 並び、件数、カレンダーの名前は最初にまとめる")
    func listEvents() throws {
        let fixture = Fixture()
        let second = makeEvent("午後", TestDate.make(2026, 12, 3, 15), TestDate.make(2026, 12, 3, 16), calendarID: "home", itemID: "E2", calendarTitle: "家庭")
        let first = makeEvent("終日", TestDate.make(2026, 12, 3), TestDate.make(2026, 12, 3, 23, 59, 59), allDay: true, calendarID: "work", itemID: "E0")
        fixture.source.events = [editable, second, first, recurring]
        let response = fixture.call(.listEvents, ["start": "2026-12-03", "end": "2026-12-03"])
        #expect(!response.isError)
        let events = response.json["events"]?.arrayValue ?? []
        #expect(events.map { $0["title"]?.stringValue } == ["終日", "週次", "午後", "定例"])
        #expect(response.json["count"] == 4)
        #expect(response.json["total_count"] == 4)
        #expect(response.json["next_cursor"] == nil)
        #expect(response.json["calendars"] == ["work": "仕事", "home": "家庭"])
        #expect(events[1]["id"] == "r.20261203T010000Z.R1")
        #expect(events[1]["recurring"] == true)
        // 1 行の JSON(整形なし)で返せる。
        #expect(!response.json.compactString().contains("\n"))
    }

    @Test("終日の end の日付はその日を含み、含まない日の予定は返らない")
    func listEventsPeriod() {
        let fixture = Fixture()
        let dec3 = makeEvent("3 日", TestDate.make(2026, 12, 3, 23), TestDate.make(2026, 12, 4), itemID: "a")
        let dec4 = makeEvent("4 日", TestDate.make(2026, 12, 4, 0), TestDate.make(2026, 12, 4, 1), itemID: "b")
        fixture.source.events = [dec3, dec4]
        let inclusive = fixture.call(.listEvents, ["start": "2026-12-03", "end": "2026-12-03"])
        #expect((inclusive.json["events"]?.arrayValue ?? []).count == 1)
        let both = fixture.call(.listEvents, ["start": "2026-12-03", "end": "2026-12-04"])
        #expect((both.json["events"]?.arrayValue ?? []).count == 2)
        let exclusive = fixture.call(.listEvents, ["start": "2026-12-03T00:00:00+09:00", "end": "2026-12-04T00:00:00+09:00"])
        #expect((exclusive.json["events"]?.arrayValue ?? []).count == 1)
    }

    @Test("予定の一覧: 祝日のカレンダーの予定も読める")
    func listEventsHoliday() {
        let fixture = Fixture()
        fixture.source.events = [makeEvent("元日", TestDate.make(2026, 12, 3), TestDate.make(2026, 12, 3, 23, 59, 59), allDay: true, calendarID: "holiday", itemID: "H")]
        let response = fixture.call(.listEvents, ["start": "2026-12-03", "end": "2026-12-03"])
        #expect((response.json["events"]?.arrayValue ?? []).count == 1)
    }

    @Test("カレンダーの絞り込み: 指定、[]、null、知らない ID")
    func listEventsCalendars() {
        let fixture = Fixture()
        let home = makeEvent("家庭", TestDate.make(2026, 12, 3, 9), TestDate.make(2026, 12, 3, 10), calendarID: "home", itemID: "h")
        fixture.source.events = [editable, home]
        func titles(_ ids: JSONValue?) -> [String]? {
            var args: [String: JSONValue] = ["start": "2026-12-03", "end": "2026-12-03"]
            if let ids { args["calendar_ids"] = ids }
            let response = fixture.call(.listEvents, .object(args))
            return response.isError ? nil : (response.json["events"]?.arrayValue ?? []).compactMap { $0["title"]?.stringValue }
        }
        #expect(titles(["home"]) == ["家庭"])
        #expect(titles(["home", "work"]) == ["家庭", "定例"])
        #expect(titles([]) == ["家庭", "定例"])
        #expect(titles(.null) == ["家庭", "定例"])
        #expect(titles(nil) == ["家庭", "定例"])
        #expect(titles(["home", "nothing"]) == nil)
        let missing = fixture.call(.listEvents, ["start": "2026-12-03", "end": "2026-12-03", "calendar_ids": ["nothing"]])
        #expect(missing.message == "カレンダーが見つかりません")
    }

    @Test("キーワードで絞り込む")
    func listEventsKeyword() {
        let fixture = Fixture()
        fixture.source.events = [editable, makeEvent("ランチ", TestDate.make(2026, 12, 3, 12), TestDate.make(2026, 12, 3, 13), itemID: "L")]
        let response = fixture.call(.listEvents, ["start": "2026-12-03", "end": "2026-12-03", "keyword": "定例"])
        #expect((response.json["events"]?.arrayValue ?? []).compactMap { $0["title"]?.stringValue } == ["定例"])
        #expect(response.json["total_count"] == 1)
    }

    @Test("期間の誤り")
    func listEventsInvalid() {
        let fixture = Fixture()
        #expect(fixture.call(.listEvents, ["end": "2026-12-03"]).message == "start を指定してください")
        #expect(fixture.call(.listEvents, ["start": "2026-12-03"]).message == "end を指定してください")
        #expect(fixture.call(.listEvents, ["start": "2026-12-04", "end": "2026-12-03"]).message == "期間の終了は開始より後にしてください")
        #expect(fixture.call(.listEvents, ["start": "2026-01-01", "end": "2027-01-02"]).message == "期間は 366 日以内にしてください")
        #expect(fixture.call(.listEvents, ["start": "あした", "end": "2026-12-03"]).message?.contains("start の形式が正しくありません") == true)
    }

    @Test("100 件と 101 件の境目、続きを最後まで取れる")
    func listEventsPaging() {
        let fixture = Fixture()
        fixture.source.events = (0..<101).map {
            makeEvent("予定\($0)", TestDate.make(2026, 12, 3, 0, $0 % 60).addingTimeInterval(Double($0 / 60) * 3600), TestDate.make(2026, 12, 3, 23), itemID: "p\($0)")
        }
        let args: [String: JSONValue] = ["start": "2026-12-03", "end": "2026-12-03"]
        let first = fixture.call(.listEvents, .object(args))
        #expect((first.json["events"]?.arrayValue ?? []).count == 100)
        #expect(first.json["count"] == 100)
        #expect(first.json["total_count"] == 101)
        let cursor = first.json["next_cursor"]?.stringValue
        #expect(cursor != nil)
        #expect(first.json["message"]?.stringValue?.contains("next_cursor") == true)

        var next = args
        next["cursor"] = .string(cursor ?? "")
        let second = fixture.call(.listEvents, .object(next))
        #expect((second.json["events"]?.arrayValue ?? []).count == 1)
        #expect(second.json["next_cursor"] == nil)

        // 100 件ちょうどなら続きはない。
        fixture.source.events.removeLast()
        #expect(fixture.call(.listEvents, .object(args)).json["next_cursor"] == nil)
    }

    @Test("条件を変えた cursor は断る")
    func listEventsCursorMismatch() {
        let fixture = Fixture()
        fixture.source.events = (0..<150).map {
            makeEvent("予定\($0)", TestDate.make(2026, 12, 3, 0, 0).addingTimeInterval(Double($0) * 60), TestDate.make(2026, 12, 3, 23), itemID: "p\($0)")
        }
        let first = fixture.call(.listEvents, ["start": "2026-12-03", "end": "2026-12-03"])
        let cursor = first.json["next_cursor"]?.stringValue ?? ""
        let other = fixture.call(.listEvents, ["start": "2026-12-03", "end": "2026-12-04", "cursor": .string(cursor)])
        #expect(other.message == "cursor が正しくありません。最初から list_events を呼び直してください")
        let broken = fixture.call(.listEvents, ["start": "2026-12-03", "end": "2026-12-03", "cursor": "xx"])
        #expect(broken.message == "cursor が正しくありません。最初から list_events を呼び直してください")
    }

    // MARK: - get_event

    @Test("予定の詳細")
    func getEvent() {
        let fixture = Fixture()
        fixture.source.events = [editable, recurring]
        let single = fixture.call(.getEvent, ["event_id": "e.E1"])
        #expect(single.json["event"]?["title"] == "定例")
        #expect(single.json["event"]?["calendar"]?["title"] == "仕事")
        let occurrence = fixture.call(.getEvent, ["event_id": .string(recurringID)])
        #expect(occurrence.json["event"]?["recurring"] == true)
    }

    @Test("見つからない ID、形の違う ID、繰り返しの予定を e. で引いたとき、繰り返しでない予定を r. で引いたときは「予定が見つかりません」")
    func getEventNotFound() {
        let fixture = Fixture()
        // 偽のカレンダーは、ID が完全に合う予定だけを返す(実体の `CalendarStore` は、種類の違う ID を引けないようにしてある)。
        fixture.source.events = [editable, recurring]
        for id in ["e.NOPE", "x", "", "r.20261203T010000Z.NOPE", "e.R1", "r.20261203T010000Z.E1", "r.broken"] {
            let response = fixture.call(.getEvent, ["event_id": .string(id)])
            #expect(response.message == "予定が見つかりません", "\(id)")
        }
        #expect(fixture.call(.getEvent, [:]).message == "event_id を指定してください")
    }

    // MARK: - create_event

    @Test("作成: 設定のカレンダーに作り、詳細を返す。lastCreatedEventCalendarID は変えない")
    func createUsesSetting() throws {
        let fixture = Fixture(create: true)
        fixture.settings.aiNewEventCalendarID = "home"
        fixture.settings.lastCreatedEventCalendarID = "work"
        let response = fixture.call(.createEvent, ["title": " 歯医者 ", "start": "2026-12-05T10:00", "end": "2026-12-05T11:00", "location": "駅前", "notes": ""])
        #expect(!response.isError)
        #expect(response.json["event"]?["title"] == "歯医者")
        #expect(response.json["event"]?["id"] == "e.NEW")
        guard case .create(let values, let calendarID)? = fixture.source.calls.first else {
            Issue.record("作成が呼ばれていません")
            return
        }
        #expect(calendarID == "home")
        #expect(values.title == "歯医者")
        #expect(values.location == "駅前")
        #expect(values.notes == nil)
        #expect(values.startDate == TestDate.make(2026, 12, 5, 10))
        #expect(fixture.settings.lastCreatedEventCalendarID == "work")
    }

    @Test("作成: カレンダーを指定しない → 設定 → 使えなければ既定 → それもなければ文")
    func createCalendarFallback() {
        let fixture = Fixture(create: true)
        let args: JSONValue = ["title": "x", "start": "2026-12-05T10:00", "end": "2026-12-05T11:00"]
        func createdCalendar() -> String? {
            fixture.call(.createEvent, args)
            if case .create(_, let id)? = fixture.source.calls.last { return id }
            return nil
        }
        #expect(createdCalendar() == "work")  // 設定なし → macOS の既定
        fixture.settings.aiNewEventCalendarID = "home"
        #expect(createdCalendar() == "home")
        fixture.settings.aiNewEventCalendarID = "readonly"  // 使えない
        #expect(createdCalendar() == "work")
        fixture.source.defaultCalendarID = nil
        let count = fixture.source.calls.count
        let response = fixture.call(.createEvent, args)
        #expect(response.message == "予定を作るカレンダーがありません")
        #expect(fixture.source.calls.count == count)
    }

    @Test("作成: カレンダーを指定する")
    func createWithCalendar() {
        let fixture = Fixture(create: true)
        let ok = fixture.call(.createEvent, ["title": "x", "start": "2026-12-05", "end": "2026-12-06", "all_day": true, "calendar_id": "home"])
        #expect(!ok.isError)
        if case .create(let values, let id)? = fixture.source.calls.last {
            #expect(id == "home")
            #expect(values.isAllDay)
        }
        let missing = fixture.call(.createEvent, ["title": "x", "start": "2026-12-05T10:00", "end": "2026-12-05T11:00", "calendar_id": "nothing"])
        #expect(missing.message == "カレンダーが見つかりません")
        for id in ["readonly", "holiday"] {
            let denied = fixture.call(.createEvent, ["title": "x", "start": "2026-12-05T10:00", "end": "2026-12-05T11:00", "calendar_id": .string(id)])
            #expect(denied.message == "このカレンダーには予定を作れません")
        }
        #expect(fixture.source.calls.count == 1)
    }

    @Test("作成: 保存できない条件は書き込まない")
    func createInvalid() {
        let fixture = Fixture(create: true)
        #expect(fixture.call(.createEvent, ["title": "", "start": "2026-12-05T10:00", "end": "2026-12-05T11:00"]).message == "タイトルを入れてください")
        #expect(fixture.call(.createEvent, ["title": "x", "start": "2026-12-05T11:00", "end": "2026-12-05T10:00"]).message == "終了は開始より後にしてください")
        #expect(fixture.call(.createEvent, ["title": "x"]).message == "title、start、end を指定してください")
        #expect(fixture.call(.createEvent, ["title": "x", "start": "2026-12-05", "end": "2026-12-05"]).message == "時刻付きの予定の start と end は日時で指定してください")
        #expect(fixture.source.calls.isEmpty)
    }

    @Test("作成: location と notes の null は「なし」")
    func createNullFields() {
        let fixture = Fixture(create: true)
        fixture.call(.createEvent, ["title": "x", "start": "2026-12-05T10:00", "end": "2026-12-05T11:00", "location": .null, "notes": .null])
        if case .create(let values, _)? = fixture.source.calls.last {
            #expect(values.location == nil)
            #expect(values.notes == nil)
        } else {
            Issue.record("作成が呼ばれていません")
        }
    }

    // MARK: - 引数の型

    @Test("引数の型違いは、項目ごとの文で断る", arguments: typeMismatchCases)
    func argumentTypes(tool: MCPToolName, arguments: [String: JSONValue], message: String) {
        let fixture = Fixture(create: true, update: true, delete: true)
        fixture.source.events = [editable]
        #expect(fixture.call(tool, .object(arguments)).message == message)
        #expect(fixture.source.calls.isEmpty)
    }

    private static let typeMismatchCases: [(MCPToolName, [String: JSONValue], String)] = [
        (.createEvent, ["title": "x", "start": 1, "end": "2026-12-05T11:00"], "start は文字列で指定してください"),
        (.createEvent, ["title": 5, "start": "a", "end": "b"], "title は文字列で指定してください"),
        (.createEvent, ["title": "x", "start": "2026-12-05", "end": "2026-12-05", "all_day": "yes"], "all_day は true か false で指定してください"),
        (.createEvent, ["title": "x", "start": "2026-12-05", "end": "2026-12-05", "all_day": 1], "all_day は true か false で指定してください"),
        (.listEvents, ["start": "2026-12-03", "end": "2026-12-03", "calendar_ids": "a"], "calendar_ids は文字列の配列で指定してください"),
        (.listEvents, ["start": "2026-12-03", "end": "2026-12-03", "calendar_ids": [1]], "calendar_ids は文字列の配列で指定してください"),
        (.listEvents, ["start": "2026-12-03", "end": "2026-12-03", "keyword": ["a"]], "keyword は文字列で指定してください"),
        (.updateEvent, ["event_id": "e.E1", "scope": "everything"], "scope は this_event か future_events で指定してください"),
        (.updateEvent, ["event_id": 3], "event_id は文字列で指定してください"),
        (.deleteEvent, ["event_id": "e.E1", "scope": 1], "scope は this_event か future_events で指定してください"),
        (.getEvent, ["event_id": true], "event_id は文字列で指定してください"),
    ]

    @Test("引数がオブジェクトでないときは断る。null と省略は空のオブジェクトと同じ")
    func argumentsNotObject() {
        let fixture = Fixture()
        #expect(fixture.call(.getEvent, ["a"]).message == "引数はオブジェクトで指定してください")
        #expect(!fixture.call(.listCalendars, .null).isError)
        #expect(!fixture.call(.listCalendars, nil).isError)
        #expect(!fixture.call(.listCalendars, ["unknown_key": 1]).isError)
    }

    // MARK: - update_event

    @Test("変更: 指定した項目だけを書く。結果は保存した予定")
    func updateFields() {
        let fixture = Fixture(update: true)
        fixture.source.events = [editable]
        let response = fixture.call(.updateEvent, ["event_id": "e.E1", "title": "新しい"])
        #expect(!response.isError)
        #expect(response.json["updated"] == true)
        #expect(response.json["event"]?["title"] == "新しい")
        guard case .update(let ref, let values, let span)? = fixture.source.calls.first else {
            Issue.record("変更が呼ばれていません")
            return
        }
        #expect(ref.itemID == "E1")
        #expect(values.title == "新しい")
        #expect(values.startDate == editable.startDate)
        #expect(values.endDate == editable.endDate)
        #expect(values.location == "A")
        #expect(span == .thisEvent)
    }

    @Test("変更: start だけを指定すると end もずれる")
    func updateStartShiftsEnd() {
        let fixture = Fixture(update: true)
        fixture.source.events = [editable]
        fixture.call(.updateEvent, ["event_id": "e.E1", "start": "2026-12-03T17:00"])
        if case .update(_, let values, _)? = fixture.source.calls.first {
            #expect(values.startDate == TestDate.make(2026, 12, 3, 17))
            #expect(values.endDate == TestDate.make(2026, 12, 3, 18))
        } else {
            Issue.record("変更が呼ばれていません")
        }
    }

    @Test("変更: 場所の null は変えない、\"\" は消す")
    func updateLocation() {
        let fixture = Fixture(update: true)
        fixture.source.events = [editable]
        fixture.call(.updateEvent, ["event_id": "e.E1", "title": "x", "location": .null])
        if case .update(_, let values, _)? = fixture.source.calls.last { #expect(values.location == "A") }
        fixture.call(.updateEvent, ["event_id": "e.E1", "location": ""])
        if case .update(_, let values, _)? = fixture.source.calls.last { #expect(values.location == nil) }
    }

    @Test("変更: 変える項目がない")
    func updateNoChanges() {
        let fixture = Fixture(update: true)
        fixture.source.events = [editable]
        #expect(fixture.call(.updateEvent, ["event_id": "e.E1"]).message == "変える項目を指定してください")
        #expect(fixture.call(.updateEvent, ["event_id": "e.E1", "title": .null]).message == "変える項目を指定してください")
        #expect(fixture.source.calls.isEmpty)
    }

    @Test("変更・削除: 変更できない予定は F11 と同じ理由で断る")
    func notEditable() {
        let fixture = Fixture(update: true, delete: true)
        fixture.source.events = [readOnlyEvent, invitation]
        #expect(fixture.call(.updateEvent, ["event_id": "e.RO", "title": "x"]).message == "このカレンダーの予定は変更できません")
        #expect(fixture.call(.deleteEvent, ["event_id": "e.RO"]).message == "このカレンダーの予定は変更できません")
        #expect(fixture.call(.updateEvent, ["event_id": "e.INV", "title": "x"]).message == "招待された予定は変更できません")
        #expect(fixture.call(.deleteEvent, ["event_id": "e.INV"]).message == "招待された予定は変更できません")
        #expect(fixture.source.calls.isEmpty)
    }

    @Test("変更・削除: 見つからない予定")
    func updateNotFound() {
        let fixture = Fixture(update: true, delete: true)
        #expect(fixture.call(.updateEvent, ["event_id": "e.NOPE", "title": "x"]).message == "予定が見つかりません")
        #expect(fixture.call(.deleteEvent, ["event_id": "e.NOPE"]).message == "予定が見つかりません")
        #expect(fixture.call(.deleteEvent, [:]).message == "event_id を指定してください")
    }

    @Test("繰り返しの予定で scope がなければ、書き込まずに範囲を求める")
    func recurringNeedsScope() {
        let fixture = Fixture(update: true, delete: true)
        fixture.source.events = [recurring]
        let message = "繰り返しの予定です。scope に this_event(この予定のみ)か future_events(これ以降すべて)を指定してください"
        #expect(fixture.call(.updateEvent, ["event_id": .string(recurringID), "title": "x"]).message == message)
        #expect(fixture.call(.deleteEvent, ["event_id": .string(recurringID)]).message == message)
        #expect(fixture.source.calls.isEmpty)
    }

    @Test("scope が EventSpan に渡る", arguments: [("this_event", EventSpan.thisEvent), ("future_events", .futureEvents)])
    func scopePassed(scope: String, span: EventSpan) {
        let fixture = Fixture(update: true, delete: true)
        fixture.source.events = [recurring]
        fixture.call(.updateEvent, ["event_id": .string(recurringID), "title": "x", "scope": .string(scope)])
        guard case .update(let ref, _, let updateSpan)? = fixture.source.calls.last else {
            Issue.record("変更が呼ばれていません")
            return
        }
        #expect(updateSpan == span)
        #expect(ref.isRecurring)
        #expect(ref.occurrenceDate == recurring.occurrenceDate)
        fixture.call(.deleteEvent, ["event_id": .string(recurringID), "scope": .string(scope)])
        guard case .delete(_, let deleteSpan)? = fixture.source.calls.last else {
            Issue.record("削除が呼ばれていません")
            return
        }
        #expect(deleteSpan == span)
    }

    @Test("繰り返しでない予定は scope を無視する")
    func scopeIgnoredForSingle() {
        let fixture = Fixture(update: true, delete: true)
        fixture.source.events = [editable]
        fixture.call(.updateEvent, ["event_id": "e.E1", "title": "x", "scope": "future_events"])
        if case .update(_, _, let span)? = fixture.source.calls.last { #expect(span == .thisEvent) }
        fixture.call(.deleteEvent, ["event_id": "e.E1", "scope": "future_events"])
        if case .delete(_, let span)? = fixture.source.calls.last { #expect(span == .thisEvent) }
    }

    @Test("変更の結果は、保存した予定の新しい ID")
    func updateReturnsNewID() {
        let fixture = Fixture(update: true)
        fixture.source.events = [recurring]
        fixture.source.updatedItemID = "R2"
        let response = fixture.call(.updateEvent, ["event_id": .string(recurringID), "start": "2026-12-03T12:00", "scope": "future_events"])
        #expect(response.json["event"]?["id"] == "r.20261203T010000Z.R2")
    }

    // MARK: - delete_event

    @Test("削除")
    func deleteEvent() {
        let fixture = Fixture(delete: true)
        fixture.source.events = [editable]
        let response = fixture.call(.deleteEvent, ["event_id": "e.E1"])
        #expect(response.json == ["deleted": true])
        guard case .delete(let ref, _)? = fixture.source.calls.first else {
            Issue.record("削除が呼ばれていません")
            return
        }
        #expect(ref.itemID == "E1")
    }

    // MARK: - 失敗

    @Test("書き込みが失敗したときの文")
    func writeFailures() {
        let fixture = Fixture(create: true, update: true, delete: true)
        fixture.source.events = [editable]
        fixture.source.shouldThrow = true
        #expect(fixture.call(.createEvent, ["title": "x", "start": "2026-12-05T10:00", "end": "2026-12-05T11:00"]).message == "保存できませんでした(テスト用の失敗)")
        #expect(fixture.call(.updateEvent, ["event_id": "e.E1", "title": "x"]).message == "保存できませんでした(テスト用の失敗)")
        #expect(fixture.call(.deleteEvent, ["event_id": "e.E1"]).message == "削除できませんでした(テスト用の失敗)")
    }

    @Test("EventKit の書き込みの失敗の内容が文に入る")
    func calendarWriteErrorDescription() {
        #expect(CalendarWriteError.notFound.localizedDescription == "予定が見つかりません")
        #expect(CalendarWriteError.notAuthorized.localizedDescription == "カレンダーへのアクセスが許可されていません")
        #expect(CalendarWriteError.noCalendar.localizedDescription == "カレンダーが見つかりません")
    }

    // MARK: - 表示の状態に関係しない

    @Test("書き込みは、表示の状態(壁紙・最前面)を見ずに、カレンダーの書き込みを呼ぶ")
    func independentOfDisplay() {
        // ハンドラーは AppModel の表示の状態を持たない。設定とカレンダーの読み書きだけで動く。
        let fixture = Fixture(create: true, update: true, delete: true)
        fixture.source.events = [editable]
        fixture.call(.createEvent, ["title": "x", "start": "2026-12-05T10:00", "end": "2026-12-05T11:00"])
        fixture.call(.updateEvent, ["event_id": "e.E1", "title": "y"])
        fixture.call(.deleteEvent, ["event_id": "e.E1"])
        #expect(fixture.source.calls.count == 3)
    }

    // MARK: - 長さの上限と、返す分だけの変換

    @Test("長すぎるタイトルの create_event は、保存せずにエラーを返す")
    func createRejectsTooLongTitle() {
        let fixture = Fixture(create: true)
        let title = String(repeating: "あ", count: 1_001)
        let response = fixture.call(.createEvent, ["title": .string(title), "start": "2026-12-05T10:00", "end": "2026-12-05T11:00"])
        #expect(response.isError)
        #expect(response.message == MCPMessages.tooLong("title", limit: 1_000))
        #expect(fixture.source.calls.isEmpty)
    }

    @Test("list_events は、返す分だけを CalendarEvent に変換する")
    func listEventsConvertsOnlyReturnedEvents() {
        let fixture = Fixture()
        fixture.source.events = (0..<250).map {
            makeEvent("予定\($0)", TestDate.make(2026, 12, 3, 0, 0).addingTimeInterval(Double($0) * 60), TestDate.make(2026, 12, 3, 23), itemID: "p\($0)")
        }
        let args: [String: JSONValue] = ["start": "2026-12-03", "end": "2026-12-03"]
        let first = fixture.call(.listEvents, .object(args))
        #expect(fixture.source.conversionCount == 100)
        #expect(first.json["count"] == 100)
        #expect(first.json["total_count"] == 250)

        var next = args
        next["cursor"] = first.json["next_cursor"]
        let second = fixture.call(.listEvents, .object(next))
        #expect(fixture.source.conversionCount == 200)
        #expect(second.json["count"] == 100)

        next["cursor"] = second.json["next_cursor"]
        let third = fixture.call(.listEvents, .object(next))
        #expect(fixture.source.conversionCount == 250)
        #expect(third.json["count"] == 50)
        #expect(third.json["next_cursor"] == nil)
    }
}
