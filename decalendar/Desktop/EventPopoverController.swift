import AppKit
import SwiftUI

/// 予定の詳細、「他 N 件」の一覧、入力フォームを出す `NSPopover` の表示・位置・閉じ方を受け持つ。
///
/// 何を出すかは `EventEditor.presentation` が決め(状態が主、ポップオーバーは従)、`sync()` で合わせる。
/// 詳細と一覧は外のクリックで閉じ(`.transient`)、フォームはこちらが閉じるまで閉じない(`.applicationDefined`)。
final class EventPopoverController: NSObject, NSPopoverDelegate {
    /// ポップオーバーの表示の種類。これが変わったら作り直す。
    private struct Kind: Equatable {
        let anchor: PopoverAnchor
        let isForm: Bool
    }

    private weak var model: AppModel?
    private weak var positioningView: NSView?
    private var anchorRects: [PopoverAnchor: CGRect] = [:]

    /// 今のポップオーバーと、その表示の種類。
    private var popover: NSPopover?
    private var kind: Kind?
    /// 閉じかけのポップオーバー(閉じる動きが終わるまで持っておく)。
    private var closingPopover: NSPopover?
    /// 想定外に閉じたフォームを出し直した表示の種類(同じ表示で出し直すのは 1 回まで)。
    private var reopenedKind: Kind?
    /// 最後に設定した位置の基準の矩形(ビューの座標)。
    private var lastRect: NSRect?
    /// ポップオーバーのウインドウの枠が変わったとき(表示、移動、大きさの変化、閉じた)。閉じたら nil。
    var onWindowFrameChange: ((CGRect?) -> Void)?
    /// ポップオーバーのウインドウの移動・大きさの変化を受ける通知の登録。
    private var frameObservers: [NSObjectProtocol] = []

    init(model: AppModel, positioningView: NSView) {
        self.model = model
        self.positioningView = positioningView
        super.init()
    }

    // MARK: - 状態

    /// 表示中のポップオーバーのウインドウ。
    var window: NSWindow? {
        guard let popover, popover.isShown else { return nil }
        return popover.contentViewController?.view.window
    }

    /// ポップオーバーの中で、メモ(複数行)の欄に入力しているか。
    /// `TextField` の入力中は共有の field editor が、`TextEditor` では複数行の `NSTextView` が firstResponder になる。
    var isMultilineTextFocused: Bool {
        guard let textView = window?.firstResponder as? NSTextView else { return false }
        return !textView.isFieldEditor
    }

    // MARK: - 位置の基準

    /// 位置の基準の矩形を丸ごと置き換え、表示中なら位置を解決し直す。
    func setAnchorRects(_ rects: [PopoverAnchor: CGRect]) {
        anchorRects = rects
        updatePosition()
    }

    /// アンカー → 「+」ボタン → ウインドウの上端の中央、の順に解決する。
    private func resolveRect(for anchor: PopoverAnchor, in view: NSView) -> NSRect {
        let global = anchorRects[anchor]
            ?? anchorRects[.plusButton]
            ?? CGRect(x: view.bounds.midX, y: 0, width: 1, height: 1)
        return Self.viewRect(from: global, in: view)
    }

    /// SwiftUI の `.global` の矩形(左上原点)を、ビューの座標に直す。
    private static func viewRect(from rect: CGRect, in view: NSView) -> NSRect {
        if view.isFlipped { return rect }
        return NSRect(x: rect.minX, y: view.bounds.height - rect.maxY, width: rect.width, height: rect.height)
    }

    private func updatePosition() {
        guard let popover, popover.isShown, closingPopover !== popover,
              let anchor = kind?.anchor, let view = positioningView else { return }
        let rect = resolveRect(for: anchor, in: view)
        guard rect != lastRect else { return }
        lastRect = rect
        popover.positioningRect = rect
    }

    // MARK: - 表示

    /// `editor.presentation` に合わせて、ポップオーバーを開く・閉じる・作り直す。
    func sync() {
        guard let model, let view = positioningView else { return }
        guard let presentation = model.editor.presentation else {
            reopenedKind = nil
            let hadPopover = popover != nil
            retire(popover, closeNow: true)
            if hadPopover { restoreKeyWindow() }
            return
        }
        let newKind = Kind(anchor: presentation.anchor, isForm: model.editor.isFormOpen)
        if let popover, popover.isShown, closingPopover !== popover, kind == newKind {
            // 中身は SwiftUI が描き直す。位置だけ確かめる。
            updatePosition()
            return
        }
        guard view.window != nil else { return }
        // 詳細 ↔ フォームの切り替えは、同じアンカーなら動きなしで作り直す(ちらつきを抑える)。
        let animates = popover == nil || kind?.anchor != newKind.anchor
        retire(popover, closeNow: true)
        show(newKind, animates: animates, in: view, model: model)
        // フォームでなければ、Esc と ⌘N を受け取り続けるために本体のウインドウをキーに戻す。
        if !newKind.isForm { restoreKeyWindow() }
    }

    private func show(_ newKind: Kind, animates: Bool, in view: NSView, model: AppModel) {
        let popover = NSPopover()
        popover.behavior = newKind.isForm ? .applicationDefined : .transient
        popover.animates = animates
        popover.delegate = self
        popover.contentViewController = Self.makeContentController(model: model)
        self.popover = popover
        kind = newKind

        let rect = resolveRect(for: newKind.anchor, in: view)
        lastRect = rect
        // 「+」は下、それ以外は右に出す(入らないときは AppKit が反対側に出す)。
        let below: NSRectEdge = view.isFlipped ? .maxY : .minY
        popover.show(relativeTo: rect, of: view, preferredEdge: newKind.anchor == .plusButton ? below : .maxX)

        observeFrame(of: popover)

        if newKind.isForm {
            // フォームは、ポップオーバーのウインドウをキーにして、入力できるようにする。
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    /// ポップオーバーのウインドウの枠を知らせる。表示した時と、移動・大きさの変化のたびに呼ぶ。
    private func observeFrame(of popover: NSPopover) {
        stopObservingFrame()
        guard let popoverWindow = popover.contentViewController?.view.window else { return }
        let center = NotificationCenter.default
        let report: (Notification) -> Void = { [weak self, weak popoverWindow] _ in
            guard let self, let popoverWindow, self.popover?.contentViewController?.view.window === popoverWindow else { return }
            onWindowFrameChange?(popoverWindow.frame)
        }
        frameObservers = [
            center.addObserver(forName: NSWindow.didMoveNotification, object: popoverWindow, queue: .main, using: report),
            center.addObserver(forName: NSWindow.didResizeNotification, object: popoverWindow, queue: .main, using: report),
        ]
        onWindowFrameChange?(popoverWindow.frame)
    }

    private func stopObservingFrame() {
        frameObservers.forEach { NotificationCenter.default.removeObserver($0) }
        frameObservers = []
    }

    /// ポップオーバーの中身。SwiftUI の中身の理想の大きさを `preferredContentSize` にして、ポップオーバーの大きさをぴったり合わせる。
    /// 開いた後に中身の高さが変わったとき(メモの高さが決まったとき、確認の帯や文言が出たときなど)も追従する。
    private static func makeContentController(model: AppModel) -> NSViewController {
        let controller = NSHostingController(rootView: EventPopoverView(model: model))
        controller.sizingOptions = [.preferredContentSize]
        return controller
    }

    /// 今のポップオーバーを手放す。`closeNow` なら、閉じた通知を受けないようにして閉じる。
    private func retire(_ target: NSPopover?, closeNow: Bool) {
        guard let target else { return }
        if target === popover {
            popover = nil
            kind = nil
            lastRect = nil
            stopObservingFrame()
            onWindowFrameChange?(nil)
        }
        if target === closingPopover { return }
        if closeNow {
            target.delegate = nil
            target.close()
        }
    }

    /// 全部閉じる(壁紙に戻すときの念のための後始末)。
    func close() {
        retire(popover, closeNow: true)
        reopenedKind = nil
    }

    /// ポップオーバーを閉じた後、Esc と ⌘N を受け取り続けるために、本体のウインドウをキーに戻す。
    private func restoreKeyWindow() {
        guard NSApp.isActive, model?.isPeeking == true, let window = positioningView?.window, window.canBecomeKey else { return }
        window.makeKey()
    }

    /// フォームを出していれば、ポップオーバーのウインドウをキーに戻す。
    /// タイトルバーや端、仕切りのドラッグで本体のウインドウがキーになった後、フォームに文字を入れられるようにする。
    func restoreFormKeyIfNeeded() {
        guard kind?.isForm == true, let window, window.canBecomeKey else { return }
        window.makeKey()
    }

    // MARK: - 入力の確定

    /// 編集中の欄の値を確定させてから、次の実行ループで `action` を行う(SwiftUI の `Binding` に値が届いてから処理するため)。
    /// フォームが開いたままなら(保存しなかったとき)、編集していた欄に戻す。
    func commitEditing(then action: @escaping () -> Void) {
        guard let window else {
            action()
            return
        }
        let responder = Self.restorableResponder(window.firstResponder)
        window.makeFirstResponder(nil)
        DispatchQueue.main.async { [weak self, weak window] in
            action()
            guard let self, let window, self.model?.editor.isFormOpen == true, let responder else { return }
            window.makeFirstResponder(responder)
        }
    }

    /// 戻す先。共有の field editor は編集を終えると外れるので、持ち主の欄に戻す。
    private static func restorableResponder(_ responder: NSResponder?) -> NSResponder? {
        if let textView = responder as? NSTextView, textView.isFieldEditor {
            return textView.delegate as? NSResponder
        }
        return responder
    }

    // MARK: - NSPopoverDelegate

    /// 外のクリックが、表示中のアンカーの上なら閉じない。
    /// 予定や「他 N 件」のダブルクリックで、2 回目のクリックのときに詳細・一覧が閉じたままになるのを防ぐ。
    func popoverShouldClose(_ popover: NSPopover) -> Bool {
        guard popover === self.popover, let view = positioningView, let window = view.window,
              let anchor = kind?.anchor, let global = anchorRects[anchor] else { return true }
        let inWindow = window.convertPoint(fromScreen: NSEvent.mouseLocation)
        let point = view.convert(inWindow, from: nil)
        return !Self.viewRect(from: global, in: view).contains(point)
    }

    /// 表示の動きが終わったとき。最終的な枠を知らせる。
    func popoverDidShow(_ notification: Notification) {
        guard let shown = notification.object as? NSPopover, shown === popover, closingPopover !== shown,
              let popoverWindow = shown.contentViewController?.view.window else { return }
        onWindowFrameChange?(popoverWindow.frame)
    }

    /// 利用者が閉じたとき。閉じる動きが終わるのを待たずに状態を閉じる(続くクリックの表示の要求が新しいポップオーバーで出るように)。
    func popoverWillClose(_ notification: Notification) {
        guard let closing = notification.object as? NSPopover, closing === popover else { return }
        closingPopover = closing
        // 閉じる動きの間も、ポップオーバーは見えているが、操作はできない。吹き出しは先に戻す。
        onWindowFrameChange?(nil)
        model?.editor.popoverClosedByUser()
    }

    func popoverDidClose(_ notification: Notification) {
        guard let closed = notification.object as? NSPopover else { return }
        if closed === closingPopover { closingPopover = nil }
        // 今のポップオーバー以外の通知は無視する。
        guard closed === popover, let model, let currentKind = kind else {
            if closed !== popover, popover == nil { restoreKeyWindow() }
            return
        }
        // 今のポップオーバーが、こちらが閉じていないのに閉じた(想定外のフォームの閉じ)。
        popover = nil
        kind = nil
        lastRect = nil
        stopObservingFrame()
        onWindowFrameChange?(nil)
        guard currentKind.isForm, model.editor.isFormOpen else { return }
        if model.isPeeking, reopenedKind != currentKind {
            reopenedKind = currentKind
            sync()
        } else {
            // 出し直しても閉じるときは、壁紙に戻るときと同じく下書きにする。
            reopenedKind = nil
            model.editor.suspend()
        }
    }
}
