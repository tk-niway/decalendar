import Foundation

/// メニューバーに表示する予定と、その文字(F9)。
struct MenuBarEvent: Equatable {
    /// メニューバーに出す文字(例: 「定例 5分後」)。
    let text: String
    /// メニューの「会議に参加」の項目名。会議 URL がない予定では nil。
    let joinTitle: String?
    /// 会議 URL。
    let meetingURL: URL?
}

/// メニューバーに表示する予定を選ぶときの条件(設定の値)。
struct MenuBarEventOptions {
    /// メニューバーで非表示にしたカレンダーの識別子。
    var hiddenCalendarIDs: Set<String> = []
    /// 開始の何分前から表示するか。0 は「常に表示」。
    var leadMinutes = 30
    /// 会議 URL がある予定だけ表示するか。
    var meetingOnly = false
    /// 終日の予定を表示するか。
    var showAllDay = false
    /// タイトルを隠し、時間だけを表示するか。
    var hideTitle = false
}

extension MenuBarEvent {
    /// タイトルの長さの上限。全角 1 文字を 2、半角 1 文字を 1 と数える(全角 12 文字相当)。
    static let titleWidthLimit = 24

    /// メニューバーに表示する予定を選ぶ。表示するものがなければ nil(アイコンだけにする)。
    ///
    /// 自分が不参加の予定と、同じ会議のほかのカレンダーの分で不参加にしている予定は対象にしない。
    ///
    /// 次の順に当てはめ、最初に当てはまったものを表示する。
    /// 1. 今日これから始まる予定のうち、開始までの時間が「表示を始める時間」以内のもの
    /// 2. 進行中の予定(時刻付き)
    /// 3. 終日予定(設定がオンのとき)
    static func pick(
        from events: [CalendarEvent],
        now: Date,
        options: MenuBarEventOptions,
        calendar: Calendar = DateUtil.calendar
    ) -> MenuBarEvent? {
        // 不参加の会議(どのカレンダーの分でも)。非表示のカレンダーの分も使う。
        let declinedMeetings = Set(events.filter(\.isDeclined).compactMap(\.meetingKey))
        let candidates = events
            .filter { event in
                !options.hiddenCalendarIDs.contains(event.calendarID)
                    && !event.isDeclined
                    && !(event.meetingKey.map(declinedMeetings.contains) ?? false)
                    && (!options.meetingOnly || event.meetingURL != nil)
            }
            .sorted { lhs, rhs in
                if lhs.startDate != rhs.startDate { return lhs.startDate < rhs.startDate }
                if lhs.endDate != rhs.endDate { return lhs.endDate < rhs.endDate }
                return lhs.title < rhs.title
            }
        let timed = candidates.filter { !$0.isAllDay }
        let startOfToday = calendar.startOfDay(for: now)
        let endOfToday = calendar.date(byAdding: .day, value: 1, to: startOfToday) ?? now

        let upcoming = timed.first { event in
            guard event.startDate > now, event.startDate < endOfToday else { return false }
            return options.leadMinutes == 0
                || event.startDate.timeIntervalSince(now) <= Double(options.leadMinutes) * 60
        }
        if let upcoming {
            let minutes = minutesCeil(upcoming.startDate.timeIntervalSince(now))
            let time = minutes < 60 ? "\(minutes)分後" : DateUtil.time(upcoming.startDate)
            return make(upcoming, time: time, options: options)
        }

        if let ongoing = timed.first(where: { $0.startDate <= now && $0.endDate > now }) {
            let minutes = minutesCeil(ongoing.endDate.timeIntervalSince(now))
            return make(ongoing, time: "あと\(duration(minutes))", options: options)
        }

        // 終日予定はタイトルしか出すものがないので、タイトルを隠すときは表示しない。
        if options.showAllDay, !options.hideTitle,
           let allDay = candidates.first(where: { $0.isAllDay && $0.startDate <= now && $0.endDate > now }) {
            return make(allDay, time: nil, options: options)
        }
        return nil
    }

    private static func make(_ event: CalendarEvent, time: String?, options: MenuBarEventOptions) -> MenuBarEvent {
        let title = options.hideTitle ? nil : truncated(event.title)
        let joinTitle: String? = event.meetingURL.map { _ in
            title.map { "会議に参加(\($0))" } ?? "会議に参加"
        }
        return MenuBarEvent(
            text: [title, time].compactMap(\.self).joined(separator: " "),
            joinTitle: joinTitle,
            meetingURL: event.meetingURL
        )
    }

    /// 秒を分に直す。端数は切り上げる(30 秒なら 1 分)。
    private static func minutesCeil(_ seconds: TimeInterval) -> Int {
        max(1, Int((seconds / 60).rounded(.up)))
    }

    /// 例: 25分、1時間、1時間20分
    private static func duration(_ minutes: Int) -> String {
        guard minutes >= 60 else { return "\(minutes)分" }
        let rest = minutes % 60
        return rest == 0 ? "\(minutes / 60)時間" : "\(minutes / 60)時間\(rest)分"
    }

    /// タイトルを全角 12 文字相当で切り詰め、切った場合は末尾に「…」を付ける。
    static func truncated(_ title: String) -> String {
        var width = 0
        var result = ""
        for character in title {
            width += character.isASCII ? 1 : 2
            if width > titleWidthLimit { return result + "…" }
            result.append(character)
        }
        return result
    }
}
