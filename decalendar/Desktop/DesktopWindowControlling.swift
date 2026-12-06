import Foundation

/// `AppModel` が使うウインドウ管理。テストでは偽物に差し替える。
protocol DesktopWindowControlling: AnyObject {
    var frame: CGRect { get }
    func beginInteraction()
    /// 壁紙に戻す。keepingPlacement が true なら位置・サイズ・モニターを保存する。
    /// 保存できたら true。保存しなかった・できなかったときは、保存した配置を当てはめて false。
    @discardableResult func endInteraction(keepingPlacement: Bool) -> Bool
    /// 自前のドラッグから枠を変える(帯の制限を当てはめる)。
    func setFrame(_ frame: CGRect)
    func screensDidChange()
    func syncEventPopover()
    /// `AppModel.usageGuide` に合わせて、使い方の案内の吹き出しを出す・動かす・消す。
    func syncUsageGuide()
    func setPopoverAnchorRects(_ rects: [PopoverAnchor: CGRect])
    func commitPopoverEditing(then action: @escaping () -> Void)
    func setFloatingControlAnchors(_ anchors: [FloatingControlID: CGRect])
    /// 壁紙表示でボタン用のウインドウを出すか。最前面表示中の変更は、壁紙に戻ったときに反映する。
    func setShowsDesktopButtons(_ shows: Bool)
    /// フォームを開いていれば、ポップオーバーのウインドウをキーに戻す。
    func restoreFormKeyIfNeeded()
}
