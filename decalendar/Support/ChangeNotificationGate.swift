import Foundation

/// EventKit の変更通知の扱い(まとめる、自分の書き込みでは読み直さない)を決める。EventKit には触れない。
///
/// - 通知は、最後の通知から `debounce` 待ってから、まとめて 1 回だけ `onFire` で知らせる。
/// - 自分の書き込みの直後は表示を更新済みなので、その書き込みで届く通知 1 件は、読み直さずに済ませる。
///   書き込みごとに「通知 1 件を読み直さずに済ませる権利」を `ownWriteWindow` の間だけ持ち、使うと消える。
final class ChangeNotificationGate {
    /// 通知をまとめる時間の既定値。最後の通知からこの時間待つ。
    static let defaultDebounce: Duration = .milliseconds(200)
    /// 自分の書き込みの通知を読み直さずに済ませる権利の、有効な時間(秒)の既定値。
    static let defaultOwnWriteWindow: TimeInterval = 0.5

    /// まとめた通知で読み直すときに呼ぶ。
    var onFire: (() -> Void)?

    /// 待っている読み直し。テストが `await gate.pendingTask?.value` で待つための窓口。
    private(set) var pendingTask: Task<Void, Never>?

    private let debounce: Duration
    private let ownWriteWindow: TimeInterval
    private let now: () -> TimeInterval
    private let sleepFor: (Duration) async throws -> Void
    /// 自分の書き込みの権利ごとの期限。
    private var ownWriteDeadlines: [TimeInterval] = []
    /// 待ちの世代。待ちが終わったときに世代が変わっていれば何もしない(取り消しが間に合わなかったときの保険)。
    private var generation = 0

    init(
        debounce: Duration = ChangeNotificationGate.defaultDebounce,
        ownWriteWindow: TimeInterval = ChangeNotificationGate.defaultOwnWriteWindow,
        now: @escaping () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
        sleep: @escaping (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.debounce = debounce
        self.ownWriteWindow = ownWriteWindow
        self.now = now
        self.sleepFor = sleep
    }

    /// 変更通知を受けたとき。自分の書き込みの権利があれば 1 つ使って終わり。なければ、待ちを作り直す。
    func notificationArrived() {
        let current = now()
        ownWriteDeadlines.removeAll { $0 <= current }
        if !ownWriteDeadlines.isEmpty {
            ownWriteDeadlines.removeFirst()
            return
        }
        schedule()
    }

    /// 自分の書き込みが成功したとき。届く通知 1 件を、`ownWriteWindow` の間だけ読み直さずに済ませる。
    /// 待っている読み直しは取り消さない。
    func ownWriteCommitted() {
        ownWriteDeadlines.append(now() + ownWriteWindow)
    }

    /// 読み直したとき。読み直しは、その時点までの変更を含むので、待っている読み直しを取り消す。
    func reloadPerformed() {
        pendingTask?.cancel()
        pendingTask = nil
        generation += 1
    }

    private func schedule() {
        pendingTask?.cancel()
        generation += 1
        let scheduledGeneration = generation
        pendingTask = Task { [weak self] in
            guard let self else { return }
            try? await sleepFor(debounce)
            guard !Task.isCancelled, scheduledGeneration == generation else { return }
            pendingTask = nil
            onFire?()
        }
    }
}
