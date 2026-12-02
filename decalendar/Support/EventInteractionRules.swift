import Foundation

/// 予定の操作の入り口の可否と、キーの振り分け。
enum EventInteractionRules {
    /// ポップオーバーに出している内容。
    enum ContentKind: Equatable {
        case dayList
        case detail
        case form
    }

    struct State: Equatable {
        var mode: InteractionMode
        var isAccessGranted: Bool
        /// nil = 何も出していない。
        var content: ContentKind?
        var hasConfirmation: Bool
        var canSave: Bool
    }

    struct KeyContext: Equatable {
        /// キーを受けたのが、ポップオーバーのウインドウか。
        var isPopoverWindow: Bool
        /// メモの欄(複数行)に入力中か。
        var isMultilineTextFocused: Bool
    }

    enum KeyAction: Equatable {
        case passThrough
        case ignore
        case editorEscape
        case finishInteraction
        case openNewEventForToday
        case saveForm
        case setDisplayMode(DisplayMode)
    }

    /// 入り口(新規、詳細、一覧)を開けるか。最前面表示中で、許可があり、フォームを出していないとき。
    static func canOpen(_ state: State) -> Bool {
        state.mode == .peek && state.isAccessGranted && state.content != .form
    }

    static func keyAction(for command: EditorKeyCommand, state: State, context: KeyContext) -> KeyAction {
        // 壁紙表示では監視を付けていないが、来たときは何もしない。
        guard state.mode != .desktop else { return .passThrough }

        switch command {
        case .escape:
            return state.content != nil || state.hasConfirmation ? .editorEscape : .finishInteraction
        case .newEvent:
            return canOpen(state) ? .openNewEventForToday : .ignore
        case .submit:
            guard context.isPopoverWindow, state.content == .form else { return .passThrough }
            if state.hasConfirmation { return .ignore }
            if context.isMultilineTextFocused { return .passThrough }
            return state.canSave ? .saveForm : .ignore
        case .save:
            guard state.content == .form else { return .passThrough }
            return state.hasConfirmation || !state.canSave ? .ignore : .saveForm
        case .showMonth:
            return displayModeAction(.month, state: state)
        case .showWeek:
            return displayModeAction(.week, state: state)
        }
    }

    /// 詳細、一覧、フォーム、確認を出している間は切り替えない。アクセス許可は見ない。
    private static func displayModeAction(_ mode: DisplayMode, state: State) -> KeyAction {
        state.content != nil || state.hasConfirmation ? .ignore : .setDisplayMode(mode)
    }
}
