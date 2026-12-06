import AppKit
import SwiftUI

/// 吹き出しのウインドウ。キーにもメインにもならず、押してもアプリを前面に出さない
/// (最前面表示中に押しても、ほかのアプリのクリックとして扱われず、最前面表示は終わらない)。
private final class UsageGuidePanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// 1 回のクリックで押せるようにする。
private final class UsageGuideHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 使い方の案内の吹き出しのウインドウを出し、`UsageGuidePlacement` が決めた枠に置く。
final class UsageGuidePanelController {
    /// 最前面表示のカレンダー(`.floating`)と、ほかのアプリの常に手前のウインドウより前に出す。
    private static let level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)
    /// 薄く出し入れする時間。
    private static let fadeDuration: TimeInterval = 0.15
    /// 予定のポップオーバー・フォーム、このアプリのほかのウインドウと重なっている間の不透明度。
    private static let obstructedAlpha: CGFloat = 0.2

    private let panel: UsageGuidePanel
    private let display = UsageGuideDisplay()
    private weak var model: AppModel?

    /// 本体の大きさ。中身が測るまでは、およその値。
    private var bodySize = CGSize(width: UsageGuidePlacement.bodyWidth, height: 150)
    /// 最後に受け取った、置くための材料(中身の大きさが変わったときの置き直しに使う)。
    private var lastInput: (calendarFrame: CGRect, isPeeking: Bool, screens: [WindowPlacement.Screen])?
    /// 予定のポップオーバー・フォームのウインドウの枠(開いていなければ nil)。
    private var popoverFrame: CGRect?
    /// 重なりを調べない、このアプリのウインドウか(本体のカレンダーのウインドウ、予定のポップオーバーなど。吹き出し自身は常に除く)。
    var isExcludedFromObstruction: (NSWindow) -> Bool = { _ in false }
    private var windowObservers: [NSObjectProtocol] = []
    /// 出し入れの動きの世代(古い動きの完了で、新しい状態を消さないため)。
    private var fadeGeneration = 0
    /// 最後に決めた不透明度の目標(動きの途中でも、今の `alphaValue` ではなくこの値と比べる)。
    private var fadeTarget: CGFloat = 0
    /// 隠すことにした(動きの途中を含む)。
    private var isHiding = true

    init(model: AppModel) {
        self.model = model
        panel = UsageGuidePanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        // 影は、しっぽの形に合わせて SwiftUI で描く。
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = Self.level
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        panel.title = UsageGuideText.panelName
        panel.setAccessibilityLabel(UsageGuideText.panelName)
        panel.alphaValue = 0

        let hostingView = UsageGuideHostingView(
            rootView: UsageGuideView(model: model, display: display) { [weak self] size in
                self?.bodySizeDidChange(size)
            }
        )
        // 大きさは、置き場所の計算で決める(SwiftUI の中身からは決めさせない)。
        hostingView.sizingOptions = []
        panel.contentView = hostingView
        observeOtherWindows()
    }

    deinit {
        windowObservers.forEach { NotificationCenter.default.removeObserver($0) }
    }

    /// 案内の吹き出しが出ているか(動きの途中を含まない。隠すことにしたら false)。
    var isShown: Bool { !isHiding }

    /// `AppModel.usageGuide` に合わせて、出す・置き直す・隠す。
    /// calendarFrame はカレンダーのウインドウの枠、isPeeking は最前面表示中か。
    func sync(calendarFrame: CGRect, isPeeking: Bool, screens: [WindowPlacement.Screen]) {
        guard model?.usageGuide.isRunning == true else {
            lastInput = nil
            hide()
            return
        }
        lastInput = (calendarFrame, isPeeking, screens)
        place()
    }

    /// 予定のポップオーバー・フォームのウインドウの枠を受け取る(閉じたら nil)。
    func setPopoverFrame(_ frame: CGRect?) {
        popoverFrame = frame
        applyObstruction()
    }

    // MARK: - 置く

    private func place() {
        guard let input = lastInput, let step = model?.usageGuide.step else { return }
        let result = UsageGuidePlacement.place(
            step: step,
            isPeeking: input.isPeeking,
            bodySize: bodySize,
            windowFrame: input.calendarFrame,
            screens: input.screens
        )
        if display.tail != result.tail { display.tail = result.tail }
        if panel.frame != result.windowFrame {
            // 動きは付けない(カレンダーを動かしている間、遅れて見えないように)。
            panel.setFrame(result.windowFrame, display: true, animate: false)
        }
        applyObstruction()
        show()
    }

    /// 中身の大きさが変わったとき(文の切り替え、ホットキーの変更)。
    private func bodySizeDidChange(_ size: CGSize) {
        guard size.width > 0, size.height > 0,
              abs(size.width - bodySize.width) >= 0.5 || abs(size.height - bodySize.height) >= 0.5 else { return }
        bodySize = size
        if lastInput != nil { place() }
    }

    // MARK: - ほかのウインドウとの重なり

    /// このアプリのほかのウインドウ(設定画面、「decalendar について」など)が、開いた・動いた・閉じたときに、重なりを調べ直す。
    private func observeOtherWindows() {
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            NSWindow.didMoveNotification, NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification,
            NSWindow.didChangeOcclusionStateNotification, NSWindow.didMiniaturizeNotification,
            NSWindow.didDeminiaturizeNotification, NSWindow.willCloseNotification,
        ]
        windowObservers = names.map { name in
            center.addObserver(forName: name, object: nil, queue: .main) { [weak self] notification in
                guard let self, lastInput != nil, let window = notification.object as? NSWindow, window !== panel else { return }
                // 閉じる途中のウインドウは、まだ見えているが、除いて調べる。
                applyObstruction(closing: name == NSWindow.willCloseNotification ? window : nil)
            }
        }
    }

    /// 重なりを調べる、ほかのウインドウの枠。見えていて、キーになれるウインドウ(設定画面など)だけ。
    private func otherWindowFrames(closing: NSWindow?) -> [CGRect] {
        NSApp.windows.compactMap { window in
            guard window !== panel, window !== closing, window.isVisible, window.isOnActiveSpace,
                  window.canBecomeKey, !isExcludedFromObstruction(window) else { return nil }
            return window.frame
        }
    }

    /// ポップオーバーや、ほかのウインドウの枠と重なっている間は、薄くして、マウスを通す。
    private func applyObstruction(closing: NSWindow? = nil) {
        let frames = (popoverFrame.map { [$0] } ?? []) + otherWindowFrames(closing: closing)
        let obstructed = UsageGuidePlacement.isObstructed(guideWindowFrame: panel.frame, by: frames)
        panel.ignoresMouseEvents = obstructed
        if display.isObstructed != obstructed { display.isObstructed = obstructed }
        guard !isHiding else { return }
        fade(to: obstructed ? Self.obstructedAlpha : 1)
    }

    // MARK: - 出し入れ

    private func show() {
        let wasHiding = isHiding
        isHiding = false
        if !panel.isVisible || wasHiding {
            // 見えない状態から見えるようになる。出たときの動きの合図。
            display.appearanceID += 1
            if !panel.isVisible {
                panel.alphaValue = 0
                fadeTarget = 0
            }
            panel.orderFrontRegardless()
        }
        applyObstruction()
    }

    private func hide() {
        guard !isHiding else { return }
        isHiding = true
        guard panel.isVisible else {
            panel.alphaValue = 0
            fadeTarget = 0
            return
        }
        fade(to: 0) { [weak self] in
            guard let self, isHiding else { return }
            panel.orderOut(nil)
        }
    }

    /// 不透明度を、動きを付けて目標の値にする。今の `alphaValue` ではなく、最後に決めた目標と比べる
    /// (動きの途中で逆向きの指示が来ても、取りこぼさないため)。completion は、この動きが最後まで進んだときだけ呼ぶ。
    private func fade(to alpha: CGFloat, completion: (() -> Void)? = nil) {
        guard fadeTarget != alpha else { return }
        fadeTarget = alpha
        fadeGeneration += 1
        let generation = fadeGeneration
        NSAnimationContext.runAnimationGroup { context in
            context.duration = Self.fadeDuration
            panel.animator().alphaValue = alpha
        } completionHandler: { [weak self] in
            guard let self, generation == fadeGeneration else { return }
            completion?()
        }
    }
}
