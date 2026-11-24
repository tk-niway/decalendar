import AppKit
import SwiftUI

/// 配置調整モード中に、ウインドウの 4 辺と 4 隅に表示するリサイズ用のハンドル。
/// 標準のウインドウ端の当たり判定は数 pt しかないため、広い当たり判定を持つハンドルを自前で用意する。
struct ResizeHandles: View {
    let model: AppModel

    /// 辺のハンドルの当たり判定の太さ。
    static let edgeThickness: CGFloat = 16
    /// 隅のハンドルの当たり判定の一辺。
    static let cornerSize: CGFloat = 32

    var body: some View {
        GeometryReader { geometry in
            ForEach(ResizeHandle.allCases, id: \.self) { handle in
                let rect = handle.rect(in: geometry.size)
                ResizeHandleView(model: model, handle: handle)
                    .frame(width: rect.width, height: rect.height)
                    .position(x: rect.midX, y: rect.midY)
            }
        }
    }
}

/// ハンドルの位置。
enum ResizeHandle: CaseIterable {
    case top, bottom, left, right
    case topLeft, topRight, bottomLeft, bottomRight

    private var movesTop: Bool { [.top, .topLeft, .topRight].contains(self) }
    private var movesBottom: Bool { [.bottom, .bottomLeft, .bottomRight].contains(self) }
    private var movesLeft: Bool { [.left, .topLeft, .bottomLeft].contains(self) }
    private var movesRight: Bool { [.right, .topRight, .bottomRight].contains(self) }
    var isCorner: Bool { movesTop != movesBottom && movesLeft != movesRight }

    /// ビュー座標(左上原点)での当たり判定の範囲。
    func rect(in size: CGSize) -> CGRect {
        let edge = ResizeHandles.edgeThickness
        let corner = ResizeHandles.cornerSize
        switch self {
        case .top: return CGRect(x: corner, y: 0, width: size.width - corner * 2, height: edge)
        case .bottom: return CGRect(x: corner, y: size.height - edge, width: size.width - corner * 2, height: edge)
        case .left: return CGRect(x: 0, y: corner, width: edge, height: size.height - corner * 2)
        case .right: return CGRect(x: size.width - edge, y: corner, width: edge, height: size.height - corner * 2)
        case .topLeft: return CGRect(x: 0, y: 0, width: corner, height: corner)
        case .topRight: return CGRect(x: size.width - corner, y: 0, width: corner, height: corner)
        case .bottomLeft: return CGRect(x: 0, y: size.height - corner, width: corner, height: corner)
        case .bottomRight: return CGRect(x: size.width - corner, y: size.height - corner, width: corner, height: corner)
        }
    }

    var pointerPosition: FrameResizePosition {
        switch self {
        case .top: .top
        case .bottom: .bottom
        case .left: .leading
        case .right: .trailing
        case .topLeft: .topLeading
        case .topRight: .topTrailing
        case .bottomLeft: .bottomLeading
        case .bottomRight: .bottomTrailing
        }
    }

    /// ドラッグ開始時の枠とマウスの移動量(スクリーン座標、Y は上向き)から、新しい枠を求める。
    func resized(_ frame: NSRect, dx: CGFloat, dy: CGFloat, minimumSize: NSSize) -> NSRect {
        var minX = frame.minX, maxX = frame.maxX
        var minY = frame.minY, maxY = frame.maxY
        if movesLeft { minX = min(frame.minX + dx, maxX - minimumSize.width) }
        if movesRight { maxX = max(frame.maxX + dx, minX + minimumSize.width) }
        if movesTop { maxY = max(frame.maxY + dy, minY + minimumSize.height) }
        if movesBottom { minY = min(frame.minY + dy, maxY - minimumSize.height) }
        return NSRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }
}

private struct ResizeHandleView: View {
    let model: AppModel
    let handle: ResizeHandle

    /// ドラッグ開始時のウインドウの枠とマウスの位置。
    @State private var dragStart: (frame: NSRect, mouse: NSPoint)?
    @State private var isHovering = false

    var body: some View {
        ZStack {
            // 当たり判定(透明)
            Rectangle()
                .fill(Color.clear)
                .contentShape(Rectangle())

            indicator
                .scaleEffect(isHovering || dragStart != nil ? 1.25 : 1)
                .animation(.easeOut(duration: 0.12), value: isHovering || dragStart != nil)
        }
        .pointerStyle(.frameResize(position: handle.pointerPosition))
        .onHover { isHovering = $0 }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    // ドラッグ中にウインドウ自体が動くため、ビュー座標ではなくスクリーン上のマウス位置を使う。
                    let mouse = NSEvent.mouseLocation
                    let start = dragStart ?? (model.windowFrame, mouse)
                    dragStart = start
                    let frame = handle.resized(
                        start.frame,
                        dx: mouse.x - start.mouse.x,
                        dy: mouse.y - start.mouse.y,
                        minimumSize: DesktopWindowController.minimumSize
                    )
                    model.setWindowFrame(frame)
                }
                .onEnded { _ in dragStart = nil }
        )
    }

    /// 目に見えるつまみ。辺は中央に棒、隅は丸。
    @ViewBuilder
    private var indicator: some View {
        if handle.isCorner {
            Circle()
                .fill(Color.accentColor)
                .stroke(Color.white, lineWidth: 2)
                .frame(width: 14, height: 14)
        } else {
            let isHorizontal = handle == .top || handle == .bottom
            Capsule()
                .fill(Color.accentColor)
                .stroke(Color.white, lineWidth: 2)
                .frame(width: isHorizontal ? 64 : 8, height: isHorizontal ? 8 : 64)
        }
    }
}
