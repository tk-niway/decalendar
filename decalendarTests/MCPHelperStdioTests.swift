import Foundation
import Testing
@testable import decalendar

/// ビルドしたヘルパー(`decalendar-mcp`)を `Process` で起動し、標準入出力で MCP の要求を送る。
private nonisolated final class HelperSession: @unchecked Sendable {
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let lock = NSLock()
    private var buffer = Data()
    private var messages: [Int: JSONValue] = [:]
    private var exited = false
    private var stderrText = ""

    /// テストのホストのアプリの `Contents/MacOS/decalendar-mcp`。
    static var helperURL: URL {
        Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("decalendar-mcp")
    }

    /// `arguments` の既定は `-displayLanguage ja`。ヘルパーは別のプロセスで、スキームの `-AppleLanguages (ja)` が渡らないので、
    /// 文の言語が開発者や CI の設定(本物のドメインの `displayLanguage`、macOS の言語)に左右されないように、引数のドメインで決める。
    init(environment: [String: String], arguments: [String] = ["-displayLanguage", "ja"]) throws {
        process.executableURL = Self.helperURL
        process.arguments = arguments
        var env = ProcessInfo.processInfo.environment
        for (key, value) in environment { env[key] = value }
        process.environment = env
        process.standardInput = input
        process.standardOutput = output
        let errors = Pipe()
        process.standardError = errors
        output.fileHandleForReading.readabilityHandler = { [weak self] handle in
            self?.consume(handle.availableData)
        }
        errors.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let self, !data.isEmpty else { return }
            lock.lock()
            stderrText += String(decoding: data, as: UTF8.self)
            lock.unlock()
        }
        process.terminationHandler = { [weak self] _ in
            self?.lock.lock()
            self?.exited = true
            self?.lock.unlock()
        }
        try process.run()
    }

    deinit {
        output.fileHandleForReading.readabilityHandler = nil
        if process.isRunning { process.terminate() }
    }

    private func locked<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private func consume(_ data: Data) {
        lock.lock()
        defer { lock.unlock() }
        buffer.append(data)
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<newline]
            buffer = Data(buffer[buffer.index(after: newline)...])
            if let json = try? JSONDecoder().decode(JSONValue.self, from: line), let id = json["id"]?.intValue {
                messages[id] = json
            }
        }
    }

    func send(_ message: JSONValue) {
        guard let data = try? JSONEncoder().encode(message) else { return }
        input.fileHandleForWriting.write(data + Data([0x0A]))
    }

    func request(id: Int, method: String, params: JSONValue = [:]) {
        send(["jsonrpc": "2.0", "id": .number(Double(id)), "method": .string(method), "params": params])
    }

    func initialize(protocolVersion: String = "2025-06-18") async throws -> JSONValue {
        request(id: 1, method: "initialize", params: [
            "protocolVersion": .string(protocolVersion), "capabilities": [:], "clientInfo": ["name": "test", "version": "1"],
        ])
        let response = try await response(id: 1)
        send(["jsonrpc": "2.0", "method": "notifications/initialized"])
        return response
    }

    func callTool(id: Int, name: String, arguments: JSONValue = [:]) {
        request(id: id, method: "tools/call", params: ["name": .string(name), "arguments": arguments])
    }

    func response(id: Int, timeout: TimeInterval = 15) async throws -> JSONValue {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if let message = locked({ messages[id] }) { return message }
            try await Task.sleep(for: .milliseconds(10))
        }
        let errors = locked { stderrText }
        throw HelperError.noResponse(id: id, stderr: errors)
    }

    func closeInput() {
        try? input.fileHandleForWriting.close()
    }

    func waitForExit(timeout: TimeInterval = 10) async throws -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if locked({ exited }) { return true }
            try await Task.sleep(for: .milliseconds(20))
        }
        return false
    }

    enum HelperError: Error {
        case noResponse(id: Int, stderr: String)
    }
}

/// 一時フォルダーの、短いソケットのパス。
private func makeSocketPath() -> (String, () -> Void) {
    var base = NSTemporaryDirectory()
    if base.utf8.count > 60 { base = "/tmp/" }
    if !base.hasSuffix("/") { base += "/" }
    let directory = base + "dcm-" + UUID().uuidString.prefix(8).lowercased()
    try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
    return (directory + "/s.sock", { try? FileManager.default.removeItem(atPath: directory) })
}

private func text(of response: JSONValue) -> String? {
    response["result"]?["content"]?.arrayValue?.first?["text"]?.stringValue
}

struct MCPHelperStdioTests {
    @Test("ヘルパーは、アプリの中の Contents/MacOS にある")
    func helperExists() {
        #expect(FileManager.default.isExecutableFile(atPath: HelperSession.helperURL.path))
    }

    @Test("initialize に答える(2 つの版)", arguments: ["2025-06-18", "2025-11-25"])
    func initialize(version: String) async throws {
        let (path, cleanup) = makeSocketPath()
        defer { cleanup() }
        let session = try HelperSession(environment: ["DECALENDAR_MCP_SOCKET": path, "DECALENDAR_MCP_NO_LAUNCH": "1"])
        let response = try await session.initialize(protocolVersion: version)
        let result = try #require(response["result"])
        #expect(result["protocolVersion"] == .string(version))
        #expect(result["serverInfo"]?["name"] == "decalendar")
        #expect(result["capabilities"]?["tools"] != nil)
        #expect(result["capabilities"]?["tools"]?["listChanged"] == false)
        #expect(result["instructions"]?.stringValue?.contains("list_events") == true)
        session.closeInput()
    }

    @Test("ChatGPT が送る、オブジェクトの値を持つ experimental でも initialize に答え、tools/list も使える")
    func initializeWithObjectExperimental() async throws {
        let (path, cleanup) = makeSocketPath()
        defer { cleanup() }
        let session = try HelperSession(environment: ["DECALENDAR_MCP_SOCKET": path, "DECALENDAR_MCP_NO_LAUNCH": "1"])
        session.request(id: 1, method: "initialize", params: [
            "protocolVersion": "2025-06-18",
            "capabilities": ["experimental": ["codex/sandbox-state": [:]], "roots": ["listChanged": true]],
            "clientInfo": ["name": "test", "version": "1"],
        ])
        let response = try await session.response(id: 1)
        #expect(response["error"] == nil)
        #expect(response["result"]?["serverInfo"]?["name"] == "decalendar")
        session.send(["jsonrpc": "2.0", "method": "notifications/initialized"])
        session.request(id: 2, method: "tools/list")
        let tools = try #require(try await session.response(id: 2)["result"]?["tools"]?.arrayValue)
        #expect(tools.count == 6)
        session.closeInput()
    }

    @Test("tools/list に 6 つの名前と annotations が並ぶ。アプリにつながなくても答える")
    func toolsList() async throws {
        let (path, cleanup) = makeSocketPath()
        defer { cleanup() }
        // アプリは動いていない(ソケットがない)。
        let session = try HelperSession(environment: ["DECALENDAR_MCP_SOCKET": path, "DECALENDAR_MCP_NO_LAUNCH": "1"])
        _ = try await session.initialize()
        session.request(id: 2, method: "tools/list")
        let response = try await session.response(id: 2)
        let tools = try #require(response["result"]?["tools"]?.arrayValue)
        #expect(tools.compactMap { $0["name"]?.stringValue } == MCPToolCatalog.tools.map(\.name.rawValue))
        for tool in tools {
            let definition = MCPToolCatalog.definition(for: MCPToolName(rawValue: tool["name"]?.stringValue ?? "")!)
            let annotations = tool["annotations"]
            #expect(annotations?["readOnlyHint"] == .bool(definition.readOnlyHint))
            #expect(annotations?["openWorldHint"] == false)
            #expect(annotations?["destructiveHint"]?.boolValue == definition.destructiveHint)
            #expect(annotations?["idempotentHint"]?.boolValue == definition.idempotentHint)
            #expect(tool["inputSchema"]?["type"] == "object")
            #expect(tool["description"]?.stringValue?.isEmpty == false)
        }
        session.closeInput()
    }

    @Test("tools/call が偽のアプリに届き、返った JSON がそのまま 1 行の text になる。structuredContent は付かない")
    func toolsCall() async throws {
        let (path, cleanup) = makeSocketPath()
        defer { cleanup() }
        let server = MCPBridgeServer(endpoint: MCPBridgeEndpoint(primaryPath: path, fallbackPath: path + "2"), handler: { @Sendable request in
            if request.tool == "delete_event" {
                return .failure(id: request.id, message: "予定が見つかりません")
            }
            return .success(id: request.id, result: ["tool": .string(request.tool), "arguments": request.arguments ?? .null, "count": 3])
        })
        #expect(server.start() == .listening)
        defer { server.stop() }

        let session = try HelperSession(environment: ["DECALENDAR_MCP_SOCKET": path, "DECALENDAR_MCP_NO_LAUNCH": "1"])
        _ = try await session.initialize()

        session.callTool(id: 2, name: "list_events", arguments: ["start": "2026-12-03", "end": "2026-12-03", "keyword": "日本語"])
        let ok = try await session.response(id: 2)
        let body = try #require(text(of: ok))
        #expect(!body.contains("\n"))
        #expect(JSONValue.parse(body) == ["tool": "list_events", "arguments": ["start": "2026-12-03", "end": "2026-12-03", "keyword": "日本語"], "count": 3])
        #expect(ok["result"]?["structuredContent"] == nil)
        #expect(ok["result"]?["isError"] != true)
        #expect(ok["result"]?["content"]?.arrayValue?.count == 1)

        session.callTool(id: 3, name: "delete_event", arguments: ["event_id": "e.X"])
        let failed = try await session.response(id: 3)
        #expect(failed["result"]?["isError"] == true)
        #expect(text(of: failed) == "予定が見つかりません")

        session.callTool(id: 4, name: "no_such_tool")
        let unknown = try await session.response(id: 4)
        #expect(unknown["result"]?["isError"] == true)
        #expect(text(of: unknown) == "知らない操作です: no_such_tool")
        session.closeInput()
    }

    @Test("同じ接続で tools/call を並行に 3 つ送ると、すべて正しい id で返る")
    func parallelCalls() async throws {
        let (path, cleanup) = makeSocketPath()
        defer { cleanup() }
        let server = MCPBridgeServer(endpoint: MCPBridgeEndpoint(primaryPath: path, fallbackPath: path + "2"), handler: { @Sendable request in
            let delay = request.arguments?["delay"]?.intValue ?? 0
            try? await Task.sleep(for: .milliseconds(delay))
            return .success(id: request.id, result: ["tag": request.arguments?["tag"] ?? .null])
        })
        #expect(server.start() == .listening)
        defer { server.stop() }

        let session = try HelperSession(environment: ["DECALENDAR_MCP_SOCKET": path, "DECALENDAR_MCP_NO_LAUNCH": "1"])
        _ = try await session.initialize()
        session.callTool(id: 10, name: "list_events", arguments: ["tag": "遅い", "delay": 600])
        session.callTool(id: 11, name: "list_events", arguments: ["tag": "速い", "delay": 0])
        session.callTool(id: 12, name: "list_events", arguments: ["tag": "中間", "delay": 250])
        for (id, tag) in [(10, "遅い"), (11, "速い"), (12, "中間")] {
            let response = try await session.response(id: id)
            #expect(JSONValue.parse(text(of: response) ?? "")?["tag"] == .string(tag))
        }
        session.closeInput()
    }

    @Test("返事をしないアプリには、書き込みなら「確認できません」、読み取りなら「もう一度試してください」")
    func responseTimeout() async throws {
        let (path, cleanup) = makeSocketPath()
        defer { cleanup() }
        let server = MCPBridgeServer(endpoint: MCPBridgeEndpoint(primaryPath: path, fallbackPath: path + "2"), handler: { @Sendable request in
            try? await Task.sleep(for: .seconds(30))
            return .success(id: request.id, result: [:])
        })
        #expect(server.start() == .listening)
        defer { server.stop() }

        let session = try HelperSession(environment: [
            "DECALENDAR_MCP_SOCKET": path, "DECALENDAR_MCP_NO_LAUNCH": "1", "DECALENDAR_MCP_RESPONSE_TIMEOUT": "1",
        ])
        _ = try await session.initialize()
        session.callTool(id: 2, name: "create_event", arguments: ["title": "x", "start": "2026-12-03T10:00", "end": "2026-12-03T11:00"])
        session.callTool(id: 3, name: "list_events", arguments: ["start": "2026-12-03", "end": "2026-12-03"])
        let write = try await session.response(id: 2)
        let read = try await session.response(id: 3)
        #expect(write["result"]?["isError"] == true)
        #expect(text(of: write)?.contains("予定が変わったかどうか確認できません") == true)
        #expect(read["result"]?["isError"] == true)
        #expect(text(of: read) == "Decalendar から応答がありませんでした。もう一度試してください。")
        session.closeInput()
    }

    @Test("ソケットがなく、起動しない設定なら「起動できませんでした」")
    func launchFailure() async throws {
        let (path, cleanup) = makeSocketPath()
        defer { cleanup() }
        let session = try HelperSession(environment: [
            "DECALENDAR_MCP_SOCKET": path, "DECALENDAR_MCP_NO_LAUNCH": "1", "DECALENDAR_MCP_LAUNCH_TIMEOUT": "1",
        ])
        _ = try await session.initialize()
        session.callTool(id: 2, name: "list_calendars")
        let response = try await session.response(id: 2)
        #expect(response["result"]?["isError"] == true)
        #expect(text(of: response) == "Decalendar を起動できませんでした")
        session.closeInput()
    }

    @Test("-displayLanguage en の引数で、「起動できませんでした」が英語になる(本番と同じ CFPreferences の読み方)")
    func englishByArgument() async throws {
        let (path, cleanup) = makeSocketPath()
        defer { cleanup() }
        let session = try HelperSession(
            environment: ["DECALENDAR_MCP_SOCKET": path, "DECALENDAR_MCP_NO_LAUNCH": "1", "DECALENDAR_MCP_LAUNCH_TIMEOUT": "1"],
            arguments: ["-displayLanguage", "en"]
        )
        _ = try await session.initialize()
        session.callTool(id: 2, name: "list_calendars")
        #expect(text(of: try await session.response(id: 2)) == "Couldn't launch Decalendar.")
        session.closeInput()
    }

    @Test("動いたまま displayLanguage が変わると、次の呼び出しから新しい言語になる")
    func languageChangesWhileRunning() async throws {
        let (path, cleanup) = makeSocketPath()
        defer { cleanup() }
        let domain = "jp.co.woube.decalendar.test.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        defaults.set("zh-Hant", forKey: LanguageDefaults.displayLanguageKey)

        let session = try HelperSession(environment: [
            "DECALENDAR_MCP_SOCKET": path, "DECALENDAR_MCP_NO_LAUNCH": "1", "DECALENDAR_MCP_LAUNCH_TIMEOUT": "1",
            "DECALENDAR_MCP_DEFAULTS_DOMAIN": domain,
        ], arguments: [])
        _ = try await session.initialize()
        session.callTool(id: 2, name: "list_calendars")
        #expect(text(of: try await session.response(id: 2)) == "無法啟動 Decalendar。")

        defaults.set("en", forKey: LanguageDefaults.displayLanguageKey)
        session.callTool(id: 3, name: "list_calendars")
        #expect(text(of: try await session.response(id: 3)) == "Couldn't launch Decalendar.")
        session.closeInput()
    }

    @Test("displayLanguage がないときは、アプリ本体(Bundle.main)の言語")
    func noDisplayLanguage() async throws {
        let (path, cleanup) = makeSocketPath()
        defer { cleanup() }
        let domain = "jp.co.woube.decalendar.test.\(UUID().uuidString)"
        defer { UserDefaults(suiteName: domain)?.removePersistentDomain(forName: domain) }
        let session = try HelperSession(environment: [
            "DECALENDAR_MCP_SOCKET": path, "DECALENDAR_MCP_NO_LAUNCH": "1", "DECALENDAR_MCP_LAUNCH_TIMEOUT": "1",
            "DECALENDAR_MCP_DEFAULTS_DOMAIN": domain,
        ], arguments: ["-AppleLanguages", "(zh-Hans)"])
        _ = try await session.initialize()
        session.callTool(id: 2, name: "list_calendars")
        #expect(text(of: try await session.response(id: 2)) == "无法启动 Decalendar。")
        session.closeInput()
    }

    @Test("標準入力を閉じると、ヘルパーが終わる")
    func exitsWhenInputCloses() async throws {
        let (path, cleanup) = makeSocketPath()
        defer { cleanup() }
        let session = try HelperSession(environment: ["DECALENDAR_MCP_SOCKET": path, "DECALENDAR_MCP_NO_LAUNCH": "1"])
        _ = try await session.initialize()
        session.closeInput()
        #expect(try await session.waitForExit())
    }
}
