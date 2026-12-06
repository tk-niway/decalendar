import os

/// 記録(Console.app で見られる)。予定の中身(タイトル、メモ、参加者)は書かない。
nonisolated enum AppLog {
    static let calendar = Logger(subsystem: "jp.co.woube.decalendar", category: "calendar")
}
