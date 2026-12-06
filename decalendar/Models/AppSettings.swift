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
    /// メニューバーの次の予定(F9)。
    case menuBar
}

/// ユーザー設定。変更すると UserDefaults に保存する。
@Observable
final class AppSettings {
    static let upcomingDaysRange = 1...14
    static let sidebarWidthRange: ClosedRange<Double> = 200...480
    static let fontScaleRange: ClosedRange<Double> = 0.8...1.6
    /// メニューバーに次の予定を出し始める時間(開始の何分前か)の選択肢。0 は「常に表示」。
    static let menuBarLeadMinutesChoices = [5, 10, 15, 30, 60, 0]

    private enum Keys {
        static let displayMode = "displayMode"
        /// メインカレンダーの非表示カレンダー。表示先を分ける前からのキーをそのまま使う。
        static let hiddenCalendarIDs = "hiddenCalendarIDs"
        static let subHiddenCalendarIDs = "subHiddenCalendarIDs"
        static let menuBarHiddenCalendarIDs = "menuBarHiddenCalendarIDs"
        static let menuBarEventEnabled = "menuBarEventEnabled"
        static let menuBarLeadMinutes = "menuBarLeadMinutes"
        static let menuBarMeetingOnly = "menuBarMeetingOnly"
        static let menuBarShowAllDay = "menuBarShowAllDay"
        static let menuBarHideTitle = "menuBarHideTitle"
        static let upcomingDays = "upcomingDays"
        static let backgroundOpacity = "backgroundOpacity"
        static let sidebarWidth = "sidebarWidth"
        static let fontScale = "fontScale"
        static let showDesktopButtons = "showDesktopButtons"
        static let hotKey = "hotKey"
        static let hotKeyCleared = "hotKeyCleared"
        static let lastCreatedEventCalendarID = "lastCreatedEventCalendarID"
        static let aiIntegrationEnabled = "aiIntegrationEnabled"
        static let aiCreateAllowed = "aiCreateAllowed"
        static let aiUpdateAllowed = "aiUpdateAllowed"
        static let aiDeleteAllowed = "aiDeleteAllowed"
        static let aiNewEventCalendarID = "aiNewEventCalendarID"
        static let usageGuidePending = "usageGuidePending"
    }

    /// 以前の版から保存しうる設定のキーのすべて(`usageGuidePending` は除く)。キーを足したら、ここにも足す。
    static let storedKeys: [String] = [
        Keys.displayMode, Keys.hiddenCalendarIDs, Keys.subHiddenCalendarIDs, Keys.menuBarHiddenCalendarIDs,
        Keys.menuBarEventEnabled, Keys.menuBarLeadMinutes, Keys.menuBarMeetingOnly, Keys.menuBarShowAllDay,
        Keys.menuBarHideTitle, Keys.upcomingDays, Keys.backgroundOpacity, Keys.sidebarWidth, Keys.fontScale,
        Keys.showDesktopButtons, Keys.hotKey, Keys.hotKeyCleared, Keys.lastCreatedEventCalendarID,
        Keys.aiIntegrationEnabled, Keys.aiCreateAllowed, Keys.aiUpdateAllowed, Keys.aiDeleteAllowed,
        Keys.aiNewEventCalendarID,
    ]

    /// 「以前の版を使っていた」と判定するために調べるキー。1 つでもあれば、新しく入れた人ではない。
    /// 設定のキー、保存した配置のキー、Sparkle の設定と起動の記録。
    /// `displayLanguage`(起動のたびに書く)、`AppleLanguages`(初めての起動の前でも入りうる)、
    /// macOS が書くキーは、新しく入れた人にも入るので調べない。
    static let migrationProbeKeys: Set<String> = Set(storedKeys).union([
        WindowPlacement.DefaultsKeys.frame,
        WindowPlacement.DefaultsKeys.displayID,
        "SUEnableAutomaticChecks",
        "SUAutomaticallyUpdate",
        // Sparkle が更新の確認の周期を始めるときに書く。以前の版を 1 回でも起動した人には必ずある。
        "SUHasLaunchedBefore",
    ])

    /// 保存済みの値のうち、以前の版のものが 1 つもなければ、新しく入れた人。
    static func isNewInstall(hasValue: (String) -> Bool) -> Bool {
        !migrationProbeKeys.contains(where: hasValue)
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

    /// メニューバーの次の予定(F9)で非表示にしたカレンダーの識別子。
    var menuBarHiddenCalendarIDs: Set<String> {
        didSet { defaults.set(Array(menuBarHiddenCalendarIDs).sorted(), forKey: Keys.menuBarHiddenCalendarIDs) }
    }

    /// メニューバーに次の予定を表示するか。
    var menuBarEventEnabled: Bool {
        didSet { defaults.set(menuBarEventEnabled, forKey: Keys.menuBarEventEnabled) }
    }

    /// 開始の何分前からメニューバーに表示するか。0 は「常に表示」。
    var menuBarLeadMinutes: Int {
        didSet { defaults.set(menuBarLeadMinutes, forKey: Keys.menuBarLeadMinutes) }
    }

    /// 会議 URL がある予定だけをメニューバーに表示するか。
    var menuBarMeetingOnly: Bool {
        didSet { defaults.set(menuBarMeetingOnly, forKey: Keys.menuBarMeetingOnly) }
    }

    /// 終日の予定をメニューバーに表示するか。
    var menuBarShowAllDay: Bool {
        didSet { defaults.set(menuBarShowAllDay, forKey: Keys.menuBarShowAllDay) }
    }

    /// メニューバーでタイトルを隠し、時間だけを表示するか。
    var menuBarHideTitle: Bool {
        didSet { defaults.set(menuBarHideTitle, forKey: Keys.menuBarHideTitle) }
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

    /// 壁紙表示で、月送りなどのボタンを表示するか(F3)。最前面表示中は、設定に関係なく表示する。
    var showDesktopButtons: Bool {
        didSet { defaults.set(showDesktopButtons, forKey: Keys.showDesktopButtons) }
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

    /// 前回の新規作成で使ったカレンダーの識別子。新規の保存に成功したときに保存する。
    var lastCreatedEventCalendarID: String? {
        didSet {
            if let lastCreatedEventCalendarID {
                defaults.set(lastCreatedEventCalendarID, forKey: Keys.lastCreatedEventCalendarID)
            } else {
                defaults.removeObject(forKey: Keys.lastCreatedEventCalendarID)
            }
        }
    }

    /// AI 連携(F12)を有効にするか。
    var aiIntegrationEnabled: Bool {
        didSet { defaults.set(aiIntegrationEnabled, forKey: Keys.aiIntegrationEnabled) }
    }

    /// AI からの予定の作成を許可するか。
    var aiCreateAllowed: Bool {
        didSet { defaults.set(aiCreateAllowed, forKey: Keys.aiCreateAllowed) }
    }

    /// AI からの予定の変更を許可するか。
    var aiUpdateAllowed: Bool {
        didSet { defaults.set(aiUpdateAllowed, forKey: Keys.aiUpdateAllowed) }
    }

    /// AI からの予定の削除を許可するか。
    var aiDeleteAllowed: Bool {
        didSet { defaults.set(aiDeleteAllowed, forKey: Keys.aiDeleteAllowed) }
    }

    /// 次の起動で、使い方の案内を自動で出すか。
    /// 保存がなければ(初めての起動)、以前の設定がない人だけ true にする。判定の保存は `saveUsageGuidePendingIfNeeded()` で行う。
    var usageGuidePending: Bool {
        didSet { defaults.set(usageGuidePending, forKey: Keys.usageGuidePending) }
    }

    /// 判定の結果を、まだ保存していないか。
    @ObservationIgnored private var needsSavingUsageGuidePending = false

    /// AI が、カレンダーを指定せずに予定を作るときのカレンダーの識別子。nil は macOS の既定のカレンダー。
    var aiNewEventCalendarID: String? {
        didSet {
            if let aiNewEventCalendarID {
                defaults.set(aiNewEventCalendarID, forKey: Keys.aiNewEventCalendarID)
            } else {
                defaults.removeObject(forKey: Keys.aiNewEventCalendarID)
            }
        }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        aiIntegrationEnabled = defaults.bool(forKey: Keys.aiIntegrationEnabled)
        aiCreateAllowed = defaults.bool(forKey: Keys.aiCreateAllowed)
        aiUpdateAllowed = defaults.bool(forKey: Keys.aiUpdateAllowed)
        aiDeleteAllowed = defaults.bool(forKey: Keys.aiDeleteAllowed)
        aiNewEventCalendarID = defaults.string(forKey: Keys.aiNewEventCalendarID)
        lastCreatedEventCalendarID = defaults.string(forKey: Keys.lastCreatedEventCalendarID)
        displayMode = defaults.string(forKey: Keys.displayMode).flatMap(DisplayMode.init(rawValue:)) ?? .month
        let storedHidden = Set(defaults.stringArray(forKey: Keys.hiddenCalendarIDs) ?? [])
        hiddenCalendarIDs = storedHidden
        // 表示先を分ける前の設定は両方に共通だったので、サブ側が未保存ならメインと同じにする。
        subHiddenCalendarIDs = defaults.stringArray(forKey: Keys.subHiddenCalendarIDs).map(Set.init) ?? storedHidden
        // 「メニューバー」列がない版から更新した場合も、メインと同じ状態から始める。
        menuBarHiddenCalendarIDs = defaults.stringArray(forKey: Keys.menuBarHiddenCalendarIDs).map(Set.init) ?? storedHidden
        menuBarEventEnabled = defaults.object(forKey: Keys.menuBarEventEnabled) as? Bool ?? true
        let storedLead = defaults.object(forKey: Keys.menuBarLeadMinutes) as? Int ?? 30
        menuBarLeadMinutes = Self.menuBarLeadMinutesChoices.contains(storedLead) ? storedLead : 30
        menuBarMeetingOnly = defaults.bool(forKey: Keys.menuBarMeetingOnly)
        menuBarShowAllDay = defaults.bool(forKey: Keys.menuBarShowAllDay)
        menuBarHideTitle = defaults.bool(forKey: Keys.menuBarHideTitle)
        let storedDays = defaults.object(forKey: Keys.upcomingDays) as? Int ?? 7
        upcomingDays = Self.clampUpcomingDays(storedDays)
        let storedOpacity = defaults.object(forKey: Keys.backgroundOpacity) as? Double ?? 1
        backgroundOpacity = min(max(storedOpacity, 0), 1)
        let storedWidth = defaults.object(forKey: Keys.sidebarWidth) as? Double ?? 260
        sidebarWidth = min(max(storedWidth, Self.sidebarWidthRange.lowerBound), Self.sidebarWidthRange.upperBound)
        let storedScale = defaults.object(forKey: Keys.fontScale) as? Double ?? 1
        fontScale = min(max(storedScale, Self.fontScaleRange.lowerBound), Self.fontScaleRange.upperBound)
        showDesktopButtons = defaults.object(forKey: Keys.showDesktopButtons) as? Bool ?? true
        if let data = defaults.data(forKey: Keys.hotKey),
           let stored = try? JSONDecoder().decode(HotKeyShortcut.self, from: data) {
            hotKey = stored
        } else if defaults.bool(forKey: Keys.hotKeyCleared) {
            hotKey = nil
        } else {
            hotKey = .defaultShortcut
        }
        // 判定は、このときまだ何も書いていない状態で行う(`init` の中の代入では `didSet` は呼ばれない)。
        if let stored = defaults.object(forKey: Keys.usageGuidePending) as? Bool {
            usageGuidePending = stored
        } else {
            usageGuidePending = Self.isNewInstall { defaults.object(forKey: $0) != nil }
            needsSavingUsageGuidePending = true
        }
    }

    /// 初めての起動で決めた `usageGuidePending` を保存する(保存済みなら何もしない)。
    func saveUsageGuidePendingIfNeeded() {
        guard needsSavingUsageGuidePending else { return }
        needsSavingUsageGuidePending = false
        defaults.set(usageGuidePending, forKey: Keys.usageGuidePending)
    }

    /// 指定した場所で非表示にしているカレンダーの識別子。
    func hiddenCalendarIDs(for target: CalendarTarget) -> Set<String> {
        switch target {
        case .main: hiddenCalendarIDs
        case .sub: subHiddenCalendarIDs
        case .menuBar: menuBarHiddenCalendarIDs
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
        case .menuBar:
            if visible { menuBarHiddenCalendarIDs.remove(id) } else { menuBarHiddenCalendarIDs.insert(id) }
        }
    }

    /// その書き込みの操作を、AI に許可しているか。
    func isAIWriteAllowed(_ permission: MCPWritePermission) -> Bool {
        switch permission {
        case .create: aiCreateAllowed
        case .update: aiUpdateAllowed
        case .delete: aiDeleteAllowed
        }
    }

    private static func clampUpcomingDays(_ value: Int) -> Int {
        min(max(value, upcomingDaysRange.lowerBound), upcomingDaysRange.upperBound)
    }
}
