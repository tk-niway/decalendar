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

    private let endpoint: MCPBridgeEndpoint
    private let handler: Handler
    private let acceptQueue = DispatchQueue(label: "decalendar.mcp.accept")
    private let lock = NSLock()

    private var _status: Status = .failed(String(localized: "まだ始めていません"))
    private var listenFD: Int32 = -1
    private var source: DispatchSourceRead?
    private var listeningPath: String?
    private var socketIdentity: (device: dev_t, inode: ino_t)?
    private var connections: [ObjectIdentifier: MCPBridgeIO] = [:]

    init(endpoint: MCPBridgeEndpoint = .standard, handler: @escaping Handler) {
        self.endpoint = endpoint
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

    /// 待ち受けているソケットのパス。待ち受け中でなければ nil。
    var path: String? {
        lock.lock()
        defer { lock.unlock() }
        return listeningPath
    }

    // MARK: - 始める・終える

    /// 待ち受けを始める。待ち受け中なら何もしない。「ほかの decalendar が受け持っている」「失敗」のときは、試し直す。
    @discardableResult
    func start() -> Status {
        lock.lock()
        if case .listening = _status {
            lock.unlock()
            return .listening
        }
        lock.unlock()

        var lastError = String(localized: "不明なエラー")
        for path in endpoint.candidates {
            do {
                switch try listen(at: path) {
                case .listening:
                    return setStatus(.listening)
                case .otherInstance:
                    return setStatus(.otherInstance)
                default:
                    break
                }
            } catch {
                lastError = "\(error)"
            }
        }
        return setStatus(.failed(lastError))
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

    private func setStatus(_ status: Status) -> Status {
        lock.lock()
        _status = status
        lock.unlock()
        return status
    }

    /// 1 つのパスで待ち受ける。ほかの decalendar がそのパスで待ち受けていれば `.otherInstance`。
    private func listen(at path: String) throws -> Status {
        try endpoint.prepareDirectory(for: path)

        var info = stat()
        if lstat(path, &info) == 0 {
            // つながったら、ほかの decalendar が使っている。
            if let fd = try? UnixSocket.connect(to: path) {
                Darwin.close(fd)
                return .otherInstance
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
        listenFD = fd
        self.source = source
        listeningPath = path
        socketIdentity = (info.st_dev, info.st_ino)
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
        let ios = Array(connections.values)
        self.source = nil
        listeningPath = nil
        socketIdentity = nil
        listenFD = -1
        connections = [:]
        _status = .failed(String(localized: "止めました"))
        lock.unlock()

        source?.cancel()
        for io in ios { io.close() }
        if let path, let identity {
            var info = stat()
            if lstat(path, &info) == 0, info.st_dev == identity.device, info.st_ino == identity.inode {
                unlink(path)
            }
        }
    }

    deinit {
        stop()
    }

    // MARK: - 接続

    private func acceptConnections(listenFD: Int32) {
        while let fd = UnixSocket.accept(listenFD) {
            guard UnixSocket.peerIsCurrentUser(fd) else {
                Darwin.close(fd)
                continue
            }
            addConnection(fd)
        }
    }

    private func addConnection(_ fd: Int32) {
        // 接続を作る前に、onClose から自分を取り除けるよう、箱を用意する。
        let box = ConnectionBox()
        let io = MCPBridgeIO(
            fd: fd,
            onLine: { [weak self, box] line in
                guard let io = box.io else { return }
                self?.receive(line, on: io)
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

    private final class ConnectionBox: @unchecked Sendable {
        var io: MCPBridgeIO?
    }

    /// 1 行の要求を処理する。`id` が読めない行は、接続を閉じる。
    private func receive(_ line: Data, on io: MCPBridgeIO) {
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
        let handler = self.handler
        Task { [weak self] in
            let response = await handler(request)
            self?.write(response, to: io)
        }
    }

    private func write(_ response: MCPBridgeResponse, to io: MCPBridgeIO) {
        guard let line = MCPBridgeCoding.line(response) else { return }
        // 相手が閉じていれば、書き込みは失敗する(結果は捨てる)。
        io.write(line)
    }
}
