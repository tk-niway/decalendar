import AppKit
import SwiftUI

/// 壁紙のすぐ上に置くウインドウ。
/// クリックしてもアプリを前面に出さないパネルにし、キーウインドウになるのは配置調整モード中だけにする。
final class DesktopWindow: NSPanel {
    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
}

/// 配置調整モードで、最初のクリックからボタンやハンドルが反応するようにする。
private final class DesktopHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 壁紙レイヤー表示(F3)と、移動・サイズ変更(F7)を担当する。
/// 月送りのボタンは FloatingControlsController が別の小さなウインドウに表示する。
final class DesktopWindowController {
    /// 壁紙のすぐ上、デスクトップのアイコンより下のレベル(通常時)。
    private static let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
    static let minimumSize = NSSize(width: 640, height: 420)

    private enum Keys {
        static let frame = "windowFrame"
        static let displayID = "windowDisplayID"
    }

    private let window: DesktopWindow
    private let floatingControls: FloatingControlsController
    private weak var model: AppModel?
    private var keyMonitor: Any?
    /// 予定の詳細・一覧・入力フォームのポップオーバー。
    private let eventPopover: EventPopoverController
    /// 最前面表示中または配置調整モード中か。
    private var isInteracting = false

    init(model: AppModel) {
        self.model = model
        floatingControls = FloatingControlsController(model: model)
        window = DesktopWindow(
            contentRect: NSRect(origin: .zero, size: Self.minimumSize),
            styleMask: [.titled, .resizable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        window.hidesOnDeactivate = false
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
            window.standardWindowButton(button)?.isHidden = true
        }
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        // 背景ドラッグでの移動は AppKit に任せない(仕切りやハンドルのドラッグでもウインドウが動いてしまうため)。
        // 移動は配置調整モード中に RootView のドラッグから setFrame(_:) で行う。
        window.isMovableByWindowBackground = false
        window.contentMinSize = Self.minimumSize
        // すべての操作スペースに表示し、Mission Control などでも動かさない。
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]

        let hostingView = DesktopHostingView(rootView: RootView(model: model))
        // SwiftUI の内容からウインドウサイズを決めさせない(サイズはユーザーが決める)。
        hostingView.sizingOptions = []
        window.contentView = hostingView
        eventPopover = EventPopoverController(model: model, positioningView: hostingView)

        applyDesktopMode()
    }

    func show() {
        applySavedOrInitialPlacement()
        window.orderFrontRegardless()
    }

    // MARK: - 最前面表示・配置調整モード

    /// カレンダーを最前面に出し、全体を操作できるようにする(最前面表示・配置調整モード共通)。
    func beginInteraction() {
        isInteracting = true
        // 操作できる間は、本体に描いたボタンを使う。
        floatingControls.setVisible(false, windowFrame: window.frame)
        window.allowsKey = true
        window.ignoresMouseEvents = false
        window.level = .floating
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)

        if keyMonitor == nil {
            keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                self?.handleKeyDown(event) ?? event
            }
        }
    }

    /// Esc、⌘N、Return、⌘Return を 1 か所で扱う。消費したら nil を返す。
    private func handleKeyDown(_ event: NSEvent) -> NSEvent? {
        // 設定画面など、本体とポップオーバー以外のウインドウでのキーは奪わない。
        let popoverWindow = eventPopover.window
        let isPopoverWindow = popoverWindow != nil && event.window === popoverWindow
        guard event.window === window || isPopoverWindow, let eventWindow = event.window else { return event }
        // 日本語入力の変換中の Esc・Return は、入力のほうに渡す。
        if let client = eventWindow.firstResponder as? NSTextInputClient, client.hasMarkedText() { return event }
        guard let command = EditorKeyCommand(
            keyCode: event.keyCode,
            modifiers: event.modifierFlags,
            characters: event.charactersIgnoringModifiers
        ) else { return event }
        let context = EventInteractionRules.KeyContext(
            isPopoverWindow: isPopoverWindow,
            isMultilineTextFocused: isPopoverWindow && eventPopover.isMultilineTextFocused
        )
        return model?.handleKeyCommand(command, context: context) == true ? nil : event
    }

    /// 壁紙レイヤーに戻す。配置調整モードを終えるときは位置とサイズを保存する。
    func endInteraction(savePlacement shouldSave: Bool) {
        isInteracting = false
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        // 念のため、ポップオーバーを閉じてからレベルを戻す。
        eventPopover.close()
        // 予定の上で指の形になっていたカーソルを戻す(壁紙表示ではマウスの動きを受け取らず、こちらでは戻せないため)。
        NSCursor.arrow.set()
        if shouldSave { savePlacement() }
        window.allowsKey = false
        window.resignKey()
        applyDesktopMode()
        window.orderFrontRegardless()
        floatingControls.setVisible(true, windowFrame: window.frame)
    }

    private func applyDesktopMode() {
        window.level = Self.desktopLevel
        // 通常時はクリックを受け付けず、すべてデスクトップに届ける(月送りのボタンは別ウインドウで受け取る)。
        window.ignoresMouseEvents = true
    }

    // MARK: - 予定のポップオーバー

    /// `editor.presentation` に合わせて、ポップオーバーを開く・閉じる。
    func syncEventPopover() {
        eventPopover.sync()
    }

    /// ポップオーバーの位置の基準になるビューの矩形を受け取る。
    func setPopoverAnchorRects(_ rects: [PopoverAnchor: CGRect]) {
        eventPopover.setAnchorRects(rects)
    }

    /// 編集中の欄の値を確定させてから、`action` を行う。
    func commitPopoverEditing(then action: @escaping () -> Void) {
        eventPopover.commitEditing(then: action)
    }

    // MARK: - 月送りのボタン

    /// カレンダー本体の中のボタンの位置を受け取り、ボタン用のウインドウを重ねる。
    func setFloatingControlAnchors(_ anchors: [FloatingControlID: CGRect]) {
        floatingControls.setAnchors(anchors, windowFrame: window.frame)
    }

    // MARK: - 位置とサイズ

    var frame: NSRect { window.frame }

    /// リサイズ用のハンドルや移動のドラッグから枠を変更する。
    func setFrame(_ frame: NSRect) {
        setWindowFrame(frame)
    }

    func resetPlacement() {
        UserDefaults.standard.removeObject(forKey: Keys.frame)
        UserDefaults.standard.removeObject(forKey: Keys.displayID)
        setWindowFrame(Self.initialFrame())
    }

    func screensDidChange() {
        guard !isInteracting else { return }
        applySavedOrInitialPlacement()
    }

    /// 本体の枠を変え、ボタン用のウインドウの位置も合わせる。
    private func setWindowFrame(_ frame: NSRect) {
        window.setFrame(frame, display: true)
        floatingControls.layout(in: window.frame)
    }

    /// 保存した位置・サイズ・モニターを復元する。モニターがなければメインディスプレイ全面に表示する。
    private func applySavedOrInitialPlacement() {
        let defaults = UserDefaults.standard
        if let frameString = defaults.string(forKey: Keys.frame),
           let displayID = defaults.object(forKey: Keys.displayID) as? Int,
           let screen = NSScreen.screens.first(where: { $0.displayID == CGDirectDisplayID(displayID) }) {
            let frame = NSRectFromString(frameString)
            if frame.width >= Self.minimumSize.width,
               frame.height >= Self.minimumSize.height,
               screen.frame.intersects(frame) {
                setWindowFrame(frame)
                return
            }
        }
        setWindowFrame(Self.initialFrame())
    }

    private func savePlacement() {
        guard let displayID = window.screen?.displayID else { return }
        UserDefaults.standard.set(NSStringFromRect(window.frame), forKey: Keys.frame)
        UserDefaults.standard.set(Int(displayID), forKey: Keys.displayID)
    }

    /// メインディスプレイの全面(メニューバーを除く領域)。
    private static func initialFrame() -> NSRect {
        guard let screen = NSScreen.screens.first else {
            return NSRect(origin: .zero, size: minimumSize)
        }
        let menuBarHeight = screen.frame.maxY - screen.visibleFrame.maxY
        var frame = screen.frame
        frame.size.height -= menuBarHeight
        return frame
    }
}

private extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
