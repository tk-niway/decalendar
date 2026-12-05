import Foundation
import Testing
@testable import decalendar

/// `decalendar-mcp` が文の言語を選ぶ仕組み。設定の読み方は差し替え、本物のドメインは読まない。
struct HelperLanguageTests {
    private func reader(_ value: Any?) -> HelperLanguage.Reader {
        { key in key == LanguageDefaults.displayLanguageKey ? value : nil }
    }

    @Test("設定の値が 4 つのどれかなら、その言語", arguments: AppLanguage.allCases)
    func knownValue(language: AppLanguage) {
        #expect(HelperLanguage.preferenceValue(read: reader(language.code)) == language)
    }

    @Test("値がない、知らない値、文字列でない値は nil", arguments: [nil, "fr", "", "zh", 3] as [Any?])
    func unknownValue(value: Any?) {
        #expect(HelperLanguage.preferenceValue(read: reader(value)) == nil)
    }

    @Test("Bundle は、選んだ言語の .lproj")
    func bundleForLanguage() {
        let bundle = HelperLanguage.messageBundle(read: reader("en"))
        #expect(bundle.bundleURL.lastPathComponent == "en.lproj")
        #expect(MCPMessages.eventNotFound == "予定が見つかりません")
        #expect(MCPMessages.permissionDenied(.create).contains("作成"))
    }

    @Test("値がない、知らない値、.lproj がないときは main")
    func fallbackToMain() {
        #expect(HelperLanguage.messageBundle(read: reader(nil)) == Bundle.main)
        #expect(HelperLanguage.messageBundle(read: reader("fr")) == Bundle.main)
        let noLproj = FileManager.default.temporaryDirectory
        let bundle = Bundle(url: noLproj) ?? .main
        #expect(HelperLanguage.messageBundle(read: reader("en"), main: bundle) == bundle)
    }

    @Test("読み方は呼ぶたびに値を読む(言語が変わると追いつく)")
    func readsEveryTime() {
        final class Box: @unchecked Sendable { var value: String = "ja" }
        let box = Box()
        let read: HelperLanguage.Reader = { _ in box.value }
        #expect(HelperLanguage.messageBundle(read: read).bundleURL.lastPathComponent == "ja.lproj")
        box.value = "zh-Hant"
        #expect(HelperLanguage.messageBundle(read: read).bundleURL.lastPathComponent == "zh-Hant.lproj")
    }

    @Test("文を、選んだ言語の Bundle で引く")
    func messagesPerLanguage() {
        func bundle(_ code: String) -> Bundle { HelperLanguage.messageBundle(read: reader(code)) }
        #expect(MCPMessages.launchFailed(bundle: bundle("ja")) == "Decalendar を起動できませんでした")
        #expect(MCPMessages.launchFailed(bundle: bundle("en")) == "Couldn't launch Decalendar.")
        #expect(MCPMessages.launchFailed(bundle: bundle("zh-Hans")) == "无法启动 Decalendar。")
        #expect(MCPMessages.launchFailed(bundle: bundle("zh-Hant")) == "無法啟動 Decalendar。")
        #expect(MCPMessages.noResponse(isWrite: false, bundle: bundle("en")) == "Decalendar didn't respond. Try again.")
        #expect(MCPMessages.disconnected(isWrite: true, bundle: bundle("en")).contains("list_events"))
        #expect(MCPMessages.unknownTool("x", bundle: bundle("en")) == "Unknown operation: x")
        #expect(MCPMessages.connectFailed("d", bundle: bundle("zh-Hans")) == "无法连接到 Decalendar(d)。Decalendar 正在运行,但不接受此连接。")
        #expect(MCPMessages.malformedRequest(bundle: bundle("en")) == "Couldn't read the request.")
    }
}

/// AI 向けの操作の説明は、表示の言語によらず英語だけ。
struct MCPEnglishDescriptionTests {
    @Test("操作の説明、引数の説明、拡張機能の説明に、日本語が入らない")
    func noJapanese() throws {
        func hasJapanese(_ text: String) -> Bool {
            text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x4E00...0x9FFF).contains($0.value) }
        }
        #expect(!hasJapanese(MCPToolCatalog.instructions))
        for tool in MCPToolCatalog.tools {
            #expect(!hasJapanese(tool.title), "\(tool.name)")
            #expect(!hasJapanese(tool.description), "\(tool.name)")
            let data = try JSONEncoder().encode(tool.inputSchema)
            #expect(!hasJapanese(String(decoding: data, as: UTF8.self)), "\(tool.name)")
        }
        let manifest = MCPRegistration.manifestData(version: "1", helperPath: "/x", includesIcon: false)
        #expect(!hasJapanese(String(decoding: manifest, as: UTF8.self)))
    }
}
