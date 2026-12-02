import Foundation
import Testing
@testable import decalendar

nonisolated private func date(_ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
    TestDate.make(2026, month, day, hour, minute, second)
}

private let calendar = TestDate.calendar

/// 12/3(木)の日時。
nonisolated private func dec(_ day: Int, _ hour: Int = 0, _ minute: Int = 0, _ second: Int = 0) -> Date {
    date(12, day, hour, minute, second)
}

private func draft(
    title: String = "会議",
    allDay: Bool = false,
    start: Date = dec(3, 15),
    end: Date = dec(3, 16),
    calendarID: String? = "cal",
    location: String = "",
    notes: String = ""
) -> EventDraft {
    EventDraft(title: title, isAllDay: allDay, start: start, end: end, calendarID: calendarID, location: location, notes: notes)
}

private func form(_ draft: EventDraft) -> EventForm {
    EventForm(mode: .new, draft: draft, original: draft)
}

struct EventFormLogicTests {
    @Test("タイトルが空かどうか(空白と改行だけも空)", arguments: [("", true), ("  ", true), (" \n\t ", true), ("　", true), ("a", false), (" a ", false)])
    func titleBlank(title: String, isBlank: Bool) {
        #expect(EventFormLogic.isTitleBlank(title) == isBlank)
        #expect(!EventFormLogic.validate(draft(title: title), isNew: false, candidateIDs: [], calendar: calendar).canSave == isBlank)
    }

    // MARK: - 初期時刻

    @Test("今日の初期時刻は次の正時から 1 時間", arguments: [
        (dec(3, 14, 20), dec(3, 15), dec(3, 16)),
        (dec(3, 15, 0, 0), dec(3, 16), dec(3, 17)),       // ちょうどなら次の正時
        (dec(3, 15, 0, 30), dec(3, 16), dec(3, 17)),
        (dec(3, 0, 0), dec(3, 1), dec(3, 2)),
        (dec(3, 23, 30), dec(4, 0), dec(4, 1)),           // 23 時台は翌日の 0:00
        (date(12, 31, 23, 10), TestDate.make(2027, 1, 1), TestDate.make(2027, 1, 1, 1)),
    ])
    func initialRangeToday(now: Date, start: Date, end: Date) {
        let day = calendar.startOfDay(for: now)
        let range = EventFormLogic.initialRange(for: day, now: now, calendar: calendar)
        #expect(range == TimedRange(start: start, end: end))
    }

    @Test("今日以外の初期時刻は 9:00 から 1 時間", arguments: [
        dec(4),                 // 明日
        dec(2),                 // 昨日
        date(11, 20),           // 前の月
        date(1, 5),             // 次の年(2026 内の過去)
        date(12, 25, 18, 30),   // 時刻付きの日付でも
    ])
    func initialRangeOtherDay(day: Date) {
        let now = dec(3, 14, 20)
        let range = EventFormLogic.initialRange(for: day, now: now, calendar: calendar)
        let nine = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)!
        #expect(range == TimedRange(start: nine, end: nine.addingTimeInterval(3600)))
    }

    @Test("新規の入力値")
    func newDraft() {
        let result = EventFormLogic.newDraft(for: dec(4), now: dec(3, 14, 20), calendarID: "work", calendar: calendar)
        #expect(result.title == "")
        #expect(result.location == "")
        #expect(result.notes == "")
        #expect(result.isAllDay == false)
        #expect(result.calendarID == "work")
        #expect(result.start == dec(4, 9))
        #expect(result.end == dec(4, 10))
    }

    @Test("既存の予定から入力値を作る")
    func draftFromEvent() {
        let event = makeEvent("会議", dec(3, 15), dec(3, 16), calendarID: "work", location: "会議室A", notes: "メモ")
        let result = EventFormLogic.draft(from: event, calendar: calendar)
        #expect(result == EventDraft(title: "会議", isAllDay: false, start: dec(3, 15), end: dec(3, 16), calendarID: "work", location: "会議室A", notes: "メモ"))
    }

    @Test("HTML のメモは、文字にして入力値の初期値にする")
    func draftFromHTMLNotes() {
        let event = makeEvent("会議", dec(3, 15), dec(3, 16), notes: "<p>1行目</p><p>2行目</p>")
        #expect(EventFormLogic.draft(from: event, calendar: calendar).notes == "1行目\n2行目")
    }

    @Test("既存の終日予定は最初の日と最後の日になる", arguments: [dec(6), dec(5, 23, 59, 59)])
    func draftFromAllDayEvent(end: Date) {
        let event = makeEvent("出張", dec(3), end, allDay: true)
        let result = EventFormLogic.draft(from: event, calendar: calendar)
        #expect(result.start == dec(3))
        #expect(result.end == dec(5))
    }

    // MARK: - 開始の変更

    @Test("開始を変えると終了も同じだけずれる", arguments: [
        (dec(3, 15), dec(3, 16), dec(3, 17, 30), dec(3, 18, 30)),
        (dec(3, 22), dec(3, 23, 30), dec(3, 23), dec(4, 0, 30)),   // 日をまたぐ
    ])
    func settingStart(start: Date, end: Date, newStart: Date, newEnd: Date) {
        let result = EventFormLogic.settingStart(newStart, in: draft(start: start, end: end), calendar: calendar)
        #expect(result.start == newStart)
        #expect(result.end == newEnd)
    }

    @Test("終日の開始を変えると日数の差を保つ")
    func settingStartAllDay() {
        let result = EventFormLogic.settingStart(dec(10), in: draft(allDay: true, start: dec(3), end: dec(5)), calendar: calendar)
        #expect(result.start == dec(10))
        #expect(result.end == dec(12))
    }

    // MARK: - combine

    @Test("日付の欄の形は、元の時刻を保って日だけを変える")
    func combineDayField() {
        #expect(EventFormLogic.combine(day: dec(10), time: dec(3, 15, 30), calendar: calendar) == dec(10, 15, 30))
    }

    @Test("時刻の欄の形は、元の日を保って時刻だけを変える")
    func combineTimeField() {
        let picker = TestDate.make(2000, 1, 1, 9, 5)
        #expect(EventFormLogic.combine(day: dec(3, 15, 30), time: picker, calendar: calendar) == dec(3, 9, 5))
    }

    // MARK: - 終日の切り替え

    @Test("終日をオンにすると、最後の日は終了の 1 秒前の日になる", arguments: [
        (dec(3, 15), dec(3, 16), dec(3), dec(3)),
        (dec(3, 22), dec(4, 1), dec(3), dec(4)),
        (dec(3, 23), dec(4, 0), dec(3), dec(3)),
        (dec(3, 15), dec(3, 15), dec(3), dec(3)),   // 0 分の予定
    ])
    func allDayOn(start: Date, end: Date, first: Date, last: Date) {
        let result = EventFormLogic.settingAllDay(true, in: form(draft(start: start, end: end)), calendar: calendar)
        #expect(result.draft.isAllDay)
        #expect(result.draft.start == first)
        #expect(result.draft.end == last)
        #expect(result.lastTimedRange == TimedRange(start: start, end: end))
    }

    @Test("終日をオンにして日付を変えてからオフにすると、覚えた時刻と長さで戻る")
    func allDayOffRestoresTimedRange() {
        var current = EventFormLogic.settingAllDay(true, in: form(draft(start: dec(3, 15), end: dec(3, 16))), calendar: calendar)
        current.draft = EventFormLogic.settingStart(dec(10), in: current.draft, calendar: calendar)
        let result = EventFormLogic.settingAllDay(false, in: current, calendar: calendar)
        #expect(result.draft.isAllDay == false)
        #expect(result.draft.start == dec(10, 15))
        #expect(result.draft.end == dec(10, 16))
    }

    @Test("もとが終日の予定をオフにすると 9:00 から 10:00")
    func allDayOffFromAllDayEvent() {
        let result = EventFormLogic.settingAllDay(false, in: form(draft(allDay: true, start: dec(3), end: dec(5))), calendar: calendar)
        #expect(result.draft.start == dec(3, 9))
        #expect(result.draft.end == dec(3, 10))
    }

    @Test("同じ状態への切り替えは何も変えない")
    func allDayNoChange() {
        let original = form(draft())
        #expect(EventFormLogic.settingAllDay(false, in: original, calendar: calendar) == original)
    }

    // MARK: - 検証

    @Test("タイトルが空白だけなら保存できず、文言も出さない", arguments: ["", " ", "\n", " \n "])
    func emptyTitle(title: String) {
        let result = EventFormLogic.validate(draft(title: title), isNew: true, candidateIDs: ["cal"], calendar: calendar)
        #expect(result == EventFormLogic.Validation(canSave: false, message: nil))
    }

    @Test("終了が開始より前なら保存できない")
    func endBeforeStart() {
        let result = EventFormLogic.validate(draft(start: dec(3, 16), end: dec(3, 15)), isNew: true, candidateIDs: ["cal"], calendar: calendar)
        #expect(result == EventFormLogic.Validation(canSave: false, message: "終了は開始より後にしてください"))
    }

    @Test("終了が開始と同じなら保存できる")
    func endEqualsStart() {
        let result = EventFormLogic.validate(draft(start: dec(3, 15), end: dec(3, 15)), isNew: true, candidateIDs: ["cal"], calendar: calendar)
        #expect(result == EventFormLogic.Validation(canSave: true, message: nil))
    }

    @Test("終日で最後の日が最初の日より前なら保存できない。同じ日なら保存できる")
    func allDayValidation() {
        let invalid = EventFormLogic.validate(draft(allDay: true, start: dec(5), end: dec(3)), isNew: true, candidateIDs: ["cal"], calendar: calendar)
        #expect(invalid == EventFormLogic.Validation(canSave: false, message: "終了は開始より後にしてください"))
        let valid = EventFormLogic.validate(draft(allDay: true, start: dec(3), end: dec(3)), isNew: true, candidateIDs: ["cal"], calendar: calendar)
        #expect(valid == EventFormLogic.Validation(canSave: true, message: nil))
    }

    @Test("新規で候補が空なら、保存できず専用の文言を出す")
    func noCandidates() {
        let result = EventFormLogic.validate(draft(calendarID: nil), isNew: true, candidateIDs: [], calendar: calendar)
        #expect(result == EventFormLogic.Validation(canSave: false, message: "予定を追加できるカレンダーがありません"))
    }

    @Test("新規で、選んだカレンダーが候補にないときは文言なしで保存できない")
    func calendarNotInCandidates() {
        let result = EventFormLogic.validate(draft(calendarID: "gone"), isNew: true, candidateIDs: ["cal"], calendar: calendar)
        #expect(result == EventFormLogic.Validation(canSave: false, message: nil))
    }

    @Test("新規で、カレンダーが nil なら保存できない")
    func calendarNil() {
        let result = EventFormLogic.validate(draft(calendarID: nil), isNew: true, candidateIDs: ["cal"], calendar: calendar)
        #expect(result.canSave == false)
    }

    @Test("編集ではカレンダーを検証しない")
    func editIgnoresCalendar() {
        let result = EventFormLogic.validate(draft(calendarID: "gone"), isNew: false, candidateIDs: [], calendar: calendar)
        #expect(result == EventFormLogic.Validation(canSave: true, message: nil))
    }

    @Test("文言は候補なし、終了の順で 1 つだけ")
    func messagePriority() {
        let result = EventFormLogic.validate(draft(start: dec(3, 16), end: dec(3, 15), calendarID: nil), isNew: true, candidateIDs: [], calendar: calendar)
        #expect(result.message == "予定を追加できるカレンダーがありません")
    }

    // MARK: - 正規化

    @Test("タイトルは前後の空白と改行を除く")
    func normalizeTitle() {
        #expect(EventFormLogic.normalized(draft(title: "  会議\n"), calendar: calendar).title == "会議")
    }

    @Test("場所とメモは、空白と改行だけなら nil")
    func normalizeBlank() {
        for blank in ["", "  ", "\n\n"] {
            let values = EventFormLogic.normalized(draft(location: blank, notes: blank), calendar: calendar)
            #expect(values.location == nil)
            #expect(values.notes == nil)
        }
        let values = EventFormLogic.normalized(draft(location: "会議室A", notes: "1行目\n2行目"), calendar: calendar)
        #expect(values.location == "会議室A")
        #expect(values.notes == "1行目\n2行目")
    }

    @Test("終日の日時は EventKit の形になる")
    func normalizeAllDay() {
        let values = EventFormLogic.normalized(draft(allDay: true, start: dec(3), end: dec(5)), calendar: calendar)
        #expect(values.isAllDay)
        #expect(values.startDate == dec(3))
        #expect(values.endDate == dec(5, 23, 59, 59))
    }

    // MARK: - 変更の有無

    @Test("変更の有無")
    func isDirty() {
        var current = form(draft())
        #expect(current.isDirty == false)
        current.draft.title = "別のタイトル"
        #expect(current.isDirty)
        current.draft.title = "会議"
        #expect(current.isDirty == false)
    }
}
