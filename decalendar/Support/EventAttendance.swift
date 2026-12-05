import Foundation

/// 参加者の返事。EventKit の `EKParticipantStatus` の写し。
enum ParticipantStatus: Hashable {
    case unknown, pending, accepted, declined, tentative, delegated, completed, inProcess
}

/// 参加者の種類。EventKit の `EKParticipantType` の写し。
enum ParticipantKind: Hashable {
    case unknown, person, room, resource, group
}

/// 参加者 1 人の情報。EventKit の `EKParticipant` から写し取った値。
struct ParticipantSnapshot: Hashable {
    var name: String?
    /// `mailto:a@example.com` など。
    var url: String?
    var status: ParticipantStatus
    var kind: ParticipantKind
    var isCurrentUser: Bool

    init(
        name: String? = nil,
        url: String? = nil,
        status: ParticipantStatus = .unknown,
        kind: ParticipantKind = .person,
        isCurrentUser: Bool = false
    ) {
        self.name = name
        self.url = url
        self.status = status
        self.kind = kind
        self.isCurrentUser = isCurrentUser
    }
}

/// 出欠の区分。
enum AttendanceResponse: Hashable, CaseIterable {
    case accepted, declined, tentative, noReply, delegated

    init(_ status: ParticipantStatus) {
        switch status {
        case .accepted: self = .accepted
        case .declined: self = .declined
        case .tentative: self = .tentative
        case .delegated: self = .delegated
        case .pending, .unknown, .completed, .inProcess: self = .noReply
        }
    }

    /// 画面に出す文言。
    var label: String {
        switch self {
        case .accepted: String(localized: "参加")
        case .declined: String(localized: "不参加")
        case .tentative: String(localized: "未定")
        case .noReply: String(localized: "未回答")
        case .delegated: String(localized: "代理を依頼")
        }
    }
}

/// 参加者の欄に出す 1 行。
struct Attendee: Hashable, Identifiable {
    let id: Int
    let displayName: String
    /// 空白を除いた名前。なければ nil(AI 連携 F12 が使う)。
    let name: String?
    /// メールアドレス。なければ nil(AI 連携 F12 が使う)。
    let email: String?
    let response: AttendanceResponse
    let isOrganizer: Bool
    let isCurrentUser: Bool
}

/// 予定の参加者と、自分の出欠。
struct EventAttendance: Hashable {
    static let none = EventAttendance(attendees: [], myResponse: nil)

    /// 名前が取れない参加者の表示。
    static let nameless = String(localized: "(名前なし)")

    /// 整えた後の参加者(会議室・設備を除き、主催者の重複をまとめ、並べ替えたもの)。
    let attendees: [Attendee]
    /// 自分の出欠。招待された予定で、自分が参加者にいるときだけ。
    let myResponse: AttendanceResponse?

    /// 参加者の人数(主催者を含む)。
    var count: Int { attendees.count }

    /// 区分ごとの人数。0 の区分は含めない。
    var breakdown: [(response: AttendanceResponse, count: Int)] {
        AttendanceResponse.allCases.compactMap { response in
            let n = attendees.filter { $0.response == response }.count
            return n > 0 ? (response, n) : nil
        }
    }

    /// 参加者のうち「参加」の人数。
    var acceptedCount: Int {
        attendees.filter { $0.response == .accepted }.count
    }

    /// EventKit の参加者から作る。
    /// - Parameters:
    ///   - attendees: 予定の参加者(会議室・設備を含む)。
    ///   - organizer: 主催者。取れなければ nil。
    ///   - organizerIsCurrentUser: 主催者が自分か。主催者が取れなければ nil。
    static func make(
        attendees: [ParticipantSnapshot],
        organizer: ParticipantSnapshot?,
        organizerIsCurrentUser: Bool?,
        collationLocale: Locale = AppLanguage.current.collationLocale
    ) -> EventAttendance {
        let isInvitation = EditRestriction.isInvitation(
            hasAttendees: !attendees.isEmpty,
            organizerIsCurrentUser: organizerIsCurrentUser
        )
        let myResponse: AttendanceResponse? = isInvitation
            ? attendees.first(where: \.isCurrentUser).map { AttendanceResponse($0.status) }
            : nil

        // 人として数える参加者(会議室・設備を除く)。
        let people = attendees.filter { $0.kind != .room && $0.kind != .resource }
        var organizerIndex: Int?
        var extraOrganizer: ParticipantSnapshot?
        // 参加者が 1 人もいない予定は、主催者の行も足さない(欄を出さない)。
        if let organizer, !people.isEmpty {
            if let index = people.firstIndex(where: { isSamePerson($0, organizer) }) {
                organizerIndex = index
            } else {
                extraOrganizer = organizer
            }
        }

        struct Row {
            let snapshot: ParticipantSnapshot
            let response: AttendanceResponse
            let isOrganizer: Bool
            let order: Int
        }
        var rows = people.enumerated().map {
            Row(snapshot: $0.element, response: AttendanceResponse($0.element.status), isOrganizer: $0.offset == organizerIndex, order: $0.offset + 1)
        }
        if let extraOrganizer {
            // 参加者に含まれない主催者は、自分の予定に出席する前提。EventKit が状態を不明で返すことがあるため、未回答は「参加」とする。
            let response: AttendanceResponse = switch extraOrganizer.status {
            case .unknown, .pending: .accepted
            default: AttendanceResponse(extraOrganizer.status)
            }
            rows.append(Row(snapshot: extraOrganizer, response: response, isOrganizer: true, order: 0))
        }

        func rank(_ row: Row) -> Int { row.isOrganizer ? 0 : row.snapshot.isCurrentUser ? 1 : 2 }
        let sorted = rows.sorted { a, b in
            let ra = rank(a), rb = rank(b)
            if ra != rb { return ra < rb }
            if ra == 2 {
                let na = displayName(of: a.snapshot), nb = displayName(of: b.snapshot)
                let aNameless = na == nameless, bNameless = nb == nameless
                if aNameless != bNameless { return bNameless }
                let order = na.compare(nb, options: [], range: nil, locale: collationLocale)
                if order != .orderedSame { return order == .orderedAscending }
            }
            return a.order < b.order
        }
        let result = sorted.enumerated().map { offset, row in
            Attendee(
                id: offset,
                displayName: displayName(of: row.snapshot),
                name: trimmedName(of: row.snapshot),
                email: email(of: row.snapshot),
                response: row.response,
                isOrganizer: row.isOrganizer,
                isCurrentUser: row.snapshot.isCurrentUser
            )
        }
        return EventAttendance(attendees: result, myResponse: myResponse)
    }

    // MARK: - 名前・メールアドレス

    /// 表示する名前。名前、なければメールアドレス、どちらもなければ「(名前なし)」。
    static func displayName(of participant: ParticipantSnapshot) -> String {
        let name = participant.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !name.isEmpty { return name }
        return email(of: participant) ?? nameless
    }

    /// 空白を除いた名前。なければ nil。
    static func trimmedName(of participant: ParticipantSnapshot) -> String? {
        let name = participant.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? nil : name
    }

    /// `mailto:` の URL からメールアドレスを取り出す。`?` 以降は捨て、パーセントエンコードを戻す。
    static func email(of participant: ParticipantSnapshot) -> String? {
        guard let url = participant.url else { return nil }
        let trimmed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.lowercased().hasPrefix("mailto:") else { return nil }
        var address = String(trimmed.dropFirst("mailto:".count))
        if let question = address.firstIndex(of: "?") {
            address = String(address[..<question])
        }
        address = (address.removingPercentEncoding ?? address).trimmingCharacters(in: .whitespacesAndNewlines)
        return address.isEmpty ? nil : address
    }

    /// 参加者と主催者が同じ人か。
    private static func isSamePerson(_ attendee: ParticipantSnapshot, _ organizer: ParticipantSnapshot) -> Bool {
        if attendee.isCurrentUser && organizer.isCurrentUser { return true }
        let a = email(of: attendee)?.lowercased()
        let o = email(of: organizer)?.lowercased()
        if let a, let o { return a == o }
        if a == nil && o == nil {
            let an = attendee.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let on = organizer.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return !an.isEmpty && an == on
        }
        return false
    }
}

/// 月・週・今後の予定での、予定の見え方。
enum AttendanceAppearance: Hashable {
    case normal
    /// 自分が不参加の予定(薄く表示する)。
    case declined
    /// 自分が未回答の予定(目印を付ける)。
    case needsReply

    static func make(myResponse: AttendanceResponse?) -> AttendanceAppearance {
        switch myResponse {
        case .declined: .declined
        case .noReply: .needsReply
        case .accepted, .tentative, .delegated, nil: .normal
        }
    }
}
