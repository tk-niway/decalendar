import Foundation

/// 使い方の案内の文。手順ごとに、見出し、本文、添える文などを選ぶ。画面を使わない。
enum UsageGuideText {
    /// 吹き出しに出す文。
    struct Content: Equatable {
        /// 見出し。
        let heading: String
        /// 本文。
        let body: String
        /// 本文に添える文(手順 1 に戻ったとき)。
        let note: String?
        /// 箇条書き(手順 5)。
        let bullets: [String]
        /// 「2 / 4」の形の番号。手順 5 は nil。
        let number: String?
        /// キーの絵に並べるキー(例: ⌥ ⇧ Space)。出さないときは空。
        let keyCaps: [String]
    }

    /// 案内の手順の数(手順 5 の終わりは数えない)。
    static let stepCount = 4

    /// メニューの項目名。
    static var menuTitle: String { String(localized: "使い方…") }

    /// 吹き出しのウインドウのアクセシビリティの名前。
    static var panelName: String { String(localized: "使い方の案内") }

    static var skipTitle: String { String(localized: "スキップ") }
    static var closeTitle: String { String(localized: "閉じる") }

    /// hotKey は、今登録できているホットキー(なければ nil)。
    static func content(step: UsageGuideStep, showsRevertNote: Bool, hotKey: HotKeyShortcut?) -> Content {
        let hotKeyName = hotKey?.displayString
        switch step {
        case .bringToFront:
            return Content(
                heading: String(localized: "カレンダーを最前面に出す"),
                body: bringToFrontBody(hotKeyName),
                note: showsRevertNote
                    ? String(localized: "配置は元に戻りました。変えた配置のまま戻すには、ピンのボタンを押します。") : nil,
                bullets: [],
                number: number(step),
                keyCaps: hotKey.map { keyCaps(of: $0.displayString) } ?? []
            )
        case .resize:
            return Content(
                heading: String(localized: "大きさを変える"),
                body: String(localized: "端か隅をドラッグすると、大きさを変えられます。"),
                note: nil, bullets: [], number: number(step), keyCaps: []
            )
        case .move:
            return Content(
                heading: String(localized: "動かす"),
                body: String(localized: "上の帯(タイトルバー)をドラッグすると、動かせます。"),
                note: nil, bullets: [], number: number(step), keyCaps: []
            )
        case .pin:
            return Content(
                heading: String(localized: "壁紙に固定する"),
                body: String(localized: "ピンのボタンを押すと、この配置のまま壁紙に戻ります。"),
                note: nil, bullets: [], number: number(step), keyCaps: []
            )
        case .done:
            let move = hotKeyName.map { String(localized: "\($0) で最前面に出すと、いつでも動かせます。") }
                ?? String(localized: "メニューバーの「最前面に表示」で、いつでも動かせます。")
            return Content(
                heading: String(localized: "できました"),
                body: String(localized: "カレンダーを壁紙に固定しました。"),
                note: nil,
                bullets: [move, String(localized: "もう一度見るには、メニューバーの「使い方…」を選びます。")],
                number: nil,
                keyCaps: []
            )
        }
    }

    private static func bringToFrontBody(_ hotKeyName: String?) -> String {
        if let hotKeyName {
            return String(localized: "\(hotKeyName) を押すと、カレンダーが最前面に出て、操作できるようになります。")
        }
        return String(localized: "メニューバーの decalendar のアイコンから「最前面に表示」を選ぶと、カレンダーが最前面に出て、操作できるようになります。")
    }

    private static func number(_ step: UsageGuideStep) -> String {
        String(localized: "\(step.rawValue) / 4")
    }

    /// ホットキーの表示名(例: ⌥⇧Space)を、修飾キーと残りに分ける(例: ⌥ ⇧ Space)。
    static func keyCaps(of displayString: String) -> [String] {
        let modifiers: Set<Character> = ["⌃", "⌥", "⇧", "⌘"]
        var caps: [String] = []
        var rest = Substring(displayString)
        while let first = rest.first, modifiers.contains(first) {
            caps.append(String(first))
            rest = rest.dropFirst()
        }
        if !rest.isEmpty { caps.append(String(rest)) }
        return caps
    }
}
