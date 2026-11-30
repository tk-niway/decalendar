import AppKit
import SwiftUI

/// デスクトップのウインドウ全体。左にサブカレンダー、右にメインカレンダーを並べる。
struct RootView: View {
    let model: AppModel

    static let outerPadding: CGFloat = 16
    static let gap: CGFloat = 16

    /// 移動のドラッグ開始時のウインドウの枠とマウスの位置。
    @State private var moveStart: (frame: NSRect, mouse: NSPoint)?

    var body: some View {
        VStack(spacing: 0) {
            // 前面表示中は、ウインドウらしく見せるためにタイトルバーを付ける。
            if model.isPeeking {
                PeekTitleBar(model: model)
                    .transition(.opacity)
            }
            HStack(alignment: .top, spacing: Self.gap) {
                SidebarView(model: model)
                    .frame(width: model.settings.sidebarWidth)
                MainCalendarView(model: model)
            }
            .padding(Self.outerPadding)
        }
        // 前面表示中は、全体をウインドウ風の背景(縁取りと影付き)で囲み、壁紙表示との違いをはっきりさせる。
        .background {
            if model.isPeeking {
                PeekWindowBackground()
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.18), value: model.isPeeking)
        .environment(\.fontScale, model.settings.fontScale)
        .environment(\.panelOpacity, model.settings.backgroundOpacity)
        // キーボードのフォーカス枠を出さない。
        .focusEffectDisabled()
        // 中身がウインドウより大きくなっても、ウインドウの大きさを超えて配置しない。
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        // 配置調整モード中だけ、ボタン以外の場所をドラッグしてウインドウを動かせる。
        .contentShape(Rectangle())
        .gesture(moveGesture, including: model.isAdjusting ? .all : .subviews)
        // 月送りのボタンの位置を、ボタン用の小さなウインドウに伝える。
        .onPreferenceChange(FloatingControlFramesKey.self) { anchors in
            model.setFloatingControlAnchors(anchors)
        }
        // 予定のポップオーバーの位置の基準を、ポップオーバーの管理に伝える。
        .onPreferenceChange(PopoverAnchorFramesKey.self) { rects in
            model.setPopoverAnchorRects(rects)
        }
        // 配置調整用のハンドルは、ウインドウ移動のドラッグと競合しないように最前面の層に置く。
        .overlay {
            if model.isAdjusting {
                AdjustingOverlay(model: model)
            }
        }
        // タイトルバーの領域も含めてウインドウ全体に広げ、見えている枠とウインドウの端をそろえる。
        .ignoresSafeArea()
    }

    /// ウインドウを移動するドラッグ。ウインドウ自体が動くため、スクリーン上のマウス位置で計算する。
    private var moveGesture: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { _ in
                let mouse = NSEvent.mouseLocation
                let start = moveStart ?? (model.windowFrame, mouse)
                moveStart = start
                var frame = start.frame
                frame.origin.x += mouse.x - start.mouse.x
                frame.origin.y += mouse.y - start.mouse.y
                model.setWindowFrame(frame)
            }
            .onEnded { _ in moveStart = nil }
    }
}

/// 前面表示中のウインドウ風の背景。不透明に近い背景、縁取り、影を付ける。
private struct PeekWindowBackground: View {
    private let shape = RoundedRectangle(cornerRadius: 14)

    var body: some View {
        shape
            .fill(Color(nsColor: .windowBackgroundColor).opacity(0.94))
            .overlay {
                shape.strokeBorder(Color.primary.opacity(0.15), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
            // 影が見えるように、ウインドウの端から少し内側に描く。
            .padding(6)
    }
}

/// 前面表示中のタイトルバー。閉じるボタンと、壁紙に戻す方法の案内を表示する。
private struct PeekTitleBar: View {
    let model: AppModel

    @State private var isHoveringClose = false

    var body: some View {
        HStack(spacing: 10) {
            Button {
                model.finishInteraction()
            } label: {
                Circle()
                    .fill(Color(nsColor: .systemRed))
                    .frame(width: 12, height: 12)
                    .overlay {
                        if isHoveringClose {
                            Image(systemName: "xmark")
                                .font(.system(size: 7, weight: .bold))
                                .foregroundStyle(.black.opacity(0.6))
                        }
                    }
            }
            .buttonStyle(.plain)
            .onHover { isHoveringClose = $0 }
            .help("壁紙に戻す")

            Text("decalendar")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.secondary)

            Spacer()

            Text(hint)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)

            Button {
                model.openNewEventForToday()
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help("新規予定(⌘N)")
            .disabled(!model.canCreateEvent)
            .popoverAnchor(.plusButton)
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .frame(height: 36)
    }

    private var hint: String {
        if let hotKey = model.settings.hotKey {
            return "\(hotKey.displayString) または Esc で壁紙に戻る"
        }
        return "Esc で壁紙に戻る"
    }
}

/// 配置調整モード中であることを示す枠、リサイズ用のハンドル、幅の仕切り、案内。
private struct AdjustingOverlay: View {
    let model: AppModel

    var body: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 24)
                .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [10, 6]))
                .allowsHitTesting(false)

            ResizeHandles(model: model)

            SidebarSplitter(model: model)

            // 見出しやボタンと重ならないように、案内は下部に表示する。
            HStack(spacing: 12) {
                Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                Text("配置を調整中:ドラッグで移動、端や仕切りをドラッグでサイズ変更(Esc キーで終了)")
                Button("完了") { model.finishInteraction() }
                    .buttonStyle(.glassProminent)
            }
            .font(.callout)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: .capsule)
            .padding(.bottom, 28)
        }
    }
}

/// サブカレンダーとメインカレンダーの間の仕切り。ドラッグしてサブカレンダーの幅を変える。
private struct SidebarSplitter: View {
    let model: AppModel

    /// ドラッグ開始時の幅とマウスの位置。
    @State private var dragStart: (width: Double, mouseX: CGFloat)?
    @State private var isHovering = false

    var body: some View {
        GeometryReader { geometry in
            let padding = RootView.outerPadding
            let centerX = padding + model.settings.sidebarWidth + RootView.gap / 2

            ZStack {
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())

                Capsule()
                    .fill(Color.accentColor)
                    .stroke(Color.white, lineWidth: 2)
                    .frame(width: 8, height: 64)
                    .scaleEffect(isHovering || dragStart != nil ? 1.25 : 1)
                    .animation(.easeOut(duration: 0.12), value: isHovering || dragStart != nil)
            }
            .frame(width: RootView.gap, height: max(geometry.size.height - padding * 2 - 160, 64))
            .position(x: centerX, y: geometry.size.height / 2)
            .pointerStyle(.columnResize)
            .onHover { isHovering = $0 }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        // 仕切り自体が動くため、ビュー座標ではなくスクリーン上のマウス位置を使う。
                        let mouseX = NSEvent.mouseLocation.x
                        let start = dragStart ?? (model.settings.sidebarWidth, mouseX)
                        dragStart = start
                        model.settings.sidebarWidth = clampedWidth(start.width + Double(mouseX - start.mouseX))
                    }
                    .onEnded { _ in dragStart = nil }
            )
        }
    }

    /// サブカレンダーの幅を、設定の範囲内かつメインカレンダーの幅を確保できる範囲に収める。
    private func clampedWidth(_ width: Double) -> Double {
        let range = AppSettings.sidebarWidthRange
        let mainMinimum = 360.0
        let available = model.windowFrame.width - RootView.outerPadding * 2 - RootView.gap - mainMinimum
        let upper = max(range.lowerBound, min(range.upperBound, available))
        return min(max(width, range.lowerBound), upper)
    }
}
