import CoreGraphics
import Foundation

/// 最前面表示中のウインドウの枠の変化が、使う人の操作によるものかを判定する(画面を使わない)。
/// ウインドウ管理のアプリ(BetterTouchTool など)は、アクセシビリティの機能で枠を変える。
/// その変化も使う人の操作として数えるため、アプリ自身の変化と OS の変化を除いた残りを使う人の操作とする。
enum FrameChangeOrigin {
    /// モニターの構成の変化の通知から、この時間(秒)の間に届いた枠の変化は OS の変化とする。
    /// OS がモニターのつなぎ直しの後、少し遅れてウインドウを戻すことがあるため、長めにとる。
    static let screenChangeWindow: TimeInterval = 3

    /// モニターの構成。各モニターの表示番号と枠を、先頭(メインディスプレイ)から並べたもの。
    struct ScreenLayout: Equatable {
        struct Item: Equatable {
            let displayID: Int
            let frame: CGRect
        }

        var items: [Item]

        init(items: [Item]) {
            self.items = items
        }

        init(screens: [WindowPlacement.Screen]) {
            items = screens.map { Item(displayID: $0.displayID, frame: $0.frame) }
        }
    }

    /// 枠の変化が使う人の操作か。
    /// - Parameters:
    ///   - isLiveResizing: OS の端のサイズ変更(ライブリサイズ)の途中か。
    ///   - isOwnChange: このアプリのコードが枠を変えている間か。
    ///   - screensChanged: 通知の時点のモニターの構成が、前に覚えた構成と違うか。
    ///   - sinceScreenChange: モニターの構成の変化の通知を受けてからの秒数。受けていなければ nil。
    static func isUserChange(
        isLiveResizing: Bool,
        isOwnChange: Bool,
        screensChanged: Bool,
        sinceScreenChange: TimeInterval?
    ) -> Bool {
        if isLiveResizing { return true }
        if isOwnChange || screensChanged { return false }
        if let sinceScreenChange, sinceScreenChange <= screenChangeWindow { return false }
        return true
    }
}

/// 枠の変化の通知を受けるときの状態(画面を使わない)。
/// アプリ自身の枠の変更の入れ子と、覚えているモニターの構成、構成の変化の通知を受けた時刻を持つ。
struct FrameChangeTracker {
    /// このアプリのコードが枠を変えている間は 0 より大きい(入れ子になりうるので数える)。
    private(set) var ownChangeDepth = 0
    /// 前に覚えたモニターの構成。
    private(set) var screenLayout: FrameChangeOrigin.ScreenLayout
    /// モニターの構成の変化の通知を受けた時刻(`ProcessInfo.systemUptime`)。受けていなければ nil。
    private(set) var lastScreenChangeUptime: TimeInterval?

    init(screenLayout: FrameChangeOrigin.ScreenLayout) {
        self.screenLayout = screenLayout
    }

    /// このアプリのコードが枠を変えている間か。
    var isOwnChange: Bool { ownChangeDepth > 0 }

    /// アプリ自身の枠の変更を始める。入れ子にできる。
    mutating func beginOwnChange() {
        ownChangeDepth += 1
    }

    /// アプリ自身の枠の変更を終える。始めた数より多く呼んでも、0 より小さくならない。
    mutating func endOwnChange() {
        ownChangeDepth = max(0, ownChangeDepth - 1)
    }

    /// モニターの構成の変化の通知を受けた。構成を覚え直し、時刻を残す。
    mutating func screenParametersDidChange(layout: FrameChangeOrigin.ScreenLayout, uptime: TimeInterval) {
        screenLayout = layout
        lastScreenChangeUptime = uptime
    }

    /// 枠の変化の通知を受けた。通知の時点のモニターの構成が前に覚えた構成と違えば、覚え直して OS の変化とする。
    /// 使う人の操作なら true。
    mutating func isUserChange(isLiveResizing: Bool, layout: FrameChangeOrigin.ScreenLayout, uptime: TimeInterval) -> Bool {
        let screensChanged = layout != screenLayout
        screenLayout = layout
        return FrameChangeOrigin.isUserChange(
            isLiveResizing: isLiveResizing,
            isOwnChange: isOwnChange,
            screensChanged: screensChanged,
            sinceScreenChange: lastScreenChangeUptime.map { uptime - $0 }
        )
    }
}
