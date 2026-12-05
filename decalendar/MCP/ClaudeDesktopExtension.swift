import AppKit
import Foundation

/// Claude Desktop の拡張機能(`.mcpb`)を作って開く(F12)。
enum ClaudeDesktopExtension {
    /// Claude Desktop のバンドル ID。
    static let claudeBundleID = "com.anthropic.claudefordesktop"

    enum Outcome: Equatable {
        /// Claude Desktop で開いた(インストール画面が出る)。
        case opened
        /// Claude Desktop で開けなかったので、ファイルを Finder で表示した。
        case revealedInFinder
        /// ファイルを作れなかった。
        case creationFailed
    }

    struct PackageError: Error {
        let message: String
    }

    /// 出力先: `~/Library/Application Support/decalendar/decalendar.mcpb`(上書き)。
    static var defaultOutputURL: URL {
        URL(fileURLWithPath: MCPBridgeEndpoint.homeDirectory)
            .appendingPathComponent("Library/Application Support/decalendar/decalendar.mcpb")
    }

    // MARK: - 作る

    /// 拡張機能のファイルを作る。作業用のフォルダーは作って、終わったら消す。
    /// - Parameters:
    ///   - helperPath: アプリの中のヘルパーの絶対パス。
    ///   - iconPNG: アイコン(512×512 の PNG)。nil ならアイコンなし。
    static func createPackage(helperPath: String, version: String, iconPNG: Data?, outputURL: URL) async throws {
        let fileManager = FileManager.default
        let work = fileManager.temporaryDirectory.appendingPathComponent("decalendar-mcpb-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: work) }

        let server = work.appendingPathComponent("server")
        try fileManager.createDirectory(at: server, withIntermediateDirectories: true)
        try MCPRegistration.manifestData(version: version, helperPath: helperPath, includesIcon: iconPNG != nil)
            .write(to: work.appendingPathComponent("manifest.json"))
        if let iconPNG { try iconPNG.write(to: work.appendingPathComponent("icon.png")) }
        let script = server.appendingPathComponent("decalendar-mcp")
        try MCPRegistration.launcherScript(helperPath: helperPath).write(to: script, atomically: true, encoding: .utf8)
        try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)

        // `--keepParent` を付けないので、manifest.json が zip の最上位に入る。実行権は残る。
        try fileManager.createDirectory(at: outputURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let temporaryOutput = work.deletingLastPathComponent().appendingPathComponent("decalendar-\(UUID().uuidString).mcpb")
        defer { try? fileManager.removeItem(at: temporaryOutput) }
        try await run("/usr/bin/ditto", ["-c", "-k", "--norsrc", "--noextattr", work.path, temporaryOutput.path])
        if fileManager.fileExists(atPath: outputURL.path) {
            _ = try fileManager.replaceItemAt(outputURL, withItemAt: temporaryOutput)
        } else {
            try fileManager.moveItem(at: temporaryOutput, to: outputURL)
        }
    }

    private static func run(_ executable: String, _ arguments: [String]) async throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let status: Int32 = try await withCheckedThrowingContinuation { continuation in
            process.terminationHandler = { continuation.resume(returning: $0.terminationStatus) }
            do {
                try process.run()
            } catch {
                process.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        guard status == 0 else { throw PackageError(message: "\(executable) exited with status \(status)") }
    }

    /// アプリのアイコンを 512×512 の PNG にする。取れなければ nil。
    static func appIconPNG() -> Data? {
        guard let image = NSImage(named: NSImage.applicationIconName) else { return nil }
        let pixels = 512
        guard let representation = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ), let context = NSGraphicsContext(bitmapImageRep: representation) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        image.draw(in: NSRect(x: 0, y: 0, width: pixels, height: pixels), from: .zero, operation: .copy, fraction: 1)
        NSGraphicsContext.restoreGraphicsState()
        return representation.representation(using: .png, properties: [:])
    }

    // MARK: - 開く

    /// 拡張機能のファイルを作り直して、Claude Desktop で開く。
    /// Claude Desktop が見つからない・開けないときは、ファイルを Finder で表示する。ファイルを作れなければ `.creationFailed`。
    static func addToClaudeDesktop(helperPath: String, version: String) async -> Outcome {
        let output = defaultOutputURL
        do {
            try await createPackage(helperPath: helperPath, version: version, iconPNG: appIconPNG(), outputURL: output)
        } catch {
            return .creationFailed
        }
        let workspace = NSWorkspace.shared
        if let claude = workspace.urlForApplication(withBundleIdentifier: claudeBundleID) {
            do {
                try await workspace.open([output], withApplicationAt: claude, configuration: NSWorkspace.OpenConfiguration())
                return .opened
            } catch {
                // 下で Finder に出す。
            }
        }
        workspace.activateFileViewerSelecting([output])
        return .revealedInFinder
    }
}
