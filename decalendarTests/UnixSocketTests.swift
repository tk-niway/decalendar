import Darwin
import Testing
@testable import decalendar

struct UnixSocketTests {
    @Test("accept の失敗は、errno から、受け直す・待つ・あきらめるに振り分ける")
    func acceptFailureActions() {
        for code in [EINTR, ECONNABORTED] {
            #expect(UnixSocket.acceptFailureAction(errno: code) == .retry, "errno \(code)")
        }
        for code in [EAGAIN, EWOULDBLOCK] {
            #expect(UnixSocket.acceptFailureAction(errno: code) == .wait, "errno \(code)")
        }
        for code in [EMFILE, ENFILE, ENOBUFS, ENOMEM, EBADF, EINVAL, ENOTSOCK] {
            #expect(UnixSocket.acceptFailureAction(errno: code) == .giveUp, "errno \(code)")
        }
    }
}
