import AppKit
import SwiftUI

/// 壁紙のすぐ上に置くウインドウ。
/// クリックしてもアプリを前面に出さないパネルにし、キーウインドウになるのは最前面表示中だけにする。
final class DesktopWindow: NSPanel {
    var allowsKey = false
    override var canBecomeKey: Bool { allowsKey }
    override var canBecomeMain: Bool { false }
    /// タイトルバーのダブルクリックで OS がウインドウを拡大しないようにする。
    override func zoom(_ sender: Any?) {}
}

/// 最前面表示で、最初のクリックからボタンやハンドルが反応するようにする。
private final class DesktopHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 壁紙レイヤー表示(F3)と、移動・サイズ変更(F7)を担当する。
/// 月送りのボタンは(表示する設定のとき)FloatingControlsController が別の小さなウインドウに表示する。
final class DesktopWindowController: DesktopWindowControlling {
    /// 壁紙のすぐ上、デスクトップのアイコンより下のレベル(通常時)。
    private static let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
    static let minimumSize = NSSize(width: 640, height: 420)

    private let window: DesktopWindow
    private let floatingControls: FloatingControlsController
    private weak var model: AppModel?
    private var keyMonitor: Any?
    /// 予定の詳細・一覧・入力フォームのポップオーバー。
    private let eventPopover: EventPopoverController
    /// 使い方の案内の吹き出し。
    private let usageGuide: UsageGuidePanelController
    /// 最前面表示の始まりと終わりの間、案内の吹き出しの置き直しを止める(モデルが案内の状態を更新してから、まとめて合わせる)。
    private var suppressesUsageGuideSync = false
    /// 最前面表示中か。
    private var isInteracting = false
    /// OS の端のサイズ変更の途中か(使う人の操作として数える)。
    private var isLiveResizing = false
    private var frameObservers: [NSObjectProtocol] = []
    /// 枠の変化の判定に使う状態(アプリ自身の変更の入れ子、覚えているモニターの構成)。
    private var frameChangeTracker = FrameChangeTracker(
        screenLayout: FrameChangeOrigin.ScreenLayout(screens: DesktopWindowController.placementScreens())
    )

    init(model: AppModel) {
        self.model = model
        floatingControls = FloatingControlsController(model: model)
        usageGuide = UsageGuidePanelController(model: model)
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
        window.isMovableByWindowBackground = false
        // OS のタイトルバーのドラッグでは動かさない。移動はタイトルバーの帯の自前のドラッグ(setFrame)で行う。
        window.isMovable = false
        window.contentMinSize = Self.minimumSize
        // すべての操作スペースに表示し、Mission Control などでも動かさない。
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]

        let hostingView = DesktopHostingView(rootView: RootView(model: model))
        // SwiftUI の内容からウインドウサイズを決めさせない(サイズはユーザーが決める)。
        hostingView.sizingOptions = []
        window.contentView = hostingView
        eventPopover = EventPopoverController(model: model, positioningView: hostingView)
        // 予定のポップオーバー・フォームと重なる間は、案内の吹き出しを薄くして、マウスを通す。
        eventPopover.onWindowFrameChange = { [weak self] frame in
            self?.usageGuide.setPopoverFrame(frame)
        }
        // このアプリのほかのウインドウ(設定画面など)とも重なるときは、同じように薄くする。
        // 本体のカレンダーのウインドウと、その子のウインドウ(予定のポップオーバー)は除く。
        usageGuide.isExcludedFromObstruction = { [weak self] other in
            guard let self else { return true }
            return other === window || other.parent === window || other === eventPopover.window
        }

        applyDesktopMode()
        observeFrameChanges()
    }

    deinit {
        frameObservers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    /// ウインドウの枠の変化を、モデルに伝える。
    /// アプリ自身の変化と OS の変化(モニターの構成の変化)以外は、使う人の操作として伝える。
    /// ウインドウ管理のアプリがアクセシビリティの機能で枠を変える場合も、ここに含まれる。
    /// 自前のドラッグ(setFrame)は使う人の操作としてモデルが数えるため、通知のほうでは数えない。
    /// アプリ自身の変化の判定は、通知が枠を変えた処理の中で同期に届くことを前提にする(queue を指定しない)。
    private func observeFrameChanges() {
        let center = NotificationCenter.default
        let frameChanged: (Notification) -> Void = { [weak self] _ in
            guard let self else { return }
            model?.windowFrameDidChange(window.frame, byUser: isUserFrameChange())
        }
        frameObservers = [
            center.addObserver(forName: NSWindow.didMoveNotification, object: window, queue: nil, using: frameChanged),
            center.addObserver(forName: NSWindow.didResizeNotification, object: window, queue: nil, using: frameChanged),
            center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: nil) { [weak self] _ in
                guard let self else { return }
                frameChangeTracker.screenParametersDidChange(
                    layout: FrameChangeOrigin.ScreenLayout(screens: Self.placementScreens()),
                    uptime: ProcessInfo.processInfo.systemUptime
                )
            },
            center.addObserver(forName: NSWindow.willStartLiveResizeNotification, object: window, queue: .main) { [weak self] _ in
                self?.isLiveResizing = true
            },
            center.addObserver(forName: NSWindow.didEndLiveResizeNotification, object: window, queue: .main) { [weak self] _ in
                guard let self else { return }
                isLiveResizing = false
                // ライブリサイズの途中で壁紙に戻った場合、OS の追跡が枠を変え続けうる。保存した配置を当てはめ直す。
                guard isInteracting else {
                    applySavedOrInitialPlacement()
                    return
                }
                model?.windowFrameDidChange(window.frame, byUser: true)
                model?.layoutDragDidEnd()
            },
        ]
    }

    /// 枠の変化が使う人の操作か。モニターの構成が前と違っていれば、覚え直す。
    private func isUserFrameChange() -> Bool {
        frameChangeTracker.isUserChange(
            isLiveResizing: isLiveResizing,
            layout: FrameChangeOrigin.ScreenLayout(screens: Self.placementScreens()),
            uptime: ProcessInfo.processInfo.systemUptime
        )
    }

    /// このアプリのコードが枠を変える処理を囲む。この間に届いた枠の通知は、アプリ自身の変化として扱う。
    private func performOwnChange<T>(_ body: () -> T) -> T {
        frameChangeTracker.beginOwnChange()
        defer { frameChangeTracker.endOwnChange() }
        return body()
    }

    func show() {
        performOwnChange {
            applySavedOrInitialPlacement()
            window.orderFrontRegardless()
        }
    }

    // MARK: - 最前面表示

    /// カレンダーを最前面に出し、全体を操作できるようにする。
    func beginInteraction() {
        frameChangeTracker.beginOwnChange()
        defer { frameChangeTracker.endOwnChange() }
        suppressesUsageGuideSync = true
        defer { suppressesUsageGuideSync = false }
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

    /// 壁紙レイヤーに戻す。keepingPlacement が true なら、今の位置・サイズ・モニターを保存する。
    /// 保存できたら true。保存しなかった・できなかったときは、保存した配置を当てはめて false を返す。
    @discardableResult
    func endInteraction(keepingPlacement: Bool) -> Bool {
        frameChangeTracker.beginOwnChange()
        defer { frameChangeTracker.endOwnChange() }
        suppressesUsageGuideSync = true
        defer { suppressesUsageGuideSync = false }
        isInteracting = false
        isLiveResizing = false
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
        // 念のため、ポップオーバーを閉じてからレベルを戻す。
        eventPopover.close()
        // 予定の上で指の形になっていたカーソルを戻す(壁紙表示ではマウスの動きを受け取らず、こちらでは戻せないため)。
        NSCursor.arrow.set()
        let didKeep = keepingPlacement && savePlacement()
        if !didKeep {
            // 最前面表示中に変えた配置を捨て、保存した配置に戻す。止めていたモニターの変化もここで反映する。
            applySavedOrInitialPlacement()
        }
        window.allowsKey = false
        window.resignKey()
        applyDesktopMode()
        window.orderFrontRegardless()
        floatingControls.setVisible(true, windowFrame: window.frame)
        return didKeep
    }

    private func applyDesktopMode() {
        window.level = Self.desktopLevel
        // 通常時はクリックを受け付けず、すべてデスクトップに届ける(月送りのボタンは、表示する設定のとき別ウインドウで受け取る)。
        window.ignoresMouseEvents = true
    }

    // MARK: - 使い方の案内

    /// `AppModel.usageGuide` に合わせて、吹き出しを出す・置き直す・隠す。
    func syncUsageGuide() {
        // 案内をしていなくて、吹き出しも出ていないときは、何もしない。
        guard model?.usageGuide.isRunning == true || usageGuide.isShown else { return }
        usageGuide.sync(
            calendarFrame: window.frame,
            isPeeking: model?.isPeeking ?? false,
            screens: Self.placementScreens()
        )
    }

    // MARK: - 予定のポップオーバー

    /// フォームを開いていれば、ポップオーバーのウインドウをキーに戻す(ドラッグの後にフォームへ文字を入れられるように)。
    func restoreFormKeyIfNeeded() {
        eventPopover.restoreFormKeyIfNeeded()
    }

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

    func setShowsDesktopButtons(_ shows: Bool) {
        floatingControls.setShowsInDesktop(shows, windowFrame: window.frame)
    }

    // MARK: - 位置とサイズ

    var frame: NSRect { window.frame }

    /// タイトルバーの帯のドラッグ、端と隅のドラッグから枠を変更する。
    /// 帯が画面の外に出て戻せなくならないように、枠を制限してから当てはめる。
    func setFrame(_ frame: NSRect) {
        let current = window.frame
        // 枠が今と同じなら何もしない(辺をクリックしただけで、制限がかかって動かないように)。
        guard frame != current else { return }
        let constrained = WindowPlacement.constrainedForDrag(
            frame, from: current, isResize: frame.size != current.size,
            screens: Self.placementScreens(), minimumSize: Self.minimumSize
        )
        setWindowFrame(constrained)
    }

    func screensDidChange() {
        // 最前面表示中は配置を動かさないが、吹き出しは今のモニターに合わせて置き直す。
        syncUsageGuide()
        guard !isInteracting else { return }
        applySavedOrInitialPlacement()
    }

    /// 本体の枠を変え、ボタン用のウインドウの位置も合わせる。
    private func setWindowFrame(_ frame: NSRect) {
        performOwnChange { window.setFrame(frame, display: true) }
        floatingControls.layout(in: window.frame)
        if !suppressesUsageGuideSync { syncUsageGuide() }
    }

    /// 保存した位置・サイズ・モニターを復元する。モニターがなければメインディスプレイ全面に表示する。
    private func applySavedOrInitialPlacement() {
        let defaults = UserDefaults.standard
        let frame = WindowPlacement.restoredFrame(
            savedFrame: defaults.string(forKey: WindowPlacement.DefaultsKeys.frame),
            savedDisplayID: defaults.object(forKey: WindowPlacement.DefaultsKeys.displayID) as? Int,
            screens: Self.placementScreens(),
            initialFrame: Self.initialFrame(),
            minimumSize: Self.minimumSize
        )
        setWindowFrame(frame)
    }

    /// 今の位置・サイズ・モニターを保存する。モニターが分からないときは何も書かずに false を返す。
    private func savePlacement() -> Bool {
        guard let displayID = window.screen?.displayID else { return false }
        UserDefaults.standard.set(NSStringFromRect(window.frame), forKey: WindowPlacement.DefaultsKeys.frame)
        UserDefaults.standard.set(Int(displayID), forKey: WindowPlacement.DefaultsKeys.displayID)
        return true
    }

    /// メインディスプレイの全面(メニューバーを除く領域)。
    private static func initialFrame() -> NSRect {
        guard let screen = NSScreen.screens.first else {
            return NSRect(origin: .zero, size: minimumSize)
        }
        return WindowPlacement.initialFrame(screenFrame: screen.frame, visibleFrame: screen.visibleFrame)
    }

    /// 接続しているモニター。先頭がメインディスプレイ。
    static func placementScreens() -> [WindowPlacement.Screen] {
        NSScreen.screens.compactMap { screen in
            guard let displayID = screen.displayID else { return nil }
            return WindowPlacement.Screen(displayID: Int(displayID), frame: screen.frame, visibleFrame: screen.visibleFrame)
        }
    }
}

private extension NSScreen {
    var displayID: CGDirectDisplayID? {
        deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
    }
}
