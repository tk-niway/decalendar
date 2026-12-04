import Foundation

/// AI に返す文(F12)。アプリ名は `MCPAppName.display` を使う。
nonisolated enum MCPMessages {
    private static var app: String { MCPAppName.display }

    // MARK: - 設定・アクセス

    static var integrationOff: String {
        "\(app) の AI 連携がオフになっています。\(app) の設定 → AI 連携 でオンにしてください"
    }

    static func permissionDenied(_ permission: MCPWritePermission) -> String {
        "\(app) の設定で、AI からの予定の\(permission.verb)が許可されていません。設定 → AI 連携 で許可してください"
    }

    static var accessDenied: String {
        "\(app) にカレンダーへのアクセスが許可されていません。システム設定 → プライバシーとセキュリティ → カレンダー で許可してください"
    }

    // MARK: - 見つからない

    static let eventNotFound = "予定が見つかりません"
    static let calendarNotFound = "カレンダーが見つかりません"
    static let noCalendarForCreation = "予定を作るカレンダーがありません"
    static let cannotCreateInCalendar = "このカレンダーには予定を作れません"

    // MARK: - 書き込みの失敗

    static func saveFailed(_ detail: String) -> String { "保存できませんでした(\(detail))" }
    static func deleteFailed(_ detail: String) -> String { "削除できませんでした(\(detail))" }

    // MARK: - 引数

    static let argumentsNotObject = "引数はオブジェクトで指定してください"
    static func missing(_ field: String) -> String { "\(field) を指定してください" }
    static let missingCreateFields = "title、start、end を指定してください"
    static func notString(_ field: String) -> String { "\(field) は文字列で指定してください" }
    static let notBool = "all_day は true か false で指定してください"
    static let notStringArray = "calendar_ids は文字列の配列で指定してください"
    static let invalidScope = "scope は this_event か future_events で指定してください"
    static func invalidFormat(_ field: String) -> String {
        "\(field) の形式が正しくありません。例: 2026-12-03T15:00:00+09:00"
    }
    static func nonexistentLocalTime(_ text: String) -> String {
        "\(text) はこの Mac のタイムゾーンでは存在しない時刻です(夏時間の切り替え)。タイムゾーン付きで指定してください"
    }
    static let allDayNeedsDates = "終日の予定の start と end は日付(例: 2026-12-03)で指定してください"
    static let timedNeedsDateTimes = "時刻付きの予定の start と end は日時で指定してください"
    static let allDayOffNeedsTimes = "終日をオフにするときは、start と end を日時で指定してください"
    static let noChanges = "変える項目を指定してください"
    static let scopeRequired = "繰り返しの予定です。scope に this_event(この予定のみ)か future_events(これ以降すべて)を指定してください"
    static let titleBlank = "タイトルを入れてください"
    static let periodInverted = "期間の終了は開始より後にしてください"
    static let periodTooLong = "期間は 366 日以内にしてください"
    static let invalidCursor = "cursor が正しくありません。最初から list_events を呼び直してください"
    static let hasMore = "続きがあります。next_cursor の値を cursor に指定して list_events を呼び直すと、続きの予定を得られます(start、end、calendar_ids、keyword は同じにしてください)。"

    // MARK: - ヘルパーとアプリのやり取り

    static var versionMismatch: String {
        "\(app) と decalendar-mcp の版が合いません。AI クライアントを再起動してください"
    }

    static func unknownTool(_ name: String) -> String { "知らない操作です: \(name)" }
    static let malformedRequest = "要求を読めませんでした"

    static var launchFailed: String { "\(app) を起動できませんでした" }

    static func connectFailed(_ detail: String) -> String {
        "\(app) に接続できませんでした(\(detail))。\(app) は起動していますが、この接続は受け付けられません。"
    }

    static func noResponse(isWrite: Bool) -> String {
        if isWrite {
            return "\(app) から応答がありませんでした。予定が変わったかどうか確認できません。list_events で確かめてから、必要なら操作し直してください。"
        }
        return "\(app) から応答がありませんでした。もう一度試してください。"
    }

    static func disconnected(isWrite: Bool) -> String {
        if isWrite {
            return "\(app) との接続が切れました。予定が変わったかどうか確認できません。list_events で確かめてから、必要なら操作し直してください。"
        }
        return "\(app) との接続が切れました。もう一度試してください。"
    }
}
