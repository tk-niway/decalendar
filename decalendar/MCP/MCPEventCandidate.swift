import EventKit
import Foundation

/// `list_events` の絞り込みと並べ替えに使う予定。返す分だけを `CalendarEvent` にする(参加者の変換は重い)。
struct MCPEventCandidate {
    let sortKey: MCPEventQuery.SortKey
    let editableTitle: String
    let location: String?
    let notes: String?
    /// 返すときに `CalendarEvent` を作る。
    let makeEvent: () -> CalendarEvent?

    /// `CalendarEvent` から作る(テストと偽物のソース用)。`makeEvent` はその値を返す。
    init(_ event: CalendarEvent) {
        self.init(event, onMake: {})
    }

    /// `makeEvent` が呼ばれたときに `onMake` も呼ぶ(変換の回数を数えるため)。
    init(_ event: CalendarEvent, onMake: @escaping () -> Void) {
        sortKey = MCPEventQuery.SortKey(event)
        editableTitle = event.editableTitle
        location = event.location
        notes = event.notes
        makeEvent = {
            onMake()
            return event
        }
    }

    /// EventKit の予定から作る。`CalendarEvent.init?` と同じ条件(カレンダー、開始、終了がない)で nil。
    init?(_ event: EKEvent, collationLocale: Locale) {
        guard event.calendar != nil, let startDate = event.startDate, let endDate = event.endDate else { return nil }
        let isRecurring = event.hasRecurrenceRules || event.isDetached
        let title = event.title ?? ""
        sortKey = MCPEventQuery.SortKey(
            start: startDate,
            isAllDay: event.isAllDay,
            end: endDate,
            title: title,
            id: MCPEventID.make(
                itemID: event.calendarItemIdentifier,
                isRecurring: isRecurring,
                occurrenceDate: isRecurring ? event.occurrenceDate : nil,
                startDate: startDate
            ).string
        )
        editableTitle = title
        location = event.location
        notes = event.notes
        makeEvent = { CalendarEvent(event, collationLocale: collationLocale) }
    }
}
