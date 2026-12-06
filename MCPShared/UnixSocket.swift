import Darwin
import Foundation

/// POSIX のソケットの失敗。
nonisolated struct UnixSocketError: Error, CustomStringConvertible, Sendable {
    let operation: String
    let code: Int32

    var description: String {
        "\(operation): \(String(cString: strerror(code)))"
    }
}

/// Unix ドメインソケットの薄い包み(F12)。ファイル記述子は呼び出し側が閉じる。
nonisolated enum UnixSocket {
    /// `sun_path` に入るパスの長さの上限(終端を含まない)。
    static let maxPathLength: Int = {
        var address = sockaddr_un()
        return MemoryLayout.size(ofValue: address.sun_path) - 1
    }()

    static func fits(_ path: String) -> Bool {
        path.utf8.count <= maxPathLength
    }

    private static func makeAddress(_ path: String) throws -> sockaddr_un {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count <= maxPathLength else { throw UnixSocketError(operation: "path", code: ENAMETOOLONG) }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            for (index, byte) in bytes.enumerated() { buffer[index] = byte }
            buffer[bytes.count] = 0
        }
        return address
    }

    private static func withSockAddr<R>(_ address: sockaddr_un, _ body: (UnsafePointer<sockaddr>, socklen_t) -> R) -> R {
        var copy = address
        return withUnsafePointer(to: &copy) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    private static func makeSocket() throws -> Int32 {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw UnixSocketError(operation: "socket", code: errno) }
        var on: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        return fd
    }

    /// 待ち受けのソケットを作る。`bind` の直後、`listen` の前に `chmod 0600` する。ノンブロッキング。
    static func listen(at path: String) throws -> Int32 {
        let address = try makeAddress(path)
        let fd = try makeSocket()
        let bound = withSockAddr(address) { Darwin.bind(fd, $0, $1) }
        guard bound == 0 else {
            let code = errno
            Darwin.close(fd)
            throw UnixSocketError(operation: "bind", code: code)
        }
        guard chmod(path, 0o600) == 0 else {
            let code = errno
            Darwin.close(fd)
            unlink(path)
            throw UnixSocketError(operation: "chmod", code: code)
        }
        guard Darwin.listen(fd, 16) == 0 else {
            let code = errno
            Darwin.close(fd)
            unlink(path)
            throw UnixSocketError(operation: "listen", code: code)
        }
        let flags = fcntl(fd, F_GETFL)
        _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        return fd
    }

    /// つなぐ。相手の uid が自分と違えば失敗にする。
    static func connect(to path: String) throws -> Int32 {
        let address = try makeAddress(path)
        let fd = try makeSocket()
        let result = withSockAddr(address) { Darwin.connect(fd, $0, $1) }
        guard result == 0 else {
            let code = errno
            Darwin.close(fd)
            throw UnixSocketError(operation: "connect", code: code)
        }
        guard peerIsCurrentUser(fd) else {
            Darwin.close(fd)
            throw UnixSocketError(operation: "getpeereid", code: EPERM)
        }
        return fd
    }

    /// 受けた接続の相手が、同じユーザーか。
    static func peerIsCurrentUser(_ fd: Int32) -> Bool {
        var uid: uid_t = 0
        var gid: gid_t = 0
        guard getpeereid(fd, &uid, &gid) == 0 else { return false }
        return uid == getuid()
    }

    /// `accept` の結果。
    enum AcceptResult: Equatable, Sendable {
        /// 受けた接続。
        case accepted(Int32)
        /// 今はもうない。
        case wouldBlock
        /// 一時的でない失敗(errno)。
        case failed(Int32)
    }

    /// `accept` が失敗したときの扱い。errno から決める(テストのため、純粋な関数に分ける)。
    enum AcceptFailureAction: Equatable, Sendable {
        /// 受け直す(`EINTR`: 割り込み、`ECONNABORTED`: 相手が先に切った)。
        case retry
        /// 待つ(`EAGAIN`、`EWOULDBLOCK`: 今はもうない)。
        case wait
        /// あきらめる(それ以外。`EMFILE`、`ENFILE`、`ENOBUFS`、`ENOMEM`、`EBADF`、`EINVAL` など)。
        case giveUp
    }

    static func acceptFailureAction(errno code: Int32) -> AcceptFailureAction {
        switch code {
        case EINTR, ECONNABORTED: .retry
        case EAGAIN, EWOULDBLOCK: .wait
        default: .giveUp
        }
    }

    /// 接続を 1 つ受ける。失敗は `acceptFailureAction` で振り分け、`.retry` なら受け直す。
    static func accept(_ listenFD: Int32) -> AcceptResult {
        while true {
            let fd = Darwin.accept(listenFD, nil, nil)
            if fd >= 0 {
                var on: Int32 = 1
                setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
                _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
                return .accepted(fd)
            }
            let code = errno
            switch acceptFailureAction(errno: code) {
            case .retry: continue
            case .wait: return .wouldBlock
            case .giveUp: return .failed(code)
            }
        }
    }
}
