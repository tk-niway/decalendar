// decalendar のアプリアイコン (1024x1024 PNG) を生成するスクリプト。
// コンクリートの質感の板に、くっきりしたベタ塗りの「曜日」と「日付 (18)」、チェックリストを描く。
//
// 使い方:
//   swiftc -O tools/make_app_icon.swift -o "$TMPDIR/make_app_icon"
//   "$TMPDIR/make_app_icon" decalendar/Assets.xcassets/AppIcon.appiconset   (全サイズを書き出す)
//   "$TMPDIR/make_app_icon" out.png [フォント名]                              (1024px を1枚)

import AppKit
import CoreGraphics
import Foundation

let S = 1024
let W = CGFloat(S)

// MARK: - 乱数 (再現性のため固定シード)

struct RNG {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * unit() }
}

var rng = RNG(state: 2025)

// MARK: - バリューノイズ

func hash2(_ x: Int, _ y: Int, _ seed: Int) -> Double {
    var h = UInt64(bitPattern: Int64(x &* 374761393 &+ y &* 668265263 &+ seed &* 1442695040888963407))
    h = (h ^ (h >> 13)) &* 1274126177
    h = h ^ (h >> 16)
    return Double(h & 0xFFFF) / 65535.0
}

func smooth(_ t: Double) -> Double { t * t * (3 - 2 * t) }

func valueNoise(_ x: Double, _ y: Double, _ seed: Int) -> Double {
    let xi = Int(floor(x)), yi = Int(floor(y))
    let xf = smooth(x - floor(x)), yf = smooth(y - floor(y))
    let a = hash2(xi, yi, seed), b = hash2(xi + 1, yi, seed)
    let c = hash2(xi, yi + 1, seed), d = hash2(xi + 1, yi + 1, seed)
    return (a + (b - a) * xf) + ((c + (d - c) * xf) - (a + (b - a) * xf)) * yf
}

func fbm(_ x: Double, _ y: Double, octaves: Int, seed: Int) -> Double {
    var sum = 0.0, amp = 0.5, freq = 1.0, norm = 0.0
    for o in 0..<octaves {
        sum += amp * valueNoise(x * freq, y * freq, seed + o * 17)
        norm += amp
        amp *= 0.5
        freq *= 2.0
    }
    return sum / norm
}

// MARK: - 描画ヘルパー

let colorSpace = CGColorSpaceCreateDeviceRGB()

func makeRGBContext() -> CGContext {
    let ctx = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: S * 4,
                        space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // 左上原点で描けるように反転する
    ctx.translateBy(x: 0, y: W)
    ctx.scaleBy(x: 1, y: -1)
    return ctx
}

func makeMaskContext() -> CGContext {
    let ctx = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: S,
                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    ctx.setFillColor(gray: 0, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: W, height: W))
    ctx.translateBy(x: 0, y: W)
    ctx.scaleBy(x: 1, y: -1)
    return ctx
}

/// 字形の幅を測る
func glyphWidth(_ text: String, fontName: String, size: CGFloat) -> CGFloat {
    let font = NSFont(name: fontName, size: size) ?? NSFont.systemFont(ofSize: size, weight: .heavy)
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
    return CTLineGetBoundsWithOptions(line, .useGlyphPathBounds).width
}

/// 文字を描き、描いた字形の外接矩形 (左上原点のキャンバス座標) を返す
@discardableResult
func drawText(_ text: String, in ctx: CGContext, fontName: String, size: CGFloat, centerX: CGFloat, baselineY: CGFloat, kern: CGFloat = 0) -> CGRect {
    let font = NSFont(name: fontName, size: size) ?? NSFont.systemFont(ofSize: size, weight: .heavy)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor.white,
        .kern: kern,
    ]
    let str = NSAttributedString(string: text, attributes: attrs)
    let line = CTLineCreateWithAttributedString(str)
    let bounds = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    ctx.saveGState()
    // テキストは上向き座標で描く必要があるので、ここだけ再反転する
    ctx.translateBy(x: centerX - bounds.midX, y: baselineY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.textPosition = .zero
    CTLineDraw(line, ctx)
    ctx.restoreGState()
    let x0 = centerX - bounds.midX
    return CGRect(x: x0 + bounds.minX, y: baselineY - bounds.maxY, width: bounds.width, height: bounds.height)
}

// MARK: - 1. コンクリートの地

let fontName = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "Futura-CondensedExtraBold"
let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon-1024.png"

var pixels = [UInt8](repeating: 0, count: S * S * 4)

// 文字とチェックリストのインクのマスク
let ink = makeMaskContext()
ink.setFillColor(gray: 1, alpha: 1)
ink.setStrokeColor(gray: 1, alpha: 1)
drawText("Tue", in: ink, fontName: fontName, size: 190, centerX: W * 0.5, baselineY: 262, kern: 4)

// 「18」は「1」と「8」の間隔を調整したいので別々に置く
let numSize: CGFloat = 480
let w1 = glyphWidth("1", fontName: fontName, size: numSize)
let w8 = glyphWidth("8", fontName: fontName, size: numSize)
let gap: CGFloat = 26
let numLeft = W * 0.5 - (w1 + gap + w8) / 2
drawText("1", in: ink, fontName: fontName, size: numSize, centerX: numLeft + w1 / 2, baselineY: 692)
drawText("8", in: ink, fontName: fontName, size: numSize, centerX: numLeft + w1 + gap + w8 / 2, baselineY: 692)


// チェックリスト (左下): 角のある直線と四角い点
ink.setLineCap(.butt)
ink.setLineJoin(.miter)
ink.setLineWidth(18)
ink.move(to: CGPoint(x: 184, y: 800))
ink.addLine(to: CGPoint(x: 202, y: 818))
ink.addLine(to: CGPoint(x: 236, y: 776))
ink.strokePath()
for (i, row) in [(y: 800.0, x1: 440.0), (y: 858.0, x1: 540.0), (y: 916.0, x1: 400.0)].enumerated() {
    ink.fill(CGRect(x: 270, y: row.y - 9, width: row.x1 - 270, height: 18))
    // 2 行目以降の行頭は四角い点
    if i > 0 {
        ink.fill(CGRect(x: 200, y: row.y - 11, width: 22, height: 22))
    }
}
let inkMask = ink.makeImage()!

for y in 0..<S {
    for x in 0..<S {
        let fx = Double(x) / Double(S), fy = Double(y) / Double(S)
        // 打ちたての明るいコンクリート: 左上がわずかに明るい
        var v = 0.82 - 0.05 * (fx + fy) / 2
        // 大きなムラ (控えめ)
        v += (fbm(fx * 3, fy * 3, octaves: 4, seed: 1) - 0.5) * 0.08
        // 中くらいのムラ
        v += (fbm(fx * 14, fy * 14, octaves: 4, seed: 7) - 0.5) * 0.05
        // 砂の細かな粒: 表面のざらつきは残す
        let sand = fbm(fx * 300, fy * 300, octaves: 2, seed: 41)
        if sand > 0.72 { v -= (sand - 0.72) * 0.55 }
        if sand < 0.26 { v += (0.26 - sand) * 0.25 }
        v += (rng.unit() - 0.5) * 0.05
        // 型枠の薄い筋
        v += (valueNoise(fx * 3, fy * 60, 99) - 0.5) * 0.015
        // ごくわずかな暖色・寒色の振れ
        let tint = (fbm(fx * 2, fy * 2, octaves: 2, seed: 61) - 0.5) * 0.015

        var r = v * 0.995 + tint, g = v * 0.99, b = v * 0.975 - tint

        let i = (y * S + x) * 4
        pixels[i] = UInt8(max(0, min(255, r * 255)))
        pixels[i + 1] = UInt8(max(0, min(255, g * 255)))
        pixels[i + 2] = UInt8(max(0, min(255, b * 255)))
        pixels[i + 3] = 255
    }
}

let ctx = makeRGBContext()
let baseProvider = CGDataProvider(data: Data(pixels) as CFData)!
let baseImage = CGImage(width: S, height: S, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: S * 4,
                        space: colorSpace, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                        provider: baseProvider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
ctx.saveGState()
ctx.translateBy(x: 0, y: W)
ctx.scaleBy(x: 1, y: -1)
ctx.draw(baseImage, in: CGRect(x: 0, y: 0, width: W, height: W))
ctx.restoreGState()

// MARK: - 2. 気泡の穴と斑点

func drawPore(_ c: CGPoint, _ r: CGFloat) {
    // 穴の内側: 上側が影、下側に光
    ctx.setFillColor(CGColor(gray: 0.30, alpha: 0.75))
    ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    ctx.setFillColor(CGColor(gray: 0.55, alpha: 0.8))
    let r2 = r * 0.78
    ctx.fillEllipse(in: CGRect(x: c.x - r2, y: c.y - r2 + r * 0.25, width: r2 * 2, height: r2 * 2))
    ctx.setStrokeColor(CGColor(gray: 0.95, alpha: 0.35))
    ctx.setLineWidth(max(1, r * 0.18))
    ctx.addArc(center: c, radius: r * 1.02, startAngle: .pi * 0.15, endAngle: .pi * 0.85, clockwise: false)
    ctx.strokePath()
}

// 型枠を外したときの気泡の穴 (数は控えめ)
for (x, y, r) in [(120.0, 135.0, 16.0), (150.0, 560.0, 18.0), (115.0, 470.0, 9.0),
                  (900.0, 180.0, 7.0), (930.0, 420.0, 6.0), (560.0, 900.0, 6.0)] {
    drawPore(CGPoint(x: x, y: y), CGFloat(r))
}
for _ in 0..<45 {
    let p = CGPoint(x: rng.range(30, 994), y: rng.range(30, 994))
    drawPore(p, CGFloat(rng.range(2, 5)))
}
// ピンホール
for _ in 0..<160 {
    let p = CGPoint(x: rng.range(10, 1014), y: rng.range(10, 1014))
    let r = CGFloat(rng.range(0.8, 1.8))
    ctx.setFillColor(CGColor(gray: 0.38, alpha: rng.range(0.3, 0.6)))
    ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
}

// MARK: - 3. 文字 (コンクリートの質感を拾わない、均一なベタ塗り)

ctx.saveGState()
ctx.translateBy(x: 0, y: W)
ctx.scaleBy(x: 1, y: -1)
ctx.clip(to: CGRect(x: 0, y: 0, width: W, height: W), mask: inkMask)
ctx.setFillColor(CGColor(red: 0.13, green: 0.13, blue: 0.14, alpha: 1))
ctx.fill(CGRect(x: 0, y: 0, width: W, height: W))
ctx.restoreGState()

// MARK: - 4. 全体の陰影 (中央を明るく、周辺をわずかに暗く)

let vignette = CGGradient(colorsSpace: colorSpace, colors: [
    CGColor(gray: 1, alpha: 0.08), CGColor(gray: 0, alpha: 0.07),
] as CFArray, locations: [0, 1])!
ctx.drawRadialGradient(vignette, startCenter: CGPoint(x: W * 0.42, y: W * 0.38), startRadius: 0,
                       endCenter: CGPoint(x: W * 0.5, y: W * 0.5), endRadius: W * 0.78, options: [.drawsAfterEndLocation])

// MARK: - 書き出し

let art = ctx.makeImage()!

// macOS のアイコングリッドに合わせ、1024 の中に 824 の角丸タイルとして配置し、影を付ける
let out = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: S * 4,
                    space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)
out.saveGState()
out.setShadow(offset: CGSize(width: 0, height: -12), blur: 24, color: CGColor(gray: 0, alpha: 0.35))
out.addPath(tilePath)
out.setFillColor(CGColor(gray: 0.7, alpha: 1))
out.fillPath()
out.restoreGState()
out.saveGState()
out.addPath(tilePath)
out.clip()
out.draw(art, in: tile)
out.restoreGState()
// タイルの縁にごく薄い立体感
out.addPath(tilePath)
out.setStrokeColor(CGColor(gray: 0, alpha: 0.18))
out.setLineWidth(2)
out.strokePath()

let image = out.makeImage()!

func writePNG(_ img: CGImage, size: Int, to path: String) {
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                      space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.draw(img, in: CGRect(x: 0, y: 0, width: size, height: size))
    let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

var isDir: ObjCBool = false
if FileManager.default.fileExists(atPath: outPath, isDirectory: &isDir), isDir.boolValue {
    // 出力先がディレクトリ (AppIcon.appiconset) なら macOS 用の全サイズを書き出す
    for s in [16, 32, 128, 256, 512] {
        writePNG(image, size: s, to: "\(outPath)/icon_\(s)x\(s).png")
        writePNG(image, size: s * 2, to: "\(outPath)/icon_\(s)x\(s)@2x.png")
    }
    print("wrote icon set to \(outPath) with font \(fontName)")
} else {
    writePNG(image, size: S, to: outPath)
    print("wrote \(outPath) with font \(fontName)")
}
