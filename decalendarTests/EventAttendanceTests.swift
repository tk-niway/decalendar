import Foundation
import Testing
@testable import decalendar

private func person(
    _ name: String?,
    email: String? = nil,
    _ status: ParticipantStatus = .accepted,
    kind: ParticipantKind = .person,
    me: Bool = false
) -> ParticipantSnapshot {
    ParticipantSnapshot(name: name, url: email.map { "mailto:\($0)" }, status: status, kind: kind, isCurrentUser: me)
}

private func make(
    _ attendees: [ParticipantSnapshot],
    organizer: ParticipantSnapshot? = nil,
    organizerIsMe: Bool? = false
) -> EventAttendance {
    EventAttendance.make(attendees: attendees, organizer: organizer, organizerIsCurrentUser: organizerIsMe)
}

struct EventAttendanceTests {
    @Test("参加者は、名前(空白を除く)とメールアドレスを別に持つ")
    func nameAndEmail() {
        let result = make(
            [person("  佐藤  ", email: "sato@example.com"), person(nil, email: "a@b.c"), person("   ")],
            organizerIsMe: false
        )
        let byDisplay = Dictionary(uniqueKeysWithValues: result.attendees.map { ($0.displayName, $0) })
        #expect(byDisplay["佐藤"]?.name == "佐藤")
        #expect(byDisplay["佐藤"]?.email == "sato@example.com")
        #expect(byDisplay["a@b.c"]?.name == nil)
        #expect(byDisplay["a@b.c"]?.email == "a@b.c")
        #expect(byDisplay[EventAttendance.nameless]?.name == nil)
        #expect(byDisplay[EventAttendance.nameless]?.email == nil)
    }

    // MARK: - 区分

    @Test("EventKit の写しの全部が、表の区分になる")
    func responseMapping() {
        #expect(AttendanceResponse(.accepted) == .accepted)
        #expect(AttendanceResponse(.declined) == .declined)
        #expect(AttendanceResponse(.tentative) == .tentative)
        #expect(AttendanceResponse(.pending) == .noReply)
        #expect(AttendanceResponse(.unknown) == .noReply)
        #expect(AttendanceResponse(.completed) == .noReply)
        #expect(AttendanceResponse(.inProcess) == .noReply)
        #expect(AttendanceResponse(.delegated) == .delegated)
    }

    @Test("区分の文言")
    func responseLabels() {
        #expect(AttendanceResponse.allCases.map(\.label) == ["参加", "不参加", "未定", "未回答", "代理を依頼"])
    }

    // MARK: - 招待された予定の判定

    @Test("招待された予定の判定")
    func isInvitation() {
        #expect(!EditRestriction.isInvitation(hasAttendees: false, organizerIsCurrentUser: false))
        #expect(!EditRestriction.isInvitation(hasAttendees: false, organizerIsCurrentUser: nil))
        #expect(!EditRestriction.isInvitation(hasAttendees: true, organizerIsCurrentUser: true))
        #expect(EditRestriction.isInvitation(hasAttendees: true, organizerIsCurrentUser: false))
        #expect(EditRestriction.isInvitation(hasAttendees: true, organizerIsCurrentUser: nil))
    }

    // MARK: - 自分の出欠

    @Test("招待され、自分が参加者にいれば、その区分")
    func myResponseInvited() {
        let result = make([person("A"), person("私", .tentative, me: true)], organizerIsMe: false)
        #expect(result.myResponse == .tentative)
    }

    @Test("主催者が取れなくても、招待として自分の区分を出す")
    func myResponseOrganizerUnknown() {
        let result = make([person("私", .declined, me: true)], organizerIsMe: nil)
        #expect(result.myResponse == .declined)
    }

    @Test("自分が主催者なら、自分の出欠は出さない")
    func myResponseOwnEvent() {
        let result = make([person("私", .accepted, me: true), person("A")], organizer: person("私", me: true), organizerIsMe: true)
        #expect(result.myResponse == nil)
    }

    @Test("参加者がいなければ、自分の出欠は出さない")
    func myResponseNoAttendees() {
        #expect(make([]).myResponse == nil)
        #expect(EventAttendance.none.myResponse == nil)
    }

    @Test("参加者の中に自分がいなければ、自分の出欠は出さない")
    func myResponseNotIncluded() {
        #expect(make([person("A"), person("B")]).myResponse == nil)
    }

    // MARK: - 除外

    @Test("会議室・設備は、人数にも一覧にも入らない")
    func excludesRoomsAndResources() {
        let result = make([
            person("A"),
            person("会議室A", kind: .room),
            person("プロジェクター", kind: .resource),
        ])
        #expect(result.count == 1)
        #expect(result.attendees.map(\.displayName) == ["A"])
    }

    @Test("グループ・種類不明は人として入る")
    func includesGroupAndUnknown() {
        let result = make([person("チーム", kind: .group), person("B", kind: .unknown)])
        #expect(result.count == 2)
    }

    @Test("会議室だけの予定は人数 0")
    func roomsOnly() {
        let result = make([person("会議室A", kind: .room)])
        #expect(result.count == 0)
        #expect(result.attendees.isEmpty)
    }

    @Test("会議室だけの予定は、主催者がいても人数 0 で欄なし")
    func roomsOnlyWithOrganizer() {
        let result = make([person("会議室A", kind: .room)], organizer: person("主催", email: "o@example.com"))
        #expect(result.count == 0)
        #expect(result.attendees.isEmpty)
        #expect(result.breakdown.isEmpty)
    }

    @Test("参加者が空で主催者だけあっても、人数 0 で欄なし")
    func organizerOnly() {
        let result = make([], organizer: person("主催", email: "o@example.com"), organizerIsMe: true)
        #expect(result.count == 0)
        #expect(result.attendees.isEmpty)
    }

    // MARK: - 名前

    @Test("名前があれば、前後の空白を除いて使う")
    func nameTrimmed() {
        #expect(make([person("  山田 花子 ")]).attendees.first?.displayName == "山田 花子")
    }

    @Test("名前が空白だけなら、メールアドレス")
    func blankNameFallsBackToEmail() {
        #expect(make([person("   ", email: "a@example.com")]).attendees.first?.displayName == "a@example.com")
    }

    @Test("名前がなく mailto: があれば、メールアドレス(大文字はそのまま、? 以降は捨て、パーセントエンコードを戻す)")
    func emailForms() {
        #expect(make([person(nil, email: "Tanaka@Example.com")]).attendees.first?.displayName == "Tanaka@Example.com")
        #expect(make([person(nil, email: "a@example.com?subject=hello")]).attendees.first?.displayName == "a@example.com")
        #expect(make([person(nil, email: "a%2Bb@example.com")]).attendees.first?.displayName == "a+b@example.com")
        let upperScheme = ParticipantSnapshot(name: nil, url: "MAILTO:z@example.com", status: .pending, kind: .person, isCurrentUser: false)
        #expect(make([upperScheme]).attendees.first?.displayName == "z@example.com")
    }

    @Test("名前もメールアドレスもなければ「(名前なし)」")
    func nameless() {
        #expect(make([person(nil)]).attendees.first?.displayName == "(名前なし)")
        #expect(make([person("", email: "")]).attendees.first?.displayName == "(名前なし)")
    }

    @Test("mailto: でない URL は、メールアドレスとして使わない")
    func nonMailtoURL() {
        let participant = ParticipantSnapshot(name: nil, url: "https://example.com/u/1", status: .accepted, kind: .person, isCurrentUser: false)
        #expect(make([participant]).attendees.first?.displayName == "(名前なし)")
    }

    // MARK: - 主催者の重複

    @Test("主催者が参加者の中にいる(自分同士)なら 1 行。出欠は参加者側の値")
    func organizerDuplicateByCurrentUser() {
        let result = make(
            [person("私", .declined, me: true), person("A")],
            organizer: person("私", .accepted, me: true),
            organizerIsMe: true
        )
        #expect(result.count == 2)
        let first = result.attendees[0]
        #expect(first.isOrganizer && first.isCurrentUser)
        #expect(first.response == .declined)
    }

    @Test("主催者が参加者の中にいる(メールが同じ。大文字小文字は区別しない)なら 1 行")
    func organizerDuplicateByEmail() {
        let result = make(
            [person("山田", email: "Yamada@Example.com", .tentative), person("B")],
            organizer: person("山田 花子", email: "yamada@example.com", .accepted)
        )
        #expect(result.count == 2)
        #expect(result.attendees[0].isOrganizer)
        #expect(result.attendees[0].displayName == "山田")
        #expect(result.attendees[0].response == .tentative)
    }

    @Test("主催者が参加者の中にいる(メールなしで名前が同じ)なら 1 行")
    func organizerDuplicateByName() {
        let result = make([person("山田"), person("B")], organizer: person("山田", .pending))
        #expect(result.count == 2)
        #expect(result.attendees.filter(\.isOrganizer).count == 1)
        #expect(result.attendees[0].response == .accepted)
    }

    @Test("主催者が参加者の中にいなければ、先頭に足して人数に含める。出欠は主催者の値")
    func organizerAdded() {
        let result = make([person("A"), person("B")], organizer: person("主催", email: "org@example.com", .tentative))
        #expect(result.count == 3)
        #expect(result.attendees[0].isOrganizer)
        #expect(result.attendees[0].response == .tentative)
    }

    @Test("主催者が参加者に含まれず、状態が不明・未回答なら、主催者の行は「参加」")
    func organizerAddedUnknownOrPendingIsAccepted() {
        for status in [ParticipantStatus.unknown, .pending] {
            let result = make([person("A", .pending)], organizer: person("主催", email: "org@example.com", status))
            #expect(result.attendees[0].isOrganizer)
            #expect(result.attendees[0].response == .accepted)
        }
    }

    @Test("主催者が参加者に含まれず、状態が不明・未回答以外なら、そのまま")
    func organizerAddedKeepsOtherStatus() {
        let cases: [(ParticipantStatus, AttendanceResponse)] = [
            (.declined, .declined), (.tentative, .tentative), (.accepted, .accepted), (.delegated, .delegated),
        ]
        for (status, expected) in cases {
            let result = make([person("A")], organizer: person("主催", email: "org@example.com", status))
            #expect(result.attendees[0].response == expected)
        }
    }

    @Test("主催者が参加者に含まれるときは、不明・未回答でも参加者側の値のまま")
    func organizerInAttendeesKeepsAttendeeStatus() {
        let result = make(
            [person("主催", email: "org@example.com", .pending), person("A")],
            organizer: person("主催", email: "org@example.com", .accepted)
        )
        #expect(result.attendees[0].isOrganizer)
        #expect(result.attendees[0].response == .noReply)
    }

    @Test("自分が主催者で、参加者に自分がいなければ、主催者かつ自分の 1 行が先頭に足される")
    func ownEventOrganizerNotInAttendees() {
        let result = make(
            [person("A"), person("B")],
            organizer: person("私", .unknown, me: true),
            organizerIsMe: true
        )
        #expect(result.count == 3)
        #expect(result.attendees[0].isOrganizer)
        #expect(result.attendees[0].isCurrentUser)
        #expect(result.attendees[0].response == .accepted)
        #expect(result.myResponse == nil)
    }

    @Test("名前だけ同じでメールが違えば、別人として別の行")
    func sameNameDifferentEmail() {
        let result = make(
            [person("山田", email: "a@example.com")],
            organizer: person("山田", email: "b@example.com")
        )
        #expect(result.count == 2)
        #expect(result.attendees.filter(\.isOrganizer).count == 1)
    }

    @Test("名前が空のときは、名前が同じとみなさない")
    func emptyNamesAreNotSame() {
        let result = make([person(nil, .pending)], organizer: person(nil))
        #expect(result.count == 2)
    }

    // MARK: - 並び

    @Test("主催者、自分、残りの順")
    func orderOrganizerMeOthers() {
        let result = make(
            [person("C"), person("私", me: true), person("B"), person("主催者", email: "o@example.com")],
            organizer: person("主催者", email: "o@example.com")
        )
        #expect(result.attendees.map(\.displayName) == ["主催者", "私", "B", "C"])
    }

    @Test("主催者が自分のときは、1 行に主催者と自分が付く")
    func organizerAndMeInOneRow() {
        let result = make(
            [person("私", me: true), person("A")],
            organizer: person("私", me: true),
            organizerIsMe: true
        )
        #expect(result.attendees.count == 2)
        #expect(result.attendees[0].isOrganizer)
        #expect(result.attendees[0].isCurrentUser)
    }

    @Test("名前順は、ひらがな・カタカナ・漢字・英字の混在でも日本語の辞書順で安定している")
    func japaneseOrder() {
        let names = ["Zed", "さとう", "アベ", "Alice", "いとう"]
        let result = make(names.map { person($0) })
        let expected = names.sorted { $0.compare($1, options: [], range: nil, locale: Locale(identifier: "ja_JP")) == .orderedAscending }
        #expect(result.attendees.map(\.displayName) == expected)
        // ひらがな・カタカナは、かな順に並ぶ(あ行 < い行 < さ行)。
        let kana = make([person("さとう"), person("いとう"), person("アベ")]).attendees.map(\.displayName)
        #expect(kana == ["アベ", "いとう", "さとう"])
    }

    @Test("collationLocale で名前の並びが変わる。ja_JP は今までと同じ")
    func collationLocaleChangesOrder() {
        let names = ["王", "李", "张", "陈", "Zed", "Alice"]
        func order(_ identifier: String) -> [String] {
            EventAttendance.make(
                attendees: names.map { person($0) }, organizer: nil, organizerIsCurrentUser: false,
                collationLocale: Locale(identifier: identifier)
            ).attendees.map(\.displayName)
        }
        #expect(order("ja_JP") == ["Alice", "Zed", "王", "李", "张", "陈"])
        #expect(order("zh_CN") == ["陈", "李", "王", "张", "Alice", "Zed"])
        #expect(order("ja_JP") != order("zh_CN"))
    }

    @Test("カレンダーの一覧の並び: 日本語は String の <、ほかは辞書順")
    func listOrder() {
        #expect(AppLanguage.listPrecedes("B", "a", language: .ja))  // "B" < "a"
        #expect(!AppLanguage.listPrecedes("B", "a", language: .en))  // a < B
        #expect(AppLanguage.listPrecedes("陈", "李", language: .zhHans))
        #expect(AppLanguage.calendarListPrecedes(("iCloud", "Z"), ("Gmail", "A"), language: .en) == false)
        #expect(AppLanguage.calendarListPrecedes(("iCloud", "a"), ("iCloud", "B"), language: .en))
    }

    @Test("名前もメールもない人は最後。同じ名前は元の順")
    func namelessLastAndStable() {
        let result = make([
            person(nil, .pending),
            person("B", .accepted),
            person("B", .declined),
            person("A", .tentative),
        ])
        #expect(result.attendees.map(\.displayName) == ["A", "B", "B", "(名前なし)"])
        #expect(result.attendees.map(\.response) == [.tentative, .accepted, .declined, .noReply])
    }

    // MARK: - 内訳

    @Test("区分ごとの人数。0 の区分は出ない")
    func breakdown() {
        let result = make([
            person("A", .accepted), person("B", .accepted), person("C", .declined),
            person("D", .pending), person("E", .unknown),
        ])
        #expect(result.breakdown.map(\.response) == [.accepted, .declined, .noReply])
        #expect(result.breakdown.map(\.count) == [2, 1, 2])
        #expect(result.acceptedCount == 2)
    }

    @Test("内訳の合計は人数と等しく、「参加」の人数は acceptedCount と等しい")
    func breakdownMatchesCount() {
        let result = make(
            [person("A", .declined), person("B", .tentative), person("C", .delegated), person("D", .completed), person("E", .accepted)],
            organizer: person("主催", email: "o@example.com", .unknown)
        )
        #expect(result.count == 6)
        #expect(result.breakdown.map(\.count).reduce(0, +) == result.count)
        #expect(result.breakdown.first { $0.response == .accepted }?.count == result.acceptedCount)
        #expect(result.acceptedCount == 2)
    }

    @Test("参加者がいなければ内訳は空")
    func breakdownEmpty() {
        #expect(EventAttendance.none.breakdown.isEmpty)
        #expect(EventAttendance.none.count == 0)
    }

    // MARK: - 見え方

    @Test("不参加は薄く、未回答は目印、それ以外は通常")
    func appearance() {
        #expect(AttendanceAppearance.make(myResponse: .declined) == .declined)
        #expect(AttendanceAppearance.make(myResponse: .noReply) == .needsReply)
        #expect(AttendanceAppearance.make(myResponse: .tentative) == .normal)
        #expect(AttendanceAppearance.make(myResponse: .accepted) == .normal)
        #expect(AttendanceAppearance.make(myResponse: .delegated) == .normal)
        #expect(AttendanceAppearance.make(myResponse: nil) == .normal)
    }
}
