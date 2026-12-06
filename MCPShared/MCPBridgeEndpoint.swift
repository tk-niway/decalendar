import Darwin
import Foundation

/// ヘルパーとアプリがやり取りするソケットの場所(F12)。
/// 決まりのパス(`~/Library/Application Support/decalendar/`)と、代わりのパス(`/tmp/decalendar-<uid>/`)を持つ。
nonisolated struct MCPBridgeEndpoint: Sendable, Equatable {
    /// 決まりのパス。ソケットのフォルダーは `0700` にする(なければ作る)。
    let primaryPath: String
    /// 代わりのパス。フォルダーは `lstat` で安全か確かめる(なければ `0700` で作る)。
    let fallbackPath: String

    init(primaryPath: String, fallbackPath: String) {
        self.primaryPath = primaryPath
        self.fallbackPath = fallbackPath
    }

    /// 既定の場所。
    static var standard: MCPBridgeEndpoint {
        let fileName = socketFileName
        return MCPBridgeEndpoint(
            primaryPath: "\(homeDirectory)/Library/Application Support/decalendar/\(fileName)",
            fallbackPath: "/tmp/decalendar-\(getuid())/\(fileName)"
        )
    }

    /// Debug ビルドは別のファイルにする(手元のビルドとインストール済みのアプリが同時に動いても混ざらない)。
    static var socketFileName: String {
        #if DEBUG
        "mcp-debug.sock"
        #else
        "mcp.sock"
        #endif
    }

    /// `getpwuid` のホーム。環境変数 `HOME` は使わない(クライアントが変えていることがある)。
    static var homeDirectory: String {
        if let entry = getpwuid(getuid()), let dir = entry.pointee.pw_dir {
            return String(cString: dir)
        }
        return NSHomeDirectory()
    }

    /// 使うパスを、試す順に返す。決まりのパスが `sun_path` に収まらないときは、代わりのパスだけ。
    var candidates: [String] {
        UnixSocket.fits(primaryPath) ? [primaryPath, fallbackPath] : [fallbackPath]
    }

    /// パスが代わりのパスか。
    func isFallback(_ path: String) -> Bool {
        path == fallbackPath && path != primaryPath
    }

    // MARK: - フォルダーの用意

    /// ソケットを置くフォルダーを使える状態にする。
    /// 決まりのパスのフォルダーは、なければ作り、あれば `chmod 0700` で直す。
    /// 代わりのパスのフォルダーは、シンボリックリンクでないこと、持ち主が自分であること、`0700` であることを確かめる。
    func prepareDirectory(for path: String) throws {
        let directory = (path as NSString).deletingLastPathComponent
        if isFallback(path) {
            try prepareFallbackDirectory(directory)
        } else {
            try prepareDirectory(directory)
        }
    }

    private func prepareDirectory(_ directory: String) throws {
        do {
            try FileManager.default.createDirectory(
                atPath: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700]
            )
        } catch {
            throw UnixSocketError(operation: "mkdir", code: Self.posixCode(of: error))
        }
        guard chmod(directory, 0o700) == 0 else { throw UnixSocketError(operation: "chmod", code: errno) }
    }

    /// エラーの中の POSIX の errno。取れなければ、Cocoa のエラーから近いものを選ぶ。
    private static func posixCode(of error: Error) -> Int32 {
        let nsError = error as NSError
        if nsError.domain == NSPOSIXErrorDomain { return Int32(nsError.code) }
        if let underlying = nsError.userInfo[NSUnderlyingErrorKey] as? NSError, underlying.domain == NSPOSIXErrorDomain {
            return Int32(underlying.code)
        }
        switch nsError.code {
        case NSFileWriteNoPermissionError: return EACCES
        case NSFileNoSuchFileError, NSFileReadNoSuchFileError: return ENOENT
        case NSFileWriteFileExistsError: return EEXIST
        case NSFileWriteOutOfSpaceError: return ENOSPC
        default: return EIO
        }
    }

    private func prepareFallbackDirectory(_ directory: String) throws {
        var info = stat()
        if lstat(directory, &info) != 0 {
            guard errno == ENOENT else { throw UnixSocketError(operation: "lstat", code: errno) }
            guard mkdir(directory, 0o700) == 0 else { throw UnixSocketError(operation: "mkdir", code: errno) }
            guard chmod(directory, 0o700) == 0 else { throw UnixSocketError(operation: "chmod", code: errno) }
        }
        try Self.validateFallbackDirectory(directory)
    }

    /// 代わりのパスのフォルダーが使えるかを、作らずに確かめる(アプリが作るときと同じ規則)。
    /// シンボリックリンクでない(lstat)、ディレクトリ、持ち主が自分、権限が 0700。
    static func validateFallbackDirectory(_ directory: String) throws {
        var info = stat()
        guard lstat(directory, &info) == 0 else { throw UnixSocketError(operation: "lstat", code: errno) }
        guard (info.st_mode & S_IFMT) == S_IFDIR else { throw UnixSocketError(operation: "directory", code: ENOTDIR) }
        guard info.st_uid == getuid() else { throw UnixSocketError(operation: "owner", code: EPERM) }
        guard (info.st_mode & 0o777) == 0o700 else { throw UnixSocketError(operation: "mode", code: EPERM) }
    }

    /// ヘルパーがつなぐ前の確認。代わりのパスはフォルダーを確かめ、決まりのパスはそのまま true(扱いを変えない)。
    /// 使えないフォルダーのパスは、最初から試さない(他人が先に作ったフォルダーの偽のソケットにつながないため)。
    func isUsableForConnecting(_ path: String) -> Bool {
        guard isFallback(path) else { return true }
        do {
            try Self.validateFallbackDirectory((path as NSString).deletingLastPathComponent)
            return true
        } catch {
            return false
        }
    }
}
