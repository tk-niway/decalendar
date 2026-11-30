import Foundation

/// 予定を特定する情報(書き込みと、下書きのもとの予定の確認に使う)。
struct EventRef: Hashable {
    /// `calendarItemIdentifier`。
    let itemID: String
    let isRecurring: Bool
    /// 繰り返しのときだけ。その回の元の開始日時(その回をほかで動かしても変わらない)。
    let occurrenceDate: Date?
    let startDate: Date
    let endDate: Date
    let calendarID: String
}

/// 繰り返しの予定を書き換える範囲。
enum EventSpan {
    case thisEvent
    case futureEvents
}

/// フォームの入力値。終日のときの start / end は、最初の日と最後の日(最後の日を含む)の 0:00。
struct EventDraft: Equatable {
    var title: String
    var isAllDay: Bool
    var start: Date
    var end: Date
    var calendarID: String?
    var location: String
    var notes: String
}

/// EventKit に書き込む値、または EventKit から読んだ今の値。
struct EventValues: Equatable {
    var title: String
    var isAllDay: Bool
    var startDate: Date
    var endDate: Date
    var location: String?
    var notes: String?
}

/// EventKit の予定のうち、書き込みで代入が要る項目。
enum EventField: Hashable {
    case title
    case isAllDay
    case dates
    case location
    case notes
}

/// フォームの入力欄。
enum EventFormField: Hashable {
    case title
    case location
    case notes
}

/// 時刻付きの予定の開始と終了。
struct TimedRange: Equatable {
    var start: Date
    var end: Date
}

/// 開いているフォームの状態。
struct EventForm: Equatable {
    enum Mode: Equatable {
        case new
        case edit(CalendarEvent)
    }

    var mode: Mode
    var draft: EventDraft
    /// 変更の有無の判定に使う(カレンダーの自動の選び直しだけで変わる)。
    var original: EventDraft
    /// 終日をオフに戻すときの時刻。
    var lastTimedRange: TimedRange?
    /// 編集のもとの予定が、最新の読み込みで見つからなかった。
    var isOriginalMissing = false

    var isDirty: Bool { draft != original }
}
