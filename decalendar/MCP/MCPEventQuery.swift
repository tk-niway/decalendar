import Foundation

/// `list_events` の期間の検査、絞り込み、並べ替え、ページ分け(F12)。
enum MCPEventQuery {
    /// 期間の上限(日数)。
    static let maxDays = 366
    /// 1 回に返す予定の数。
    static let pageSize = MCPToolCatalog.eventPageSize

    // MARK: - 期間

    /// 期間を決める。`start` が日付ならその日の 0:00。`end` が日付ならその日を含み(翌日の 0:00)、日時ならその時刻を含まない。
    static func period(start: String, end: String, calendar: Calendar = DateUtil.calendar) throws -> DateInterval {
        let parsedStart = try MCPDateFormat.parse(start, field: "start", timeZone: calendar.timeZone)
        let parsedEnd = try MCPDateFormat.parse(end, field: "end", timeZone: calendar.timeZone)
        let startDate = parsedStart.date
        var endDate = parsedEnd.date
        if parsedEnd.isDay {
            endDate = calendar.date(byAdding: .day, value: 1, to: endDate) ?? endDate.addingTimeInterval(86_400)
        }
        guard endDate > startDate else { throw MCPFailure(MCPMessages.periodInverted) }
        let limit = calendar.date(byAdding: .day, value: maxDays, to: startDate) ?? startDate.addingTimeInterval(Double(maxDays) * 86_400)
        guard endDate <= limit else { throw MCPFailure(MCPMessages.periodTooLong) }
        return DateInterval(start: startDate, end: endDate)
    }

    // MARK: - キーワード

    /// タイトル、場所、メモのどれかに含まれる予定だけを残す。`keyword` が空(空白だけ)なら、すべて。
    /// 大文字小文字と全角半角は区別しない。濁点・半濁点は区別する。
    static func filter<Item: MCPQueryable>(_ events: [Item], keyword: String?) -> [Item] {
        guard let keyword = normalizedKeyword(keyword) else { return events }
        return events.filter { matches($0, keyword: keyword) }
    }

    static func normalizedKeyword(_ keyword: String?) -> String? {
        guard let trimmed = keyword?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    /// 調べる順はタイトル → 場所 → メモ。前で合ったら、後は調べない(HTML のメモの変換は重い)。
    static func matches(_ event: some MCPQueryable, keyword: String) -> Bool {
        let options: String.CompareOptions = [.caseInsensitive, .widthInsensitive]
        if event.editableTitle.range(of: keyword, options: options) != nil { return true }
        if let location = event.location, location.range(of: keyword, options: options) != nil { return true }
        if let notes = event.notes {
            let text = NoteText.isHTML(notes) ? NoteText.plain(notes) : notes
            if text.range(of: keyword, options: options) != nil { return true }
        }
        return false
    }

    // MARK: - 並び順

    /// 並び順の位置。開始の早い順 → 同じ開始なら終日を先 → 終了の早い順 → タイトル(日本語の辞書順)→ ID。
    struct SortKey: Equatable {
        let start: Date
        let isAllDay: Bool
        let end: Date
        let title: String
        let id: String

        init(_ event: CalendarEvent) {
            start = event.startDate
            isAllDay = event.isAllDay
            end = event.endDate
            title = event.editableTitle
            id = MCPEventID.string(for: event)
        }

        init(start: Date, isAllDay: Bool, end: Date, title: String, id: String) {
            self.start = start
            self.isAllDay = isAllDay
            self.end = end
            self.title = title
            self.id = id
        }

        static func < (lhs: SortKey, rhs: SortKey) -> Bool {
            if lhs.start != rhs.start { return lhs.start < rhs.start }
            if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
            if lhs.end != rhs.end { return lhs.end < rhs.end }
            if lhs.title != rhs.title {
                let order = lhs.title.compare(rhs.title, options: [], range: nil, locale: Locale(identifier: "ja_JP"))
                if order != .orderedSame { return order == .orderedAscending }
            }
            return lhs.id < rhs.id
        }
    }

    static func sorted<Item: MCPQueryable>(_ events: [Item]) -> [Item] {
        events.map { ($0.sortKey, $0) }
            .sorted { $0.0 < $1.0 }
            .map(\.1)
    }

    // MARK: - ページ分け

    struct Page<Item> {
        let events: [Item]
        /// 条件に合う予定の合計(続きを含む)。
        let totalCount: Int
        /// 続きがあるときの、続きを取るための印。
        let nextCursor: String?
    }

    /// 並べ済みの予定から、`cursor` の続きの `pageSize` 件を取る。
    /// - Parameter fingerprint: 条件(期間、カレンダー、キーワード)を表す文字。`cursor` を作ったときと違えば断る。
    static func page<Item: MCPQueryable>(
        of sortedEvents: [Item],
        cursor: String?,
        fingerprint: String,
        limit: Int = pageSize
    ) throws -> Page<Item> {
        var remaining = sortedEvents[...]
        if let cursor {
            let key = try Cursor.decode(cursor, fingerprint: fingerprint)
            remaining = remaining.drop { !(key < $0.sortKey) }
        }
        let items = Array(remaining.prefix(limit))
        var next: String?
        if remaining.count > limit, let last = items.last {
            next = Cursor.encode(last.sortKey, fingerprint: fingerprint)
        }
        return Page(events: items, totalCount: sortedEvents.count, nextCursor: next)
    }

    /// 条件を表す文字。同じ条件なら同じ文字になる。
    static func fingerprint(period: DateInterval, calendarIDs: [String]?, keyword: String?) -> String {
        let ids = calendarIDs.map { Array(Set($0)).sorted().joined(separator: ",") } ?? "*"
        let text = "\(period.start.timeIntervalSince1970)|\(period.end.timeIntervalSince1970)|\(ids)|\(normalizedKeyword(keyword) ?? "")"
        // FNV-1a(64 ビット)。
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x100000001b3
        }
        return String(hash, radix: 16)
    }

    /// 続きの位置を表す、不透明な文字。
    private struct Cursor: Codable {
        let f: String
        let s: Double
        let a: Bool
        let e: Double
        let t: String
        let i: String

        static func encode(_ key: SortKey, fingerprint: String) -> String {
            let cursor = Cursor(
                f: fingerprint,
                s: key.start.timeIntervalSinceReferenceDate,
                a: key.isAllDay,
                e: key.end.timeIntervalSinceReferenceDate,
                t: key.title,
                i: key.id
            )
            let data = (try? JSONEncoder().encode(cursor)) ?? Data()
            return data.base64EncodedString()
                .replacingOccurrences(of: "+", with: "-")
                .replacingOccurrences(of: "/", with: "_")
                .replacingOccurrences(of: "=", with: "")
        }

        static func decode(_ text: String, fingerprint: String) throws -> SortKey {
            let invalid = MCPFailure(MCPMessages.invalidCursor)
            var base64 = text.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
            while base64.count % 4 != 0 { base64 += "=" }
            guard let data = Data(base64Encoded: base64),
                  let cursor = try? JSONDecoder().decode(Cursor.self, from: data),
                  cursor.f == fingerprint
            else { throw invalid }
            return SortKey(
                start: Date(timeIntervalSinceReferenceDate: cursor.s),
                isAllDay: cursor.a,
                end: Date(timeIntervalSinceReferenceDate: cursor.e),
                title: cursor.t,
                id: cursor.i
            )
        }
    }
}

/// 絞り込みと並べ替えに使う項目。
protocol MCPQueryable {
    var editableTitle: String { get }
    var location: String? { get }
    var notes: String? { get }
    var sortKey: MCPEventQuery.SortKey { get }
}

extension CalendarEvent: MCPQueryable {
    var sortKey: MCPEventQuery.SortKey { .init(self) }
}

extension MCPEventCandidate: MCPQueryable {}
