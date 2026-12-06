import Foundation

/// 予定を読み込む期間(F1, F4, F5)。メインのマス目、ミニカレンダーのマス目、今後の予定の期間を別々に持ち、
/// 重なる・接する期間はまとめる。今日から遠い月へ送っても、読み込む期間は広がらない。
enum EventLoadRanges {
    /// 3 つの期間を、開始の早い順に、互いに重ならない形で返す。
    /// - メイン: `focusDate` の月のマス目の先頭の日 〜 末尾の日の翌日
    /// - ミニ: `miniMonthDate` の月のマス目の先頭の日 〜 末尾の日の翌日
    /// - 今後の予定: `today` 〜 `today` + `upcomingDays` + 1 日
    static func make(
        focusDate: Date,
        miniMonthDate: Date,
        today: Date,
        upcomingDays: Int = AppSettings.upcomingDaysRange.upperBound
    ) -> [DateInterval] {
        var ranges: [DateInterval] = []
        for date in [focusDate, miniMonthDate] {
            // マス目は常に 28〜42 日。空なら、その期間を飛ばす。
            let grid = DateUtil.monthGrid(containing: date)
            guard let first = grid.first, let last = grid.last else { continue }
            ranges.append(DateInterval(start: first, end: max(DateUtil.addDays(last, 1), first)))
        }
        ranges.append(DateInterval(start: today, end: DateUtil.addDays(today, upcomingDays + 1)))
        return merged(ranges)
    }

    /// 開始で並べ、重なる・接する(`next.start <= current.end`)期間をまとめる。長さ 0 の期間も残す。
    static func merged(_ intervals: [DateInterval]) -> [DateInterval] {
        var result: [DateInterval] = []
        for interval in intervals.sorted(by: { $0.start < $1.start }) {
            if let last = result.last, interval.start <= last.end {
                if interval.end > last.end {
                    result[result.count - 1] = DateInterval(start: last.start, end: interval.end)
                }
            } else {
                result.append(interval)
            }
        }
        return result
    }
}

/// 期間ごとに取った予定を 1 つにする。
enum EventFetchMerge {
    /// `batches` を前から順につなぐ。前の期間ですでに出たキーの予定は飛ばす。
    /// 同じ期間の中の重複は、今の 1 回の取得と同じく、そのまま残す(EventKit の結果を変えない)。
    static func merge<T, Key: Hashable>(_ batches: [[T]], key: (T) -> Key) -> [T] {
        guard batches.count > 1 else { return batches.first ?? [] }
        var result: [T] = []
        var seen = Set<Key>()
        for batch in batches {
            var keysInBatch = Set<Key>()
            for item in batch {
                let itemKey = key(item)
                if seen.contains(itemKey) { continue }
                result.append(item)
                keysInBatch.insert(itemKey)
            }
            seen.formUnion(keysInBatch)
        }
        return result
    }
}
