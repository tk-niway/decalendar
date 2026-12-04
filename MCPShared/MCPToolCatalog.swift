import Foundation

/// ツール 1 つの定義(名前、説明、入力の形、annotations)。
nonisolated struct MCPToolDefinition: Sendable {
    let name: MCPToolName
    let title: String
    let description: String
    let inputSchema: JSONValue
    let readOnlyHint: Bool
    let destructiveHint: Bool?
    let idempotentHint: Bool?
    let openWorldHint: Bool
}

/// AI に提供するツールの一覧(F12)。ヘルパーがアプリにつながずに答えるため、設定には左右されない。
nonisolated enum MCPToolCatalog {
    /// 1 回の `list_events` で返す予定の数。
    static let eventPageSize = 100

    static var instructions: String {
        """
        \(MCPAppName.display) は、この Mac のカレンダーの予定を読み書きします。
        日時は、時刻付きなら 2026-12-03T15:00:00+09:00 の形(タイムゾーンを省くとこの Mac のタイムゾーン)、終日の予定なら日付 2026-12-03 の形で書きます。終日の予定の end は最後の日です(1 日だけなら start と同じ日)。
        予定の ID は、先に list_events で調べたものをそのまま使います。
        """
    }

    static let tools: [MCPToolDefinition] = [
        MCPToolDefinition(
            name: .listCalendars,
            title: "カレンダーの一覧",
            description: """
                この Mac のカレンダーの一覧を返します。ID、名前、アカウント名、書き込めるか(writable)、祝日カレンダーか(holiday)、カレンダーを指定せずに予定を作るときの作成先か(default_for_new_events)が分かります。
                holiday と default_for_new_events は、該当するときだけ true で入ります(書いていなければ false)。
                """,
            inputSchema: schema([:], required: []),
            readOnlyHint: true,
            destructiveHint: nil,
            idempotentHint: nil,
            openWorldHint: false
        ),
        MCPToolDefinition(
            name: .listEvents,
            title: "予定の一覧",
            description: """
                期間を指定して予定の一覧を返します。開始の早い順(同じ開始なら終日の予定が先)に並びます。
                \(dateFormatNote)
                end が日付ならその日を含み、日時ならその時刻は含みません。期間は 366 日までです。
                1 回に \(eventPageSize) 件まで返します。続きがあるときは結果に next_cursor が入るので、その値を cursor に指定し、ほかの引数は同じにして呼び直すと、続きを得られます。
                カレンダーの名前は結果の最初の calendars にまとめて返します(予定には calendar_id が入ります)。
                結果に書いていない項目は、真偽の項目なら false、それ以外は値なしです。
                keyword はタイトル、場所、メモの部分一致で絞り込みます(大文字小文字、全角半角は区別しません)。
                \(eventIDNote)
                """,
            inputSchema: schema([
                "start": stringProperty("期間の開始。日付(2026-12-03)か日時(2026-12-03T09:00:00+09:00)。"),
                "end": stringProperty("期間の終了。日付ならその日を含み、日時ならその時刻は含みません。"),
                "calendar_ids": [
                    "type": "array",
                    "items": ["type": "string"],
                    "description": "対象にするカレンダーの ID。省くと、祝日を含むすべてのカレンダー。list_calendars で得た ID を使います。",
                ],
                "keyword": stringProperty("タイトル、場所、メモに含まれる語。"),
                "cursor": stringProperty("前の結果の next_cursor。続きを得るときだけ指定します。"),
            ], required: ["start", "end"]),
            readOnlyHint: true,
            destructiveHint: nil,
            idempotentHint: nil,
            openWorldHint: false
        ),
        MCPToolDefinition(
            name: .getEvent,
            title: "予定の詳細",
            description: """
                予定 1 件の詳細を返します。一覧の項目に加えて、メモ(notes)、主催者(organizer)、参加者と出欠(attendees)、会議 URL(meeting_url)、変更できない理由(edit_restriction)が分かります。
                結果に書いていない項目は、真偽の項目なら false、それ以外は値なしです。
                \(eventIDNote)
                """,
            inputSchema: schema([
                "event_id": stringProperty("予定の ID。list_events などで得たものをそのまま使います。"),
            ], required: ["event_id"]),
            readOnlyHint: true,
            destructiveHint: nil,
            idempotentHint: nil,
            openWorldHint: false
        ),
        MCPToolDefinition(
            name: .createEvent,
            title: "予定の作成",
            description: """
                予定を作ります。Decalendar の設定で許可されているときだけ使えます。
                \(dateFormatNote)
                終日の予定(all_day が true)では、start と end は日付で指定します。
                calendar_id を省くと、設定の「予定を作るカレンダー」(なければ macOS の既定のカレンダー)に作ります。祝日カレンダーと書き込めないカレンダーには作れません。
                繰り返しの予定は作れません。参加者や通知は設定できません。
                結果の event に、作った予定の詳細が入ります。
                """,
            inputSchema: schema([
                "title": stringProperty("予定のタイトル。"),
                "start": stringProperty("開始。時刻付きなら 2026-12-03T15:00:00+09:00、終日なら 2026-12-03。"),
                "end": stringProperty("終了。時刻付きなら 2026-12-03T16:00:00+09:00、終日なら最後の日(1 日だけなら start と同じ日)。"),
                "all_day": ["type": "boolean", "description": "終日の予定なら true。省くと false。"],
                "calendar_id": stringProperty("作成先のカレンダーの ID。省くと設定の作成先。"),
                "location": stringProperty("場所。"),
                "notes": stringProperty("メモ。"),
            ], required: ["title", "start", "end"]),
            readOnlyHint: false,
            destructiveHint: false,
            idempotentHint: false,
            openWorldHint: false
        ),
        MCPToolDefinition(
            name: .updateEvent,
            title: "予定の変更",
            description: """
                予定を変更します。Decalendar の設定で許可されているときだけ使えます。
                指定しなかった項目は変わりません。start だけを指定すると、予定の長さを保って end も同じだけずれます(終日の予定では日数を保ちます)。end だけ、または両方を指定したときは、指定どおりになります。
                location と notes は、空の文字列 "" を渡すと消えます。参加者、通知、カレンダーは変えられません。
                \(dateFormatNote)
                終日の予定では start と end は日付で指定します。all_day を false にして時刻付きにするときは、start と end の両方を日時で指定します。
                繰り返しの予定では scope が必須です(this_event = この予定のみ、future_events = これ以降すべて)。
                招待された予定と、書き込めないカレンダーの予定は変更できません。出欠の返事はできません。
                変更の後は、結果の event の id を使ってください(ID が変わることがあります)。
                \(eventIDNote)
                """,
            inputSchema: schema([
                "event_id": stringProperty("変更する予定の ID。list_events などで得たものをそのまま使います。"),
                "title": stringProperty("新しいタイトル。"),
                "start": stringProperty("新しい開始。時刻付きなら 2026-12-03T15:00:00+09:00、終日なら 2026-12-03。"),
                "end": stringProperty("新しい終了。終日なら最後の日。"),
                "all_day": ["type": "boolean", "description": "終日にするなら true、時刻付きにするなら false。"],
                "location": stringProperty("新しい場所。空の文字列で消えます。"),
                "notes": stringProperty("新しいメモ。空の文字列で消えます。"),
                "scope": scopeProperty,
            ], required: ["event_id"]),
            readOnlyHint: false,
            destructiveHint: true,
            idempotentHint: true,
            openWorldHint: false
        ),
        MCPToolDefinition(
            name: .deleteEvent,
            title: "予定の削除",
            description: """
                予定を削除します。取り消せません。Decalendar の設定で許可されているときだけ使えます。
                繰り返しの予定では scope が必須です(this_event = この予定のみ、future_events = これ以降すべて)。
                招待された予定と、書き込めないカレンダーの予定は削除できません。
                \(eventIDNote)
                """,
            inputSchema: schema([
                "event_id": stringProperty("削除する予定の ID。list_events などで得たものをそのまま使います。"),
                "scope": scopeProperty,
            ], required: ["event_id"]),
            readOnlyHint: false,
            destructiveHint: true,
            idempotentHint: true,
            openWorldHint: false
        ),
    ]

    static func definition(for name: MCPToolName) -> MCPToolDefinition {
        tools.first { $0.name == name }!
    }

    // MARK: - 説明の部品

    private static let dateFormatNote = """
        日時の書き方: 時刻付きは 2026-12-03T15:00:00+09:00(タイムゾーンを省くとこの Mac のタイムゾーン)、終日は日付 2026-12-03。終日の予定の end は最後の日です(1 日だけなら start と同じ日)。
        """

    private static let eventIDNote = "予定の ID(event_id)は、list_events で得たものをそのまま使います。"

    private static let scopeProperty: JSONValue = [
        "type": "string",
        "enum": ["this_event", "future_events"],
        "description": "繰り返しの予定で必須。this_event = この予定のみ、future_events = これ以降すべて。",
    ]

    private static func stringProperty(_ description: String) -> JSONValue {
        ["type": "string", "description": .string(description)]
    }

    private static func schema(_ properties: [String: JSONValue], required: [String]) -> JSONValue {
        var object: [String: JSONValue] = [
            "type": "object",
            "properties": .object(properties),
            "additionalProperties": false,
        ]
        if !required.isEmpty {
            object["required"] = .array(required.map { .string($0) })
        }
        return .object(object)
    }
}
