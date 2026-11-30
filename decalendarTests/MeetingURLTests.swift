import Foundation
import Testing
@testable import decalendar

struct MeetingURLTests {
    // MARK: - isMeeting

    @Test("会議 URL と判定する", arguments: [
        "https://zoom.us/j/123",
        "https://us02web.zoom.us/j/123",
        "https://zoom.com/j/1",
        "https://meet.google.com/abc-defg-hij",
        "https://teams.microsoft.com/l/meetup-join/abc",
        "https://teams.live.com/meet/123",
        "https://webex.com/meet/x",
        "https://company.webex.com/meet/x",
        "https://ZOOM.US/j/1",
        "HTTPS://zoom.us/j/1",
    ])
    func isMeeting(_ string: String) {
        #expect(MeetingURL.isMeeting(URL(string: string)!))
    }

    @Test("会議 URL と判定しない", arguments: [
        "http://zoom.us/j/1",
        "https://zoom.us",
        "https://zoom.us/",
        "https://meet.google.com/",
        "https://example.com/j/1",
        "https://notzoom.us/j/1",
        "https://zoom.us.example.com/j/1",
        "https://google.com/meet",
        "https://microsoft.com/teams/x",
    ])
    func isNotMeeting(_ string: String) {
        #expect(!MeetingURL.isMeeting(URL(string: string)!))
    }

    // MARK: - 文字列からの検出

    @Test("文字列から会議 URL を取り出す", arguments: [
        ("参加URL: https://zoom.us/j/123?pwd=abc です", "https://zoom.us/j/123?pwd=abc"),
        ("https://zoom.us/j/123に参加してください", "https://zoom.us/j/123"),
        ("(https://zoom.us/j/123).", "https://zoom.us/j/123"),
        ("会議は https://zoom.us/j/123。", "https://zoom.us/j/123"),
        ("資料 https://example.com/doc 会議 https://meet.google.com/abc-defg-hij", "https://meet.google.com/abc-defg-hij"),
        ("https://zoom.us/ のあと https://zoom.us/j/9", "https://zoom.us/j/9"),
        ("A https://teams.microsoft.com/l/x\nB https://zoom.us/j/1", "https://teams.microsoft.com/l/x"),
        ("http://zoom.us/j/1 https://zoom.us/j/2", "https://zoom.us/j/2"),
    ])
    func findInText(_ text: String, _ expected: String) {
        #expect(MeetingURL.find(in: text) == URL(string: expected))
    }

    @Test("会議 URL がなければ nil", arguments: [
        "",
        "予定のメモ",
        "https://example.com/a",
        "http://zoom.us/j/1",
        "https://zoom.us",
    ])
    func findNothing(_ text: String) {
        #expect(MeetingURL.find(in: text) == nil)
    }

    // MARK: - 探す順(URL 欄、場所、メモ)

    @Test("URL 欄が会議でなければ場所から探す")
    func fallsBackToLocation() {
        let texts: [String?] = ["https://example.com", "https://zoom.us/j/1", "https://meet.google.com/aaa-bbbb-ccc"]
        #expect(MeetingURL.find(in: texts) == URL(string: "https://zoom.us/j/1"))
    }

    @Test("メモからも探す")
    func findsInNotes() {
        let texts: [String?] = [nil, nil, "メモ https://meet.google.com/aaa-bbbb-ccc"]
        #expect(MeetingURL.find(in: texts) == URL(string: "https://meet.google.com/aaa-bbbb-ccc"))
    }

    @Test("URL 欄を優先する")
    func prefersURLField() {
        let texts: [String?] = ["https://teams.live.com/meet/1", "https://zoom.us/j/1", nil]
        #expect(MeetingURL.find(in: texts) == URL(string: "https://teams.live.com/meet/1"))
    }

    @Test("すべて nil、または空の配列なら nil")
    func findInEmptyTexts() {
        #expect(MeetingURL.find(in: [nil, nil, nil] as [String?]) == nil)
        #expect(MeetingURL.find(in: [String?]()) == nil)
    }
}
