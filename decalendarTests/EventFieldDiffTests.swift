import Foundation
import Testing
@testable import decalendar

nonisolated private func dec(_ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
    TestDate.make(2026, 12, day, hour, minute, second)
}

private func values(
    title: String = "会議",
    allDay: Bool = false,
    start: Date = dec(3, 15),
    end: Date = dec(3, 16),
    location: String? = nil,
    notes: String? = nil
) -> EventValues {
    EventValues(title: title, isAllDay: allDay, startDate: start, endDate: end, location: location, notes: notes)
}

struct EventFieldDiffTests {
    private func changes(_ current: EventValues, _ desired: EventValues) -> Set<EventField> {
        EventFieldDiff.changes(current: current, desired: desired, calendar: TestDate.calendar)
    }

    @Test("すべて同じなら空")
    func same() {
        #expect(changes(values(), values()).isEmpty)
    }

    @Test("タイトル、場所、メモは、違う項目だけ")
    func textFields() {
        #expect(changes(values(), values(title: "別")) == [.title])
        #expect(changes(values(location: nil), values(location: "A")) == [.location])
        #expect(changes(values(notes: "a"), values(notes: nil)) == [.notes])
    }

    @Test("時刻付きで開始だけ違う")
    func startOnly() {
        #expect(changes(values(), values(start: dec(3, 14))) == [.dates])
    }

    @Test("時刻付きと終日の切り替えは isAllDay と dates")
    func toggleAllDay() {
        let timed = values()
        let allDay = values(allDay: true, start: dec(3), end: dec(3, 23, 59, 59))
        #expect(changes(timed, allDay) == [.isAllDay, .dates])
        #expect(changes(allDay, timed) == [.isAllDay, .dates])
    }

    @Test("終日どうしは、最後の日が同じなら終了の形が違っても変更なし", arguments: [
        (dec(3, 23, 59, 59), dec(3, 23, 59, 59)),
        (dec(4), dec(3, 23, 59, 59)),   // 翌日 0:00 の形
    ])
    func allDaySameDays(currentEnd: Date, desiredEnd: Date) {
        let current = values(allDay: true, start: dec(3), end: currentEnd)
        let desired = values(allDay: true, start: dec(3), end: desiredEnd)
        #expect(changes(current, desired).isEmpty)
    }

    @Test("終日どうしで最後の日が違う")
    func allDayDifferentDays() {
        let current = values(allDay: true, start: dec(3), end: dec(3, 23, 59, 59))
        let desired = values(allDay: true, start: dec(3), end: dec(5, 23, 59, 59))
        #expect(changes(current, desired) == [.dates])
    }

    @Test("HTML のメモを変えずに保存したときは、メモは変更に含まれない")
    func htmlNotesUnchanged() {
        let html = "<p>1行目</p><a href=\"https://example.com\">https://example.com</a>"
        let shown = NoteText.plain(html)
        #expect(changes(values(notes: html), values(notes: shown)).isEmpty)
    }

    @Test("HTML のメモを変えて保存したときは、メモが変更に含まれる")
    func htmlNotesChanged() {
        let html = "<p>1行目</p>"
        #expect(changes(values(notes: html), values(notes: "1行目 追記")) == [.notes])
        #expect(changes(values(notes: html), values(notes: nil)) == [.notes])
    }

    @Test("文字だけのメモは、そのまま比べる")
    func plainNotes() {
        #expect(changes(values(notes: "a < b"), values(notes: "a < b")).isEmpty)
        #expect(changes(values(notes: "a < b"), values(notes: "a < c")) == [.notes])
    }

    @Test("今のタイトルの前後に空白があっても、空白を除いて同じなら、タイトルを書き直さない")
    func titleWhitespaceOnly() {
        #expect(changes(values(title: "  会議 \n"), values(title: "会議")).isEmpty)
        #expect(changes(values(title: "  会議 "), values(title: "会議", location: "A")) == [.location])
    }

    @Test("タイトルの中身が違えば、書き直す")
    func titleContentDiffers() {
        #expect(changes(values(title: " 会議 "), values(title: "面談")) == [.title])
    }
}
