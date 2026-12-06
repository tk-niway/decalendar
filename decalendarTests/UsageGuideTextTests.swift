import Foundation
import Testing
@testable import decalendar

/// 使い方の案内の文の選び方(画面なし)。
struct UsageGuideTextTests {
    private let hotKey = HotKeyShortcut.defaultShortcut

    private func content(_ step: UsageGuideStep, note: Bool = false, hotKey: HotKeyShortcut?) -> UsageGuideText.Content {
        UsageGuideText.content(step: step, showsRevertNote: note, hotKey: hotKey)
    }

    // MARK: - 手順 1

    @Test("手順 1: ホットキーがあれば、その表示名を含む文とキーの絵")
    func bringToFrontWithHotKey() {
        let c = content(.bringToFront, hotKey: hotKey)
        #expect(c.body.contains("⌥⇧Space"))
        #expect(c.keyCaps == ["⌥", "⇧", "Space"])
        #expect(c.note == nil)
        #expect(c.number == "1 / 4")
    }

    @Test("手順 1: ホットキーがなければメニューの文で、キーの絵なし")
    func bringToFrontWithoutHotKey() {
        let c = content(.bringToFront, hotKey: nil)
        #expect(!c.body.contains("⌥⇧Space"))
        #expect(c.keyCaps.isEmpty)
        #expect(c.body != content(.bringToFront, hotKey: hotKey).body)
    }

    @Test("手順 1: 添える文は、戻ったときだけ付く")
    func revertNote() {
        #expect(content(.bringToFront, note: true, hotKey: hotKey).note != nil)
        #expect(content(.bringToFront, note: false, hotKey: hotKey).note == nil)
        // 手順 1 以外には付けない。
        #expect(content(.resize, note: true, hotKey: hotKey).note == nil)
    }

    // MARK: - 番号と手順 5

    @Test("手順 2〜4 の番号が n / 4。手順 1 を含め、手順 5 には番号がない")
    func numbers() {
        for step in [UsageGuideStep.bringToFront, .resize, .move, .pin] {
            #expect(content(step, hotKey: hotKey).number == "\(step.rawValue) / 4")
        }
        #expect(content(.done, hotKey: hotKey).number == nil)
    }

    @Test("手順 2〜4 は、見出しと本文があり、箇条書きとキーの絵がない")
    func middleSteps() {
        for step in [UsageGuideStep.resize, .move, .pin] {
            let c = content(step, hotKey: hotKey)
            #expect(!c.heading.isEmpty)
            #expect(!c.body.isEmpty)
            #expect(c.bullets.isEmpty)
            #expect(c.keyCaps.isEmpty)
        }
    }

    @Test("手順 5: 箇条書き 2 つ。1 つ目はホットキーの有無で変わる")
    func doneBullets() {
        let with = content(.done, hotKey: hotKey)
        let without = content(.done, hotKey: nil)
        #expect(with.bullets.count == 2)
        #expect(without.bullets.count == 2)
        #expect(with.bullets[0].contains("⌥⇧Space"))
        #expect(!without.bullets[0].contains("⌥⇧Space"))
        #expect(with.bullets[0] != without.bullets[0])
        #expect(with.bullets[1] == without.bullets[1])
        #expect(with.keyCaps.isEmpty)
    }

    @Test("キーの絵: 修飾キーと残りに分ける")
    func keyCaps() {
        #expect(UsageGuideText.keyCaps(of: "⌥⇧Space") == ["⌥", "⇧", "Space"])
        #expect(UsageGuideText.keyCaps(of: "⌃⌘C") == ["⌃", "⌘", "C"])
        #expect(UsageGuideText.keyCaps(of: "⌘⌫") == ["⌘", "⌫"])
        #expect(UsageGuideText.keyCaps(of: "F5") == ["F5"])
    }

    // MARK: - 文の中のメニュー名(カタログの 4 言語)

    private static let languages = ["ja", "en", "zh-Hans", "zh-Hant"]

    private static func translations() throws -> [String: [String: String]] {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let data = try Data(contentsOf: root.appendingPathComponent("decalendar/Localizable.xcstrings"))
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let strings = try #require(object["strings"] as? [String: Any])
        var result: [String: [String: String]] = [:]
        for (key, value) in strings {
            let localizations = (value as? [String: Any])?["localizations"] as? [String: Any] ?? [:]
            for (language, localization) in localizations {
                let unit = (localization as? [String: Any])?["stringUnit"] as? [String: Any]
                if let text = unit?["value"] as? String { result[key, default: [:]][language] = text }
            }
        }
        return result
    }

    /// 文の中の「 」や “ ” の引用符を除いた、メニューの名前の訳。
    private static func menuName(_ table: [String: [String: String]], _ key: String, _ language: String) throws -> String {
        try #require(table[key]?[language], "\(key) [\(language)]")
    }

    @Test("文の中のメニュー名が、メニューの項目の訳と同じ(4 言語)", arguments: languages)
    func menuNamesMatchMenuItems(language: String) throws {
        let table = try Self.translations()
        let again = try Self.menuName(table, "使い方…", language)
        let bringToFront = try Self.menuName(table, "最前面に表示", language)
        let guideAgain = try Self.menuName(table, "もう一度見るには、メニューバーの「使い方…」を選びます。", language)
        #expect(guideAgain.contains(again), "\(guideAgain) に \(again)")
        for key in [
            "メニューバーの decalendar のアイコンから「最前面に表示」を選ぶと、カレンダーが最前面に出て、操作できるようになります。",
            "メニューバーの「最前面に表示」で、いつでも動かせます。",
        ] {
            let text = try Self.menuName(table, key, language)
            #expect(text.contains(bringToFront), "\(text) に \(bringToFront)")
        }
    }
}
