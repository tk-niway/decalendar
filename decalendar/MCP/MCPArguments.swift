import Foundation

/// 繰り返しの予定の変更・削除の範囲。
enum MCPScope: String, Decodable {
    case thisEvent = "this_event"
    case futureEvents = "future_events"

    var span: EventSpan {
        switch self {
        case .thisEvent: .thisEvent
        case .futureEvents: .futureEvents
        }
    }
}

struct MCPListEventsArguments: Decodable {
    var start: String?
    var end: String?
    var calendarIDs: [String]?
    var keyword: String?
    var cursor: String?

    private enum CodingKeys: String, CodingKey {
        case start, end, keyword, cursor
        case calendarIDs = "calendar_ids"
    }
}

struct MCPGetEventArguments: Decodable {
    var eventID: String?

    private enum CodingKeys: String, CodingKey {
        case eventID = "event_id"
    }
}

struct MCPCreateEventArguments: Decodable {
    var title: String?
    var start: String?
    var end: String?
    var allDay: Bool?
    var calendarID: String?
    var location: String?
    var notes: String?

    private enum CodingKeys: String, CodingKey {
        case title, start, end, location, notes
        case allDay = "all_day"
        case calendarID = "calendar_id"
    }
}

struct MCPUpdateEventArguments: Decodable {
    var eventID: String?
    var title: String?
    var start: String?
    var end: String?
    var allDay: Bool?
    var location: String?
    var notes: String?
    var scope: MCPScope?

    private enum CodingKeys: String, CodingKey {
        case title, start, end, location, notes, scope
        case eventID = "event_id"
        case allDay = "all_day"
    }

    /// 変える項目が 1 つでも指定されているか。
    var hasChanges: Bool {
        title != nil || start != nil || end != nil || allDay != nil || location != nil || notes != nil
    }
}

struct MCPDeleteEventArguments: Decodable {
    var eventID: String?
    var scope: MCPScope?

    private enum CodingKeys: String, CodingKey {
        case eventID = "event_id"
        case scope
    }
}

/// ツールの引数を、`Decodable` の型に読む。`null` は「指定なし」と同じ。
/// 型が違うときは、項目ごとに期待する型を伝える文で断る。知らないキーは無視する。
enum MCPArguments {
    static func decode<T: Decodable>(_ type: T.Type, from value: JSONValue?) throws -> T {
        let object: JSONValue
        switch value {
        case nil, .some(.null): object = .object([:])
        case .some(.object): object = value!
        default: throw MCPFailure(MCPMessages.argumentsNotObject)
        }
        do {
            let data = try JSONEncoder().encode(object)
            return try JSONDecoder().decode(T.self, from: data)
        } catch let error as DecodingError {
            throw MCPFailure(message(for: error))
        } catch {
            throw MCPFailure(MCPMessages.argumentsNotObject)
        }
    }

    private static func message(for error: DecodingError) -> String {
        let context: DecodingError.Context
        switch error {
        case .typeMismatch(_, let value), .valueNotFound(_, let value), .keyNotFound(_, let value), .dataCorrupted(let value):
            context = value
        @unknown default:
            return MCPMessages.argumentsNotObject
        }
        var path = context.codingPath
        if case .keyNotFound(let key, _) = error { path.append(key) }
        let field = path.first?.stringValue ?? ""
        switch field {
        case "all_day": return MCPMessages.notBool
        case "calendar_ids": return MCPMessages.notStringArray
        case "scope": return MCPMessages.invalidScope
        case "": return MCPMessages.argumentsNotObject
        default: return MCPMessages.notString(field)
        }
    }
}
