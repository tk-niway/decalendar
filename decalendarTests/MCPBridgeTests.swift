import Darwin
import Foundation
import Testing
@testable import decalendar

/// 一時フォルダーの、短いパス(ソケットのパスは 103 バイトまで)。
private final class TempDirectory {
    let path: String

    init() {
        var base = NSTemporaryDirectory()
        if base.utf8.count > 60 { base = "/tmp/" }
        if !base.hasSuffix("/") { base += "/" }
        path = base + "dcm-" + UUID().uuidString.prefix(8).lowercased()
        try? FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(atPath: path) }

    func endpoint() -> MCPBridgeEndpoint {
        MCPBridgeEndpoint(primaryPath: path + "/p/mcp.sock", fallbackPath: path + "/f/mcp.sock")
    }
}

/// 呼ばれた回数などを数える。
private nonisolated final class Counter: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0

    @discardableResult
    func increment() -> Int {
        lock.lock()
        defer { lock.unlock() }
        value += 1
        return value
    }

    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

/// 要求の `arguments["text"]` をそのまま返す。`arguments["delay"](秒)があれば、その間待つ。
nonisolated private let echoHandler: MCPBridgeServer.Handler = { @Sendable request in
    if let delay = request.arguments?["delay"]?.intValue {
        try? await Task.sleep(for: .milliseconds(delay))
    }
    return .success(id: request.id, result: ["tool": .string(request.tool), "text": request.arguments?["text"] ?? .null])
}

private func makeClient(
    _ paths: [String],
    launch: (@Sendable () async throws -> Void)? = nil,
    launchTimeout: TimeInterval = 2,
    responseTimeout: TimeInterval = 5
) -> MCPBridgeClient {
    MCPBridgeClient(configuration: .init(
        socketPaths: paths, launchApp: launch, launchTimeout: launchTimeout, retryInterval: 0.05, responseTimeout: responseTimeout
    ))
}

/// 条件が満たされるまで待つ(最大 30 秒)。時間ではなく状態を待つ。
private func waitUntil(_ condition: @Sendable () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(30)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return false
}

private func mode(_ path: String) -> Int {
    var info = stat()
    guard lstat(path, &info) == 0 else { return -1 }
    return Int(info.st_mode & 0o777)
}

private func exists(_ path: String) -> Bool {
    var info = stat()
    return lstat(path, &info) == 0
}

struct MCPBridgeTests {
    // MARK: - 往復と権限

    @Test("サーバーとクライアントの往復、フォルダーは 0700、ソケットは 0600")
    func roundTrip() async throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        #expect(server.start() == .listening)
        defer { server.stop() }

        #expect(server.path == endpoint.primaryPath)
        #expect(mode(temp.path + "/p") == 0o700)
        #expect(mode(endpoint.primaryPath) == 0o600)

        let client = makeClient(endpoint.candidates)
        let response = try await client.call(tool: "list_events", arguments: ["text": "こんにちは"])
        #expect(!response.isError)
        #expect(response.id == 1)
        #expect(response.result == ["tool": "list_events", "text": "こんにちは"])
        let second = try await client.call(tool: "get_event", arguments: nil)
        #expect(second.id == 2)
        #expect(second.result?["tool"] == "get_event")
    }

    @Test("既にあるフォルダーの権限も 0700 に直す")
    func directoryModeFixed() throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        try FileManager.default.createDirectory(atPath: temp.path + "/p", withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { server.stop() }
        #expect(server.start() == .listening)
        #expect(mode(temp.path + "/p") == 0o700)
    }

    @Test("2 本の接続から同時に送った要求が、それぞれの id で返る")
    func twoConnections() async throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { server.stop() }
        #expect(server.start() == .listening)

        let a = makeClient(endpoint.candidates)
        let b = makeClient(endpoint.candidates)
        async let ra = a.call(tool: "list_events", arguments: ["text": "A", "delay": 200])
        async let rb = b.call(tool: "list_events", arguments: ["text": "B", "delay": 20])
        let (responseA, responseB) = try await (ra, rb)
        #expect(responseA.id == 1 && responseB.id == 1)
        #expect(responseA.result?["text"] == "A")
        #expect(responseB.result?["text"] == "B")
        #expect(server.connectionCount == 2)
    }

    @Test("同じ接続で並行して送った要求が、順番が入れ替わっても、正しい id で返る")
    func outOfOrder() async throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { server.stop() }
        #expect(server.start() == .listening)

        let client = makeClient(endpoint.candidates)
        let results = try await withThrowingTaskGroup(of: (String, String?).self) { group in
            for (name, delay) in [("slow", 300), ("fast", 10), ("middle", 120)] {
                group.addTask {
                    let response = try await client.call(tool: "list_events", arguments: ["text": .string(name), "delay": .number(Double(delay))])
                    return (name, response.result?["text"]?.stringValue)
                }
            }
            var all: [(String, String?)] = []
            for try await item in group { all.append(item) }
            return all
        }
        #expect(results.count == 3)
        for (name, text) in results { #expect(text == name) }
    }

    @Test("壊れた行は接続を閉じる。版が違う要求には版の文を返す")
    func brokenLine() async throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { server.stop() }
        #expect(server.start() == .listening)

        // 版が違う。
        let fd1 = try UnixSocket.connect(to: endpoint.primaryPath)
        defer { Darwin.close(fd1) }
        let line = Data(#"{"v":99,"id":5,"tool":"list_events"}"#.utf8) + Data([0x0A])
        _ = line.withUnsafeBytes { write(fd1, $0.baseAddress, $0.count) }
        let reply = readLine(fd1)
        let response = try #require(reply.flatMap { MCPBridgeCoding.decode(MCPBridgeResponse.self, from: $0) })
        #expect(response.id == 5)
        #expect(response.isError)
        #expect(response.message == "Decalendar と decalendar-mcp の版が合いません。AI クライアントを再起動してください")

        // 壊れた行。
        let fd2 = try UnixSocket.connect(to: endpoint.primaryPath)
        defer { Darwin.close(fd2) }
        let garbage = Data("これは JSON ではありません\n".utf8)
        _ = garbage.withUnsafeBytes { write(fd2, $0.baseAddress, $0.count) }
        #expect(readLine(fd2) == nil)  // 閉じられる
    }

    /// 1 行を読む(閉じられたら nil)。最大 5 秒。
    private func readLine(_ fd: Int32) -> Data? {
        var data = Data()
        var byte: UInt8 = 0
        var tv = timeval(tv_sec: 5, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
        while read(fd, &byte, 1) == 1 {
            if byte == 0x0A { return data }
            data.append(byte)
        }
        return nil
    }

    // MARK: - 古いファイル・ほかの decalendar

    @Test("前回の残りのソケットのファイルは、置き換えて待ち受ける")
    func staleSocketReplaced() throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        // 待ち受けのソケットを作って、ファイルを残したまま閉じる(前回の異常終了の再現)。
        try FileManager.default.createDirectory(atPath: temp.path + "/p", withIntermediateDirectories: true)
        let stale = try UnixSocket.listen(at: endpoint.primaryPath)
        Darwin.close(stale)
        #expect(exists(endpoint.primaryPath))

        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { server.stop() }
        #expect(server.start() == .listening)
        #expect(server.path == endpoint.primaryPath)
    }

    @Test("ソケットでないファイルは消さず、代わりのパスで待ち受ける")
    func regularFileKept() throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        try FileManager.default.createDirectory(atPath: temp.path + "/p", withIntermediateDirectories: true)
        try "大事なファイル".write(toFile: endpoint.primaryPath, atomically: true, encoding: .utf8)

        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { server.stop() }
        #expect(server.start() == .listening)
        #expect(server.path == endpoint.fallbackPath)
        #expect(try String(contentsOfFile: endpoint.primaryPath, encoding: .utf8) == "大事なファイル")
        #expect(mode(temp.path + "/f") == 0o700)
        #expect(mode(endpoint.fallbackPath) == 0o600)
    }

    @Test("ほかの decalendar が待ち受けているときは待ち受けず、その終了後に引き継ぐ")
    func otherInstance() async throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let first = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        let second = MCPBridgeServer(endpoint: endpoint, handler: { @Sendable request in
            .success(id: request.id, result: ["server": "second"])
        })
        defer { first.stop(); second.stop() }
        #expect(first.start() == .listening)
        #expect(second.start() == .otherInstance)
        #expect(second.path == nil)

        // つなぐ先は先に動いている方。
        let client = makeClient(endpoint.candidates)
        let viaFirst = try await client.call(tool: "list_calendars", arguments: nil)
        #expect(viaFirst.result?["tool"] == "list_calendars")

        // 先の方が終了したら、1 回の試し直しで引き継ぐ。
        first.stop()
        #expect(!exists(endpoint.primaryPath))
        #expect(second.start() == .listening)
        let viaSecond = try await makeClient(endpoint.candidates).call(tool: "list_calendars", arguments: nil)
        #expect(viaSecond.result?["server"] == "second")
    }

    @Test("終了時、自分のものでないファイル(inode が違う)は消さない")
    func stopKeepsForeignFile() throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        #expect(server.start() == .listening)

        // ほかの decalendar が、同じパスにソケットを作り直した状態。
        unlink(endpoint.primaryPath)
        let foreign = try UnixSocket.listen(at: endpoint.primaryPath)
        defer { Darwin.close(foreign); unlink(endpoint.primaryPath) }

        server.stop()
        #expect(exists(endpoint.primaryPath))
    }

    @Test("終了時、自分のファイルは消す")
    func stopRemovesOwnFile() {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        #expect(server.start() == .listening)
        #expect(exists(endpoint.primaryPath))
        server.stop()
        #expect(!exists(endpoint.primaryPath))
    }

    @Test("決まりのパスで bind できないときは、代わりのパス")
    func fallbackWhenPrimaryFails() async throws {
        let temp = TempDirectory()
        // /dev/null はファイルなので、その下にフォルダーを作れない。
        let endpoint = MCPBridgeEndpoint(primaryPath: "/dev/null/x/mcp.sock", fallbackPath: temp.path + "/f/mcp.sock")
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { server.stop() }
        #expect(server.start() == .listening)
        #expect(server.path == endpoint.fallbackPath)

        // 決まりのパスは親が通常のファイルなので ENOTDIR になる。ここでは、待ち受けているパスにつなぐ。
        let response = try await makeClient([endpoint.fallbackPath]).call(tool: "list_events", arguments: ["text": "x"])
        #expect(response.result?["text"] == "x")
    }

    @Test("フォルダーを作れなかった理由は、本当の errno になる")
    func directoryErrorCode() {
        let endpoint = MCPBridgeEndpoint(primaryPath: "/dev/null/x/mcp.sock", fallbackPath: "/dev/null/y/mcp.sock")
        do {
            try endpoint.prepareDirectory(for: endpoint.primaryPath)
            Issue.record("失敗になるはずです")
        } catch let error as UnixSocketError {
            #expect(error.code == ENOTDIR || error.code == EEXIST)
            #expect(error.code != EIO)
        } catch {
            Issue.record("UnixSocketError のはずです: \(error)")
        }
    }

    // MARK: - 待ち受け中のファイルの見直し

    @Test("待ち受け中にソケットのファイルが消えたら、毎分の見直しで作り直す")
    func refreshRecreatesDeletedFile() async throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { server.stop() }
        #expect(server.start() == .listening)
        #expect(server.refresh() == .listening)  // 変わっていなければ何もしない
        let before = try #require(identity(endpoint.primaryPath))

        unlink(endpoint.primaryPath)
        #expect(server.refresh() == .listening)
        let after = try #require(identity(endpoint.primaryPath))
        #expect(after != before)

        let response = try await makeClient(endpoint.candidates).call(tool: "list_events", arguments: ["text": "再作成"])
        #expect(response.result?["text"] == "再作成")
    }

    @Test("待ち受け中にソケットのファイルが別のものに置き換わったら、作り直す")
    func refreshRecreatesReplacedFile() async throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { server.stop() }
        #expect(server.start() == .listening)

        // 閉じたソケットのファイル(つながらない残り)に置き換わった状態。
        unlink(endpoint.primaryPath)
        let stale = try UnixSocket.listen(at: endpoint.primaryPath)
        Darwin.close(stale)

        #expect(server.refresh() == .listening)
        let response = try await makeClient(endpoint.candidates).call(tool: "list_events", arguments: ["text": "置換後"])
        #expect(response.result?["text"] == "置換後")
    }

    private func identity(_ path: String) -> [UInt64]? {
        var info = stat()
        guard lstat(path, &info) == 0 else { return nil }
        return [UInt64(info.st_dev), UInt64(info.st_ino)]
    }

    @Test("アプリが動いている以外の理由でつなげないときは、起動を頼まずに失敗する")
    func connectFailureDoesNotLaunch() async throws {
        let temp = TempDirectory()
        // ソケットでない通常のファイル(connect は ENOTSOCK などで失敗する)。
        let path = temp.path + "/file.sock"
        try "x".write(toFile: path, atomically: true, encoding: .utf8)
        let counter = Counter()
        let client = makeClient([path], launch: { counter.increment() }, launchTimeout: 1)
        do {
            _ = try await client.call(tool: "list_events", arguments: nil)
            Issue.record("失敗になるはずです")
        } catch MCPBridgeClientError.connectFailed(let detail) {
            #expect(!detail.isEmpty)
        } catch {
            Issue.record("connectFailed のはずです: \(error)")
        }
        #expect(counter.count == 0)
        #expect(MCPMessages.connectFailed("x").contains("Decalendar"))
    }

    @Test("決まりのパスが長すぎるときは、代わりのパスだけ")
    func longPrimaryPath() {
        let long = "/tmp/" + String(repeating: "a", count: 120) + "/mcp.sock"
        let endpoint = MCPBridgeEndpoint(primaryPath: long, fallbackPath: "/tmp/decalendar-test/mcp.sock")
        #expect(endpoint.candidates == ["/tmp/decalendar-test/mcp.sock"])
        #expect(!UnixSocket.fits(long))
        #expect(UnixSocket.maxPathLength == 103)
        let short = MCPBridgeEndpoint(primaryPath: "/tmp/a.sock", fallbackPath: "/tmp/b.sock")
        #expect(short.candidates == ["/tmp/a.sock", "/tmp/b.sock"])
    }

    @Test("どちらでも待ち受けられなければ、失敗と理由")
    func failed() {
        let endpoint = MCPBridgeEndpoint(primaryPath: "/dev/null/x/mcp.sock", fallbackPath: "/dev/null/y/mcp.sock")
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { server.stop() }
        guard case .failed(let reason) = server.start() else {
            Issue.record("失敗になるはずです")
            return
        }
        #expect(!reason.isEmpty)
    }

    @Test("標準の場所は、ホームの Application Support と /tmp/decalendar-<uid>")
    func standardEndpoint() {
        let endpoint = MCPBridgeEndpoint.standard
        #expect(endpoint.primaryPath.hasSuffix("/Library/Application Support/decalendar/\(MCPBridgeEndpoint.socketFileName)"))
        #expect(endpoint.fallbackPath == "/tmp/decalendar-\(getuid())/\(MCPBridgeEndpoint.socketFileName)")
        #if DEBUG
        #expect(MCPBridgeEndpoint.socketFileName == "mcp-debug.sock")
        #endif
    }

    @Test("代わりのパスのフォルダーが安全でないとき(権限が違う)は使わない")
    func unsafeFallbackDirectory() throws {
        let temp = TempDirectory()
        try FileManager.default.createDirectory(atPath: temp.path + "/f", withIntermediateDirectories: true, attributes: [.posixPermissions: 0o755])
        let endpoint = MCPBridgeEndpoint(primaryPath: "/dev/null/x/mcp.sock", fallbackPath: temp.path + "/f/mcp.sock")
        #expect(throws: UnixSocketError.self) { try endpoint.prepareDirectory(for: endpoint.fallbackPath) }

        // シンボリックリンクのフォルダーも使わない。
        try FileManager.default.createSymbolicLink(atPath: temp.path + "/link", withDestinationPath: temp.path + "/p0")
        try FileManager.default.createDirectory(atPath: temp.path + "/p0", withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let linked = MCPBridgeEndpoint(primaryPath: "/dev/null/x/mcp.sock", fallbackPath: temp.path + "/link/mcp.sock")
        #expect(throws: UnixSocketError.self) { try linked.prepareDirectory(for: linked.fallbackPath) }
    }

    // MARK: - 起動の依頼

    @Test("つながらなければ起動を頼み、時間切れで「起動できませんでした」")
    func launchTimeout() async {
        let temp = TempDirectory()
        let counter = Counter()
        let client = makeClient([temp.path + "/none.sock"], launch: { counter.increment() }, launchTimeout: 0.5)
        let started = Date()
        do {
            _ = try await client.call(tool: "list_events", arguments: nil)
            Issue.record("失敗になるはずです")
        } catch {
            #expect(error as? MCPBridgeClientError == .launchFailed)
        }
        #expect(counter.count == 1)
        #expect(Date().timeIntervalSince(started) < 3)
    }

    @Test("起動を頼むのに失敗したら、待たずに失敗")
    func launchThrows() async {
        struct Boom: Error {}
        let temp = TempDirectory()
        let client = makeClient([temp.path + "/none.sock"], launch: { throw Boom() }, launchTimeout: 5)
        let started = Date()
        do {
            _ = try await client.call(tool: "list_events", arguments: nil)
            Issue.record("失敗になるはずです")
        } catch {
            #expect(error as? MCPBridgeClientError == .launchFailed)
        }
        #expect(Date().timeIntervalSince(started) < 2)
    }

    @Test("起動を頼んだ後、アプリが待ち受けを始めたら処理される")
    func launchThenConnect() async throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { server.stop() }
        let counter = Counter()
        let client = makeClient(endpoint.candidates, launch: {
            counter.increment()
            // アプリの起動に 0.3 秒かかる想定。
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { server.start() }
        })
        let response = try await client.call(tool: "list_events", arguments: ["text": "起動後"])
        #expect(response.result?["text"] == "起動後")
        #expect(counter.count == 1)
    }

    @Test("起動を頼まない設定なら、起動せずに待ち時間で失敗")
    func noLaunch() async {
        let temp = TempDirectory()
        let client = makeClient([temp.path + "/none.sock"], launch: nil, launchTimeout: 0.3)
        do {
            _ = try await client.call(tool: "list_events", arguments: nil)
            Issue.record("失敗になるはずです")
        } catch {
            #expect(error as? MCPBridgeClientError == .launchFailed)
        }
    }

    @Test("最初の呼び出しを同時に 5 つ出しても、接続と起動の依頼は 1 回だけ")
    func concurrentFirstCalls() async throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { server.stop() }
        let counter = Counter()
        let client = makeClient(endpoint.candidates, launch: {
            counter.increment()
            DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { server.start() }
        })
        let ids = try await withThrowingTaskGroup(of: Int.self) { group in
            for index in 0..<5 {
                group.addTask {
                    let response = try await client.call(tool: "list_events", arguments: ["text": .string("\(index)")])
                    #expect(response.result?["text"] == .string("\(index)"))
                    return response.id
                }
            }
            var all: [Int] = []
            for try await id in group { all.append(id) }
            return all
        }
        #expect(counter.count == 1)
        #expect(server.connectionCount == 1)
        #expect(Set(ids) == [1, 2, 3, 4, 5])
    }

    // MARK: - 時間切れ・切断

    @Test("返事の時間切れ。遅れて届いた返事は捨て、次の呼び出しは正しく返る")
    func responseTimeout() async throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let finished = Counter()
        let server = MCPBridgeServer(endpoint: endpoint, handler: { @Sendable request in
            if let delay = request.arguments?["delay"]?.intValue {
                try? await Task.sleep(for: .milliseconds(delay))
            }
            finished.increment()
            return .success(id: request.id, result: ["tool": .string(request.tool), "text": request.arguments?["text"] ?? .null])
        })
        defer { server.stop() }
        #expect(server.start() == .listening)

        let client = makeClient(endpoint.candidates, responseTimeout: 0.5)
        do {
            _ = try await client.call(tool: "create_event", arguments: ["text": "遅い", "delay": 3000])
            Issue.record("時間切れになるはずです")
        } catch {
            #expect(error as? MCPBridgeClientError == .timedOut)
        }
        // アプリが遅い返事を出し終えるのを、状態で待つ(その返事は、クライアントが捨てる)。
        #expect(await waitUntil { finished.count == 1 })
        try await Task.sleep(for: .milliseconds(200))
        let next = try await client.call(tool: "list_events", arguments: ["text": "次"])
        #expect(next.id == 2)
        #expect(next.result?["text"] == "次")
    }

    @Test("処理中の切断で、待っている要求がすべて失敗になり、送り直さない")
    func disconnectDuringRequest() async throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let counter = Counter()
        let server = MCPBridgeServer(endpoint: endpoint, handler: { @Sendable request in
            counter.increment()
            try? await Task.sleep(for: .seconds(10))
            return .success(id: request.id, result: ["ok": true])
        })
        defer { server.stop() }
        #expect(server.start() == .listening)

        let client = makeClient(endpoint.candidates, responseTimeout: 10)
        let results = await withTaskGroup(of: String.self) { group in
            for _ in 0..<3 {
                group.addTask {
                    do {
                        _ = try await client.call(tool: "update_event", arguments: nil)
                        return "ok"
                    } catch {
                        return "\(error as? MCPBridgeClientError == .disconnected ? "disconnected" : "other:\(error)")"
                    }
                }
            }
            group.addTask {
                // 3 つの要求がアプリに届いたことを、状態で待ってから、アプリを終了する。
                let arrived = await waitUntil { counter.count == 3 }
                server.stop()
                return arrived ? "stopped" : "not-arrived"
            }
            var all: [String] = []
            for await item in group { all.append(item) }
            return all
        }
        #expect(results.filter { $0 == "disconnected" }.count == 3)
        #expect(results.contains("stopped"))
        // 要求は、送り直されない(サーバーが受けたのは 3 回だけ)。
        try await Task.sleep(for: .milliseconds(300))
        #expect(counter.count == 3)
    }

    @Test("切れた後の呼び出しは、つなぎ直す")
    func reconnectAfterDisconnect() async throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let first = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        #expect(first.start() == .listening)
        let client = makeClient(endpoint.candidates, launchTimeout: 1)
        _ = try await client.call(tool: "list_events", arguments: ["text": "1"])
        first.stop()
        try await Task.sleep(for: .milliseconds(200))

        let second = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { second.stop() }
        #expect(second.start() == .listening)
        let response = try await client.call(tool: "list_events", arguments: ["text": "2"])
        #expect(response.result?["text"] == "2")
        #expect(second.connectionCount == 1)
    }

    @Test("数百 KB の返事と要求でも、読み書きが詰まらない")
    func largePayload() async throws {
        let temp = TempDirectory()
        let endpoint = temp.endpoint()
        let server = MCPBridgeServer(endpoint: endpoint, handler: echoHandler)
        defer { server.stop() }
        #expect(server.start() == .listening)

        let client = makeClient(endpoint.candidates)
        let big = String(repeating: "あいう", count: 100_000)  // 約 900 KB
        let responses = try await withThrowingTaskGroup(of: Int.self) { group in
            for _ in 0..<3 {
                group.addTask {
                    let response = try await client.call(tool: "list_events", arguments: ["text": .string(big)])
                    return response.result?["text"]?.stringValue?.count ?? 0
                }
            }
            var all: [Int] = []
            for try await count in group { all.append(count) }
            return all
        }
        #expect(responses == [300_000, 300_000, 300_000])
    }
}

struct MCPLineBufferTests {
    @Test("行に分け、途中の行は次のデータまで持つ。空行は捨てる")
    func lines() {
        var buffer = MCPLineBuffer()
        #expect(buffer.append(Data("ab".utf8)).isEmpty)
        let lines = buffer.append(Data("c\n\nd\ne".utf8))
        #expect(lines.map { String(decoding: $0, as: UTF8.self) } == ["abc", "d"])
        #expect(buffer.append(Data("\n".utf8)).map { String(decoding: $0, as: UTF8.self) } == ["e"])
    }

    @Test("日本語がデータの境目で切れても、行としてそろってから読む")
    func splitMultibyte() {
        var buffer = MCPLineBuffer()
        let bytes = Array("こんにちは\n".utf8)
        #expect(buffer.append(Data(bytes[0..<4])).isEmpty)
        let lines = buffer.append(Data(bytes[4...]))
        #expect(lines.map { String(decoding: $0, as: UTF8.self) } == ["こんにちは"])
    }

    @Test("上限を超えた行は、溢れた印になる")
    func overflow() {
        var buffer = MCPLineBuffer(limit: 10)
        #expect(buffer.append(Data("0123456789".utf8)).count == 0)
        #expect(!buffer.isOverflowed)
        _ = buffer.append(Data("0123456789X".utf8))
        #expect(buffer.isOverflowed)
        #expect(buffer.append(Data("a\n".utf8)).isEmpty)

        var withNewline = MCPLineBuffer(limit: 10)
        _ = withNewline.append(Data("0123456789X\n".utf8))
        #expect(withNewline.isOverflowed)
        #expect(MCPLineBuffer.maxLineLength == 4 * 1024 * 1024)
    }
}
