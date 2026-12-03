import Foundation
import Logging
import MCP

/// 標準入出力の Transport を包み、受け取った各メッセージを `MCPInitializeSanitizer` に通す。
/// 送信、エラー、入力の終わりは、そのまま渡す。
actor SanitizingTransport: Transport {
    private let base: StdioTransport

    nonisolated var logger: Logger { base.logger }

    init(base: StdioTransport = StdioTransport()) {
        self.base = base
    }

    func connect() async throws {
        try await base.connect()
    }

    func disconnect() async {
        await base.disconnect()
    }

    func send(_ data: Data) async throws {
        try await base.send(data)
    }

    func receive() -> AsyncThrowingStream<Data, Swift.Error> {
        let base = base
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let source = await base.receive()
                    for try await message in source {
                        continuation.yield(MCPInitializeSanitizer.sanitize(message))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
