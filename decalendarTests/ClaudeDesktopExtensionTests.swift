import Foundation
import Testing
@testable import decalendar

struct ClaudeDesktopExtensionTests {
    private func run(_ executable: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }

    @Test(".mcpb を作ると、最上位に manifest.json があり、server/decalendar-mcp は実行できる")
    func createPackage() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mcpb-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let output = directory.appendingPathComponent("decalendar.mcpb")
        let helperPath = "/Applications/decalendar.app/Contents/MacOS/decalendar-mcp"
        try await ClaudeDesktopExtension.createPackage(helperPath: helperPath, version: "0.3.0", iconPNG: Data([0x89, 0x50, 0x4E, 0x47]), outputURL: output)

        let listing = try run("/usr/bin/unzip", ["-Z", "-l", output.path])
        let lines = listing.split(separator: "\n").map(String.init)
        let names = lines.compactMap { $0.split(separator: " ").last.map(String.init) }
        #expect(names.contains("manifest.json"))
        #expect(names.contains("icon.png"))
        #expect(names.contains("server/decalendar-mcp"))
        // 最上位に manifest.json がある(フォルダーの下ではない)。
        #expect(!names.contains { $0.hasSuffix("/manifest.json") })
        // 実行権が残っている。
        let script = try #require(lines.first { $0.hasSuffix("server/decalendar-mcp") })
        #expect(script.hasPrefix("-rwxr-xr-x"))

        // 中身を取り出して確かめる。
        let extracted = directory.appendingPathComponent("extracted")
        _ = try run("/usr/bin/unzip", ["-q", output.path, "-d", extracted.path])
        let manifest = try Data(contentsOf: extracted.appendingPathComponent("manifest.json"))
        let json = try #require(JSONValue.parse(String(decoding: manifest, as: UTF8.self)))
        #expect(json["server"]?["mcp_config"]?["command"] == .string(helperPath))
        let scriptText = try String(contentsOf: extracted.appendingPathComponent("server/decalendar-mcp"), encoding: .utf8)
        #expect(scriptText == MCPRegistration.launcherScript(helperPath: helperPath))
    }

    @Test("同じ場所に作り直すと、上書きする")
    func overwrite() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("mcpb-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let output = directory.appendingPathComponent("sub/decalendar.mcpb")
        try await ClaudeDesktopExtension.createPackage(helperPath: "/a/decalendar-mcp", version: "0.3.0", iconPNG: nil, outputURL: output)
        try await ClaudeDesktopExtension.createPackage(helperPath: "/b/decalendar-mcp", version: "0.3.1", iconPNG: nil, outputURL: output)

        let extracted = directory.appendingPathComponent("extracted")
        _ = try run("/usr/bin/unzip", ["-q", output.path, "-d", extracted.path])
        let manifest = try Data(contentsOf: extracted.appendingPathComponent("manifest.json"))
        let json = try #require(JSONValue.parse(String(decoding: manifest, as: UTF8.self)))
        #expect(json["version"] == "0.3.1")
        #expect(json["server"]?["mcp_config"]?["command"] == "/b/decalendar-mcp")
        #expect(json["icon"] == nil)
        #expect(!FileManager.default.fileExists(atPath: extracted.appendingPathComponent("icon.png").path))
    }

    @Test("アプリのアイコンを 512×512 の PNG にできる")
    func icon() throws {
        let data = try #require(ClaudeDesktopExtension.appIconPNG())
        #expect(data.starts(with: [0x89, 0x50, 0x4E, 0x47]))
    }

    @Test("出力先は Application Support の decalendar.mcpb")
    func outputURL() {
        #expect(ClaudeDesktopExtension.defaultOutputURL.path.hasSuffix("/Library/Application Support/decalendar/decalendar.mcpb"))
    }
}
