import AppKit
import Carbon.HIToolbox

/// グローバルホットキーのキーの組み合わせ。
struct HotKeyShortcut: Codable, Equatable {
    /// 仮想キーコード(kVK_*)。
    var keyCode: UInt16
    /// 修飾キー(NSEvent.ModifierFlags の rawValue。command / option / control / shift のみ)。
    var modifierFlags: UInt
    /// 表示用のキー名(例: "Space"、"C")。
    var keyLabel: String

    /// 初期値: ⌥⇧Space
    static let defaultShortcut = HotKeyShortcut(
        keyCode: UInt16(kVK_Space),
        modifierFlags: NSEvent.ModifierFlags([.option, .shift]).rawValue,
        keyLabel: "Space"
    )

    var modifiers: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifierFlags)
    }

    /// Carbon の RegisterEventHotKey に渡す修飾キー。
    var carbonModifiers: UInt32 {
        var result: UInt32 = 0
        if modifiers.contains(.command) { result |= UInt32(cmdKey) }
        if modifiers.contains(.option) { result |= UInt32(optionKey) }
        if modifiers.contains(.control) { result |= UInt32(controlKey) }
        if modifiers.contains(.shift) { result |= UInt32(shiftKey) }
        return result
    }

    /// 表示用の文字列(例: ⌥⇧Space)。修飾キーは macOS の標準の順序(⌃⌥⇧⌘)で並べる。
    var displayString: String {
        var text = ""
        if modifiers.contains(.control) { text += "⌃" }
        if modifiers.contains(.option) { text += "⌥" }
        if modifiers.contains(.shift) { text += "⇧" }
        if modifiers.contains(.command) { text += "⌘" }
        return text + keyLabel
    }

    /// キー入力からホットキーを作る。⌘ ⌥ ⌃ のいずれも押されていない場合は作らない
    /// (文字入力とぶつかるため)。
    init?(event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
        guard !modifiers.intersection([.command, .option, .control]).isEmpty else { return nil }
        self.keyCode = event.keyCode
        self.modifierFlags = modifiers.rawValue
        self.keyLabel = Self.label(for: event)
    }

    init(keyCode: UInt16, modifierFlags: UInt, keyLabel: String) {
        self.keyCode = keyCode
        self.modifierFlags = modifierFlags
        self.keyLabel = keyLabel
    }

    private static let specialKeyLabels: [Int: String] = [
        kVK_Space: "Space",
        kVK_Return: "↩",
        kVK_Tab: "⇥",
        kVK_Delete: "⌫",
        kVK_ForwardDelete: "⌦",
        kVK_Escape: "⎋",
        kVK_LeftArrow: "←",
        kVK_RightArrow: "→",
        kVK_UpArrow: "↑",
        kVK_DownArrow: "↓",
        kVK_Home: "↖",
        kVK_End: "↘",
        kVK_PageUp: "⇞",
        kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4",
        kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8",
        kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
    ]

    private static func label(for event: NSEvent) -> String {
        if let special = specialKeyLabels[Int(event.keyCode)] { return special }
        let characters = event.charactersIgnoringModifiers?.uppercased() ?? ""
        return characters.isEmpty ? String(localized: "キー\(event.keyCode)") : characters
    }
}
