import AppKit
import Foundation
import Testing
@testable import decalendar

struct ResizeHandleTests {
    private let size = CGSize(width: 1000, height: 700)
    private let minimumSize = NSSize(width: 640, height: 420)
    /// ドラッグ開始時の枠(スクリーン座標、Y は上向き)。
    private let frame = NSRect(x: 100, y: 100, width: 1000, height: 700)

    // MARK: - 当たり判定

    @Test("辺は太さ 16pt、隅は 32pt 四方。ビュー座標(左上原点)での位置")
    func hitAreas() {
        #expect(ResizeHandle.top.rect(in: size) == CGRect(x: 32, y: 0, width: 936, height: 16))
        #expect(ResizeHandle.bottom.rect(in: size) == CGRect(x: 32, y: 684, width: 936, height: 16))
        #expect(ResizeHandle.left.rect(in: size) == CGRect(x: 0, y: 32, width: 16, height: 636))
        #expect(ResizeHandle.right.rect(in: size) == CGRect(x: 984, y: 32, width: 16, height: 636))
        #expect(ResizeHandle.topLeft.rect(in: size) == CGRect(x: 0, y: 0, width: 32, height: 32))
        #expect(ResizeHandle.topRight.rect(in: size) == CGRect(x: 968, y: 0, width: 32, height: 32))
        #expect(ResizeHandle.bottomLeft.rect(in: size) == CGRect(x: 0, y: 668, width: 32, height: 32))
        #expect(ResizeHandle.bottomRight.rect(in: size) == CGRect(x: 968, y: 668, width: 32, height: 32))
    }

    @Test("当たり判定の太さは定数どおり")
    func hitAreaConstants() {
        #expect(ResizeHandles.edgeThickness == 16)
        #expect(ResizeHandles.cornerSize == 32)
    }

    // MARK: - ドラッグ

    private func resized(_ handle: ResizeHandle, dx: CGFloat, dy: CGFloat) -> NSRect {
        handle.resized(frame, dx: dx, dy: dy, minimumSize: minimumSize)
    }

    @Test("左の辺: 左だけが動く")
    func dragLeft() {
        let result = resized(.left, dx: -50, dy: 30)
        #expect(result == NSRect(x: 50, y: 100, width: 1050, height: 700))
        #expect(result.maxX == frame.maxX)
    }

    @Test("右の辺: 右だけが動く")
    func dragRight() {
        let result = resized(.right, dx: 50, dy: 30)
        #expect(result == NSRect(x: 100, y: 100, width: 1050, height: 700))
        #expect(result.minX == frame.minX)
    }

    @Test("上の辺: 上だけが動く(Y は上向き)")
    func dragTop() {
        let result = resized(.top, dx: 30, dy: 40)
        #expect(result == NSRect(x: 100, y: 100, width: 1000, height: 740))
        #expect(result.minY == frame.minY)
    }

    @Test("下の辺: 下だけが動く(Y は上向き)")
    func dragBottom() {
        let result = resized(.bottom, dx: 30, dy: -40)
        #expect(result == NSRect(x: 100, y: 60, width: 1000, height: 740))
        #expect(result.maxY == frame.maxY)
    }

    @Test("左上の隅: 左と上が動き、右と下は動かない")
    func dragTopLeft() {
        let result = resized(.topLeft, dx: -20, dy: 30)
        #expect(result == NSRect(x: 80, y: 100, width: 1020, height: 730))
        #expect(result.maxX == frame.maxX)
        #expect(result.minY == frame.minY)
    }

    @Test("右上の隅: 右と上が動き、左と下は動かない")
    func dragTopRight() {
        let result = resized(.topRight, dx: 20, dy: 30)
        #expect(result == NSRect(x: 100, y: 100, width: 1020, height: 730))
        #expect(result.minX == frame.minX)
        #expect(result.minY == frame.minY)
    }

    @Test("左下の隅: 左と下が動き、右と上は動かない")
    func dragBottomLeft() {
        let result = resized(.bottomLeft, dx: -20, dy: -30)
        #expect(result == NSRect(x: 80, y: 70, width: 1020, height: 730))
        #expect(result.maxX == frame.maxX)
        #expect(result.maxY == frame.maxY)
    }

    @Test("右下の隅: 右と下が動き、左と上は動かない")
    func dragBottomRight() {
        let result = resized(.bottomRight, dx: 20, dy: -30)
        #expect(result == NSRect(x: 100, y: 70, width: 1020, height: 730))
        #expect(result.minX == frame.minX)
        #expect(result.maxY == frame.maxY)
    }

    // MARK: - 最小サイズ

    @Test("左の辺を最小サイズより小さくしようとしても、幅 640 で止まり、右の辺は動かない")
    func minimumWidthLeft() {
        let result = resized(.left, dx: 900, dy: 0)
        #expect(result.width == 640)
        #expect(result.maxX == frame.maxX)
        #expect(result.height == frame.height)
    }

    @Test("下の辺を最小サイズより小さくしようとしても、高さ 420 で止まり、上の辺は動かない")
    func minimumHeightBottom() {
        let result = resized(.bottom, dx: 0, dy: 900)
        #expect(result.height == 420)
        #expect(result.maxY == frame.maxY)
        #expect(result.width == frame.width)
    }

    @Test("左下の隅を最小サイズより小さくしようとしても、640×420 で止まり、右と上は動かない")
    func minimumSizeBottomLeft() {
        let result = resized(.bottomLeft, dx: 900, dy: 900)
        #expect(result.size == minimumSize)
        #expect(result.maxX == frame.maxX)
        #expect(result.maxY == frame.maxY)
    }

    @Test("右の辺と上の辺も、最小サイズで止まり、反対の辺は動かない")
    func minimumSizeRightAndTop() {
        let right = resized(.right, dx: -900, dy: 0)
        #expect(right.width == 640)
        #expect(right.minX == frame.minX)
        let top = resized(.top, dx: 0, dy: -900)
        #expect(top.height == 420)
        #expect(top.minY == frame.minY)
    }
}
