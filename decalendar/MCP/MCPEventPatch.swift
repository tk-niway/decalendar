import Foundation

/// 作成・変更の引数から、書き込む値を作る(F12)。保存できない条件は F11 と同じ(`EventFormLogic`)。
enum MCPEventPatch {
    /// AI からの作成・変更で受け付ける長さ(`String.count`、書記素の数)。ちょうどは受け付ける。
    static let titleLimit = 1_000
    static let locationLimit = 1_000
    static let notesLimit = 100_000

    /// 指定した項目(nil でない)だけを調べる。超えていたら、上限を伝える文で断る。
    static func checkLengths(title: String?, location: String?, notes: String?) throws {
        if let title, title.count > titleLimit { throw MCPFailure(MCPMessages.tooLong("title", limit: titleLimit)) }
        if let location, location.count > locationLimit { throw MCPFailure(MCPMessages.tooLong("location", limit: locationLimit)) }
        if let notes, notes.count > notesLimit { throw MCPFailure(MCPMessages.tooLong("notes", limit: notesLimit)) }
    }

    // MARK: - 作成

    /// 作成の下書きを作る。作成先のカレンダー(`calendarID`)は、`MCPCalendarChoice` で決めて、後で入れる。
    static func makeCreateDraft(
        _ arguments: MCPCreateEventArguments,
        calendar: Calendar = DateUtil.calendar
    ) throws -> EventDraft {
        guard let title = arguments.title, let startText = arguments.start, let endText = arguments.end else {
            throw MCPFailure(MCPMessages.missingCreateFields)
        }
        try checkLengths(title: arguments.title, location: arguments.location, notes: arguments.notes)
        let isAllDay = arguments.allDay ?? false
        let start = try parse(startText, field: "start", allDay: isAllDay, calendar: calendar)
        let end = try parse(endText, field: "end", allDay: isAllDay, calendar: calendar)
        return EventDraft(
            title: title,
            isAllDay: isAllDay,
            start: start,
            end: end,
            calendarID: nil,
            location: arguments.location ?? "",
            notes: arguments.notes ?? ""
        )
    }

    // MARK: - 変更

    /// 変更の下書きを作る。今の値に、指定した項目だけを当てる。
    /// - `start` だけを指定したときは、予定の長さを保って `end` もずらす(F11 のフォームと同じ規則)。
    /// - `end` だけ、または両方を指定したときは、指定どおりにする。
    static func makeUpdateDraft(
        _ arguments: MCPUpdateEventArguments,
        current event: CalendarEvent,
        calendar: Calendar = DateUtil.calendar
    ) throws -> EventDraft {
        try checkLengths(title: arguments.title, location: arguments.location, notes: arguments.notes)
        var draft = EventFormLogic.draft(from: event, calendar: calendar)
        let wasAllDay = event.isAllDay
        let isAllDay = arguments.allDay ?? wasAllDay

        if let title = arguments.title { draft.title = title }
        if let location = arguments.location { draft.location = location }
        if let notes = arguments.notes { draft.notes = notes }

        let start = try arguments.start.map { try parse($0, field: "start", allDay: isAllDay, calendar: calendar) }
        let end = try arguments.end.map { try parse($0, field: "end", allDay: isAllDay, calendar: calendar) }

        if isAllDay != wasAllDay {
            if isAllDay {
                // 時刻付きから終日へ。今の開始・終了の日付を残す。
                let days = AllDayDates.days(start: event.startDate, end: event.endDate, calendar: calendar)
                draft.isAllDay = true
                draft.start = days.first
                draft.end = days.last
            } else {
                // 終日から時刻付きへ。時刻がないので、start と end の両方を指定させる。
                guard let start, let end else { throw MCPFailure(MCPMessages.allDayOffNeedsTimes) }
                draft.isAllDay = false
                draft.start = start
                draft.end = end
                return draft
            }
        }

        switch (start, end) {
        case (let start?, let end?):
            draft.start = start
            draft.end = end
        case (let start?, nil):
            draft = EventFormLogic.settingStart(start, in: draft, calendar: calendar)
        case (nil, let end?):
            draft.end = end
        case (nil, nil):
            break
        }
        return draft
    }

    // MARK: - 検証

    /// 保存できなければ、F11 と同じ理由の文で断る。保存できるなら、書き込む値を返す。
    static func validatedValues(_ draft: EventDraft, calendar: Calendar = DateUtil.calendar) throws -> EventValues {
        if EventFormLogic.isTitleBlank(draft.title) { throw MCPFailure(MCPMessages.titleBlank) }
        let validation = EventFormLogic.validate(draft, isNew: false, candidateIDs: [], calendar: calendar)
        guard validation.canSave else {
            throw MCPFailure(validation.message ?? EventFormLogic.endBeforeStartMessage)
        }
        return EventFormLogic.normalized(draft, calendar: calendar)
    }

    // MARK: - 日時

    /// 終日の予定なら日付だけ、時刻付きの予定なら日時だけを受け付ける。
    private static func parse(_ text: String, field: String, allDay: Bool, calendar: Calendar) throws -> Date {
        let parsed = try MCPDateFormat.parse(text, field: field, timeZone: calendar.timeZone)
        switch (parsed, allDay) {
        case (.day(let date), true), (.dateTime(let date), false):
            return date
        case (.dateTime, true):
            throw MCPFailure(MCPMessages.allDayNeedsDates)
        case (.day, false):
            throw MCPFailure(MCPMessages.timedNeedsDateTimes)
        }
    }
}
