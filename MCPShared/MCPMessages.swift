import Foundation

/// AI に返す文(F12)。アプリ名は `MCPAppName.display` を使う。
nonisolated enum MCPMessages {
    private static var app: String { MCPAppName.display }

    // MARK: - 設定・アクセス

    static var integrationOff: String {
        String(localized: "\(app) の AI 連携がオフになっています。\(app) の設定 → AI 連携 でオンにしてください")
    }

    /// 許可の種類ごとに 3 つの文にする(動詞を差し込むと、語順が違う言語で訳せないため)。
    static func permissionDenied(_ permission: MCPWritePermission) -> String {
        switch permission {
        case .create: String(localized: "\(app) の設定で、AI からの予定の作成が許可されていません。設定 → AI 連携 で許可してください")
        case .update: String(localized: "\(app) の設定で、AI からの予定の変更が許可されていません。設定 → AI 連携 で許可してください")
        case .delete: String(localized: "\(app) の設定で、AI からの予定の削除が許可されていません。設定 → AI 連携 で許可してください")
        }
    }

    static var accessDenied: String {
        String(localized: "\(app) にカレンダーへのアクセスが許可されていません。システム設定 → プライバシーとセキュリティ → カレンダー で許可してください")
    }

    // MARK: - 見つからない

    static var eventNotFound: String { String(localized: "予定が見つかりません") }
    static var calendarNotFound: String { String(localized: "カレンダーが見つかりません") }
    static var noCalendarForCreation: String { String(localized: "予定を作るカレンダーがありません") }
    static var cannotCreateInCalendar: String { String(localized: "このカレンダーには予定を作れません") }

    // MARK: - 書き込みの失敗

    static func saveFailed(_ detail: String) -> String { String(localized: "保存できませんでした(\(detail))") }
    static func deleteFailed(_ detail: String) -> String { String(localized: "削除できませんでした(\(detail))") }

    // MARK: - 引数

    static var argumentsNotObject: String { String(localized: "引数はオブジェクトで指定してください") }
    static func missing(_ field: String) -> String { String(localized: "\(field) を指定してください") }
    static var missingCreateFields: String { String(localized: "title、start、end を指定してください") }
    static func notString(_ field: String) -> String { String(localized: "\(field) は文字列で指定してください") }
    static var notBool: String { String(localized: "all_day は true か false で指定してください") }
    static var notStringArray: String { String(localized: "calendar_ids は文字列の配列で指定してください") }
    static var invalidScope: String { String(localized: "scope は this_event か future_events で指定してください") }
    static func invalidFormat(_ field: String) -> String {
        String(localized: "\(field) の形式が正しくありません。例: 2026-12-03T15:00:00+09:00")
    }
    static func nonexistentLocalTime(_ text: String) -> String {
        String(localized: "\(text) はこの Mac のタイムゾーンでは存在しない時刻です(夏時間の切り替え)。タイムゾーン付きで指定してください")
    }
    static var allDayNeedsDates: String { String(localized: "終日の予定の start と end は日付(例: 2026-12-03)で指定してください") }
    static var timedNeedsDateTimes: String { String(localized: "時刻付きの予定の start と end は日時で指定してください") }
    static var allDayOffNeedsTimes: String { String(localized: "終日をオフにするときは、start と end を日時で指定してください") }
    static var noChanges: String { String(localized: "変える項目を指定してください") }
    static var scopeRequired: String { String(localized: "繰り返しの予定です。scope に this_event(この予定のみ)か future_events(これ以降すべて)を指定してください") }
    static func tooLong(_ field: String, limit: Int) -> String {
        String(localized: "\(field) は \(limit) 文字以内で指定してください")
    }
    static var titleBlank: String { String(localized: "タイトルを入れてください") }
    static var periodInverted: String { String(localized: "期間の終了は開始より後にしてください") }
    static var periodTooLong: String { String(localized: "期間は 366 日以内にしてください") }
    static var invalidCursor: String { String(localized: "cursor が正しくありません。最初から list_events を呼び直してください") }
    static var hasMore: String { String(localized: "続きがあります。next_cursor の値を cursor に指定して list_events を呼び直すと、続きの予定を得られます(start、end、calendar_ids、keyword は同じにしてください)。") }

    // MARK: - ヘルパーとアプリのやり取り

    static var versionMismatch: String {
        String(localized: "\(app) と decalendar-mcp の版が合いません。AI クライアントを再起動してください")
    }

    /// 混み合っていて、要求を処理しなかったとき(接続や処理中の要求の上限)。
    static var busy: String {
        String(localized: "\(app) が混み合っているため、この要求は処理しませんでした。予定は変わっていません。少し待ってから、もう一度試してください。")
    }

    // `decalendar-mcp` が使う文。`bundle` は、ヘルパーが選んだ言語の `.lproj`(アプリの中では `.main`)。
    static func unknownTool(_ name: String, bundle: Bundle = .main) -> String {
        String(localized: "知らない操作です: \(name)", bundle: bundle)
    }

    static func malformedRequest(bundle: Bundle) -> String { String(localized: "要求を読めませんでした", bundle: bundle) }
    static var malformedRequest: String { malformedRequest(bundle: .main) }

    static func launchFailed(bundle: Bundle) -> String { String(localized: "\(app) を起動できませんでした", bundle: bundle) }
    static var launchFailed: String { launchFailed(bundle: .main) }

    static func connectFailed(_ detail: String, bundle: Bundle = .main) -> String {
        String(localized: "\(app) に接続できませんでした(\(detail))。\(app) は起動していますが、この接続は受け付けられません。", bundle: bundle)
    }

    static func noResponse(isWrite: Bool, bundle: Bundle = .main) -> String {
        if isWrite {
            return String(localized: "\(app) から応答がありませんでした。予定が変わったかどうか確認できません。list_events で確かめてから、必要なら操作し直してください。", bundle: bundle)
        }
        return String(localized: "\(app) から応答がありませんでした。もう一度試してください。", bundle: bundle)
    }

    static func disconnected(isWrite: Bool, bundle: Bundle = .main) -> String {
        if isWrite {
            return String(localized: "\(app) との接続が切れました。予定が変わったかどうか確認できません。list_events で確かめてから、必要なら操作し直してください。", bundle: bundle)
        }
        return String(localized: "\(app) との接続が切れました。もう一度試してください。", bundle: bundle)
    }
}
