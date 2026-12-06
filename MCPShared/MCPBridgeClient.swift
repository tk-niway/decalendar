import Foundation

/// ヘルパーからアプリへの要求の失敗。
nonisolated enum MCPBridgeClientError: Error, Equatable, Sendable {
    /// アプリを起動できなかった、または待ち時間内につながらなかった。
    case launchFailed
    /// アプリが動いていない以外の理由(相手の uid が違う、など)でつなげなかった。起動は頼まない。
    case connectFailed(String)
    /// 返事が待ち時間内に来なかった。
    case timedOut
    /// 返事を待っている間に接続が切れた。
    case disconnected
}

/// ヘルパー側の接続(F12)。ヘルパー 1 つにつき、アプリへ 1 本つなぐ。
/// 切れたら次の要求でつなぎ直す。要求は送り直さない(書き込みは、アプリに届いて済んでいるかもしれないため)。
actor MCPBridgeClient {
    nonisolated struct Configuration: Sendable {
        /// つなぐソケットのパス。前から順に試す。
        var socketPaths: [String]
        /// アプリを起動する。nil なら起動を頼まない。
        var launchApp: (@Sendable () async throws -> Void)?
        /// つながるまで待つ秒数(最初につなげなかった時点から)。
        var launchTimeout: TimeInterval = 10
        /// 起動を頼んだ後、つなぎ直す間隔。
        var retryInterval: TimeInterval = 0.2
        /// 返事を待つ秒数。
        var responseTimeout: TimeInterval = 30
        /// つなぐ前の確認。false のパスは「アプリが動いていない」と同じに扱う(起動へ進む)。
        var isUsablePath: @Sendable (String) -> Bool = { _ in true }

        init(
            socketPaths: [String],
            launchApp: (@Sendable () async throws -> Void)? = nil,
            launchTimeout: TimeInterval = 10,
            retryInterval: TimeInterval = 0.2,
            responseTimeout: TimeInterval = 30,
            isUsablePath: @escaping @Sendable (String) -> Bool = { _ in true }
        ) {
            self.socketPaths = socketPaths
            self.launchApp = launchApp
            self.launchTimeout = launchTimeout
            self.retryInterval = retryInterval
            self.responseTimeout = responseTimeout
            self.isUsablePath = isUsablePath
        }
    }

    /// 状態は actor の中でだけ変える。
    private nonisolated final class Connection: @unchecked Sendable {
        let io: MCPBridgeIO
        var nextID = 1
        var pending: [Int: CheckedContinuation<MCPBridgeResponse, Error>] = [:]
        var timeouts: [Int: Task<Void, Never>] = [:]
        var reader: Task<Void, Never>?

        init(io: MCPBridgeIO) {
            self.io = io
        }
    }

    private let configuration: Configuration
    private var connection: Connection?
    private var connectTask: Task<Connection, Error>?

    /// 今、つながっているか(テスト用)。
    var hasConnection: Bool { connection != nil }
    /// 待っている要求がなく、捨てた返事の数(テスト用)。
    private(set) var discardedResponseCount = 0

    init(configuration: Configuration) {
        self.configuration = configuration
    }

    // MARK: - 要求

    /// ツールを呼ぶ。成功・失敗にかかわらず、アプリの返事を返す。
    /// つなげない・時間切れ・切断は `MCPBridgeClientError` を投げる。
    func call(tool: String, arguments: JSONValue?) async throws -> MCPBridgeResponse {
        var connection = try await ensureConnection()
        // 待っている間に切れた接続には、まだ何も送っていないので、つなぎ直してよい。
        if self.connection !== connection {
            connection = try await ensureConnection()
        }
        guard self.connection === connection else { throw MCPBridgeClientError.disconnected }

        let id = connection.nextID
        connection.nextID += 1
        let request = MCPBridgeRequest(id: id, tool: tool, arguments: arguments)
        guard let line = MCPBridgeCoding.line(request) else { throw MCPBridgeClientError.disconnected }
        let timeout = configuration.responseTimeout
        let target = connection

        return try await withCheckedThrowingContinuation { continuation in
            target.pending[id] = continuation
            target.timeouts[id] = Task { [weak self] in
                try? await Task.sleep(for: .seconds(timeout))
                guard !Task.isCancelled else { return }
                await self?.fail(id: id, on: target, error: .timedOut)
            }
            target.io.write(line) { [weak self] error in
                guard error != nil else { return }
                Task { await self?.fail(id: id, on: target, error: .disconnected) }
            }
        }
    }

    // MARK: - 接続

    private func ensureConnection() async throws -> Connection {
        if let connection { return connection }
        if let connectTask { return try await connectTask.value }
        let task = Task { try await self.establish() }
        connectTask = task
        return try await task.value
    }

    /// つなぐ。つながらなければアプリを起動し(1 回だけ)、つながるまで待つ。
    private func establish() async throws -> Connection {
        defer { connectTask = nil }
        var launched = false
        var deadline = Date()
        while true {
            switch connectToApp() {
            case .connected(let fd):
                let connection = adopt(fd)
                self.connection = connection
                return connection
            case .failed(let reason):
                // アプリが動いていない(ソケットがない、受け付けていない)以外では、起動しない。
                throw MCPBridgeClientError.connectFailed(reason)
            case .notRunning:
                break
            }
            if !launched {
                launched = true
                deadline = Date().addingTimeInterval(configuration.launchTimeout)
                if let launch = configuration.launchApp {
                    do {
                        try await launch()
                    } catch {
                        throw MCPBridgeClientError.launchFailed
                    }
                }
            }
            if Date() >= deadline { throw MCPBridgeClientError.launchFailed }
            try? await Task.sleep(for: .seconds(configuration.retryInterval))
        }
    }

    private enum ConnectResult {
        case connected(Int32)
        /// どのパスも、ソケットがない(ENOENT)か、受け付けていない(ECONNREFUSED)。
        case notRunning
        /// それ以外の失敗の理由。
        case failed(String)
    }

    private func connectToApp() -> ConnectResult {
        var otherFailure: String?
        for path in configuration.socketPaths {
            // 使えないパスは、アプリが動いていないのと同じに扱う(otherFailure に入れない)。
            guard configuration.isUsablePath(path) else { continue }
            do {
                return .connected(try UnixSocket.connect(to: path))
            } catch let error as UnixSocketError {
                if error.code != ENOENT && error.code != ECONNREFUSED, otherFailure == nil {
                    otherFailure = error.description
                }
            } catch {
                if otherFailure == nil { otherFailure = "\(error)" }
            }
        }
        if let otherFailure { return .failed(otherFailure) }
        return .notRunning
    }

    private func adopt(_ fd: Int32) -> Connection {
        let (stream, continuation) = AsyncStream<Data>.makeStream()
        let io = MCPBridgeIO(
            fd: fd,
            onLine: { continuation.yield($0) },
            onClose: { continuation.finish() }
        )
        let connection = Connection(io: io)
        connection.reader = Task { [weak self, connection] in
            for await line in stream {
                await self?.receive(line, on: connection)
            }
            await self?.connectionClosed(connection)
        }
        io.start()
        return connection
    }

    // MARK: - 返事・切断

    private func receive(_ line: Data, on connection: Connection) {
        guard let response = MCPBridgeCoding.decode(MCPBridgeResponse.self, from: line) else { return }
        // 時間切れの後に遅れて届いた返事は、待っている要求がないので捨てる。
        guard let continuation = connection.pending.removeValue(forKey: response.id) else {
            discardedResponseCount += 1
            return
        }
        connection.timeouts.removeValue(forKey: response.id)?.cancel()
        continuation.resume(returning: response)
    }

    private func fail(id: Int, on connection: Connection, error: MCPBridgeClientError) {
        guard let continuation = connection.pending.removeValue(forKey: id) else { return }
        connection.timeouts.removeValue(forKey: id)?.cancel()
        continuation.resume(throwing: error)
    }

    private func connectionClosed(_ connection: Connection) {
        if self.connection === connection { self.connection = nil }
        connection.io.close()
        let pending = connection.pending
        connection.pending = [:]
        for task in connection.timeouts.values { task.cancel() }
        connection.timeouts = [:]
        for continuation in pending.values { continuation.resume(throwing: MCPBridgeClientError.disconnected) }
    }
}
