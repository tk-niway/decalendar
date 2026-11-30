import Foundation

/// 新規作成で選べるカレンダーの候補と、初期選択。
enum EventCalendarChoice {
    /// 書き込めて、メインカレンダーで表示しているカレンダー。渡された順を保つ。
    static func candidates(from calendars: [CalendarInfo], hiddenInMain: Set<String>) -> [CalendarInfo] {
        calendars.filter { $0.isWritable && !hiddenInMain.contains($0.id) }
    }

    /// 前回の作成で使ったカレンダー → macOS の既定のカレンダー → 候補の先頭 → nil の順に選ぶ。
    static func initialCalendarID(candidates: [CalendarInfo], lastUsedID: String?, systemDefaultID: String?) -> String? {
        let ids = candidates.map(\.id)
        if let lastUsedID, ids.contains(lastUsedID) { return lastUsedID }
        if let systemDefaultID, ids.contains(systemDefaultID) { return systemDefaultID }
        return ids.first
    }

    /// 選んでいるカレンダーが候補にあればそのまま、なければ初期選択にする。
    static func reconcile(
        selectedID: String?,
        candidates: [CalendarInfo],
        lastUsedID: String?,
        systemDefaultID: String?
    ) -> String? {
        if let selectedID, candidates.contains(where: { $0.id == selectedID }) { return selectedID }
        return initialCalendarID(candidates: candidates, lastUsedID: lastUsedID, systemDefaultID: systemDefaultID)
    }
}
