import Foundation

/// AI 連携(F12)に見せるカレンダーの情報。
struct MCPCalendar: Hashable {
    let id: String
    let title: String
    let account: String
    /// 予定を書き込めるか。
    let writable: Bool
    /// 祝日カレンダーか。
    let holiday: Bool
}

/// AI 連携の処理(`MCPToolHandler`)が使う、カレンダーの読み書き。
/// 実体は `CalendarStore`。テストでは偽物に差し替える。
protocol MCPCalendarSource: CalendarWriting {
    var access: CalendarStore.Access { get }
    /// macOS の既定のカレンダー(新規の予定の登録先)の識別子。
    var defaultCalendarID: String? { get }

    /// システム設定で許可が変わった場合に備えて、状態を確認し直す。
    func refreshAuthorization()
    /// 祝日を含むすべてのカレンダー。
    func mcpCalendars() -> [MCPCalendar]
    /// 期間と重なる予定。`calendarIDs` が nil なら、祝日を含むすべてのカレンダー。
    func mcpEvents(start: Date, end: Date, calendarIDs: [String]?) -> [MCPEventCandidate]
    /// ID で予定を探す。見つからなければ nil。
    func mcpEvent(id: MCPEventID) -> CalendarEvent?
    /// 作成して、保存した予定を返す。
    func createEventForMCP(_ values: EventValues, calendarID: String) throws -> CalendarEvent
    /// 変更して、保存した予定を返す。
    func updateEventForMCP(_ ref: EventRef, with values: EventValues, span: EventSpan) throws -> CalendarEvent
}

/// AI に返す断りの文を持つ、処理の失敗。
struct MCPFailure: Error, Equatable {
    let message: String

    init(_ message: String) {
        self.message = message
    }
}
