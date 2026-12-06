import Foundation

/// 予定の入力フォームの計算。画面や EventKit に依存しない純粋な関数だけを置く。
enum EventFormLogic {
    static let endBeforeStartMessage = String(localized: "終了は開始より後にしてください")
    static let noCalendarMessage = String(localized: "予定を追加できるカレンダーがありません")

    // MARK: - 初期値

    /// 新規作成の初期の開始と終了。
    /// 作る日が今日なら今の時刻の次の正時(ちょうどなら 1 時間後)、今日以外なら 9:00。長さは 1 時間。
    static func initialRange(for day: Date, now: Date, calendar: Calendar = DateUtil.calendar) -> TimedRange {
        let start: Date
        if calendar.isDate(day, inSameDayAs: now) {
            let hourStart = calendar.dateInterval(of: .hour, for: now)?.start ?? now
            start = calendar.date(byAdding: .hour, value: 1, to: hourStart) ?? hourStart.addingTimeInterval(3600)
        } else {
            start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
        }
        let end = calendar.date(byAdding: .hour, value: 1, to: start) ?? start.addingTimeInterval(3600)
        return TimedRange(start: start, end: end)
    }

    static func newDraft(
        for day: Date,
        now: Date,
        calendarID: String?,
        calendar: Calendar = DateUtil.calendar
    ) -> EventDraft {
        let range = initialRange(for: day, now: now, calendar: calendar)
        return EventDraft(
            title: "",
            isAllDay: false,
            start: range.start,
            end: range.end,
            calendarID: calendarID,
            location: "",
            notes: ""
        )
    }

    /// 既存の予定から、編集の入力値を作る。
    static func draft(from event: CalendarEvent, calendar: Calendar = DateUtil.calendar) -> EventDraft {
        var start = event.startDate
        var end = event.endDate
        if event.isAllDay {
            let days = AllDayDates.days(start: start, end: end, calendar: calendar)
            start = days.first
            end = days.last
        }
        return EventDraft(
            title: event.editableTitle,
            isAllDay: event.isAllDay,
            start: start,
            end: end,
            calendarID: event.calendarID,
            location: event.location ?? "",
            notes: NoteText.plain(event.notes ?? "")
        )
    }

    // MARK: - 開始・終了・終日

    /// 開始を変える。予定の長さを保ったまま、終了も同じだけずらす(終日は日数の差を保つ)。
    static func settingStart(_ start: Date, in draft: EventDraft, calendar: Calendar = DateUtil.calendar) -> EventDraft {
        var result = draft
        if draft.isAllDay {
            let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: draft.start), to: calendar.startOfDay(for: draft.end)).day ?? 0
            let first = calendar.startOfDay(for: start)
            result.start = first
            result.end = calendar.date(byAdding: .day, value: days, to: first) ?? first
        } else {
            let length = draft.end.timeIntervalSince(draft.start)
            result.start = start
            result.end = start.addingTimeInterval(length)
        }
        return result
    }

    /// 終日のオン・オフを切り替える。
    /// オンにしたときは、直前の時刻付きの値を `lastTimedRange` に覚える。
    /// オフに戻したときは、覚えた時刻と長さを今の最初の日に当てる(なければ 9:00〜10:00)。
    static func settingAllDay(_ isAllDay: Bool, in form: EventForm, calendar: Calendar = DateUtil.calendar) -> EventForm {
        guard form.draft.isAllDay != isAllDay else { return form }
        var result = form
        if isAllDay {
            result.lastTimedRange = TimedRange(start: form.draft.start, end: form.draft.end)
            let days = AllDayDates.days(start: form.draft.start, end: form.draft.end, calendar: calendar)
            result.draft.isAllDay = true
            result.draft.start = days.first
            result.draft.end = days.last
        } else {
            let day = calendar.startOfDay(for: form.draft.start)
            let range: TimedRange
            if let last = form.lastTimedRange {
                let start = combine(day: day, time: last.start, calendar: calendar)
                range = TimedRange(start: start, end: start.addingTimeInterval(last.end.timeIntervalSince(last.start)))
            } else {
                let start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
                range = TimedRange(start: start, end: start.addingTimeInterval(3600))
            }
            result.draft.isAllDay = false
            result.draft.start = range.start
            result.draft.end = range.end
        }
        return result
    }

    /// `day` の日付に、`time` の時刻を合わせた日時。日付の欄・時刻の欄のどちらの変更もこれを通す。
    static func combine(day: Date, time: Date, calendar: Calendar = DateUtil.calendar) -> Date {
        let dayParts = calendar.dateComponents([.year, .month, .day], from: day)
        let timeParts = calendar.dateComponents([.hour, .minute, .second], from: time)
        var parts = DateComponents()
        parts.year = dayParts.year
        parts.month = dayParts.month
        parts.day = dayParts.day
        parts.hour = timeParts.hour
        parts.minute = timeParts.minute
        parts.second = timeParts.second
        return calendar.date(from: parts) ?? day
    }

    // MARK: - 検証

    struct Validation: Equatable {
        let canSave: Bool
        let message: String?
    }

    /// 保存できるかと、出す文言。文言は 1 つだけ(候補なし → 終了の順)。
    static func validate(
        _ draft: EventDraft,
        isNew: Bool,
        candidateIDs: [String],
        calendar: Calendar = DateUtil.calendar
    ) -> Validation {
        var canSave = true
        var message: String?

        if isTitleBlank(draft.title) {
            canSave = false
        }

        if isNew {
            if candidateIDs.isEmpty {
                canSave = false
                message = noCalendarMessage
            } else if let id = draft.calendarID, candidateIDs.contains(id) {
                // 選べている。
            } else {
                // 選び直しの前の一瞬。文言は出さない。
                canSave = false
            }
        }

        let isEndBeforeStart = draft.isAllDay
            ? calendar.startOfDay(for: draft.end) < calendar.startOfDay(for: draft.start)
            : draft.end < draft.start
        if isEndBeforeStart {
            canSave = false
            message = message ?? endBeforeStartMessage
        }

        return Validation(canSave: canSave, message: message)
    }

    /// タイトルが空(空白と改行だけを含む)か。
    static func isTitleBlank(_ title: String) -> Bool {
        title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: - 書き込む値

    /// 書き込む値に直す。タイトルは前後の空白と改行を除く。場所・メモは空白と改行だけなら nil。
    /// 終日の日時は `AllDayDates.eventKitRange` で作る。
    static func normalized(_ draft: EventDraft, calendar: Calendar = DateUtil.calendar) -> EventValues {
        var startDate = draft.start
        var endDate = draft.end
        if draft.isAllDay {
            let range = AllDayDates.eventKitRange(first: draft.start, last: draft.end, calendar: calendar)
            startDate = range.start
            endDate = range.end
        }
        return EventValues(
            title: draft.title.trimmingCharacters(in: .whitespacesAndNewlines),
            isAllDay: draft.isAllDay,
            startDate: startDate,
            endDate: endDate,
            location: nilIfBlank(draft.location),
            notes: nilIfBlank(draft.notes)
        )
    }

    private static func nilIfBlank(_ text: String) -> String? {
        text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : text
    }
}

/// 今の値と書き込む値を比べ、代入が要る項目を返す。
/// 同じ値を代入し直すと、EventKit が場所の情報を消したり、繰り返しの回を個別の予定にしたりするため、違う項目だけを書く。
enum EventFieldDiff {
    /// `isAllDay` が変わったら `dates` も含める。終日どうしの日時は `AllDayDates.days` で比べる。
    static func changes(
        current: EventValues,
        desired: EventValues,
        calendar: Calendar = DateUtil.calendar
    ) -> Set<EventField> {
        var fields: Set<EventField> = []
        // 保存する値のタイトルは前後の空白を除いてある。今の値も除いてから比べ、空白だけの違いでは書き直さない。
        if current.title.trimmingCharacters(in: .whitespacesAndNewlines) != desired.title { fields.insert(.title) }
        if current.location != desired.location { fields.insert(.location) }
        // メモが HTML のときは、文字にしたものと比べる(メモの欄を変えていなければ、元の HTML を書き換えない)。
        let currentNotes = current.notes.map { NoteText.plain($0) }.flatMap { $0.isEmpty ? nil : $0 }
        if currentNotes != desired.notes { fields.insert(.notes) }

        if current.isAllDay != desired.isAllDay {
            fields.insert(.isAllDay)
            fields.insert(.dates)
        } else if desired.isAllDay {
            let currentDays = AllDayDates.days(start: current.startDate, end: current.endDate, calendar: calendar)
            let desiredDays = AllDayDates.days(start: desired.startDate, end: desired.endDate, calendar: calendar)
            if currentDays.first != desiredDays.first || currentDays.last != desiredDays.last {
                fields.insert(.dates)
            }
        } else if current.startDate != desired.startDate || current.endDate != desired.endDate {
            fields.insert(.dates)
        }
        return fields
    }
}
