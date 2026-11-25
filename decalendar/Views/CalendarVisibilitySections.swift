import SwiftUI

/// 設定画面の「表示するカレンダー」(F2)。アカウントごとのセクションに、
/// カレンダー 1 つにつき 1 行を並べ、「メイン」「サブ」「メニューバー」の列のチェックボックスで表示・非表示を切り替える。
/// 祝日カレンダーは、そのアカウントのセクションの最後に「祝日」の印を付けて並べる(F6)。
/// grouped スタイルの Form の中に置く。
struct CalendarVisibilitySections: View {
    let calendars: [CalendarInfo]
    let holidayCalendars: [CalendarInfo]
    let settings: AppSettings

    /// 一覧の下に置く説明。
    static let footer = """
        メイン:月表示・週表示
        サブ:今後の予定一覧とミニカレンダー
        メニューバー:次の予定の表示
        祝日は予定としては表示せず、日付の色と祝日名の表示だけを切り替えます。
        """

    var body: some View {
        ForEach(sections, id: \.source) { group in
            Section {
                ForEach(group.calendars) { calendar in
                    row(calendar)
                }
            } header: {
                HStack(spacing: 0) {
                    Text(group.source)
                    Spacer()
                    ForEach(CalendarTarget.allCases, id: \.self) { target in
                        Text(target.columnTitle)
                            .frame(width: target.columnWidth)
                    }
                }
            }
        }
    }

    private func row(_ calendar: CalendarInfo) -> some View {
        HStack(spacing: 0) {
            Circle()
                .fill(calendar.color)
                .frame(width: 10, height: 10)
                .padding(.trailing, 8)
            Text(calendar.title)
                .lineLimit(1)
            if isHoliday(calendar) {
                Text("祝日")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(.quaternary, in: Capsule())
                    .padding(.leading, 6)
            }
            Spacer(minLength: 8)
            ForEach(CalendarTarget.allCases, id: \.self) { target in
                if target == .menuBar && isHoliday(calendar) {
                    // 祝日はメニューバーの次の予定の対象にしないので、チェックボックスを置かない。
                    Color.clear
                        .frame(width: target.columnWidth, height: 1)
                } else {
                    Toggle(isOn: visibilityBinding(calendar.id, target)) {
                        Text("\(calendar.title)を\(target.columnTitle)に表示")
                    }
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .frame(width: target.columnWidth)
                }
            }
        }
    }

    /// アカウントごとのセクション。各アカウントの中は通常のカレンダー、祝日カレンダーの順に並べる。
    private var sections: [(source: String, calendars: [CalendarInfo])] {
        let normal = Dictionary(grouping: calendars, by: \.sourceTitle)
        let holiday = Dictionary(grouping: holidayCalendars, by: \.sourceTitle)
        let sources = Set(normal.keys).union(holiday.keys).sorted()
        return sources.map { ($0, (normal[$0] ?? []) + (holiday[$0] ?? [])) }
    }

    private func isHoliday(_ calendar: CalendarInfo) -> Bool {
        holidayCalendars.contains { $0.id == calendar.id }
    }

    private func visibilityBinding(_ id: String, _ target: CalendarTarget) -> Binding<Bool> {
        Binding(
            get: { settings.isCalendarVisible(id, in: target) },
            set: { settings.setCalendar(id, visible: $0, in: target) }
        )
    }
}

extension CalendarTarget {
    /// 設定画面の列の見出し。
    var columnTitle: String {
        switch self {
        case .main: "メイン"
        case .sub: "サブ"
        case .menuBar: "メニューバー"
        }
    }

    /// チェックボックスの列の幅。見出しと揃える。
    var columnWidth: CGFloat {
        switch self {
        case .main, .sub: 52
        case .menuBar: 88
        }
    }
}
