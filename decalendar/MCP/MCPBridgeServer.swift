import Darwin
import Dispatch
import Foundation

/// ヘルパー(`decalendar-mcp`)からの接続を受ける Unix ソケットのサーバー(F12)。
/// 受けた要求は `handler`(メインスレッドの `MCPToolHandler`)に渡し、結果を同じ接続に返す。
nonisolated final class MCPBridgeServer: @unchecked Sendable {
    enum Status: Equatable, Sendable {
        /// 待ち受け中。
        case listening
        /// ほかの場所の decalendar が待ち受けている(ソケットは 1 つのため)。
        case otherInstance
        /// 待ち受けられなかった(理由)。
        case failed(String)
    }

    typealias Handler = @Sendable (MCPBridgeRequest) async -> MCPBridgeResponse

    /// `path` で、ほかのプロセスが待ち受けているか(つながれば true)。
    static let isListening: @Sendable (String) -> Bool = { path in
        guard let fd = try? UnixSocket.connect(to: path) else { return false }
        Darwin.close(fd)
        return true
    }

    private let endpoint: MCPBridgeEndpoint
    private let handler: Handler
    private let maxConnections: Int
    private let maxPendingRequestsPerConnection: Int
    private let rejectTimeout: TimeInterval
    private let probe: @Sendable (String) -> Bool
    private let accept: @Sendable (Int32) -> UnixSocket.AcceptResult
    private let acceptQueue = DispatchQueue(label: "decalendar.mcp.accept")
    /// `start()` と `refresh()` を、メインスレッドの外で行うためのキュー。
    private let controlQueue = DispatchQueue(label: "decalendar.mcp.control")
    private let lock = NSLock()

    private var _status: Status = .failed(String(localized: "まだ始めていません"))
    private var listenFD: Int32 = -1
    private var source: DispatchSourceRead?
    private var listeningPath: String?
    private var socketIdentity: (device: dev_t, inode: ino_t)?
    private var connections: [ObjectIdentifier: MCPBridgeIO] = [:]
    /// 上限を超えた接続。断りの返事を書いて閉じるだけで、要求は処理しない。
    private var rejectingConnections: [ObjectIdentifier: MCPBridgeIO] = [:]
    /// 処理中の要求の合計(テスト用)。
    private var pendingTotal = 0
    /// `stop()` のたびに増える。途中の `start()` が、止められた後に待ち受けや状態を残さないための番号。
    private var generation = 0

    /// - Parameters:
    ///   - maxConnections: 同時につなげる数。使っていない接続も数える(ヘルパーは、AI クライアントを開いている間、つなぎ続ける)。
    ///   - maxPendingRequestsPerConnection: 1 本の接続で、返事がまだの要求の数。
    ///   - rejectTimeout: 断るだけの接続を、要求が来ないまま閉じるまでの秒数。
    ///   - probe: ほかの decalendar が待ち受けているかの確認(テストで差し替える)。
    ///   - accept: 接続を受ける処理(テストで差し替える)。
    init(
        endpoint: MCPBridgeEndpoint = .standard,
        maxConnections: Int = 64,
        maxPendingRequestsPerConnection: Int = 32,
        rejectTimeout: TimeInterval = 5,
        probe: @escaping @Sendable (String) -> Bool = MCPBridgeServer.isListening,
        accept: @escaping @Sendable (Int32) -> UnixSocket.AcceptResult = UnixSocket.accept,
        handler: @escaping Handler
    ) {
        self.endpoint = endpoint
        self.maxConnections = maxConnections
        self.maxPendingRequestsPerConnection = maxPendingRequestsPerConnection
        self.rejectTimeout = rejectTimeout
        self.probe = probe
        self.accept = accept
        self.handler = handler
    }

    var status: Status {
        lock.lock()
        defer { lock.unlock() }
        return _status
    }

    /// 今つながっている接続の数。
    var connectionCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return connections.count
    }

    /// 処理中の要求の数(全接続の合計)。
    var pendingRequestCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return pendingTotal
    }

    /// 待ち受けているソケットのパス。待ち受け中でなければ nil。
    var path: String? {
        lock.lock()
        defer { lock.unlock() }
        return listeningPath
    }

    // MARK: - 始める・終える

    /// 待ち受けを始める。待ち受け中なら何もしない。「ほかの decalendar が受け持っている」「失敗」のときは、試し直す。
    /// 途中で `stop()` が呼ばれたら、次へ進まず、状態にも触らずに、そのときの状態を返す。
    @discardableResult
    func start() -> Status {
        lock.lock()
        if case .listening = _status {
            lock.unlock()
            return .listening
        }
        let generation = self.generation
        lock.unlock()

        var lastError = String(localized: "不明なエラー")
        for path in endpoint.candidates {
            if isCancelled(generation) { return status }
            do {
                switch try listen(at: path, generation: generation) {
                case .listening, .cancelled:
                    return status
                case .otherInstance:
                    return setStatusIfCurrent(.otherInstance, generation: generation)
                }
            } catch {
                lastError = "\(error)"
            }
        }
        return setStatusIfCurrent(.failed(lastError), generation: generation)
    }

    /// `start()` を専用のキューで行う(ほかの decalendar の確認でメインスレッドを止めないため)。
    func startInBackground() async -> Status {
        await withCheckedContinuation { continuation in
            controlQueue.async { continuation.resume(returning: self.start()) }
        }
    }

    /// `refresh()` を専用のキューで行う。
    func refreshInBackground() async -> Status {
        await withCheckedContinuation { continuation in
            controlQueue.async { continuation.resume(returning: self.refresh()) }
        }
    }

    /// 毎分の見直し。待ち受け中でも、ソケットのファイルが消えた・置き換わった(`st_dev`・`st_ino` が違う)ときは、作り直す。
    /// 待ち受け中でなければ、試し直す。
    @discardableResult
    func refresh() -> Status {
        lock.lock()
        let current = _status
        let path = listeningPath
        let identity = socketIdentity
        lock.unlock()
        guard case .listening = current, let path, let identity else { return start() }
        var info = stat()
        if lstat(path, &info) == 0, info.st_dev == identity.device, info.st_ino == identity.inode {
            return .listening
        }
        stop()
        return start()
    }

    /// `stop()` が呼ばれて世代が変わったか。
    private func isCancelled(_ generation: Int) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return self.generation != generation
    }

    /// 世代が同じときだけ状態を書き込み、書き込んだ後の状態を返す。
    private func setStatusIfCurrent(_ status: Status, generation: Int) -> Status {
        lock.lock()
        defer { lock.unlock() }
        if self.generation == generation { _status = status }
        return _status
    }

    private enum ListenOutcome {
        case listening
        case otherInstance
        /// 途中で `stop()` が呼ばれた。何も残していない。
        case cancelled
    }

    /// 1 つのパスで待ち受ける。ほかの decalendar がそのパスで待ち受けていれば `.otherInstance`。
    private func listen(at path: String, generation: Int) throws -> ListenOutcome {
        try endpoint.prepareDirectory(for: path)

        var info = stat()
        if lstat(path, &info) == 0 {
            // つながったら、ほかの decalendar が使っている。
            if probe(path) {
                return isCancelled(generation) ? .cancelled : .otherInstance
            }
            // つながらなければ前回の残りとみなす。消すのは、ソケットで、持ち主が自分のときだけ。
            guard (info.st_mode & S_IFMT) == S_IFSOCK, info.st_uid == getuid() else {
                throw UnixSocketError(operation: "stale", code: EEXIST)
            }
            unlink(path)
        }

        let fd = try UnixSocket.listen(at: path)
        guard lstat(path, &info) == 0 else {
            Darwin.close(fd)
            throw UnixSocketError(operation: "lstat", code: errno)
        }

        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: acceptQueue)
        source.setEventHandler { [weak self] in self?.acceptConnections(listenFD: fd) }
        source.setCancelHandler { Darwin.close(fd) }

        lock.lock()
        guard self.generation == generation else {
            lock.unlock()
            // 止められた後。作ったものを残さない(取り消してから動かすと、取り消しの処理で fd が閉じる)。
            source.cancel()
            source.resume()
            removeSocketFileIfOwned(path: path, identity: (info.st_dev, info.st_ino))
            return .cancelled
        }
        listenFD = fd
        self.source = source
        listeningPath = path
        socketIdentity = (info.st_dev, info.st_ino)
        _status = .listening
        lock.unlock()
        source.resume()
        return .listening
    }

    /// 待ち受けを止める。ソケットのファイルは、作ったものと同じ(`st_dev`・`st_ino` が同じ)ときだけ消す。
    func stop() {
        lock.lock()
        let source = self.source
        let path = listeningPath
        let identity = socketIdentity
        let ios = Array(connections.values) + Array(rejectingConnections.values)
        self.source = nil
        listeningPath = nil
        socketIdentity = nil
        listenFD = -1
        connections = [:]
        rejectingConnections = [:]
        generation += 1
        _status = .failed(String(localized: "止めました"))
        lock.unlock()

        source?.cancel()
        for io in ios { io.close() }
        if let path, let identity { removeSocketFileIfOwned(path: path, identity: identity) }
    }

    /// accept が続けて失敗するときに、待ち受けだけを止める。つながっている接続は続ける。
    /// 状態を失敗にするので、毎分の見直し(`refresh()`)が待ち受けに戻す。
    private func stopListening(reason: String, listenFD failedFD: Int32) {
        lock.lock()
        // 見直しなどで、別の待ち受けに替わっていれば、触らない。
        guard listenFD == failedFD else {
            lock.unlock()
            return
        }
        let source = self.source
        let path = listeningPath
        let identity = socketIdentity
        self.source = nil
        listeningPath = nil
        socketIdentity = nil
        listenFD = -1
        _status = .failed(reason)
        lock.unlock()

        source?.cancel()
        if let path, let identity { removeSocketFileIfOwned(path: path, identity: identity) }
    }

    /// ソケットのファイルを、作ったものと同じ(`st_dev`・`st_ino` が同じ)ときだけ消す。
    private func removeSocketFileIfOwned(path: String, identity: (device: dev_t, inode: ino_t)) {
        var info = stat()
        if lstat(path, &info) == 0, info.st_dev == identity.device, info.st_ino == identity.inode {
            unlink(path)
        }
    }

    deinit {
        stop()
    }

    // MARK: - 接続

    private func acceptConnections(listenFD: Int32) {
        while true {
            switch accept(listenFD) {
            case .accepted(let fd):
                guard UnixSocket.peerIsCurrentUser(fd) else {
                    Darwin.close(fd)
                    continue
                }
                lock.lock()
                let isFull = connections.count >= maxConnections
                lock.unlock()
                // すでにつながっている接続は閉じない。新しい接続だけを断る。
                if isFull {
                    addRejectingConnection(fd)
                } else {
                    addConnection(fd)
                }
            case .wouldBlock:
                return
            case .failed(let code):
                stopListening(reason: "\(UnixSocketError(operation: "accept", code: code))", listenFD: listenFD)
                return
            }
        }
    }

    private func addConnection(_ fd: Int32) {
        // 接続を作る前に、onClose から自分を取り除けるよう、箱を用意する。
        let box = ConnectionBox()
        let io = MCPBridgeIO(
            fd: fd,
            onLine: { [weak self, box] line in
                self?.receive(line, on: box)
            },
            onClose: { [weak self, box] in
                guard let self, let io = box.io else { return }
                lock.lock()
                connections.removeValue(forKey: ObjectIdentifier(io))
                lock.unlock()
            }
        )
        box.io = io
        lock.lock()
        connections[ObjectIdentifier(io)] = io
        lock.unlock()
        io.start()
    }

    /// 上限を超えた接続。最初の 1 行の要求に「混み合っている」を返して閉じる。1 行も来なければ、`rejectTimeout` で閉じる。
    private func addRejectingConnection(_ fd: Int32) {
        lock.lock()
        // 断るだけの接続も上限までにする(fd を使い切らないため)。それも超えたら、返事なしで閉じる。
        guard rejectingConnections.count < maxConnections else {
            lock.unlock()
            Darwin.close(fd)
            return
        }
        lock.unlock()

        struct Header: Decodable { let id: Int }
        let box = ConnectionBox()
        let io = MCPBridgeIO(
            fd: fd,
            onLine: { [weak self, box] line in
                guard let self, let io = box.io else { return }
                lock.lock()
                let alreadyHandled = box.rejected
                box.rejected = true
                lock.unlock()
                guard !alreadyHandled else { return }
                if let header = MCPBridgeCoding.decode(Header.self, from: line) {
                    rejectAndClose(id: header.id, on: io)
                } else {
                    io.close()
                }
            },
            onClose: { [weak self, box] in
                guard let self, let io = box.io else { return }
                lock.lock()
                rejectingConnections.removeValue(forKey: ObjectIdentifier(io))
                lock.unlock()
            }
        )
        box.io = io
        lock.lock()
        rejectingConnections[ObjectIdentifier(io)] = io
        lock.unlock()
        io.start()
        acceptQueue.asyncAfter(deadline: .now() + rejectTimeout) { io.close() }
    }

    private final class ConnectionBox: @unchecked Sendable {
        var io: MCPBridgeIO?
        /// 返事がまだの要求の数(`lock` で守る)。
        var pendingCount = 0
        /// 断りの返事を書き始めたか(`lock` で守る)。
        var rejected = false
    }

    /// 断りの返事を書き、書き終えてから閉じる(何も処理していないことを、相手に伝える)。
    private func rejectAndClose(id: Int, on io: MCPBridgeIO) {
        guard let line = MCPBridgeCoding.line(MCPBridgeResponse.failure(id: id, message: MCPMessages.busy)) else {
            io.close()
            return
        }
        io.write(line) { _ in io.close() }
    }

    /// 1 行の要求を処理する。`id` が読めない行は、接続を閉じる。
    private func receive(_ line: Data, on box: ConnectionBox) {
        guard let io = box.io else { return }
        // 断った接続の、あとから届いた行は処理しない(返事のない副作用を残さない)。
        lock.lock()
        let alreadyRejected = box.rejected
        lock.unlock()
        guard !alreadyRejected else { return }
        struct Header: Decodable { let v: Int?; let id: Int }
        guard let header = MCPBridgeCoding.decode(Header.self, from: line) else {
            io.close()
            return
        }
        guard header.v == MCPBridgeRequest.currentVersion else {
            write(.failure(id: header.id, message: MCPMessages.versionMismatch), to: io)
            return
        }
        guard let request = MCPBridgeCoding.decode(MCPBridgeRequest.self, from: line) else {
            write(.failure(id: header.id, message: MCPMessages.malformedRequest), to: io)
            return
        }
        lock.lock()
        guard !box.rejected, box.pendingCount < maxPendingRequestsPerConnection else {
            let first = !box.rejected
            box.rejected = true
            lock.unlock()
            // この接続は、これ以降の行を処理しない。ほかの接続は続ける。
            guard first else { return }
            rejectAndClose(id: request.id, on: io)
            return
        }
        box.pendingCount += 1
        pendingTotal += 1
        lock.unlock()
        let handler = self.handler
        Task { [weak self] in
            let response = await handler(request)
            self?.write(response, to: io)
            self?.finishRequest(on: box)
        }
    }

    private func finishRequest(on box: ConnectionBox) {
        lock.lock()
        box.pendingCount -= 1
        pendingTotal -= 1
        lock.unlock()
    }

    private func write(_ response: MCPBridgeResponse, to io: MCPBridgeIO) {
        guard let line = MCPBridgeCoding.line(response) else { return }
        // 相手が閉じていれば、書き込みは失敗する(結果は捨てる)。
        io.write(line)
    }
}
