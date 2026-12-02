import Foundation
import Testing
@testable import decalendar

struct MCPRegistrationTests {
    private let path = "/Applications/decalendar.app/Contents/MacOS/decalendar-mcp"

    @Test("Claude Code のコマンド: 先に同じ名前の登録を消してから、ユーザー単位で登録する")
    func claudeCodeCommand() {
        #expect(MCPRegistration.claudeCodeCommand(helperPath: path)
            == "claude mcp remove --scope user decalendar >/dev/null 2>&1; claude mcp add --scope user decalendar -- '/Applications/decalendar.app/Contents/MacOS/decalendar-mcp'")
    }

    @Test("空白を含むパスは、単一引用符で囲む")
    func commandWithSpace() {
        let command = MCPRegistration.claudeCodeCommand(helperPath: "/Users/a b/Apps/decalendar.app/Contents/MacOS/decalendar-mcp")
        #expect(command.hasSuffix("-- '/Users/a b/Apps/decalendar.app/Contents/MacOS/decalendar-mcp'"))
    }

    @Test("パスの中の ' は '\\'' にする")
    func quoteInPath() {
        #expect(MCPRegistration.shellQuote("/Users/o'neil/x") == #"'/Users/o'\''neil/x'"#)
        #expect(MCPRegistration.shellQuote("a") == "'a'")
        #expect(MCPRegistration.shellQuote("$HOME `x` \"y\"") == "'$HOME `x` \"y\"'")
    }

    @Test("引用符で囲んだコマンドは、シェルが元のパスとして読む", arguments: [
        "/Applications/decalendar.app/Contents/MacOS/decalendar-mcp",
        "/Users/a b/decalendar.app/Contents/MacOS/decalendar-mcp",
        "/Users/o'neil/$HOME/`x`/decalendar-mcp",
        "/Users/日本語/アプリ/decalendar-mcp",
    ])
    func shellRoundTrip(helperPath: String) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", "printf %s \(MCPRegistration.shellQuote(helperPath))"]
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        #expect(String(decoding: data, as: UTF8.self) == helperPath)
    }

    @Test("ChatGPT に貼る文字列は、パスそのもの")
    func chatGPT() {
        #expect(MCPRegistration.chatGPTCommand(helperPath: path) == path)
    }

    @Test("シェルスクリプトは、アプリの中のヘルパーを呼ぶだけ")
    func launcherScript() {
        #expect(MCPRegistration.launcherScript(helperPath: path) == "#!/bin/sh\nexec '\(path)' \"$@\"\n")
    }

    @Test("manifest.json の中身")
    func manifest() throws {
        let data = MCPRegistration.manifestData(version: "0.3.0", helperPath: path, includesIcon: true)
        let json = try #require(JSONValue.parse(String(decoding: data, as: UTF8.self)))
        #expect(json["manifest_version"] == "0.3")
        #expect(json["name"] == "decalendar")
        #expect(json["display_name"] == "Decalendar")
        #expect(json["version"] == "0.3.0")
        #expect(json["description"]?.stringValue?.contains("Decalendar") == true)
        #expect(json["author"]?["name"] == "woube")
        #expect(json["homepage"] == "https://github.com/tk-niway/decalendar")
        #expect(json["icon"] == "icon.png")
        #expect(json["server"]?["type"] == "binary")
        #expect(json["server"]?["entry_point"] == "server/decalendar-mcp")
        #expect(json["server"]?["mcp_config"]?["command"] == .string(path))
        #expect(json["server"]?["mcp_config"]?["args"] == [])
        #expect(json["tools_generated"] == false)
        #expect(json["compatibility"]?["platforms"] == ["darwin"])
        #expect(json["tools"]?.arrayValue?.compactMap { $0["name"]?.stringValue } == MCPToolCatalog.tools.map(\.name.rawValue))
        #expect(json["privacy_policies"] == nil)
    }

    @Test("アイコンがなければ icon を書かない")
    func manifestWithoutIcon() throws {
        let data = MCPRegistration.manifestData(version: "0.3.0", helperPath: path, includesIcon: false)
        #expect(JSONValue.parse(String(decoding: data, as: UTF8.self))?["icon"] == nil)
    }

    @Test("一時的な場所の判定")
    func temporaryLocation() {
        #expect(!MCPRegistration.isTemporaryLocation(appPath: "/Applications/decalendar.app", volumeIsReadOnly: false))
        #expect(MCPRegistration.isTemporaryLocation(appPath: "/private/var/folders/x/AppTranslocation/ABC/d/decalendar.app", volumeIsReadOnly: false))
        #expect(MCPRegistration.isTemporaryLocation(appPath: "/Volumes/decalendar/decalendar.app", volumeIsReadOnly: true))
        #expect(!MCPRegistration.isTemporaryLocation(appPath: "/Volumes/Work/decalendar.app", volumeIsReadOnly: false))
    }
}
