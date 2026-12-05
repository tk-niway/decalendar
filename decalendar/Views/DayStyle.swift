import SwiftUI

/// 曜日と祝日による日付の色。日曜・祝日は赤、土曜は青。
enum DayStyle {
    static func color(for date: Date, isHoliday: Bool) -> Color {
        if isHoliday { return .red }
        switch DateUtil.weekday(date) {
        case 1: return .red
        case 7: return .blue
        default: return .primary
        }
    }

    static func weekdayColor(index: Int) -> Color {
        switch index {
        case 0: .red
        case 6: .blue
        default: .secondary
        }
    }
}

/// 曜日の見出し(日〜土)。
struct WeekdayHeader: View {
    var style: AppFont = .caption
    /// 曜日の記号。ミニカレンダーは `.narrow`(英語だけ 1 文字)。
    var symbols: WeekdayStyle = .short

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(DateUtil.weekdaySymbols(symbols).enumerated()), id: \.offset) { index, symbol in
                Text(symbol)
                    .appFont(style, weight: .semibold)
                    .foregroundStyle(DayStyle.weekdayColor(index: index))
                    .frame(maxWidth: .infinity)
            }
        }
    }
}

/// 日付の数字。今日は丸で囲む。
struct DayNumber: View {
    let date: Date
    let isToday: Bool
    let isHoliday: Bool
    var dimmed = false
    var style: AppFont = .callout
    /// 丸の直径(倍率を掛ける前の値)。
    var size: CGFloat = 24

    @Environment(\.fontScale) private var scale

    var body: some View {
        Text(verbatim: "\(DateUtil.day(date))")
            .appFont(style, weight: isToday ? .bold : .regular)
            .monospacedDigit()
            .foregroundStyle(isToday ? Color.white : DayStyle.color(for: date, isHoliday: isHoliday))
            .opacity(dimmed && !isToday ? 0.4 : 1)
            .frame(width: size * scale, height: size * scale)
            .background {
                if isToday {
                    Circle().fill(Color.accentColor)
                }
            }
    }
}
