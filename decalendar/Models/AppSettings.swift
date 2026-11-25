import Foundation
import Observation

enum DisplayMode: String {
    case month
    case week
}

/// 表示するカレンダーを個別に設定できる場所。
enum CalendarTarget: CaseIterable {
    /// メインカレンダー(月表示・週表示)。
    case main
    /// サブカレンダーの今後の予定一覧。
    case sub
}

/// ユーザー設定。変更すると UserDefaults に保存する。
@Observable
final class AppSettings {
    static let upcomingDaysRange = 1...14
    static let sidebarWidthRange: ClosedRange<Double> = 200...480
    static let fontScaleRange: ClosedRange<Double> = 0.8...1.6

    private enum Keys {
        static let displayMode = "displayMode"
        /// メインカレンダーの非表示カレンダー。表示先を分ける前からのキーをそのまま使う。
        static let hiddenCalendarIDs = "hiddenCalendarIDs"
        static let subHiddenCalendarIDs = "subHiddenCalendarIDs"
        static let upcomingDays = "upcomingDays"
        static let backgroundOpacity = "backgroundOpacity"
        static let sidebarWidth = "sidebarWidth"
        static let fontScale = "fontScale"
        static let hotKey = "hotKey"
        static let hotKeyCleared = "hotKeyCleared"
    }

    @ObservationIgnored private let defaults: UserDefaults

    /// メインカレンダーの表示(月表示 / 週表示)。
    var displayMode: DisplayMode {
        didSet { defaults.set(displayMode.rawValue, forKey: Keys.displayMode) }
    }

    /// メインカレンダーで非表示にしたカレンダーの識別子。
    /// 新しく追加されたカレンダーは含まれないので、初期状態で表示になる。
    var hiddenCalendarIDs: Set<String> {
        didSet { defaults.set(Array(hiddenCalendarIDs).sorted(), forKey: Keys.hiddenCalendarIDs) }
    }

    /// サブカレンダー(今後の予定一覧)で非表示にしたカレンダーの識別子。
    var subHiddenCalendarIDs: Set<String> {
        didSet { defaults.set(Array(subHiddenCalendarIDs).sorted(), forKey: Keys.subHiddenCalendarIDs) }
    }

    /// 今後の予定一覧に表示する日数(1〜14日)。
    var upcomingDays: Int {
        didSet {
            let clamped = Self.clampUpcomingDays(upcomingDays)
            if clamped != upcomingDays { upcomingDays = clamped }
            defaults.set(upcomingDays, forKey: Keys.upcomingDays)
        }
    }

    /// カレンダー背景(Liquid Glass)の不透明度(0〜1)。0 で背景なし、文字だけが壁紙の上に乗る。
    var backgroundOpacity: Double {
        didSet { defaults.set(backgroundOpacity, forKey: Keys.backgroundOpacity) }
    }

    /// サブカレンダー(左側)の幅(pt)。
    var sidebarWidth: Double {
        didSet { defaults.set(sidebarWidth, forKey: Keys.sidebarWidth) }
    }

    /// デスクトップのカレンダーの文字の大きさの倍率(0.8〜1.6)。行の高さなども合わせて変わる。
    var fontScale: Double {
        didSet { defaults.set(fontScale, forKey: Keys.fontScale) }
    }

    /// カレンダーを最前面に表示するグローバルホットキー。nil は未設定(ホットキーなし)。
    var hotKey: HotKeyShortcut? {
        didSet {
            if let hotKey, let data = try? JSONEncoder().encode(hotKey) {
                defaults.set(data, forKey: Keys.hotKey)
                defaults.set(false, forKey: Keys.hotKeyCleared)
            } else {
                defaults.removeObject(forKey: Keys.hotKey)
                // 消去したことを覚えておき、次回起動時に初期値へ戻さない。
                defaults.set(true, forKey: Keys.hotKeyCleared)
            }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        displayMode = defaults.string(forKey: Keys.displayMode).flatMap(DisplayMode.init(rawValue:)) ?? .month
        let storedHidden = Set(defaults.stringArray(forKey: Keys.hiddenCalendarIDs) ?? [])
        hiddenCalendarIDs = storedHidden
        // 表示先を分ける前の設定は両方に共通だったので、サブ側が未保存ならメインと同じにする。
        subHiddenCalendarIDs = defaults.stringArray(forKey: Keys.subHiddenCalendarIDs).map(Set.init) ?? storedHidden
        let storedDays = defaults.object(forKey: Keys.upcomingDays) as? Int ?? 7
        upcomingDays = Self.clampUpcomingDays(storedDays)
        let storedOpacity = defaults.object(forKey: Keys.backgroundOpacity) as? Double ?? 1
        backgroundOpacity = min(max(storedOpacity, 0), 1)
        let storedWidth = defaults.object(forKey: Keys.sidebarWidth) as? Double ?? 260
        sidebarWidth = min(max(storedWidth, Self.sidebarWidthRange.lowerBound), Self.sidebarWidthRange.upperBound)
        let storedScale = defaults.object(forKey: Keys.fontScale) as? Double ?? 1
        fontScale = min(max(storedScale, Self.fontScaleRange.lowerBound), Self.fontScaleRange.upperBound)
        if let data = defaults.data(forKey: Keys.hotKey),
           let stored = try? JSONDecoder().decode(HotKeyShortcut.self, from: data) {
            hotKey = stored
        } else if defaults.bool(forKey: Keys.hotKeyCleared) {
            hotKey = nil
        } else {
            hotKey = .defaultShortcut
        }
    }

    /// 指定した場所で非表示にしているカレンダーの識別子。
    func hiddenCalendarIDs(for target: CalendarTarget) -> Set<String> {
        switch target {
        case .main: hiddenCalendarIDs
        case .sub: subHiddenCalendarIDs
        }
    }

    func isCalendarVisible(_ id: String, in target: CalendarTarget) -> Bool {
        !hiddenCalendarIDs(for: target).contains(id)
    }

    func setCalendar(_ id: String, visible: Bool, in target: CalendarTarget) {
        switch target {
        case .main:
            if visible { hiddenCalendarIDs.remove(id) } else { hiddenCalendarIDs.insert(id) }
        case .sub:
            if visible { subHiddenCalendarIDs.remove(id) } else { subHiddenCalendarIDs.insert(id) }
        }
    }

    private static func clampUpcomingDays(_ value: Int) -> Int {
        min(max(value, upcomingDaysRange.lowerBound), upcomingDaysRange.upperBound)
    }
}
