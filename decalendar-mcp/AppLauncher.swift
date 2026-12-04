import Darwin
import Foundation

/// このヘルパーが入っているアプリを探して、前面に出さずに起動する(F12)。
/// AppKit は使わない(LaunchServices がヘルパーをアプリ本体と同じものとみなさないようにするため)。
enum AppLocator {
    /// 自分の実行ファイルのパス。シンボリックリンクは解決する。
    static func executablePath() -> String? {
        var size: UInt32 = 0
        _ = _NSGetExecutablePath(nil, &size)
        var buffer = [CChar](repeating: 0, count: Int(size) + 1)
        var path: String?
        if _NSGetExecutablePath(&buffer, &size) == 0 {
            path = String(decoding: buffer.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }, as: UTF8.self)
        } else if let argument = CommandLine.arguments.first {
            path = argument
        }
        guard let path else { return nil }
        guard let resolved = realpath(path, nil) else { return nil }
        defer { free(resolved) }
        return String(cString: resolved)
    }

    /// `<…>.app/Contents/MacOS/decalendar-mcp` の形のときだけ、その `.app` を返す。違う形なら nil(アプリの外で動いている)。
    static func appBundleURL(forExecutablePath path: String) -> URL? {
        let url = URL(fileURLWithPath: path)
        let macOS = url.deletingLastPathComponent()
        let contents = macOS.deletingLastPathComponent()
        let app = contents.deletingLastPathComponent()
        guard url.lastPathComponent == "decalendar-mcp",
              macOS.lastPathComponent == "MacOS",
              contents.lastPathComponent == "Contents",
              app.pathExtension == "app"
        else { return nil }
        return app
    }

    static func appBundleURL() -> URL? {
        executablePath().flatMap(appBundleURL(forExecutablePath:))
    }

    /// そのアプリの `Contents/Info.plist` の `CFBundleShortVersionString`。
    static func appVersion(of appURL: URL?) -> String? {
        guard let appURL else { return nil }
        let plist = appURL.appendingPathComponent("Contents/Info.plist")
        guard let dictionary = NSDictionary(contentsOf: plist) else { return nil }
        return dictionary["CFBundleShortVersionString"] as? String
    }
}

enum AppLauncher {
    struct Failure: Error {}

    /// `/usr/bin/open -g <アプリ>` で、前面に出さずに起動する。`open` が 0 以外で終わったら失敗。
    static func launch(appURL: URL) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-g", appURL.path]
        // 標準出力は MCP の通信に使うので、子プロセスには渡さない。
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let status: Int32 = try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { finished in
                continuation.resume(returning: finished.terminationStatus)
            }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        guard status == 0 else { throw Failure() }
    }
}
