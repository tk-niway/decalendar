import Foundation

/// 標準のカレンダーアプリを開く操作。実機では `NSWorkspace`、テストでは偽物に差し替える。
protocol CalendarAppOpening {
    /// 予定の URL を、標準のカレンダーアプリに渡す。失敗したら throw する。
    func openEvent(_ url: URL) async throws
    /// 標準のカレンダーアプリだけを前面に出す。失敗したら throw する。
    func openAppOnly() async throws
}

/// 「カレンダーで開く」の手順。予定の URL → アプリだけ → 失敗。
enum CalendarOpenFlow {
    enum Outcome: Hashable {
        /// 予定の URL を渡せた。
        case openedEvent
        /// 予定は開けず、アプリだけを開いた。
        case openedAppOnly
        case failed
    }

    static func run(link: URL?, opener: CalendarAppOpening) async -> Outcome {
        if let link {
            do {
                try await opener.openEvent(link)
                return .openedEvent
            } catch {
                // アプリだけを開く手順に進む。
            }
        }
        do {
            try await opener.openAppOnly()
            return .openedAppOnly
        } catch {
            return .failed
        }
    }
}
