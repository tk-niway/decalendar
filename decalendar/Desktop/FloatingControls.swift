import AppKit
import SwiftUI

/// 別ウインドウに浮かせて表示するボタン。
enum FloatingControlID: CaseIterable, Hashable {
    case main
    case mini
    case viewMode
}

// MARK: - 配置の基準(カレンダー本体側)

/// カレンダー本体の中での、各ボタンの位置と大きさ(ウインドウ座標、左上原点)。
struct FloatingControlFramesKey: PreferenceKey {
    static let defaultValue: [FloatingControlID: CGRect] = [:]

    static func reduce(value: inout [FloatingControlID: CGRect], nextValue: () -> [FloatingControlID: CGRect]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// カレンダー本体に置いたボタンを配置の基準にする。
    /// 通常時は本体のボタンを透明にして場所だけ取り、同じ位置に別ウインドウのボタンを重ねる(ボタンを表示しない設定のときは重ねない)。
    /// 最前面表示中は本体のボタンをそのまま表示して使う。
    func floatingControlAnchor(_ id: FloatingControlID, isPeeking: Bool) -> some View {
        self
            .opacity(isPeeking ? 1 : 0)
            .allowsHitTesting(isPeeking)
            .background {
                GeometryReader { geometry in
                    Color.clear.preference(key: FloatingControlFramesKey.self, value: [id: geometry.frame(in: .global)])
                }
            }
    }
}

// MARK: - ボタン用の小さなウインドウ

/// ボタン用のウインドウ。クリックしてもアプリを前面に出さず、キーボード入力も奪わない。
private final class FloatingControlPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// 背面のウインドウでも、1 回のクリックでボタンが反応するようにする。
private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 月送りのボタンを、カレンダー本体とは別の小さなウインドウに表示する。
///
/// カレンダー本体はデスクトップのアイコンより下にあり、Finder のアイコン用の層にクリックを取られる。
/// ボタンだけをアイコンより上の小さなウインドウにすることで、本体はアイコンの下のまま、
/// ボタンだけを常にクリックできるようにする(隠れるのはボタンの真下のアイコンだけ)。
final class FloatingControlsController {
    /// ボタンの周りの余白。文字の影が切れないようにする。
    static let margin: CGFloat = 4
    /// デスクトップのアイコンのすぐ上のレベル。
    private static let level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)

    private var panels: [FloatingControlID: FloatingControlPanel] = [:]
    private var anchors: [FloatingControlID: CGRect] = [:]
    private var isVisible = true
    /// 壁紙表示でボタンを出すか(設定)。最前面表示中は、この値に関係なく本体のボタンを使う。
    private var showsInDesktop: Bool

    init(model: AppModel) {
        showsInDesktop = model.settings.showDesktopButtons
        for id in FloatingControlID.allCases {
            let panel = FloatingControlPanel(
                contentRect: .zero,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.hidesOnDeactivate = false
            panel.isReleasedWhenClosed = false
            panel.level = Self.level
            panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]

            let hostingView = FirstMouseHostingView(rootView: FloatingControlView(model: model, id: id))
            hostingView.sizingOptions = []
            panel.contentView = hostingView
            panels[id] = panel
        }
    }

    /// カレンダー本体の中のボタンの位置を受け取る。
    func setAnchors(_ anchors: [FloatingControlID: CGRect], windowFrame: NSRect) {
        self.anchors = anchors
        layout(in: windowFrame)
    }

    /// 壁紙表示のときに出す(最前面表示中は隠し、本体のボタンを使う)。実際に出すかは `showsInDesktop` も合わせて決める。
    func setVisible(_ visible: Bool, windowFrame: NSRect) {
        isVisible = visible
        layout(in: windowFrame)
    }

    /// 壁紙表示でボタンを出すかを変える。
    func setShowsInDesktop(_ shows: Bool, windowFrame: NSRect) {
        showsInDesktop = shows
        layout(in: windowFrame)
    }

    /// カレンダー本体の位置に合わせて、各ボタンのウインドウを重ねる。
    func layout(in windowFrame: NSRect) {
        for (id, panel) in panels {
            guard isVisible, showsInDesktop, let anchor = anchors[id], anchor.width > 0, anchor.height > 0 else {
                panel.orderOut(nil)
                continue
            }
            // ウインドウ座標(左上原点)からスクリーン座標(左下原点)に変換する。
            let frame = NSRect(
                x: windowFrame.minX + anchor.minX,
                y: windowFrame.maxY - anchor.maxY,
                width: anchor.width,
                height: anchor.height
            ).insetBy(dx: -Self.margin, dy: -Self.margin)
            if panel.frame != frame {
                panel.setFrame(frame, display: true)
            }
            if !panel.isVisible {
                panel.orderFrontRegardless()
            }
        }
    }
}

/// ボタン用のウインドウの中身。カレンダー本体と同じ設定(文字の大きさ、背景の不透明度)で同じボタンを描く。
private struct FloatingControlView: View {
    let model: AppModel
    let id: FloatingControlID

    var body: some View {
        let opacity = model.settings.backgroundOpacity
        Group {
            switch id {
            case .main: MainNavigationButtons(model: model)
            case .mini: MiniNavigationButtons(model: model)
            case .viewMode: MainViewModeToggle(model: model)
            }
        }
        // パネル背景と同じく、背景が薄いときは文字に影を付ける。
        .shadow(color: .black.opacity(0.6 * (1 - opacity)), radius: 2, y: 1)
        .environment(\.fontScale, model.settings.fontScale)
        .environment(\.panelOpacity, opacity)
        .environment(\.locale, AppLanguage.current.screenLocale)
        .focusEffectDisabled()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
