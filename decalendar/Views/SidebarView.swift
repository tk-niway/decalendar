import SwiftUI

/// サブカレンダー(F5)。ミニカレンダーと今後の予定一覧。
struct SidebarView: View {
    let model: AppModel

    @State private var upcomingScrollPosition = ScrollPosition(edge: .top)
    @State private var upcomingScrollGeometry: ScrollGeometry?
    /// 今後の予定の一覧の、見えている範囲(ウインドウ座標)。ポップオーバーの位置の基準を、見えている範囲に収めるために使う。
    @State private var upcomingViewport: CGRect = .zero

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            MiniCalendarView(model: model)
            Divider()
            Text("今後の予定")
                .appFont(.headline)
            // 一覧はサイドバーの残りの高さに収め、入りきらない予定は下端でフェードさせる。
            // スクロールできるのは最前面表示中だけ(通常時はクリックもスクロールもデスクトップに届く)。
            // 壁紙レイヤーに戻ったら先頭に戻し、今日の予定が常に見えるようにする。
            ScrollView(.vertical) {
                UpcomingListView(model: model)
                    .padding(.trailing, ThinScrollIndicator.width + 4)
            }
            .scrollPosition($upcomingScrollPosition)
            // 標準のスクロールバーは太さを変えられず、システム設定によっては壁紙表示でも出てしまうため、
            // 常に隠して自前の細いバーを描く。
            .scrollIndicators(.never)
            .onScrollGeometryChange(for: ScrollGeometry.self, of: { $0 }) { _, geometry in
                upcomingScrollGeometry = geometry
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { upcomingViewport = $0 }
            // スクロールで見えなくなった行は、ポップオーバーの位置の基準から外し、一部だけ見えている行は見えている部分に切り詰める。
            .transformPreference(PopoverAnchorFramesKey.self) { [upcomingViewport] frames in
                frames = frames.compactMapValues { frame in
                    let visible = frame.intersection(upcomingViewport)
                    return visible.isNull || visible.isEmpty ? nil : visible
                }
            }
            .onChange(of: model.isPeeking) { _, isPeeking in
                if !isPeeking {
                    upcomingScrollPosition.scrollTo(edge: .top)
                }
            }
            .mask {
                LinearGradient(
                    stops: [.init(color: .black, location: 0.9), .init(color: .clear, location: 1)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .overlay(alignment: .topTrailing) {
                // 細いスクロールバーは、最前面表示中だけ表示する。
                if model.isPeeking, let upcomingScrollGeometry {
                    ThinScrollIndicator(geometry: upcomingScrollGeometry)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.15), value: model.isPeeking)
        }
        .padding(16)
        .frame(maxHeight: .infinity, alignment: .top)
        .panelBackground(opacity: model.settings.backgroundOpacity)
    }
}

/// 細いスクロールバー(表示のみ。ドラッグ操作はしない)。中身が入りきらないときだけ表示する。
private struct ThinScrollIndicator: View {
    static let width: CGFloat = 4

    let geometry: ScrollGeometry

    var body: some View {
        let container = geometry.containerSize.height
        let content = geometry.contentSize.height
        if content > container + 1, container > 0 {
            let thumbHeight = max(container * container / content, 24)
            let maxOffset = content - container
            let progress = min(max(geometry.contentOffset.y / maxOffset, 0), 1)
            Capsule()
                .fill(Color.primary.opacity(0.35))
                .frame(width: Self.width, height: thumbHeight)
                .offset(y: (container - thumbHeight) * progress)
                .allowsHitTesting(false)
        }
    }
}

/// 小さな月表示。見出しの右に月送りのボタンを常に表示する。
/// 日付クリックでメインカレンダーを移動できるのは最前面表示中のみ。
private struct MiniCalendarView: View {
    let model: AppModel

    @Environment(\.fontScale) private var scale

    var body: some View {
        let month = model.miniMonthDate
        let days = DateUtil.monthGrid(containing: month)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(DateUtil.monthTitle(month, compact: true))
                    .appFont(.headline)
                Spacer()
                // 通常時は透明にして場所だけ取り、同じ位置にボタン用の小さなウインドウを重ねる。
                MiniNavigationButtons(model: model)
                    .floatingControlAnchor(.mini, isPeeking: model.isPeeking)
            }
            .frame(minHeight: 24 * scale)

            WeekdayHeader(style: .caption2, symbols: .narrow)

            VStack(spacing: 2) {
                ForEach(0..<(days.count / 7), id: \.self) { week in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { weekday in
                            dayButton(days[week * 7 + weekday])
                        }
                    }
                }
            }
        }
    }

    private func dayButton(_ date: Date) -> some View {
        Button {
            model.focusDate = date
        } label: {
            DayNumber(
                date: date,
                isToday: DateUtil.isSameDay(date, model.today),
                isHoliday: model.holidayName(on: date, for: .sub) != nil,
                dimmed: !DateUtil.isSameMonth(date, model.miniMonthDate),
                style: .caption,
                size: 24
            )
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // キーボードのフォーカス枠(四角い枠)を出さない。
        .focusable(false)
    }
}

/// 今日から設定した日数分の予定。終了した今日の予定は表示しない。
private struct UpcomingListView: View {
    let model: AppModel

    var body: some View {
        let sections = makeSections()

        VStack(alignment: .leading, spacing: 12) {
            if sections.isEmpty {
                Text("予定はありません")
                    .appFont(.callout)
                    .foregroundStyle(.secondary)
            }
            ForEach(sections, id: \.date) { section in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(header(for: section.date))
                            .appFont(.subheadline, weight: .semibold)
                            .foregroundStyle(DayStyle.color(for: section.date, isHoliday: section.holiday != nil))
                            .lineLimit(1)
                            .layoutPriority(1)
                        if let holiday = section.holiday {
                            Text(holiday)
                                .appFont(.caption)
                                .foregroundStyle(.red)
                                .lineLimit(1)
                        }
                    }
                    ForEach(section.events) { event in
                        let anchor = PopoverAnchor.upcomingEvent(id: event.id, day: section.date)
                        EventLabel(event: event, style: .callout, showsEndTime: true)
                            .peekTapGesture(isEnabled: model.isPeeking) {
                                model.showEventDetail(event, anchor: anchor)
                            }
                            .peekLinkPointer(isEnabled: model.isPeeking)
                            .popoverAnchor(anchor)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct DaySection {
        let date: Date
        let holiday: String?
        let events: [CalendarEvent]
    }

    private func makeSections() -> [DaySection] {
        (0..<model.settings.upcomingDays).compactMap { offset in
            let date = DateUtil.addDays(model.today, offset)
            var events = model.events(on: date, for: .sub)
            if offset == 0 {
                events = events.filter { $0.endDate > model.now }
            }
            guard !events.isEmpty else { return nil }
            return DaySection(date: date, holiday: model.holidayName(on: date, for: .sub), events: events)
        }
    }

    private func header(for date: Date) -> String {
        switch DateUtil.calendar.dateComponents([.day], from: model.today, to: date).day {
        case 0: String(localized: "今日 \(DateUtil.dayHeader(date))")
        case 1: String(localized: "明日 \(DateUtil.dayHeader(date))")
        default: DateUtil.dayHeader(date)
        }
    }
}
