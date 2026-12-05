import AppKit
import SwiftUI

/// ホットキーを入力して設定する欄。クリックしてからキーの組み合わせを押すと設定される。
struct HotKeyRecorder: View {
    let model: AppModel

    @State private var isRecording = false
    @State private var monitor: Any?
    @State private var hint: String?

    var body: some View {
        VStack(alignment: .trailing, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    isRecording ? stopRecording() : startRecording()
                } label: {
                    Text(label)
                        .monospacedDigit()
                        .frame(minWidth: 120)
                }
                .buttonStyle(.bordered)
                .tint(isRecording ? .accentColor : nil)

                Button("消去") {
                    stopRecording()
                    model.setHotKey(nil)
                }
                .disabled(model.settings.hotKey == nil)

                Button("標準に戻す") {
                    stopRecording()
                    model.setHotKey(.defaultShortcut)
                }
                .disabled(model.settings.hotKey == .defaultShortcut)
            }

            if let message = hint ?? model.hotKeyError {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(model.hotKeyError != nil && hint == nil ? .red : .secondary)
            }
        }
        .onDisappear { stopRecording() }
    }

    private var label: String {
        if isRecording { return String(localized: "キーを入力…") }
        return model.settings.hotKey?.displayString ?? String(localized: "未設定")
    }

    private func startRecording() {
        guard !isRecording else { return }
        isRecording = true
        hint = String(localized: "⌘ ⌥ ⌃ のいずれかを含む組み合わせを押してください(Esc で取り消し)")
        model.setHotKeyRecording(true)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            if event.keyCode == 53, event.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
                stopRecording()  // Esc だけなら取り消し
                return nil
            }
            guard let shortcut = HotKeyShortcut(event: event) else {
                hint = String(localized: "⌘ ⌥ ⌃ のいずれかを含めてください(Esc で取り消し)")
                return nil
            }
            stopRecording()
            model.setHotKey(shortcut)
            return nil
        }
    }

    private func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        hint = nil
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        model.setHotKeyRecording(false)
    }
}
