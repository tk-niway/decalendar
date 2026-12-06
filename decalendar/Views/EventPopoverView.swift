import AppKit
import SwiftUI

/// ポップオーバーの中身。`editor.presentation` の内容で、一覧・詳細・フォームを切り替える。
/// 幅は 320pt、文字は標準の大きさ(カレンダーの文字の倍率は掛けない)。
struct EventPopoverView: View {
    static let width: CGFloat = 320

    let model: AppModel

    var body: some View {
        Group {
            switch model.editor.presentation?.content {
            case .dayList(let day):
                EventDayListView(model: model, day: day)
            case .detail(let event):
                // 別の予定に切り替わったら、参加者の欄を畳む。
                EventDetailView(model: model, event: event)
                    .id(event.occurrenceKey)
            case .form(let form):
                EventFormView(model: model, form: form)
            case nil:
                Color.clear.frame(height: 1)
            }
        }
        .padding(14)
        .frame(width: Self.width)
        // キーでないポップオーバーでも、詳細のボタンが 1 回のクリックで反応するようにする。
        .allowsWindowActivationEvents(true)
        // カレンダー本体の表示設定の影響を受けないよう、設定の倍率は渡さない。
        .environment(\.locale, AppLanguage.current.screenLocale)
    }
}

// MARK: - 一覧

/// 「他 N 件」を押したときの、その日の予定の一覧。
private struct EventDayListView: View {
    let model: AppModel
    let day: Date

    var body: some View {
        let events = model.events(on: day, for: .main)

        VStack(alignment: .leading, spacing: 8) {
            Text(DateUtil.dayHeader(day))
                .font(.headline)
            if events.isEmpty {
                Text("予定はありません")
                    .foregroundStyle(.secondary)
            } else {
                HeightLimitedScrollView(maxHeight: 320) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(events) { event in
                            Button {
                                model.showEventDetail(event, anchor: .more(day))
                            } label: {
                                EventLabel(event: event, style: .callout, showsEndTime: true)
                                    .padding(.vertical, 2)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .peekLinkPointer(isEnabled: model.isPeeking)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 詳細

private struct EventDetailView: View {
    let model: AppModel
    let event: CalendarEvent

    /// 参加者の欄を開いているか。詳細を出すたびに畳んだ状態から始める(保存しない)。
    @State private var isAttendeesExpanded = false

    var body: some View {
        let editor = model.editor
        let isEditable = event.editRestriction == .none

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                ColorDot(color: event.color)
                Text(event.title)
                    .font(.headline)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.trailing, 32)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // 行を幅いっぱいに広げ、24pt のボタンを、先頭の行の中央に合わせて右端の右上に固定する(タイトルが折り返しても動かない)。
            .overlay(alignment: .topTrailing) {
                OpenInCalendarButton {
                    Task { await model.openInCalendar(event) }
                }
                .offset(y: -4)
            }
            Text(EventDateText.make(start: event.startDate, end: event.endDate, isAllDay: event.isAllDay))
            if event.isRecurring {
                Label("繰り返し", systemImage: "repeat")
                    .foregroundStyle(.secondary)
            }
            HStack(spacing: 8) {
                ColorDot(color: event.color)
                Text(calendarName)
                    .foregroundStyle(.secondary)
            }
            if let response = event.attendance.myResponse {
                OwnAttendanceRow(response: response)
            }
            if let location = event.location, !location.isEmpty {
                Text(location)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if event.attendance.count > 0 {
                AttendeeSectionView(attendance: event.attendance, isExpanded: $isAttendeesExpanded)
            }
            if let notes = event.notes.map({ NoteText.cachedPlain($0) }), !notes.isEmpty {
                HeightLimitedScrollView(maxHeight: 160) {
                    Text(notes)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if let message = event.editRestriction.message {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            if let error = editor.errorMessage {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
            if let confirmation = editor.confirmation {
                ConfirmationBar(model: model, confirmation: confirmation, title: event.title)
            } else {
                HStack {
                    Spacer()
                    Button("削除", role: .destructive) { editor.requestDelete() }
                        .disabled(!isEditable)
                    Button("編集") { editor.beginEdit() }
                        .buttonStyle(.borderedProminent)
                        .disabled(!isEditable)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var calendarName: String {
        event.sourceTitle.isEmpty ? event.calendarTitle : String(localized: "\(event.calendarTitle)(\(event.sourceTitle))")
    }
}

/// カレンダーの色の丸。
private struct ColorDot: View {
    let color: Color

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 10, height: 10)
    }
}

// MARK: - 確認の帯

/// ポップオーバーの下部のボタンの列を置き換える確認。
/// 「変更を破棄しますか?」、繰り返しの予定の選択肢、「<タイトル>を削除しますか?」。
struct ConfirmationBar: View {
    let model: AppModel
    let confirmation: EventEditor.Confirmation
    /// 削除の確認に出す予定のタイトル。
    var title = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(message)
                .fixedSize(horizontal: false, vertical: true)
            // 幅が足りないとき(英語など)は、ボタンを縦に並べる。
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Spacer(minLength: 0)
                    buttons
                }
                VStack(alignment: .trailing, spacing: 6) {
                    buttons
                }
            }
        }
    }

    private var message: String {
        switch confirmation {
        case .discard: String(localized: "変更を破棄しますか?")
        case .saveSpan: String(localized: "繰り返しの予定です。どの予定を変更しますか?")
        case .delete: String(localized: "「\(title)」を削除しますか?")
        }
    }

    @ViewBuilder
    private var buttons: some View {
        switch confirmation {
        case .discard:
            Button("編集を続ける") { model.editor.resolveDiscard(false) }
            Button("破棄", role: .destructive) { model.editor.resolveDiscard(true) }
        case .saveSpan:
            Button("キャンセル") { model.chooseSaveSpan(nil) }
            Button("これ以降すべて") { model.chooseSaveSpan(.futureEvents) }
            Button("この予定のみ") { model.chooseSaveSpan(.thisEvent) }
        case .delete(let isRecurring):
            Button("キャンセル") { model.confirmDeleteEvent(span: nil) }
            if isRecurring {
                Button("これ以降すべて", role: .destructive) { model.confirmDeleteEvent(span: .futureEvents) }
                Button("この予定のみ", role: .destructive) { model.confirmDeleteEvent(span: .thisEvent) }
            } else {
                Button("削除", role: .destructive) { model.confirmDeleteEvent(span: .thisEvent) }
            }
        }
    }
}

// MARK: - 補助

/// 中身の高さに合わせ、`maxHeight` を超えたらスクロールする。
struct HeightLimitedScrollView<Content: View>: View {
    let maxHeight: CGFloat
    @ViewBuilder let content: Content

    @State private var contentHeight: CGFloat = 0

    var body: some View {
        ScrollView {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .frame(height: min(max(contentHeight, 1), maxHeight))
    }
}
