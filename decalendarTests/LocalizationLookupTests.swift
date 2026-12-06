import Foundation
import Testing
@testable import decalendar

/// カタログの訳を、各言語の `.lproj` から引いて確かめる(テストは日本語で動くので、言語ごとの Bundle を指定する)。
struct LocalizationLookupTests {
    private func bundle(_ code: String) throws -> Bundle {
        let url = try #require(Bundle.main.url(forResource: code, withExtension: "lproj"), "\(code).lproj")
        return try #require(Bundle(url: url))
    }

    private func locale(_ code: String) -> Locale { Locale(identifier: code) }

    @Test("開始までの時間")
    func minutesUntilStart() throws {
        let minutes = 10
        #expect(String(localized: "\(minutes)分後", bundle: try bundle("ja"), locale: locale("ja")) == "10分後")
        #expect(String(localized: "\(minutes)分後", bundle: try bundle("en"), locale: locale("en")) == "in 10 min")
        #expect(String(localized: "\(minutes)分後", bundle: try bundle("zh-Hans"), locale: locale("zh-Hans")) == "10分钟后")
        #expect(String(localized: "\(minutes)分後", bundle: try bundle("zh-Hant"), locale: locale("zh-Hant")) == "10分鐘後")
    }

    @Test("残りの時間(時間と分)")
    func remaining() throws {
        func text(_ code: String) throws -> String {
            let b = try bundle(code)
            let l = locale(code)
            let hours = 1
            let minutes = 30
            let duration = String(localized: "\(hours)時間\(minutes)分", bundle: b, locale: l)
            return String(localized: "あと\(duration)", bundle: b, locale: l)
        }
        #expect(try text("ja") == "あと1時間30分")
        #expect(try text("en") == "1 hr 30 min left")
        #expect(try text("zh-Hans") == "还剩1小时30分钟")
        #expect(try text("zh-Hant") == "還剩1小時30分鐘")
    }

    @Test("英語の複数形")
    func englishPlurals() throws {
        let en = try bundle("en")
        let l = locale("en")
        let one = 1
        let three = 3
        #expect(String(localized: "参加者 \(one) 人", bundle: en, locale: l) == "1 participant")
        #expect(String(localized: "参加者 \(three) 人", bundle: en, locale: l) == "3 participants")
        #expect(String(localized: "表示日数:\(one) 日", bundle: en, locale: l) == "Days to Show: 1 day")
        #expect(String(localized: "表示日数:\(three) 日", bundle: en, locale: l) == "Days to Show: 3 days")
        let zh = try bundle("zh-Hans")
        #expect(String(localized: "参加者 \(three) 人", bundle: zh, locale: locale("zh-Hans")) == "3 位参与者")
    }

    @Test("名前(アカウント)")
    func calendarName() throws {
        let title = "Work"
        let source = "Google"
        #expect(String(localized: "\(title)(\(source))", bundle: try bundle("en"), locale: locale("en")) == "Work (Google)")
        #expect(String(localized: "\(title)(\(source))", bundle: try bundle("ja"), locale: locale("ja")) == "Work(Google)")
    }

    @Test("今日・明日の見出しと詳細の日時")
    func dayLabels() throws {
        let en = try bundle("en")
        let l = locale("en")
        let day = "Sat, Dec 5"
        #expect(String(localized: "今日 \(day)", bundle: en, locale: l) == "Today · Sat, Dec 5")
        #expect(String(localized: "明日 \(day)", bundle: en, locale: l) == "Tomorrow · Sat, Dec 5")
        let start = "15:00"
        let end = "16:00"
        #expect(String(localized: "\(day) \(start)〜\(end)", bundle: en, locale: l) == "Sat, Dec 5, 15:00–16:00")
        #expect(String(localized: "\(day) 終日", bundle: en, locale: l) == "Sat, Dec 5, all day")
        let zh = try bundle("zh-Hans")
        #expect(String(localized: "\(day) 終日", bundle: zh, locale: locale("zh-Hans")) == "Sat, Dec 5 全天")
    }

    @Test("「他 N 件」と参加の人数")
    func counts() throws {
        let n = 2
        #expect(String(localized: "他 \(n) 件", bundle: try bundle("en"), locale: locale("en")) == "+2 more")
        #expect(String(localized: "他 \(n) 件", bundle: try bundle("zh-Hans"), locale: locale("zh-Hans")) == "还有 2 项")
        #expect(String(localized: "他 \(n) 件", bundle: try bundle("zh-Hant"), locale: locale("zh-Hant")) == "還有 2 項")
        #expect(String(localized: "・ 参加 \(n)", bundle: try bundle("en"), locale: locale("en")) == "· 2 accepted")
    }

    @Test("「%」を含む文言も、そのまま引ける")
    func percentKeys() throws {
        let en = try bundle("en")
        #expect(String(localized: "0% では文字だけを壁紙の上に表示します。", bundle: en)
            == "At 0%, only the text is shown over the wallpaper.")
        #expect(String(localized: "80〜160% の範囲で変えます。", bundle: en) == "Adjustable from 80 to 160%.")
    }
}
