import Foundation
import Testing
@testable import decalendar

/// 開き直すシェルの確認。本物の `open` は呼ばず、受け取った引数を一時のファイルに書く仮のスクリプトに差し替える。
struct AppRelauncherTests {
    private struct Sandbox {
        let directory: URL
        let outputFile: URL
        let fakeOpen: URL
        let fakeApp: URL

        init() throws {
            directory = FileManager.default.temporaryDirectory.appendingPathComponent("relauncher-\(UUID().uuidString)")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            outputFile = directory.appendingPathComponent("open-args.txt")
            fakeOpen = directory.appendingPathComponent("fake-open.sh")
            fakeApp = directory.appendingPathComponent("Fake.app")
            try "#!/bin/sh\necho \"$@\" > '\(outputFile.path).tmp' && mv '\(outputFile.path).tmp' '\(outputFile.path)'\n".write(to: fakeOpen, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fakeOpen.path)
            try FileManager.default.createDirectory(
                at: fakeApp.appendingPathComponent("Contents"), withIntermediateDirectories: true)
        }

        func writeVersion(_ version: String) throws {
            let plist: [String: Any] = ["CFBundleVersion": version]
            let data = try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0)
            try data.write(to: fakeApp.appendingPathComponent("Contents/Info.plist"))
        }

        func cleanUp() { try? FileManager.default.removeItem(at: directory) }
        var opened: Bool { FileManager.default.fileExists(atPath: outputFile.path) }
    }

    /// 条件が満たされるまで待つ(最大 `seconds` 秒)。
    private func wait(seconds: Double, until condition: () -> Bool) async {
        let deadline = Date().addingTimeInterval(seconds)
        while !condition(), Date() < deadline {
            try? await Task.sleep(for: .milliseconds(50))
        }
    }

    private func startChild(seconds: String) throws -> Process {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sleep")
        child.arguments = [seconds]
        try child.run()
        return child
    }

    @Test("アプリが終わるまで待ち、終わった後に -F とアプリのパスで開く")
    func waitsForExitThenOpens() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanUp() }
        // 子は、こちらが終わらせるまで動き続ける(負荷で時間がずれても、「動いている間は開かない」を確かめられる)。
        let child = try startChild(seconds: "60")
        defer { if child.isRunning { child.terminate() } }
        try AppRelauncher.spawn(
            pid: child.processIdentifier, appPath: sandbox.fakeApp.path, openCommand: sandbox.fakeOpen.path)

        try await Task.sleep(for: .milliseconds(500))
        #expect(child.isRunning)
        #expect(!sandbox.opened)

        child.terminate()
        child.waitUntilExit()
        await wait(seconds: 30) { sandbox.opened }
        #expect(sandbox.opened)
        let arguments = try String(contentsOf: sandbox.outputFile, encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(arguments == "-F \(sandbox.fakeApp.path)")
    }

    @Test("アップデートの版を渡したときは、CFBundleVersion がその版になるまで開かない")
    func waitsForUpdatedVersion() async throws {
        let sandbox = try Sandbox()
        defer { sandbox.cleanUp() }
        try sandbox.writeVersion("1")
        let child = try startChild(seconds: "0.3")
        defer { if child.isRunning { child.terminate() } }
        try AppRelauncher.spawn(
            pid: child.processIdentifier, appPath: sandbox.fakeApp.path, openCommand: sandbox.fakeOpen.path,
            waitForVersion: "2")

        child.waitUntilExit()
        try await Task.sleep(for: .milliseconds(800))
        #expect(!sandbox.opened)

        try sandbox.writeVersion("2")
        await wait(seconds: 30) { sandbox.opened }
        #expect(sandbox.opened)
    }

    @Test("スクリプトは、プロセスの終了を待ち、-F で開き、アップデートの版を見る")
    func scriptContent() {
        // 実行できない /bin/sh を渡すことはできないので、スクリプトの内容を確かめる。
        #expect(AppRelauncher.script.contains("kill -0"))
        #expect(AppRelauncher.script.contains("-F"))
        #expect(AppRelauncher.script.contains("CFBundleVersion"))
    }
}
