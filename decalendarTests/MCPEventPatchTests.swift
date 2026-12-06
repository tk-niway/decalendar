import Foundation
import Testing
@testable import decalendar

private let calendar = TestDate.calendar

private func create(
    title: String? = "打ち合わせ", start: String? = "2026-12-03T15:00:00+09:00", end: String? = "2026-12-03T16:00:00+09:00",
    allDay: Bool? = nil, location: String? = nil, notes: String? = nil
) -> MCPCreateEventArguments {
    MCPCreateEventArguments(title: title, start: start, end: end, allDay: allDay, calendarID: nil, location: location, notes: notes)
}

private func update(
    title: String? = nil, start: String? = nil, end: String? = nil, allDay: Bool? = nil,
    location: String? = nil, notes: String? = nil
) -> MCPUpdateEventArguments {
    MCPUpdateEventArguments(eventID: "x", title: title, start: start, end: end, allDay: allDay, location: location, notes: notes, scope: nil)
}

private func failure(_ body: () throws -> Void) -> String? {
    do {
        try body()
        return nil
    } catch let failure as MCPFailure {
        return failure.message
    } catch {
        return "\(error)"
    }
}

struct MCPEventPatchTests {
    // MARK: - 作成

    @Test("時刻付きの予定の下書き")
    func createTimed() throws {
        let draft = try MCPEventPatch.makeCreateDraft(create(location: "A", notes: "メモ"), calendar: calendar)
        #expect(draft.title == "打ち合わせ")
        #expect(!draft.isAllDay)
        #expect(draft.start == TestDate.make(2026, 12, 3, 15))
        #expect(draft.end == TestDate.make(2026, 12, 3, 16))
        #expect(draft.location == "A")
        #expect(draft.notes == "メモ")
    }

    @Test("タイムゾーンなしの日時は、この Mac のタイムゾーン")
    func createWithoutZone() throws {
        let draft = try MCPEventPatch.makeCreateDraft(create(start: "2026-12-03T15:00", end: "2026-12-03T16:30"), calendar: calendar)
        #expect(draft.start == TestDate.make(2026, 12, 3, 15))
        #expect(draft.end == TestDate.make(2026, 12, 3, 16, 30))
    }

    @Test("終日の予定は日付だけ。end は最後の日")
    func createAllDay() throws {
        let draft = try MCPEventPatch.makeCreateDraft(create(start: "2026-12-03", end: "2026-12-05", allDay: true), calendar: calendar)
        #expect(draft.isAllDay)
        #expect(draft.start == TestDate.make(2026, 12, 3))
        #expect(draft.end == TestDate.make(2026, 12, 5))
        let values = try MCPEventPatch.validatedValues(draft, calendar: calendar)
        // EventKit に書く終了は、最後の日の 23:59:59。
        #expect(values.endDate == TestDate.make(2026, 12, 5, 23, 59, 59))
    }

    @Test("必須の項目がない")
    func createMissing() {
        #expect(failure { _ = try MCPEventPatch.makeCreateDraft(create(title: nil), calendar: calendar) } == "title、start、end を指定してください")
        #expect(failure { _ = try MCPEventPatch.makeCreateDraft(create(start: nil), calendar: calendar) } == "title、start、end を指定してください")
        #expect(failure { _ = try MCPEventPatch.makeCreateDraft(create(end: nil), calendar: calendar) } == "title、start、end を指定してください")
    }

    @Test("終日と日時の形が合わない")
    func createWrongForm() {
        #expect(failure { _ = try MCPEventPatch.makeCreateDraft(create(allDay: true), calendar: calendar) }
            == "終日の予定の start と end は日付(例: 2026-12-03)で指定してください")
        #expect(failure { _ = try MCPEventPatch.makeCreateDraft(create(start: "2026-12-03", end: "2026-12-03"), calendar: calendar) }
            == "時刻付きの予定の start と end は日時で指定してください")
        #expect(failure { _ = try MCPEventPatch.makeCreateDraft(create(start: "2026-12-03", end: "2026-12-03T10:00"), calendar: calendar) }
            == "時刻付きの予定の start と end は日時で指定してください")
    }

    @Test("保存できない条件は F11 と同じ")
    func validation() throws {
        let blank = try MCPEventPatch.makeCreateDraft(create(title: " \n "), calendar: calendar)
        #expect(failure { _ = try MCPEventPatch.validatedValues(blank, calendar: calendar) } == "タイトルを入れてください")

        let reversed = try MCPEventPatch.makeCreateDraft(create(start: "2026-12-03T16:00", end: "2026-12-03T15:00"), calendar: calendar)
        #expect(failure { _ = try MCPEventPatch.validatedValues(reversed, calendar: calendar) } == "終了は開始より後にしてください")

        // 開始と終了が同じ時刻は、F11 と同じく保存できる。
        let same = try MCPEventPatch.makeCreateDraft(create(start: "2026-12-03T16:00", end: "2026-12-03T16:00"), calendar: calendar)
        #expect(failure { _ = try MCPEventPatch.validatedValues(same, calendar: calendar) } == nil)

        let reversedDays = try MCPEventPatch.makeCreateDraft(create(start: "2026-12-05", end: "2026-12-03", allDay: true), calendar: calendar)
        #expect(failure { _ = try MCPEventPatch.validatedValues(reversedDays, calendar: calendar) } == "終了は開始より後にしてください")
    }

    @Test("書き込む値は、タイトルの前後の空白を除き、空の場所・メモは nil")
    func normalizedValues() throws {
        let draft = try MCPEventPatch.makeCreateDraft(create(title: "  会議  ", location: "", notes: " "), calendar: calendar)
        let values = try MCPEventPatch.validatedValues(draft, calendar: calendar)
        #expect(values.title == "会議")
        #expect(values.location == nil)
        #expect(values.notes == nil)
    }

    @Test("過去の日時にも作れる")
    func createInPast() throws {
        let draft = try MCPEventPatch.makeCreateDraft(create(start: "2001-01-01T10:00", end: "2001-01-01T11:00"), calendar: calendar)
        #expect(failure { _ = try MCPEventPatch.validatedValues(draft, calendar: calendar) } == nil)
    }

    // MARK: - 変更

    private let timed = makeEvent("定例", TestDate.make(2026, 12, 3, 15), TestDate.make(2026, 12, 3, 16), itemID: "T", location: "A", notes: "メモ")
    private let allDay = makeEvent("出張", TestDate.make(2026, 12, 3), TestDate.make(2026, 12, 5, 23, 59, 59), allDay: true, itemID: "D")

    @Test("指定した項目だけを変える")
    func updateFields() throws {
        let draft = try MCPEventPatch.makeUpdateDraft(update(title: "新しい"), current: timed, calendar: calendar)
        #expect(draft.title == "新しい")
        #expect(draft.start == timed.startDate)
        #expect(draft.end == timed.endDate)
        #expect(draft.location == "A")
        #expect(draft.notes == "メモ")
    }

    @Test("location と notes は、空の文字列で消える")
    func updateClear() throws {
        let draft = try MCPEventPatch.makeUpdateDraft(update(location: "", notes: ""), current: timed, calendar: calendar)
        let values = try MCPEventPatch.validatedValues(draft, calendar: calendar)
        #expect(values.location == nil)
        #expect(values.notes == nil)
    }

    @Test("start だけを指定すると、長さを保って end もずらす")
    func updateStartOnly() throws {
        let draft = try MCPEventPatch.makeUpdateDraft(update(start: "2026-12-04T10:00"), current: timed, calendar: calendar)
        #expect(draft.start == TestDate.make(2026, 12, 4, 10))
        #expect(draft.end == TestDate.make(2026, 12, 4, 11))
    }

    @Test("start だけを遅らせても、断られない")
    func updateStartLater() throws {
        let draft = try MCPEventPatch.makeUpdateDraft(update(start: "2026-12-03T17:30"), current: timed, calendar: calendar)
        #expect(draft.end == TestDate.make(2026, 12, 3, 18, 30))
        #expect(failure { _ = try MCPEventPatch.validatedValues(draft, calendar: calendar) } == nil)
    }

    @Test("end だけ、または両方を指定したときは、指定どおり")
    func updateEnd() throws {
        let endOnly = try MCPEventPatch.makeUpdateDraft(update(end: "2026-12-03T18:00"), current: timed, calendar: calendar)
        #expect(endOnly.start == timed.startDate)
        #expect(endOnly.end == TestDate.make(2026, 12, 3, 18))

        let both = try MCPEventPatch.makeUpdateDraft(update(start: "2026-12-05T09:00", end: "2026-12-05T09:15"), current: timed, calendar: calendar)
        #expect(both.start == TestDate.make(2026, 12, 5, 9))
        #expect(both.end == TestDate.make(2026, 12, 5, 9, 15))

        let endBeforeStart = try MCPEventPatch.makeUpdateDraft(update(end: "2026-12-03T14:00"), current: timed, calendar: calendar)
        #expect(failure { _ = try MCPEventPatch.validatedValues(endBeforeStart, calendar: calendar) } == "終了は開始より後にしてください")
    }

    @Test("終日の予定で start だけを指定すると、日数を保つ")
    func updateAllDayStartOnly() throws {
        let draft = try MCPEventPatch.makeUpdateDraft(update(start: "2026-12-10"), current: allDay, calendar: calendar)
        #expect(draft.isAllDay)
        #expect(draft.start == TestDate.make(2026, 12, 10))
        #expect(draft.end == TestDate.make(2026, 12, 12))
    }

    @Test("終日の予定に日時を指定すると断る。時刻付きの予定に日付を指定しても断る")
    func updateWrongForm() {
        #expect(failure { _ = try MCPEventPatch.makeUpdateDraft(update(start: "2026-12-10T10:00"), current: allDay, calendar: calendar) }
            == "終日の予定の start と end は日付(例: 2026-12-03)で指定してください")
        #expect(failure { _ = try MCPEventPatch.makeUpdateDraft(update(start: "2026-12-10"), current: timed, calendar: calendar) }
            == "時刻付きの予定の start と end は日時で指定してください")
    }

    @Test("時刻付きから終日にして、日付を指定しなければ、今の日付を残す")
    func updateToAllDayKeepingDates() throws {
        let draft = try MCPEventPatch.makeUpdateDraft(update(allDay: true), current: timed, calendar: calendar)
        #expect(draft.isAllDay)
        #expect(draft.start == TestDate.make(2026, 12, 3))
        #expect(draft.end == TestDate.make(2026, 12, 3))
    }

    @Test("時刻付きから終日にして、日付を指定する")
    func updateToAllDayWithDates() throws {
        let draft = try MCPEventPatch.makeUpdateDraft(update(start: "2026-12-07", end: "2026-12-08", allDay: true), current: timed, calendar: calendar)
        #expect(draft.start == TestDate.make(2026, 12, 7))
        #expect(draft.end == TestDate.make(2026, 12, 8))
    }

    @Test("終日から時刻付きにするには、start と end の両方が要る")
    func updateAllDayOff() throws {
        let message = "終日をオフにするときは、start と end を日時で指定してください"
        #expect(failure { _ = try MCPEventPatch.makeUpdateDraft(update(allDay: false), current: allDay, calendar: calendar) } == message)
        #expect(failure { _ = try MCPEventPatch.makeUpdateDraft(update(start: "2026-12-03T10:00", allDay: false), current: allDay, calendar: calendar) } == message)
        #expect(failure { _ = try MCPEventPatch.makeUpdateDraft(update(end: "2026-12-03T10:00", allDay: false), current: allDay, calendar: calendar) } == message)
        let draft = try MCPEventPatch.makeUpdateDraft(
            update(start: "2026-12-03T10:00", end: "2026-12-03T11:00", allDay: false), current: allDay, calendar: calendar
        )
        #expect(!draft.isAllDay)
        #expect(draft.start == TestDate.make(2026, 12, 3, 10))
        #expect(draft.end == TestDate.make(2026, 12, 3, 11))
    }

    @Test("all_day を今と同じ値で指定してもよい")
    func updateSameAllDay() throws {
        let draft = try MCPEventPatch.makeUpdateDraft(update(title: "x", allDay: false), current: timed, calendar: calendar)
        #expect(draft.start == timed.startDate)
    }

    @Test("HTML のメモは、メモを指定しなければ書き換えない(EventFieldDiff がメモを含めない)")
    func htmlNotesStay() throws {
        let html = "<html><body><p>議題</p><p>資料</p></body></html>"
        let event = makeEvent("招待", TestDate.make(2026, 12, 3, 15), TestDate.make(2026, 12, 3, 16), itemID: "H", notes: html)
        let draft = try MCPEventPatch.makeUpdateDraft(update(title: "改題"), current: event, calendar: calendar)
        let values = try MCPEventPatch.validatedValues(draft, calendar: calendar)
        let current = EventValues(
            title: event.editableTitle, isAllDay: false, startDate: event.startDate, endDate: event.endDate, location: nil, notes: html
        )
        let fields = EventFieldDiff.changes(current: current, desired: values, calendar: calendar)
        #expect(fields == [.title])

        // メモを指定したときは、メモも書く。
        let withNotes = try MCPEventPatch.makeUpdateDraft(update(notes: "新しいメモ"), current: event, calendar: calendar)
        let values2 = try MCPEventPatch.validatedValues(withNotes, calendar: calendar)
        #expect(EventFieldDiff.changes(current: current, desired: values2, calendar: calendar) == [.notes])
    }

    // MARK: - 長さの上限

    private func long(_ count: Int, _ character: String = "あ") -> String {
        String(repeating: character, count: count)
    }

    @Test("作成: タイトルと場所は 1,000 字まで、メモは 100,000 字まで")
    func createLengthLimits() throws {
        _ = try MCPEventPatch.makeCreateDraft(create(title: long(1_000), location: long(1_000), notes: long(100_000)), calendar: calendar)
        #expect(failure { _ = try MCPEventPatch.makeCreateDraft(create(title: long(1_001)), calendar: calendar) }
            == MCPMessages.tooLong("title", limit: 1_000))
        #expect(failure { _ = try MCPEventPatch.makeCreateDraft(create(location: long(1_001)), calendar: calendar) }
            == MCPMessages.tooLong("location", limit: 1_000))
        #expect(failure { _ = try MCPEventPatch.makeCreateDraft(create(notes: long(100_001)), calendar: calendar) }
            == MCPMessages.tooLong("notes", limit: 100_000))
    }

    @Test("変更: タイトルと場所は 1,000 字まで、メモは 100,000 字まで")
    func updateLengthLimits() throws {
        _ = try MCPEventPatch.makeUpdateDraft(update(title: long(1_000), location: long(1_000), notes: long(100_000)), current: timed, calendar: calendar)
        #expect(failure { _ = try MCPEventPatch.makeUpdateDraft(update(title: long(1_001)), current: timed, calendar: calendar) }
            == MCPMessages.tooLong("title", limit: 1_000))
        #expect(failure { _ = try MCPEventPatch.makeUpdateDraft(update(location: long(1_001)), current: timed, calendar: calendar) }
            == MCPMessages.tooLong("location", limit: 1_000))
        #expect(failure { _ = try MCPEventPatch.makeUpdateDraft(update(notes: long(100_001)), current: timed, calendar: calendar) }
            == MCPMessages.tooLong("notes", limit: 100_000))
    }

    @Test("字は書記素(見た目の 1 文字)で数える")
    func lengthCountsGraphemes() throws {
        // 1 つの絵文字は複数のコードポイントだが、1 字として数える。
        _ = try MCPEventPatch.makeCreateDraft(create(title: long(1_000, "👨‍👩‍👧")), calendar: calendar)
        #expect(failure { _ = try MCPEventPatch.makeCreateDraft(create(title: long(1_001, "👨‍👩‍👧")), calendar: calendar) } != nil)
    }

    @Test("断る文は、項目名と上限を伝える")
    func tooLongMessage() {
        // 数字は桁区切り付きで出る(1,000)。
        #expect(MCPMessages.tooLong("title", limit: 1_000) == "title は 1,000 文字以内で指定してください")
        #expect(MCPMessages.tooLong("notes", limit: 100_000) == "notes は 100,000 文字以内で指定してください")
    }

    @Test("変更: 渡していない項目が上限を超えていても断らない")
    func updateIgnoresUnspecifiedFields() throws {
        let heavy = makeEvent("元", TestDate.make(2026, 12, 3, 15), TestDate.make(2026, 12, 3, 16), notes: long(200_000, "x"))
        let draft = try MCPEventPatch.makeUpdateDraft(update(title: "新しい"), current: heavy, calendar: calendar)
        #expect(draft.title == "新しい")
        #expect(draft.notes.count == 200_000)
    }
}
