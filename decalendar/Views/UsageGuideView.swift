import SwiftUI

/// 吹き出しの中身と、パネルの間で共有する値。
@Observable
final class UsageGuideDisplay {
    /// しっぽ(向きと、しっぽの先の本体の左端からの x)。しっぽがないときは nil。
    var tail: UsageGuidePlacement.Tail?
    /// 吹き出しが見えない状態から見えるようになるたびに増える(出たときの動きの合図)。
    var appearanceID = 0
    /// 予定の詳細やフォームと重なって、薄くしている間は true(点滅しない)。
    var isObstructed = false
}

/// 動きを起こす合図。手順が変わったか、吹き出しが出たか。
private struct AttentionTrigger: Hashable {
    let step: UsageGuideStep?
    let appearanceID: Int
}

/// 使い方の案内の吹き出し(ポップオーバー風)。しっぽは手順 4 だけ。
/// 外側に、影を描くための余白(`UsageGuidePlacement.shadowInsets`)を持つ。
struct UsageGuideView: View {
    let model: AppModel
    let display: UsageGuideDisplay
    /// 本体(角丸の吹き出し)の大きさが変わったとき。パネルが置き直す。
    let onBodySizeChange: (CGSize) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 本体の大きさの倍率。出たとき 0.9、手順が変わったとき 0.96 から 1 へ戻る。
    @State private var scale: CGFloat = 1
    /// 光(アクセントカラーの影)の半径。0 のときは光らない。
    @State private var glowRadius: CGFloat = 0
    /// 最後に動きを起こした吹き出しの出現番号。
    @State private var handledAppearanceID = 0

    /// 光の半径の最大。影の余白(`UsageGuidePlacement.shadowInsets`)に収まる大きさ。
    private static let maxGlowRadius: CGFloat = 12
    /// 光の点滅の周期。
    private static let blinkPeriod: Duration = .milliseconds(800)
    /// 気づかれないときの、光の点滅の間隔。
    private static let idleBlinkInterval: Duration = .seconds(8)

    /// 本体の外側の余白。置き場所の計算と同じ関数から取る(しっぽの向きによる余白の違いを含む)。
    private var insets: UsageGuidePlacement.EdgeInsets { UsageGuidePlacement.insets(tail: display.tail?.direction) }

    var body: some View {
        Group {
            if let step = model.usageGuide.step {
                bubble(step: step)
                    .padding(.top, insets.top)
                    .padding(.leading, insets.left)
                    .padding(.trailing, insets.right)
                    .padding(.bottom, insets.bottom)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.locale, AppLanguage.current.screenLocale)
        // キーボードのフォーカス枠を出さない。
        .focusEffectDisabled()
        // 出たとき、手順が変わったときに、目立たせる。案内を待っている間は、間を空けて光らせる。
        .task(id: AttentionTrigger(step: model.usageGuide.step, appearanceID: display.appearanceID)) {
            await playAttention()
        }
    }

    /// 出たときと手順が変わったときの動きを行い、そのあと、待っている間は 8 秒ごとに光を 1 回だけ点滅させる。
    /// 手順が変わったり吹き出しが出直したりすると、この処理ごと取り消され、数え直しになる。
    private func playAttention() async {
        guard model.usageGuide.step != nil else {
            scale = 1
            glowRadius = 0
            return
        }
        let isAppearing = display.appearanceID != handledAppearanceID
        handledAppearanceID = display.appearanceID
        if !display.isObstructed {
            if !reduceMotion {
                var reset = Transaction()
                reset.disablesAnimations = true
                withTransaction(reset) { scale = isAppearing ? 0.9 : 0.96 }
                withAnimation(.spring(duration: 0.4, bounce: 0.35)) { scale = 1 }
            }
            await blink(times: reduceMotion ? 1 : 3)
        } else {
            scale = 1
        }
        guard !reduceMotion else { return }
        while !Task.isCancelled {
            try? await Task.sleep(for: Self.idleBlinkInterval)
            guard !Task.isCancelled else { return }
            if !display.isObstructed { await blink(times: 1) }
        }
    }

    /// 光を、半径 0 → 最大 → 0 で、決まった周期で times 回点滅させる。
    private func blink(times: Int) async {
        let half = Self.blinkPeriod / 2
        for _ in 0..<times {
            withAnimation(.easeInOut(duration: 0.4)) { glowRadius = Self.maxGlowRadius }
            try? await Task.sleep(for: half)
            withAnimation(.easeInOut(duration: 0.4)) { glowRadius = 0 }
            try? await Task.sleep(for: half)
            if Task.isCancelled { break }
        }
        // 取り消されたときも、光を残さない。
        var reset = Transaction()
        reset.disablesAnimations = true
        withTransaction(reset) { glowRadius = 0 }
    }

    private func bubble(step: UsageGuideStep) -> some View {
        let content = UsageGuideText.content(
            step: step, showsRevertNote: model.usageGuide.showsRevertNote, hotKey: model.registeredHotKey
        )
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                StepIcon(step: step)
                Text(content.heading)
                    .font(.system(size: 13, weight: .semibold))
            }
            Text(content.body)
                .font(.system(size: 13))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            if !content.keyCaps.isEmpty {
                HStack(spacing: 4) {
                    ForEach(Array(content.keyCaps.enumerated()), id: \.offset) { _, cap in
                        Text(cap)
                            .font(.system(size: 12))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .overlay {
                                RoundedRectangle(cornerRadius: 5).strokeBorder(Color.primary.opacity(0.3), lineWidth: 1)
                            }
                    }
                }
                // 文を読まない人への手がかり。文にも同じことを書いてあるので、読み上げには含めない。
                .accessibilityHidden(true)
            }
            if !content.bullets.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(content.bullets.enumerated()), id: \.offset) { _, bullet in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(verbatim: "•")
                            Text(bullet)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .font(.system(size: 13))
                    }
                }
            }
            if let note = content.note {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "arrow.uturn.backward.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(.orange)
                    Text(note)
                        .font(.system(size: 12))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
            }
            footer(step: step, number: content.number)
        }
        .padding(14)
        .frame(width: UsageGuidePlacement.bodyWidth, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            // 地は、窓の地の上にアクセントカラーを 10% 重ねる。縁と光はアクセントカラー。
            BubbleShape(tail: display.tail)
                .fill(Color(nsColor: .windowBackgroundColor).opacity(0.96))
                .overlay {
                    BubbleShape(tail: display.tail).fill(Color.accentColor.opacity(0.10))
                }
                .overlay {
                    BubbleShape(tail: display.tail).stroke(Color.accentColor, lineWidth: 1.5)
                }
                .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                .shadow(
                    color: Color.accentColor.opacity(0.9 * glowRadius / Self.maxGlowRadius),
                    radius: glowRadius
                )
        }
        .scaleEffect(scale)
        .onGeometryChange(for: CGSize.self, of: { $0.size }, action: onBodySizeChange)
        .accessibilityElement(children: .contain)
    }

    private func footer(step: UsageGuideStep, number: String?) -> some View {
        HStack {
            if let number {
                Text(number)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if step == .done {
                Button(UsageGuideText.closeTitle) { model.closeUsageGuide() }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            } else {
                Button(UsageGuideText.skipTitle) { model.skipUsageGuide() }
                    .controlSize(.small)
            }
        }
    }
}

/// 見出しの左の絵。
private struct StepIcon: View {
    let step: UsageGuideStep

    /// 手順 4 の絵(ピンのボタンと同じ見た目)の直径。
    static let pinSize: CGFloat = 16

    var body: some View {
        switch step {
        case .bringToFront:
            symbol("macwindow.on.rectangle")
        case .resize:
            symbol("arrow.up.left.and.arrow.down.right")
        case .move:
            symbol("arrow.up.and.down.and.arrow.left.and.right")
        case .pin:
            // ピンのボタンと同じ絵。
            Circle()
                .fill(Color.accentColor)
                .frame(width: StepIcon.pinSize, height: StepIcon.pinSize)
                .overlay {
                    Image(systemName: "pin.fill")
                        .font(.system(size: StepIcon.pinSize / 2, weight: .bold))
                        .foregroundStyle(.white)
                }
        case .done:
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14))
                .foregroundStyle(.green)
        }
    }

    private func symbol(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 14))
            .foregroundStyle(Color.accentColor)
    }
}

/// 角丸 12pt の吹き出し。tail があるときは、上の辺から上向き(または下の辺から下向き)に、高さ 8pt のしっぽを出す(範囲の外に描く)。
private struct BubbleShape: Shape {
    let tail: UsageGuidePlacement.Tail?

    func path(in rect: CGRect) -> Path {
        let radius = UsageGuidePlacement.cornerRadius
        let halfWidth = UsageGuidePlacement.tailHalfWidth
        let height = UsageGuidePlacement.tailHeight
        var path = Path()
        let top = rect.minY, bottom = rect.maxY, left = rect.minX, right = rect.maxX
        // 角の丸みにかからない範囲に収める(計算と同じ値)。
        var tailCenter: CGFloat?
        if let tail {
            let inset = UsageGuidePlacement.tailEdgeInset
            tailCenter = left + min(max(tail.x, inset), rect.width - inset)
        }
        path.move(to: CGPoint(x: left + radius, y: top))
        if let x = tailCenter, tail?.direction == .up {
            path.addLine(to: CGPoint(x: x - halfWidth, y: top))
            path.addLine(to: CGPoint(x: x, y: top - height))
            path.addLine(to: CGPoint(x: x + halfWidth, y: top))
        }
        path.addLine(to: CGPoint(x: right - radius, y: top))
        path.addArc(tangent1End: CGPoint(x: right, y: top), tangent2End: CGPoint(x: right, y: top + radius), radius: radius)
        path.addLine(to: CGPoint(x: right, y: bottom - radius))
        path.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right - radius, y: bottom), radius: radius)
        if let x = tailCenter, tail?.direction == .down {
            path.addLine(to: CGPoint(x: x + halfWidth, y: bottom))
            path.addLine(to: CGPoint(x: x, y: bottom + height))
            path.addLine(to: CGPoint(x: x - halfWidth, y: bottom))
        }
        path.addLine(to: CGPoint(x: left + radius, y: bottom))
        path.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: bottom - radius), radius: radius)
        path.addLine(to: CGPoint(x: left, y: top + radius))
        path.addArc(tangent1End: CGPoint(x: left, y: top), tangent2End: CGPoint(x: left + radius, y: top), radius: radius)
        path.closeSubpath()
        return path
    }
}
