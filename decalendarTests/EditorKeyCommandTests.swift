import AppKit
import Testing
@testable import decalendar

struct EditorKeyCommandTests {
    private func command(_ keyCode: UInt16, _ modifiers: NSEvent.ModifierFlags = [], _ characters: String? = nil) -> EditorKeyCommand? {
        EditorKeyCommand(keyCode: keyCode, modifiers: modifiers, characters: characters)
    }

    @Test("Esc は修飾キーを問わない", arguments: [
        NSEvent.ModifierFlags([]), .shift, .command,
    ])
    func escape(modifiers: NSEvent.ModifierFlags) {
        #expect(command(53, modifiers) == .escape)
    }

    @Test("⌘N")
    func newEvent() {
        #expect(command(45, .command, "n") == .newEvent)
    }

    @Test("Caps Lock が付いても ⌘N(大文字になる)")
    func newEventWithCapsLock() {
        #expect(command(45, [.command, .capsLock], "N") == .newEvent)
    }

    @Test("numericPad や function が付いても ⌘N")
    func newEventWithOtherFlags() {
        #expect(command(45, [.command, .numericPad], "n") == .newEvent)
        #expect(command(45, [.command, .function], "n") == .newEvent)
    }

    @Test("N だけ、⌃N、⌥⌘N、⌘⇧N は対象にしない", arguments: [
        NSEvent.ModifierFlags([]), .control, [.option, .command], [.command, .shift],
    ])
    func notNewEvent(modifiers: NSEvent.ModifierFlags) {
        #expect(command(45, modifiers, "n") == nil)
    }

    @Test("Return は submit。Caps Lock は無視する")
    func submit() {
        #expect(command(36) == .submit)
        #expect(command(36, .capsLock) == .submit)
    }

    @Test("テンキーの Enter は submit。⌘ 付きは save")
    func keypadEnter() {
        #expect(command(76, .numericPad) == .submit)
        #expect(command(76, [.command, .numericPad]) == .save)
    }

    @Test("⌘Return は save")
    func save() {
        #expect(command(36, .command) == .save)
    }

    @Test("⇧Return と ⌥Return は対象にしない", arguments: [NSEvent.ModifierFlags.shift, .option])
    func notSubmit(modifiers: NSEvent.ModifierFlags) {
        #expect(command(36, modifiers) == nil)
    }

    @Test("そのほかのキーは対象にしない")
    func others() {
        #expect(command(0, [], "a") == nil)
        #expect(command(49) == nil)
    }

    // MARK: - ⌘1 / ⌘2

    @Test("⌘1 は月表示、⌘2 は週表示")
    func showMonthAndWeek() {
        #expect(command(18, .command, "1") == .showMonth)
        #expect(command(19, .command, "2") == .showWeek)
    }

    @Test("Caps Lock、numericPad、function が付いても同じ")
    func showModeWithOtherFlags() {
        #expect(command(18, [.command, .capsLock], "1") == .showMonth)
        #expect(command(18, [.command, .numericPad], "1") == .showMonth)
        #expect(command(19, [.command, .function], "2") == .showWeek)
    }

    @Test("対象外のキーと修飾キーは nil")
    func notShowMode() {
        #expect(command(18, [], "1") == nil)
        #expect(command(18, .control, "1") == nil)
        #expect(command(18, [.option, .command], "1") == nil)
        #expect(command(18, [.command, .shift], "1") == nil)
        #expect(command(20, .command, "3") == nil)
        #expect(command(29, .command, "0") == nil)
    }
}
