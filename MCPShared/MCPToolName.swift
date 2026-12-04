import Foundation

/// アプリの利用者と AI に見える文で使う、アプリの表示名(F12)。
/// 識別子(バンドル ID、ヘルパー名、MCP のサーバー名など)は小文字の `decalendar` のままにする。
nonisolated enum MCPAppName {
    static let display = "Decalendar"
}

/// 書き込みの操作ごとの許可。
nonisolated enum MCPWritePermission: String, Sendable {
    case create
    case update
    case delete

    /// 断る文に入れる語。
    var verb: String {
        switch self {
        case .create: "作成"
        case .update: "変更"
        case .delete: "削除"
        }
    }
}

/// AI に提供するツール(F12)。
nonisolated enum MCPToolName: String, CaseIterable, Sendable {
    case listCalendars = "list_calendars"
    case listEvents = "list_events"
    case getEvent = "get_event"
    case createEvent = "create_event"
    case updateEvent = "update_event"
    case deleteEvent = "delete_event"

    /// 書き込みのツールなら、要る許可。読み取りは nil。
    var writePermission: MCPWritePermission? {
        switch self {
        case .listCalendars, .listEvents, .getEvent: nil
        case .createEvent: .create
        case .updateEvent: .update
        case .deleteEvent: .delete
        }
    }

    var isWrite: Bool { writePermission != nil }
}
