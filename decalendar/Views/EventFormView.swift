import AppKit
import SwiftUI

/// 予定の入力フォーム(新規と編集)。入力値は `EventEditor` が持ち、各欄はその `set...` を呼ぶ。
struct EventFormView: View {
    let model: AppModel
    let form: EventForm

    /// 表示時にタイトルの欄にフォーカスを置くためだけに使う(Return の判定には使わない)。
    @FocusState private var focusedField: EventFormField?

    var body: some View {
        let editor = model.editor
        let draft = form.draft
        let validation = model.currentValidation

        VStack(alignment: .leading, spacing: 10) {
            // 確認の帯を出している間は、入力欄を無効にする(確認の後に入力が変わらないように)。
            Group {
            TextField("タイトル", text: Binding(get: { draft.title }, set: { editor.setTitle($0) }))
                .textFieldStyle(.roundedBorder)
                .focused($focusedField, equals: .title)

            Toggle("終日", isOn: Binding(get: { draft.isAllDay }, set: { editor.setAllDay($0) }))
                .toggleStyle(.checkbox)

            dateRow(
                String(localized: "開始"),
                value: draft.start,
                isAllDay: draft.isAllDay,
                setDay: { editor.setStart(EventFormLogic.combine(day: $0, time: draft.start)) },
                setTime: { editor.setStart(EventFormLogic.combine(day: draft.start, time: $0)) }
            )
            dateRow(
                String(localized: "終了"),
                value: draft.end,
                isAllDay: draft.isAllDay,
                setDay: { editor.setEnd(EventFormLogic.combine(day: $0, time: draft.end)) },
                setTime: { editor.setEnd(EventFormLogic.combine(day: draft.end, time: $0)) }
            )

            calendarRow(draft: draft)

            TextField("場所", text: Binding(get: { draft.location }, set: { editor.setLocation($0) }))
                .textFieldStyle(.roundedBorder)

            notesEditor(draft: draft)
            }
            .disabled(editor.confirmation != nil)

            if let message = editor.errorMessage ?? validation?.message {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let confirmation = editor.confirmation {
                ConfirmationBar(model: model, confirmation: confirmation)
            } else {
                HStack {
                    Spacer()
                    Button("キャンセル") { editor.requestCancel() }
                    Button("保存") { model.saveEventForm() }
                        .buttonStyle(.borderedProminent)
                        .disabled(validation?.canSave != true)
                }
            }
        }
        // 日付と時刻の欄は、表示の言語・24 時間表記で出す。
        .environment(\.locale, AppLanguage.current.screenLocale)
        .environment(\.calendar, DateUtil.calendar)
        .onChange(of: model.newEventCalendarCandidates.map(\.id), initial: true) {
            model.reconcileNewEventCalendar()
        }
        .onAppear {
            focusedField = .title
            // ポップオーバーのウインドウがキーになった後で、もう一度置く。
            DispatchQueue.main.async { focusedField = .title }
        }
    }

    /// 左の見出し(開始、終了、カレンダー)の幅。英語は語が長いので広げる。
    private static var labelWidth: CGFloat {
        switch AppLanguage.current {
        case .en: 72
        default: 56
        }
    }

    // MARK: - 開始・終了

    private func dateRow(
        _ label: String,
        value: Date,
        isAllDay: Bool,
        setDay: @escaping (Date) -> Void,
        setTime: @escaping (Date) -> Void
    ) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .frame(width: Self.labelWidth, alignment: .leading)
            DatePicker(selection: Binding(get: { value }, set: setDay), displayedComponents: .date) { EmptyView() }
                .labelsHidden()
                .datePickerStyle(.field)
            if !isAllDay {
                DatePicker(selection: Binding(get: { value }, set: setTime), displayedComponents: .hourAndMinute) { EmptyView() }
                    .labelsHidden()
                    .datePickerStyle(.field)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: - カレンダー

    @ViewBuilder
    private func calendarRow(draft: EventDraft) -> some View {
        HStack(spacing: 8) {
            Text("カレンダー")
                .frame(width: Self.labelWidth, alignment: .leading)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            switch form.mode {
            case .new:
                newCalendarPicker(draft: draft)
            case .edit(let event):
                HStack(spacing: 6) {
                    Circle().fill(event.color).frame(width: 10, height: 10)
                    Text(event.sourceTitle.isEmpty ? event.calendarTitle : String(localized: "\(event.calendarTitle)(\(event.sourceTitle))"))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func newCalendarPicker(draft: EventDraft) -> some View {
        let candidates = model.newEventCalendarCandidates
        if candidates.isEmpty {
            Text("なし")
                .foregroundStyle(.secondary)
        } else {
            let sources = Array(Set(candidates.map(\.sourceTitle))).sorted { AppLanguage.listPrecedes($0, $1) }
            Picker(selection: Binding(get: { draft.calendarID }, set: { model.editor.setCalendarID($0) })) {
                ForEach(sources, id: \.self) { source in
                    Section(source) {
                        ForEach(candidates.filter { $0.sourceTitle == source }) { calendar in
                            Label {
                                Text(calendar.title)
                            } icon: {
                                Image(nsImage: Self.dot(calendar.color))
                            }
                            .tag(Optional(calendar.id))
                        }
                    }
                }
            } label: {
                EmptyView()
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    /// メニューには SwiftUI の図形が出ないので、色の丸を描いた画像にする。
    private static func dot(_ color: Color) -> NSImage {
        let size = NSSize(width: 10, height: 10)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor(color).setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    // MARK: - メモ

    private func notesEditor(draft: EventDraft) -> some View {
        TextEditor(text: Binding(get: { draft.notes }, set: { model.editor.setNotes($0) }))
            .font(.body)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 3)
            .padding(.vertical, 4)
            .frame(minHeight: 60, maxHeight: 120)
            .background(Color(nsColor: .textBackgroundColor), in: .rect(cornerRadius: 5))
            .overlay {
                RoundedRectangle(cornerRadius: 5)
                    .strokeBorder(Color.primary.opacity(0.2), lineWidth: 0.5)
            }
            .overlay(alignment: .topLeading) {
                if draft.notes.isEmpty {
                    Text("メモ")
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .allowsHitTesting(false)
                }
            }
    }
}
