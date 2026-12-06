import AppKit
import SwiftUI

/// デスクトップのウインドウ全体。左にサブカレンダー、右にメインカレンダーを並べる。
struct RootView: View {
    let model: AppModel

    static let outerPadding: CGFloat = 16
    static let gap: CGFloat = 16

    var body: some View {
        VStack(spacing: 0) {
            // 前面表示中は、タイトルバーの高さだけ場所を空ける。タイトルバーの中身は、つかむ場所と一緒に重ねる層(PeekChrome)に置く。
            if model.isPeeking {
                Color.clear.frame(height: PeekTitleBar.height)
            }
            HStack(alignment: .top, spacing: Self.gap) {
                SidebarView(model: model)
                    .frame(width: model.sidebarWidth)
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
        .environment(\.locale, AppLanguage.current.screenLocale)
        // キーボードのフォーカス枠を出さない。
        .focusEffectDisabled()
        // 中身がウインドウより大きくなっても、ウインドウの大きさを超えて配置しない。
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        // タイトルバーとつかむ場所。ウインドウの大きさに合わせて置く(中身がウインドウより高くなっても、下の辺・隅・仕切りはウインドウの中に収まる)。
        // 「+」の位置の基準も、下の onPreferenceChange に届ける。
        .overlay {
            if model.isPeeking {
                PeekChrome(model: model)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.18), value: model.isPeeking)
        // 月送りのボタンの位置を、ボタン用の小さなウインドウに伝える。
        .onPreferenceChange(FloatingControlFramesKey.self) { anchors in
            model.setFloatingControlAnchors(anchors)
        }
        // 壁紙表示のボタンの表示・非表示の設定が変わったことを、ウインドウの管理に伝える。
        .onChange(of: model.settings.showDesktopButtons) {
            model.syncDesktopButtons()
        }
        // 予定のポップオーバーの位置の基準を、ポップオーバーの管理に伝える。
        .onPreferenceChange(PopoverAnchorFramesKey.self) { rects in
            model.setPopoverAnchorRects(rects)
        }
        // タイトルバーの領域も含めてウインドウ全体に広げ、見えている枠とウインドウの端をそろえる。
        .ignoresSafeArea()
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

/// 最前面表示中に重ねる、タイトルバーとつかむ場所。
/// 手前から順に、タイトルバーのボタン、端と隅、仕切り、タイトルバーの帯のドラッグ(ZStack は後に書いたものが手前になる)。
private struct PeekChrome: View {
    let model: AppModel

    var body: some View {
        ZStack(alignment: .top) {
            TitleBarDragArea(model: model)
            SidebarSplitter(model: model)
            ResizeHandles(model: model)
            PeekTitleBar(model: model)
                .frame(maxHeight: .infinity, alignment: .top)
        }
    }
}

/// タイトルバーの帯(ウインドウの上端からパネルの上端まで)。ドラッグでウインドウを動かす。
/// OS のタイトルバーのドラッグは止めてあるため、ここで枠を計算して動かす。ボタンより奥の層に置くので、ボタンの上ではボタンが受け取る。
private struct TitleBarDragArea: View {
    let model: AppModel

    /// ドラッグ開始時のウインドウの枠とマウスの位置。
    @State private var moveStart: (frame: NSRect, mouse: NSPoint)?

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .frame(maxWidth: .infinity)
            .frame(height: PeekTitleBar.height + RootView.outerPadding)
            .gesture(moveGesture)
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
            .onEnded { _ in
                moveStart = nil
                model.layoutDragDidEnd()
            }
    }
}

/// 前面表示中のタイトルバー。閉じるボタンと、壁紙に戻す方法の案内を表示する。
/// 配置を変えたときは、「この配置で壁紙に戻す」ボタンをアプリ名の右に出す。
private struct PeekTitleBar: View {
    let model: AppModel

    /// タイトルバーの高さ。
    static let height = PeekTitleBarMetrics.height

    @State private var isHoveringClose = false

    var body: some View {
        HStack(spacing: PeekTitleBarMetrics.closeToNameSpacing) {
            Button {
                model.finishInteraction()
            } label: {
                Circle()
                    .fill(Color(nsColor: .systemRed))
                    .frame(width: PeekTitleBarMetrics.closeButtonDiameter, height: PeekTitleBarMetrics.closeButtonDiameter)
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
            .help(model.isPeekLayoutChanged ? String(localized: "元の配置で壁紙に戻す") : String(localized: "壁紙に戻す"))

            // アプリ名と、その右のピンのボタン。ピンは配置を変えたときだけ出る(出ていないときは場所を取らない)。
            HStack(spacing: PeekTitleBarMetrics.nameToPinSpacing) {
                Text(verbatim: PeekTitleBarMetrics.appName)
                    .font(.system(size: PeekTitleBarMetrics.nameFontSize, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .allowsHitTesting(false)

                if model.isPeekLayoutChanged {
                    KeepLayoutButton(model: model)
                        .transition(.scale(scale: 0.3).combined(with: .opacity))
                }
            }

            Spacer()

            Text(hint)
                .font(.system(size: 11))
                .lineLimit(1)
                .foregroundStyle(.secondary)
                .allowsHitTesting(false)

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
        .animation(.spring(duration: 0.35, bounce: 0.4), value: model.isPeekLayoutChanged)
        .padding(.horizontal, PeekTitleBarMetrics.horizontalPadding)
        .padding(.top, PeekTitleBarMetrics.topPadding)
        .frame(height: Self.height)
    }

    private var hint: String {
        PeekLayout.hint(hotKey: model.settings.hotKey?.displayString, isChanged: model.isPeekLayoutChanged)
    }
}

/// 「この配置で壁紙に戻す」ボタン。アプリ名の右の、アクセントカラーの丸。
/// 押すと、今の位置・サイズ・モニター・幅を保存して壁紙に戻る。出た直後に、丸の周りの輪を 1 回だけ広げる。
/// 使い方の案内の手順 4(ピンを指している間)は、輪を 1.5 秒ごとに繰り返し広げる。
private struct KeepLayoutButton: View {
    let model: AppModel

    @State private var isRingExpanded = false

    var body: some View {
        Button {
            model.finishInteractionKeepingLayout()
        } label: {
            Circle()
                .fill(Color.accentColor)
                .frame(width: PeekTitleBarMetrics.pinDiameter, height: PeekTitleBarMetrics.pinDiameter)
                .overlay {
                    Image(systemName: "pin.fill")
                        .font(.system(size: PeekTitleBarMetrics.pinSymbolSize, weight: .bold))
                        .foregroundStyle(.white)
                }
        }
        .buttonStyle(.plain)
        .background {
            Circle()
                .stroke(Color.accentColor, lineWidth: 2)
                .scaleEffect(isRingExpanded ? 2 : 1)
                .opacity(isRingExpanded ? 0 : 0.8)
                .allowsHitTesting(false)
        }
        .help("この配置で壁紙に戻す")
        .onAppear {
            withAnimation(.easeOut(duration: 0.7)) { isRingExpanded = true }
        }
        .task(id: model.usageGuide.step == .pin) {
            guard model.usageGuide.step == .pin else { return }
            while !Task.isCancelled {
                // 輪を元の大きさに戻してから、広げ直す。
                var reset = Transaction()
                reset.disablesAnimations = true
                withTransaction(reset) { isRingExpanded = false }
                try? await Task.sleep(for: .milliseconds(50))
                withAnimation(.easeOut(duration: 0.7)) { isRingExpanded = true }
                try? await Task.sleep(for: .milliseconds(1450))
            }
        }
    }
}

/// サブカレンダーとメインカレンダーの間の仕切り。ドラッグしてサブカレンダーの幅(仮の幅)を変える。
/// ふだんは何も描かず、マウスを乗せている間とドラッグ中だけ、縦の線を出す。
private struct SidebarSplitter: View {
    let model: AppModel

    /// ドラッグ開始時の幅とマウスの位置。
    @State private var dragStart: (width: Double, mouseX: CGFloat)?
    @State private var isHovering = false

    var body: some View {
        GeometryReader { geometry in
            let padding = RootView.outerPadding
            let centerX = padding + model.sidebarWidth + RootView.gap / 2
            // パネルの上端から下端まで。
            let top = PeekTitleBar.height + padding
            let bottom = geometry.size.height - padding
            let isActive = isHovering || dragStart != nil

            ZStack {
                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())

                Capsule()
                    .fill(Color.accentColor.opacity(0.8))
                    .frame(width: 2)
                    .opacity(isActive ? 1 : 0)
                    .animation(.easeOut(duration: 0.12), value: isActive)
                    .allowsHitTesting(false)
            }
            .frame(width: RootView.gap, height: max(bottom - top, 0))
            // マウスの判定が仕切りの 16pt だけになるように、位置を決める前に付ける。
            .pointerStyle(.columnResize)
            .onHover { isHovering = $0 }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        // 仕切り自体が動くため、ビュー座標ではなくスクリーン上のマウス位置を使う。
                        let mouseX = NSEvent.mouseLocation.x
                        let start = dragStart ?? (model.sidebarWidth, mouseX)
                        dragStart = start
                        model.setSidebarWidth(start.width + Double(mouseX - start.mouseX))
                    }
                    .onEnded { _ in
                        dragStart = nil
                        model.layoutDragDidEnd()
                    }
            )
            .position(x: centerX, y: (top + bottom) / 2)
        }
    }
}
