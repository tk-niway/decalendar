import Foundation

/// AI が予定を作るときのカレンダーの決め方と、設定画面のピッカーの状態(F12)。
enum MCPCalendarChoice {
    /// 予定を作れるカレンダーか。あって、書き込めて、祝日でないこと。
    static func canCreate(in calendar: MCPCalendar) -> Bool {
        calendar.writable && !calendar.holiday
    }

    /// 作成先を決める。
    /// - `requestedID` を指定したとき: なければ「カレンダーが見つかりません」。書き込めないか祝日なら「このカレンダーには予定を作れません」。
    /// - 指定しないとき: 設定のカレンダーが使えればそれ。使えなければ(未設定を含む)macOS の既定のカレンダー。それも使えなければ「予定を作るカレンダーがありません」。
    static func resolveForCreation(
        requestedID: String?,
        calendars: [MCPCalendar],
        settingID: String?,
        systemDefaultID: String?
    ) throws -> String {
        if let requestedID {
            guard let calendar = calendars.first(where: { $0.id == requestedID }) else {
                throw MCPFailure(MCPMessages.calendarNotFound)
            }
            guard canCreate(in: calendar) else { throw MCPFailure(MCPMessages.cannotCreateInCalendar) }
            return calendar.id
        }
        guard let id = defaultCalendarID(calendars: calendars, settingID: settingID, systemDefaultID: systemDefaultID) else {
            throw MCPFailure(MCPMessages.noCalendarForCreation)
        }
        return id
    }

    /// カレンダーを指定しない作成で使うカレンダー。使えるものがなければ nil。
    static func defaultCalendarID(calendars: [MCPCalendar], settingID: String?, systemDefaultID: String?) -> String? {
        for id in [settingID, systemDefaultID] {
            if let id, let calendar = calendars.first(where: { $0.id == id }), canCreate(in: calendar) {
                return id
            }
        }
        return nil
    }

    // MARK: - 設定画面のピッカー

    enum PickerState: Equatable {
        /// 「macOS の既定のカレンダー」。
        case systemDefault
        /// 選んだカレンダー。
        case selected(String)
        /// 選んだカレンダーが、使えなくなった(削除された、書き込めなくなった)。
        case unavailable
    }

    /// 選択の状態。`writableCalendars` は、書き込めるカレンダー(祝日を除く)。
    static func pickerState(settingID: String?, writableCalendars: [CalendarInfo]) -> PickerState {
        guard let settingID else { return .systemDefault }
        return writableCalendars.contains { $0.id == settingID } ? .selected(settingID) : .unavailable
    }

    /// ピッカーの候補。書き込めるカレンダー(`calendars` は祝日を含まない)。渡された順を保つ。
    static func candidates(from calendars: [CalendarInfo]) -> [CalendarInfo] {
        calendars.filter(\.isWritable)
    }
}
