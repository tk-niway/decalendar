import Foundation
import Testing
@testable import decalendar

private let calendars = [
    MCPCalendar(id: "work", title: "仕事", account: "iCloud", writable: true, holiday: false),
    MCPCalendar(id: "home", title: "家庭", account: "iCloud", writable: true, holiday: false),
    MCPCalendar(id: "ro", title: "照会", account: "iCloud", writable: false, holiday: false),
    MCPCalendar(id: "hol", title: "日本の祝日", account: "Google", writable: false, holiday: true),
    MCPCalendar(id: "hol2", title: "書き込める祝日", account: "Google", writable: true, holiday: true),
]

private func resolve(requested: String? = nil, setting: String? = nil, system: String? = "work") throws -> String {
    try MCPCalendarChoice.resolveForCreation(requestedID: requested, calendars: calendars, settingID: setting, systemDefaultID: system)
}

struct MCPCalendarChoiceTests {
    @Test("カレンダーを指定したら、それに作る")
    func requested() throws {
        #expect(try resolve(requested: "home", setting: "work") == "home")
    }

    @Test("指定したカレンダーがない")
    func requestedMissing() {
        #expect(throws: MCPFailure("カレンダーが見つかりません")) { try resolve(requested: "nothing") }
        #expect(throws: MCPFailure("カレンダーが見つかりません")) { try resolve(requested: "") }
    }

    @Test("書き込めないカレンダーと、祝日には作れない")
    func requestedNotCreatable() {
        let message = "このカレンダーには予定を作れません"
        #expect(throws: MCPFailure(message)) { try resolve(requested: "ro") }
        #expect(throws: MCPFailure(message)) { try resolve(requested: "hol") }
        #expect(throws: MCPFailure(message)) { try resolve(requested: "hol2") }
    }

    @Test("指定しないときは、設定のカレンダー")
    func setting() throws {
        #expect(try resolve(setting: "home") == "home")
    }

    @Test("設定のカレンダーが使えなければ、macOS の既定のカレンダー", arguments: [nil, "gone", "ro", "hol", "hol2"] as [String?])
    func settingUnavailable(setting: String?) throws {
        #expect(try resolve(setting: setting, system: "work") == "work")
    }

    @Test("macOS の既定のカレンダーも使えなければ断る", arguments: [nil, "gone", "ro", "hol"] as [String?])
    func nothing(system: String?) {
        #expect(throws: MCPFailure("予定を作るカレンダーがありません")) { try resolve(setting: nil, system: system) }
        #expect(throws: MCPFailure("予定を作るカレンダーがありません")) { try resolve(setting: "gone", system: system) }
    }

    @Test("指定しない作成で使うカレンダー")
    func defaultCalendar() {
        #expect(MCPCalendarChoice.defaultCalendarID(calendars: calendars, settingID: "home", systemDefaultID: "work") == "home")
        #expect(MCPCalendarChoice.defaultCalendarID(calendars: calendars, settingID: nil, systemDefaultID: "work") == "work")
        #expect(MCPCalendarChoice.defaultCalendarID(calendars: calendars, settingID: nil, systemDefaultID: nil) == nil)
    }

    // MARK: - ピッカー

    private func info(_ id: String, writable: Bool = true) -> CalendarInfo { makeCalendarInfo(id, writable: writable) }

    @Test("ピッカーの候補は、書き込めるカレンダー")
    func candidates() {
        let all = [info("a"), info("b", writable: false), info("c")]
        #expect(MCPCalendarChoice.candidates(from: all).map(\.id) == ["a", "c"])
    }

    @Test("ピッカーの状態")
    func pickerState() {
        let writable = [info("a"), info("b")]
        #expect(MCPCalendarChoice.pickerState(settingID: nil, writableCalendars: writable) == .systemDefault)
        #expect(MCPCalendarChoice.pickerState(settingID: "a", writableCalendars: writable) == .selected("a"))
        #expect(MCPCalendarChoice.pickerState(settingID: "gone", writableCalendars: writable) == .unavailable)
        #expect(MCPCalendarChoice.pickerState(settingID: "a", writableCalendars: []) == .unavailable)
    }
}
