import Testing
@testable import decalendar

typealias Rules = EventInteractionRules

private func state(
    mode: InteractionMode = .peek,
    access: Bool = true,
    content: Rules.ContentKind? = nil,
    confirmation: Bool = false,
    canSave: Bool = true
) -> Rules.State {
    Rules.State(mode: mode, isAccessGranted: access, content: content, hasConfirmation: confirmation, canSave: canSave)
}

private func context(popover: Bool = true, multiline: Bool = false) -> Rules.KeyContext {
    Rules.KeyContext(isPopoverWindow: popover, isMultilineTextFocused: multiline)
}

struct EventInteractionRulesTests {
    // MARK: - canOpen

    @Test("最前面表示で許可があり、フォームを出していなければ開ける", arguments: [
        nil, Rules.ContentKind.detail, .dayList,
    ])
    func canOpen(content: Rules.ContentKind?) {
        #expect(Rules.canOpen(state(content: content)))
    }

    @Test("フォームを出している間は開けない")
    func cannotOpenWhileForm() {
        #expect(Rules.canOpen(state(content: .form)) == false)
    }

    @Test("壁紙表示、配置調整モード、未許可では開けない")
    func cannotOpen() {
        #expect(Rules.canOpen(state(mode: .desktop)) == false)
        #expect(Rules.canOpen(state(mode: .adjusting)) == false)
        #expect(Rules.canOpen(state(access: false)) == false)
    }

    // MARK: - Esc

    @Test("何か出していれば Esc は editorEscape", arguments: [
        Rules.ContentKind.detail, .dayList, .form,
    ])
    func escapeWithContent(content: Rules.ContentKind) {
        #expect(Rules.keyAction(for: .escape, state: state(content: content), context: context()) == .editorEscape)
    }

    @Test("確認の帯を出していれば Esc は editorEscape")
    func escapeWithConfirmation() {
        #expect(Rules.keyAction(for: .escape, state: state(content: .form, confirmation: true), context: context()) == .editorEscape)
    }

    @Test("何も出していなければ Esc で壁紙に戻る")
    func escapeWithoutContent() {
        #expect(Rules.keyAction(for: .escape, state: state(), context: context()) == .finishInteraction)
        #expect(Rules.keyAction(for: .escape, state: state(mode: .adjusting), context: context()) == .finishInteraction)
    }

    @Test("壁紙表示ではすべて通す", arguments: [
        EditorKeyCommand.escape, .newEvent, .submit, .save,
    ])
    func desktopPassThrough(command: EditorKeyCommand) {
        #expect(Rules.keyAction(for: command, state: state(mode: .desktop, content: .form), context: context()) == .passThrough)
    }

    // MARK: - ⌘N

    @Test("⌘N は、何も出していないか詳細なら今日の新規", arguments: [nil, Rules.ContentKind.detail])
    func newEventOpens(content: Rules.ContentKind?) {
        #expect(Rules.keyAction(for: .newEvent, state: state(content: content), context: context(popover: false)) == .openNewEventForToday)
    }

    @Test("⌘N は、フォーム表示中、配置調整モード、未許可では何もしない")
    func newEventIgnored() {
        #expect(Rules.keyAction(for: .newEvent, state: state(content: .form), context: context()) == .ignore)
        #expect(Rules.keyAction(for: .newEvent, state: state(mode: .adjusting), context: context()) == .ignore)
        #expect(Rules.keyAction(for: .newEvent, state: state(access: false), context: context()) == .ignore)
    }

    // MARK: - Return

    @Test("Return は、フォームで保存できれば保存する")
    func submitSaves() {
        #expect(Rules.keyAction(for: .submit, state: state(content: .form), context: context()) == .saveForm)
    }

    @Test("Return は、保存できなければ何もしない")
    func submitCannotSave() {
        #expect(Rules.keyAction(for: .submit, state: state(content: .form, canSave: false), context: context()) == .ignore)
    }

    @Test("Return は、メモの欄では改行のために通す")
    func submitInNotes() {
        #expect(Rules.keyAction(for: .submit, state: state(content: .form), context: context(multiline: true)) == .passThrough)
    }

    @Test("Return は、確認の帯があれば何もしない")
    func submitWithConfirmation() {
        #expect(Rules.keyAction(for: .submit, state: state(content: .form, confirmation: true), context: context()) == .ignore)
    }

    @Test("Return は、デスクトップのウインドウのイベントなら通す")
    func submitInDesktopWindow() {
        #expect(Rules.keyAction(for: .submit, state: state(content: .form), context: context(popover: false)) == .passThrough)
    }

    @Test("Return は、詳細・一覧では通す", arguments: [Rules.ContentKind.detail, .dayList])
    func submitInDetail(content: Rules.ContentKind) {
        #expect(Rules.keyAction(for: .submit, state: state(content: content), context: context()) == .passThrough)
    }

    // MARK: - ⌘Return

    @Test("⌘Return は、フォームで保存できればメモの欄でも保存する")
    func saveInForm() {
        #expect(Rules.keyAction(for: .save, state: state(content: .form), context: context(multiline: true)) == .saveForm)
    }

    @Test("⌘Return は、保存できないか確認の帯があれば何もしない")
    func saveIgnored() {
        #expect(Rules.keyAction(for: .save, state: state(content: .form, canSave: false), context: context()) == .ignore)
        #expect(Rules.keyAction(for: .save, state: state(content: .form, confirmation: true), context: context()) == .ignore)
    }

    @Test("⌘Return は、フォームでなければ通す")
    func saveOutsideForm() {
        #expect(Rules.keyAction(for: .save, state: state(content: .detail), context: context()) == .passThrough)
        #expect(Rules.keyAction(for: .save, state: state(), context: context()) == .passThrough)
    }

    // MARK: - ⌘1 / ⌘2

    @Test("最前面表示と配置調整モードで何も出していなければ切り替える", arguments: [
        InteractionMode.peek, .adjusting,
    ])
    func displayModeKeys(mode: InteractionMode) {
        #expect(Rules.keyAction(for: .showMonth, state: state(mode: mode), context: context()) == .setDisplayMode(.month))
        #expect(Rules.keyAction(for: .showWeek, state: state(mode: mode), context: context()) == .setDisplayMode(.week))
    }

    @Test("アクセス未許可でも切り替える")
    func displayModeKeysWithoutAccess() {
        #expect(Rules.keyAction(for: .showMonth, state: state(access: false), context: context()) == .setDisplayMode(.month))
        #expect(Rules.keyAction(for: .showWeek, state: state(access: false), context: context()) == .setDisplayMode(.week))
    }

    @Test("詳細、一覧、フォームを出している間は無視する", arguments: [
        Rules.ContentKind.detail, .dayList, .form,
    ])
    func displayModeKeysIgnoredWithContent(content: Rules.ContentKind) {
        #expect(Rules.keyAction(for: .showMonth, state: state(content: content), context: context()) == .ignore)
        #expect(Rules.keyAction(for: .showWeek, state: state(content: content), context: context()) == .ignore)
    }

    @Test("確認を出している間は無視する")
    func displayModeKeysIgnoredWithConfirmation() {
        #expect(Rules.keyAction(for: .showMonth, state: state(confirmation: true), context: context()) == .ignore)
        #expect(Rules.keyAction(for: .showWeek, state: state(confirmation: true), context: context()) == .ignore)
    }

    @Test("壁紙表示では通す")
    func displayModeKeysPassThroughOnDesktop() {
        #expect(Rules.keyAction(for: .showMonth, state: state(mode: .desktop), context: context()) == .passThrough)
        #expect(Rules.keyAction(for: .showWeek, state: state(mode: .desktop), context: context()) == .passThrough)
    }
}
