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
    func resetPlacement()
    func screensDidChange()
    func syncEventPopover()
    func setPopoverAnchorRects(_ rects: [PopoverAnchor: CGRect])
    func commitPopoverEditing(then action: @escaping () -> Void)
    func setFloatingControlAnchors(_ anchors: [FloatingControlID: CGRect])
    /// フォームを開いていれば、ポップオーバーのウインドウをキーに戻す。
    func restoreFormKeyIfNeeded()
}
