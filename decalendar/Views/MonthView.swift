import SwiftUI

/// 月表示。1 マスに表示する予定の件数は、マスの高さに合わせて自動で決める。
struct MonthView: View {
    let model: AppModel

    var body: some View {
        let days = DateUtil.monthGrid(containing: model.focusDate)
        let weekCount = days.count / 7

        VStack(spacing: 6) {
            WeekdayHeader()

            GeometryReader { geometry in
                let cellHeight = geometry.size.height / CGFloat(weekCount)
                VStack(spacing: 0) {
                    ForEach(0..<weekCount, id: \.self) { week in
                        HStack(spacing: 0) {
                            ForEach(0..<7, id: \.self) { weekday in
                                MonthDayCell(
                                    model: model,
                                    date: days[week * 7 + weekday],
                                    height: cellHeight
                                )
                            }
                        }
                        .frame(height: cellHeight)
                    }
                }
            }
        }
    }
}

private struct MonthDayCell: View {
    let model: AppModel
    let date: Date
    let height: CGFloat

    @Environment(\.fontScale) private var scale

    private static let padding: CGFloat = 4
    // 以下は倍率を掛ける前の値。
    private static let headerHeight: CGFloat = 24
    private static let lineHeight: CGFloat = 18

    var body: some View {
        let headerHeight = Self.headerHeight * scale
        let lineHeight = Self.lineHeight * scale
        let holiday = model.holidayName(on: date, for: .main)
        let isToday = DateUtil.isSameDay(date, model.today)
        let isOtherMonth = !DateUtil.isSameMonth(date, model.focusDate)
        let available = height - Self.padding * 2 - headerHeight
        let fitted = EventFitting.fit(
            model.events(on: date, for: .main),
            availableHeight: max(available, 0),
            moreLineHeight: lineHeight,
            height: { _ in lineHeight }
        )

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                DayNumber(date: date, isToday: isToday, isHoliday: holiday != nil, dimmed: isOtherMonth)
                if let holiday {
                    Text(holiday)
                        .appFont(.caption2)
                        .foregroundStyle(.red)
                        .lineLimit(1)
                }
            }
            .frame(height: headerHeight)

            ForEach(fitted.shown) { event in
                let anchor = PopoverAnchor.mainEvent(id: event.id, day: date)
                EventLabel(event: event)
                    .padding(.vertical, 1)
                    .frame(height: lineHeight)
                    .peekTapGesture(isEnabled: model.isPeeking) {
                        model.showEventDetail(event, anchor: anchor)
                    }
                    .peekLinkPointer(isEnabled: model.isPeeking)
                    .popoverAnchor(anchor)
            }
            if fitted.hiddenCount > 0 {
                MoreLabel(count: fitted.hiddenCount)
                    .frame(height: lineHeight)
                    .peekTapGesture(isEnabled: model.isPeeking) {
                        model.showDayList(date, anchor: .more(date))
                    }
                    .peekLinkPointer(isEnabled: model.isPeeking)
                    .popoverAnchor(.more(date))
            }
        }
        .padding(Self.padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .opacity(isOtherMonth ? 0.6 : 1)
        .background(isToday ? Color.accentColor.opacity(0.08) : .clear)
        .overlay {
            Rectangle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        }
        .clipped()
        // 予定と「他 N 件」以外の所のダブルクリックで、その日の新規作成(子のクリックが優先される)。
        .peekTapGesture(count: 2, isEnabled: model.isPeeking) {
            model.openNewEvent(on: date, anchor: .monthCell(date))
        }
        .popoverAnchor(.monthCell(date))
    }
}
