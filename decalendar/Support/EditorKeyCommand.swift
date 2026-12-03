import AppKit

/// 予定の編集で扱うキー。
enum EditorKeyCommand: Equatable {
    case escape
    case newEvent
    /// Return / テンキーの Enter(修飾キーなし)。
    case submit
    /// ⌘Return / ⌘ テンキーの Enter。
    case save
    /// ⌘1(月表示)。
    case showMonth
    /// ⌘2(週表示)。
    case showWeek

    private static let escapeKeyCode: UInt16 = 53
    private static let returnKeyCodes: Set<UInt16> = [36, 76]

    /// 修飾キーは `.command` `.option` `.control` `.shift` だけを見る(Caps Lock などは無視する)。
    /// `characters` は `charactersIgnoringModifiers`。
    init?(keyCode: UInt16, modifiers: NSEvent.ModifierFlags, characters: String?) {
        let relevant = modifiers.intersection([.command, .option, .control, .shift])
        if keyCode == Self.escapeKeyCode {
            self = .escape
        } else if Self.returnKeyCodes.contains(keyCode) {
            if relevant.isEmpty {
                self = .submit
            } else if relevant == [.command] {
                self = .save
            } else {
                return nil
            }
        } else if relevant == [.command], characters?.lowercased() == "n" {
            self = .newEvent
        } else if relevant == [.command], characters == "1" {
            self = .showMonth
        } else if relevant == [.command], characters == "2" {
            self = .showWeek
        } else {
            return nil
        }
    }
}
