import AppKit
import Observation

/// カレンダーの操作状態。
enum InteractionMode {
    /// 通常時(壁紙レイヤー)。月送りのボタン以外はクリックを受け付けない。
    case desktop
    /// ホットキーで最前面に表示している。カレンダー全体を操作でき、今後の予定もスクロールできる。
    case peek
    /// 配置調整モード(F7)。移動・サイズ変更ができる。
    case adjusting
}

/// アプリ全体の状態。設定、カレンダーの読み込み、表示中の日付、操作状態をまとめて持つ。
@Observable
final class AppModel {
    let settings = AppSettings()
    let store = CalendarStore()

    /// 現在時刻。定期的に更新し、日付の変化や終了した予定の判定に使う。
    private(set) var now = Date()

    /// メインカレンダーが表示する基準日。月送り・週送りやミニカレンダーの日付クリックで変わる。
    var focusDate = Date() {
        didSet { reloadEvents() }
    }

    /// ミニカレンダーが表示する月(その月に含まれる日付)。
    var miniMonthDate = Date() {
        didSet { reloadEvents() }
    }

    private(set) var interactionMode: InteractionMode = .desktop

    /// 配置調整モード中か(F7)。
    var isAdjusting: Bool { interactionMode == .adjusting }
    /// ホットキーで最前面に表示しているか。
    var isPeeking: Bool { interactionMode == .peek }
    /// カレンダー全体を操作できる状態か(最前面表示中または配置調整モード中)。
    var isInteractive: Bool { interactionMode != .desktop }

    /// ホットキーの登録に失敗したときの理由(設定画面に表示する)。
    private(set) var hotKeyError: String?

    @ObservationIgnored private var windowController: DesktopWindowController?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private let globalHotKey = GlobalHotKey()

    var today: Date { DateUtil.startOfDay(now) }

    // MARK: - 起動

    func start() {
        let controller = DesktopWindowController(model: self)
        windowController = controller
        controller.show()

        observeSystemEvents()

        globalHotKey.onPress = { [weak self] in self?.togglePeek() }
        registerHotKey(settings.hotKey)

        Task {
            await store.requestAccessIfNeeded()
            reloadEvents()
        }
    }

    // MARK: - 予定

    /// 表示中の各画面が必要とする期間の予定を読み込み直す。
    func reloadEvents() {
        store.reload(range: requiredRange)
    }

    /// 指定日に表示する予定。表示先(メイン / サブ)で非表示にしたカレンダーを除き、
    /// 終日予定を先頭、その後は開始時刻順に並べる。
    func events(on day: Date, for target: CalendarTarget) -> [CalendarEvent] {
        let start = DateUtil.startOfDay(day)
        let end = DateUtil.addDays(start, 1)
        let hidden = settings.hiddenCalendarIDs(for: target)
        return store.events
            .filter { !hidden.contains($0.calendarID) && $0.startDate < end && $0.endDate > start }
            .sorted { lhs, rhs in
                if lhs.isAllDay != rhs.isAllDay { return lhs.isAllDay }
                if lhs.startDate != rhs.startDate { return lhs.startDate < rhs.startDate }
                return lhs.title < rhs.title
            }
    }

    /// 指定日の祝日名。表示先(メイン / サブ)で非表示にした祝日カレンダーは除く。
    /// 複数の祝日カレンダーに祝日がある場合は「・」でつなぐ(同じ名前は 1 つにまとめる)。
    func holidayName(on day: Date, for target: CalendarTarget) -> String? {
        let key = DateUtil.startOfDay(day)
        let hidden = settings.hiddenCalendarIDs(for: target)
        var names: [String] = []
        for calendar in store.holidayCalendars where !hidden.contains(calendar.id) {
            // 1 つのカレンダーの中で「・」でつないだ祝日名もあるため、分けてから重複を除く。
            for name in store.holidays[calendar.id]?[key]?.components(separatedBy: "・") ?? []
            where !names.contains(name) {
                names.append(name)
            }
        }
        return names.isEmpty ? nil : names.joined(separator: "・")
    }

    /// メニューバーに表示する次の予定、または進行中の予定(F9)。なければ nil(アイコンだけを表示する)。
    var menuBarEvent: MenuBarEvent? {
        guard settings.menuBarEventEnabled else { return nil }
        let options = MenuBarEventOptions(
            hiddenCalendarIDs: settings.menuBarHiddenCalendarIDs,
            leadMinutes: settings.menuBarLeadMinutes,
            meetingOnly: settings.menuBarMeetingOnly,
            showAllDay: settings.menuBarShowAllDay,
            hideTitle: settings.menuBarHideTitle
        )
        return MenuBarEvent.pick(from: store.events, now: now, options: options)
    }

    /// メニューバーに表示中の予定の会議 URL を開く(メニューの「会議に参加」)。
    func joinMenuBarMeeting() {
        guard let url = menuBarEvent?.meetingURL else { return }
        NSWorkspace.shared.open(url)
    }

    /// メインカレンダー、ミニカレンダー、今後の予定一覧をすべて含む期間。
    private var requiredRange: DateInterval {
        let focusGrid = DateUtil.monthGrid(containing: focusDate)
        let miniGrid = DateUtil.monthGrid(containing: miniMonthDate)
        let start = min(focusGrid.first!, miniGrid.first!, today)
        let end = max(
            DateUtil.addDays(focusGrid.last!, 1),
            DateUtil.addDays(miniGrid.last!, 1),
            DateUtil.addDays(today, AppSettings.upcomingDaysRange.upperBound + 1)
        )
        return DateInterval(start: start, end: end)
    }

    // MARK: - 月送り・週送り

    /// メインカレンダーを前後に送る。月表示は 1 か月、週表示は 1 週間ずつ。
    func moveMain(by step: Int) {
        switch settings.displayMode {
        case .month:
            focusDate = DateUtil.addMonths(DateUtil.startOfMonth(focusDate), step)
        case .week:
            focusDate = DateUtil.addDays(focusDate, 7 * step)
        }
    }

    /// ミニカレンダーを 1 か月ずつ前後に送る。
    func moveMini(by step: Int) {
        miniMonthDate = DateUtil.addMonths(DateUtil.startOfMonth(miniMonthDate), step)
    }

    /// メインカレンダーを今日に戻す。
    func goToTodayInMain() {
        focusDate = now
    }

    /// ミニカレンダーを今月に戻す。
    func goToTodayInMini() {
        miniMonthDate = now
    }

    /// メインカレンダーとミニカレンダーの両方を今日に戻す(メニューバーと日付の変化で使う)。
    func goToToday() {
        goToTodayInMain()
        goToTodayInMini()
    }

    /// メインカレンダーが今日を含む月・週を表示しているか。
    var isMainShowingToday: Bool {
        switch settings.displayMode {
        case .month:
            DateUtil.isSameMonth(focusDate, today)
        case .week:
            DateUtil.weekDays(containing: focusDate).contains { DateUtil.isSameDay($0, today) }
        }
    }

    /// ミニカレンダーが今月を表示しているか。
    var isMiniShowingToday: Bool {
        DateUtil.isSameMonth(miniMonthDate, today)
    }

    /// メインカレンダーとミニカレンダーが両方とも今日を表示しているか。
    var isShowingToday: Bool {
        isMainShowingToday && isMiniShowingToday
    }

    // MARK: - 最前面表示・配置調整

    /// 配置調整モードにする(メニューバーの「配置を調整」)。
    func beginAdjusting() {
        guard !isAdjusting else { return }
        if isPeeking {
            // 最前面表示中なら、そのまま配置調整モードに切り替える。
            interactionMode = .adjusting
            return
        }
        interactionMode = .adjusting
        windowController?.beginInteraction()
    }

    /// カレンダーを最前面に表示する。
    func beginPeek() {
        guard interactionMode == .desktop else { return }
        interactionMode = .peek
        windowController?.beginInteraction()
    }

    /// ホットキーを押したとき。通常時なら最前面に表示し、最前面表示中や配置調整中なら壁紙レイヤーに戻す。
    func togglePeek() {
        if interactionMode == .desktop {
            beginPeek()
        } else {
            finishInteraction()
        }
    }

    /// 最前面表示・配置調整を終えて壁紙レイヤーに戻す(ほかのアプリをクリックしたときなど)。
    func endInteraction() {
        guard isInteractive else { return }
        let wasAdjusting = isAdjusting
        interactionMode = .desktop
        windowController?.endInteraction(savePlacement: wasAdjusting)
    }

    /// Esc キー、ホットキー、「完了」ボタンで壁紙レイヤーに戻し、直前に使っていたアプリに操作を戻す。
    func finishInteraction() {
        endInteraction()
        NSApp.deactivate()
    }

    // MARK: - ホットキー

    /// ホットキーを変更する。登録に失敗した場合は元のホットキーに戻し、false を返す。
    @discardableResult
    func setHotKey(_ shortcut: HotKeyShortcut?) -> Bool {
        let previous = settings.hotKey
        if registerHotKey(shortcut) {
            settings.hotKey = shortcut
            return true
        }
        registerHotKey(previous)
        hotKeyError = "\(shortcut?.displayString ?? "") はほかのアプリで使われているため設定できません。"
        return false
    }

    /// 設定画面でキーを入力している間は、今のホットキーを一時的に外す(入力した組み合わせが反応しないように)。
    func setHotKeyRecording(_ isRecording: Bool) {
        if isRecording {
            hotKeyError = nil
            globalHotKey.unregister()
        } else {
            registerHotKey(settings.hotKey)
        }
    }

    @discardableResult
    private func registerHotKey(_ shortcut: HotKeyShortcut?) -> Bool {
        do {
            try globalHotKey.register(shortcut)
            hotKeyError = nil
            return true
        } catch {
            hotKeyError = "\(shortcut?.displayString ?? "") はほかのアプリで使われているため設定できません。"
            return false
        }
    }

    // MARK: - 位置とサイズ

    func resetPlacement() {
        windowController?.resetPlacement()
    }

    var windowFrame: NSRect {
        windowController?.frame ?? .zero
    }

    func setWindowFrame(_ frame: NSRect) {
        windowController?.setFrame(frame)
    }

    /// カレンダー本体の中の月送りのボタンの位置。ボタン用の小さなウインドウをそこに重ねる。
    func setFloatingControlAnchors(_ anchors: [FloatingControlID: CGRect]) {
        windowController?.setFloatingControlAnchors(anchors)
    }

    // MARK: - システムのイベント

    private func observeSystemEvents() {
        // 日付の変化(深夜0時)とスリープ復帰で「今日」を更新する。
        tasks.append(Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .NSCalendarDayChanged) {
                self?.tick()
            }
        })
        tasks.append(Task { [weak self] in
            for await _ in NSWorkspace.shared.notificationCenter.notifications(named: NSWorkspace.didWakeNotification) {
                self?.tick()
            }
        })
        // 終了した予定を一覧から外し、メニューバーの残り時間を進めるため、毎分 0 秒に現在時刻を更新する。
        tasks.append(Task { [weak self] in
            while !Task.isCancelled {
                let untilNextMinute = 60 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
                try? await Task.sleep(for: .seconds(untilNextMinute + 0.05))
                self?.tick()
            }
        })
        // ほかのアプリをクリックしたら、最前面表示・配置調整モードを終える。
        tasks.append(Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: NSApplication.didResignActiveNotification) {
                self?.endInteraction()
            }
        })
        // モニターの接続・切断に合わせて配置を直す。
        tasks.append(Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: NSApplication.didChangeScreenParametersNotification) {
                self?.windowController?.screensDidChange()
            }
        })
    }

    private func tick() {
        let previousDay = today
        now = Date()
        store.refreshAuthorization()
        if today != previousDay {
            goToToday()  // didSet で予定も読み込み直す
        }
    }
}
