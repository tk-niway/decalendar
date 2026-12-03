import Darwin
import Dispatch
import Foundation

/// ソケット 1 本の読み書き(`DispatchIO`)。読み込みでスレッドを塞がない。
/// 読み込みと書き込みは別のキューで進めるので、読み込みの待ちに書き込みが詰まらない。
nonisolated final class MCPBridgeIO: @unchecked Sendable {
    private let io: DispatchIO
    private let readQueue: DispatchQueue
    private let writeQueue: DispatchQueue
    private let lock = NSLock()
    private var buffer = MCPLineBuffer()
    private var isClosed = false
    private let onLine: @Sendable (Data) -> Void
    private let onClose: @Sendable () -> Void

    /// - Parameters:
    ///   - fd: つながったソケット。閉じるのはこのオブジェクト。
    ///   - onLine: そろった 1 行(`\n` を除く)。読み込みのキューで呼ぶ。
    ///   - onClose: 相手が閉じた、読み込みに失敗した、行が長すぎた、のとき 1 回だけ呼ぶ。
    init(fd: Int32, onLine: @escaping @Sendable (Data) -> Void, onClose: @escaping @Sendable () -> Void) {
        let id = UUID().uuidString.prefix(8)
        readQueue = DispatchQueue(label: "decalendar.mcp.io.read.\(id)")
        writeQueue = DispatchQueue(label: "decalendar.mcp.io.write.\(id)")
        self.onLine = onLine
        self.onClose = onClose
        io = DispatchIO(type: .stream, fileDescriptor: fd, queue: readQueue) { _ in
            Darwin.close(fd)
        }
        io.setLimit(lowWater: 1)
    }

    /// 読み込みを始める。
    func start() {
        io.read(offset: 0, length: Int.max, queue: readQueue) { [self] done, data, error in
            if let data, !data.isEmpty {
                let chunk = Data(data)
                lock.lock()
                let lines = buffer.append(chunk)
                let overflowed = buffer.isOverflowed
                lock.unlock()
                for line in lines { onLine(line) }
                if overflowed {
                    close()
                    return
                }
            }
            if done || error != 0 {
                close()
            }
        }
    }

    /// 1 行を書く(末尾に `\n` を付けたデータを渡す)。完了を待たずに戻る。
    func write(_ line: Data, completion: (@Sendable (Error?) -> Void)? = nil) {
        lock.lock()
        let closed = isClosed
        lock.unlock()
        if closed {
            completion?(UnixSocketError(operation: "write", code: EPIPE))
            return
        }
        let dispatchData = line.withUnsafeBytes { DispatchData(bytes: $0) }
        io.write(offset: 0, data: dispatchData, queue: writeQueue) { done, _, error in
            guard done else { return }
            if error != 0 {
                completion?(UnixSocketError(operation: "write", code: error))
            } else {
                completion?(nil)
            }
        }
    }

    /// 閉じる。何度呼んでもよい。`onClose` は 1 回だけ呼ぶ。
    func close() {
        lock.lock()
        if isClosed {
            lock.unlock()
            return
        }
        isClosed = true
        lock.unlock()
        io.close(flags: .stop)
        onClose()
    }
}
