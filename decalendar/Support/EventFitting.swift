import CoreGraphics

/// 限られた高さに収まる予定を選ぶ。収まらない予定がある場合は「他 N 件」の行の分を空けておく。
enum EventFitting {
    struct Result {
        let shown: [CalendarEvent]
        let hiddenCount: Int
    }

    static func fit(
        _ events: [CalendarEvent],
        availableHeight: CGFloat,
        moreLineHeight: CGFloat,
        height: (CalendarEvent) -> CGFloat
    ) -> Result {
        var used: CGFloat = 0
        var shown: [CalendarEvent] = []
        for (index, event) in events.enumerated() {
            let rowHeight = height(event)
            let hasMoreAfter = index < events.count - 1
            let reserve = hasMoreAfter ? moreLineHeight : 0
            guard used + rowHeight + reserve <= availableHeight else { break }
            shown.append(event)
            used += rowHeight
        }
        return Result(shown: shown, hiddenCount: events.count - shown.count)
    }
}
