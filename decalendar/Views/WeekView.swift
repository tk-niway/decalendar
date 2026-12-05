import SwiftUI

/// 週表示。日ごとの列に、終日予定を先頭、その後は開始時刻順に並べる。
struct WeekView: View {
    let model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            ForEach(DateUtil.weekDays(containing: model.focusDate), id: \.self) { day in
                WeekDayColumn(model: model, date: day)
            }
        }
    }
}

private struct WeekDayColumn: View {
    let model: AppModel
    let date: Date

    @Environment(\.fontScale) private var scale

    private static let padding: CGFloat = 8
    // 以下は倍率を掛ける前の値。
    private static let headerHeight: CGFloat = 52
    private static let allDayHeight: CGFloat = 24
    private static let timedHeight: CGFloat = 42
    private static let moreHeight: CGFloat = 20

    var body: some View {
        let holiday = model.holidayName(on: date, for: .main)
        let isToday = DateUtil.isSameDay(date, model.today)
        let headerHeight = Self.headerHeight * scale
        let allDayHeight = Self.allDayHeight * scale
        let timedHeight = Self.timedHeight * scale
        let moreHeight = Self.moreHeight * scale

        GeometryReader { geometry in
            let available = geometry.size.height - Self.padding * 2 - headerHeight
            let fitted = EventFitting.fit(
                model.events(on: date, for: .main),
                availableHeight: max(available, 0),
                moreLineHeight: moreHeight,
                height: { $0.isAllDay ? allDayHeight : timedHeight }
            )

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        DayNumber(date: date, isToday: isToday, isHoliday: holiday != nil, style: .title3, size: 30)
                        Text(verbatim: DateUtil.weekColumnWeekday(date))
                            .appFont(.callout)
                            .lineLimit(1)
                            .foregroundStyle(DayStyle.color(for: date, isHoliday: holiday != nil))
                    }
                    Text(holiday ?? " ")
                        .appFont(.caption)
                        .foregroundStyle(.red)
                        .lineLimit(1)
                }
                .frame(height: headerHeight, alignment: .topLeading)

                ForEach(fitted.shown) { event in
                    let anchor = PopoverAnchor.mainEvent(id: event.id, day: date)
                    Group {
                        if event.isAllDay {
                            EventLabel(event: event, style: .callout)
                                .frame(height: allDayHeight)
                        } else {
                            TimedEventRow(event: event)
                                .frame(height: timedHeight, alignment: .top)
                        }
                    }
                    .peekTapGesture(isEnabled: model.isPeeking) {
                        model.showEventDetail(event, anchor: anchor)
                    }
                    .peekLinkPointer(isEnabled: model.isPeeking)
                    .popoverAnchor(anchor)
                }
                if fitted.hiddenCount > 0 {
                    MoreLabel(count: fitted.hiddenCount, style: .callout)
                        .frame(height: moreHeight)
                        .peekTapGesture(isEnabled: model.isPeeking) {
                            model.showDayList(date, anchor: .more(date))
                        }
                        .peekLinkPointer(isEnabled: model.isPeeking)
                        .popoverAnchor(.more(date))
                }
            }
            .padding(Self.padding)
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
        }
        .background(isToday ? Color.accentColor.opacity(0.08) : .clear)
        .overlay {
            Rectangle().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
        }
        .clipped()
        // 予定と「他 N 件」以外の所のダブルクリックで、その日の新規作成(子のクリックが優先される)。
        .peekTapGesture(count: 2, isEnabled: model.isPeeking) {
            model.openNewEvent(on: date, anchor: .weekColumn(date))
        }
        .popoverAnchor(.weekColumn(date))
    }
}

/// 週表示の時刻付き予定。1 行目に時刻、2 行目にタイトルを表示する。
private struct TimedEventRow: View {
    let event: CalendarEvent

    private var appearance: AttendanceAppearance {
        AttendanceAppearance.make(myResponse: event.attendance.myResponse)
    }

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            // 未回答は、縦の帯を破線にする。
            if appearance == .needsReply {
                DashedBar(color: event.color)
            } else {
                RoundedRectangle(cornerRadius: 2)
                    .fill(event.color)
                    .frame(width: 3)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: DateUtil.timeRange(event.startDate, event.endDate))
                    .appFont(.caption)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .strikethrough(appearance == .declined)
                Text(event.title)
                    .appFont(.callout)
                    .strikethrough(appearance == .declined)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 3)
        .frame(maxWidth: .infinity, alignment: .leading)
        // 不参加は、行の中身を薄くして取り消し線を引く(帯は消さない)。
        .opacity(appearance == .declined ? AttendanceAppearance.declinedOpacity : 1)
    }
}
