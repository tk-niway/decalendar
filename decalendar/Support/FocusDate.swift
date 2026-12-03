import Foundation

/// メインカレンダーの基準の日の決め方。画面を使わない純粋な関数で、日付だけを渡して確かめられる。
enum FocusDate {
    /// 月送り・週送りの結果の基準の日。
    /// 月表示: 移った月の 1 日。ただし、その月に今日があれば今日。週表示: 7 日ずつ。
    static func moved(from focus: Date, mode: DisplayMode, step: Int, today: Date) -> Date {
        switch mode {
        case .month:
            let first = DateUtil.addMonths(DateUtil.startOfMonth(focus), step)
            return DateUtil.isSameMonth(first, today) ? DateUtil.startOfDay(today) : first
        case .week:
            return DateUtil.addDays(focus, 7 * step)
        }
    }

    /// 基準の日で表示する月・週に、今日が含まれるか。
    static func isShowingToday(focus: Date, mode: DisplayMode, today: Date) -> Bool {
        switch mode {
        case .month:
            DateUtil.isSameMonth(focus, today)
        case .week:
            DateUtil.weekDays(containing: focus).contains { DateUtil.isSameDay($0, today) }
        }
    }

    /// 表示する月・週の先頭の日(月表示: 月の 1 日。週表示: その週の日曜)。
    static func firstDay(of focus: Date, mode: DisplayMode) -> Date {
        switch mode {
        case .month:
            DateUtil.startOfMonth(focus)
        case .week:
            DateUtil.weekDays(containing: focus)[0]
        }
    }
}
