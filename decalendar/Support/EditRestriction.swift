import Foundation

/// 予定を変更・削除できない理由。
enum EditRestriction: Hashable {
    case none
    case readOnlyCalendar
    case invitation

    /// 書き込めないカレンダーなら `.readOnlyCalendar`。
    /// 参加者がいて、主催者が自分でない(主催者が取れないときも含む)なら `.invitation`。
    /// 両方に当てはまるときは `.readOnlyCalendar`。
    static func make(
        allowsContentModifications: Bool,
        hasAttendees: Bool,
        organizerIsCurrentUser: Bool?
    ) -> EditRestriction {
        if !allowsContentModifications { return .readOnlyCalendar }
        if isInvitation(hasAttendees: hasAttendees, organizerIsCurrentUser: organizerIsCurrentUser) { return .invitation }
        return .none
    }

    /// 招待された予定か。参加者がいて、主催者が自分でない(主催者が取れないときも含む)。
    static func isInvitation(hasAttendees: Bool, organizerIsCurrentUser: Bool?) -> Bool {
        hasAttendees && organizerIsCurrentUser != true
    }

    /// 詳細に出す理由。変更できるときは nil。
    /// AI に返す値。言語で変えない(これまでと同じ日本語の固定の文)。
    var mcpValue: String? {
        switch self {
        case .none: nil
        case .readOnlyCalendar: "このカレンダーの予定は変更できません"  // l10n:keep(AI に返す値。言語で変えない)
        case .invitation: "招待された予定は変更できません"  // l10n:keep(AI に返す値。言語で変えない)
        }
    }

    var message: String? {
        switch self {
        case .none: nil
        case .readOnlyCalendar: String(localized: "このカレンダーの予定は変更できません")
        case .invitation: String(localized: "招待された予定は変更できません")
        }
    }
}
