import AppKit
import Carbon.HIToolbox

/// ホットキーの登録。テストでは、登録の成功・失敗を作れる偽物に差し替える。
protocol HotKeyRegistering: AnyObject {
    var onPress: (() -> Void)? { get set }
    /// キーの組み合わせを登録する。nil を渡すと登録を解除する。
    func register(_ shortcut: HotKeyShortcut?) throws(GlobalHotKey.RegistrationError)
    func unregister()
}

/// グローバルホットキー。どのアプリが前面にあっても、登録したキーの組み合わせで onPress を呼ぶ。
/// Carbon の RegisterEventHotKey を使うため、アクセシビリティの権限は不要。
final class GlobalHotKey: HotKeyRegistering {
    enum RegistrationError: Error {
        /// ほかのアプリなどが同じキーの組み合わせをすでに使っている。
        case alreadyInUse
        case failed(OSStatus)
    }

    var onPress: (() -> Void)?

    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private static let signature: OSType = 0x4443_414C  // "DCAL"

    init() {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return noErr }
                MainActor.assumeIsolated {
                    Unmanaged<GlobalHotKey>.fromOpaque(userData).takeUnretainedValue().onPress?()
                }
                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &handlerRef
        )
    }

    /// 登録中のキーとイベントハンドラーを外す(ハンドラーの userData は self を指すため、解放前に外す)。
    deinit {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let handlerRef {
            RemoveEventHandler(handlerRef)
        }
    }

    /// キーの組み合わせを登録する。nil を渡すと登録を解除する。
    func register(_ shortcut: HotKeyShortcut?) throws(RegistrationError) {
        unregister()
        guard let shortcut else { return }
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: 1)
        let status = RegisterEventHotKey(
            UInt32(shortcut.keyCode),
            shortcut.carbonModifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        )
        switch status {
        case noErr:
            return
        case OSStatus(eventHotKeyExistsErr):
            throw .alreadyInUse
        default:
            throw .failed(status)
        }
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }
}
