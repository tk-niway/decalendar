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

    /// 予定のポップオーバーに何を出しているか、フォームの入力値などを持つ(F11)。
    let editor = EventEditor()

    private(set) var interactionMode: InteractionMode = .desktop

    /// 配置調整モード中か(F7)。
    var isAdjusting: Bool { interactionMode == .adjusting }
    /// ホットキーで最前面に表示しているか。
    var isPeeking: Bool { interactionMode == .peek }
    /// カレンダー全体を操作できる状態か(最前面表示中または配置調整モード中)。
    var isInteractive: Bool { interactionMode != .desktop }

    /// ホットキーの登録に失敗したときの理由(設定画面に表示する)。
    private(set) var hotKeyError: String?

    /// AI クライアントからの接続を受けるサーバーと、要求の処理(F12)。
    @ObservationIgnored private var mcpServer: MCPBridgeServer?
    @ObservationIgnored private var mcpToolHandler: MCPToolHandler?
    /// 待ち受けの状態。設定画面の「AI 連携」に、待ち受け中以外のときだけ出す。
    private(set) var mcpStatus: MCPBridgeServer.Status = .listening

    @ObservationIgnored private var windowController: DesktopWindowController?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private let globalHotKey = GlobalHotKey()
    @ObservationIgnored private var resumeTask: Task<Void, Never>?
    /// 標準のカレンダーアプリを開く実装。テストでは差し替える。
    @ObservationIgnored var calendarOpener: CalendarAppOpening = WorkspaceCalendarOpener()
    /// 「カレンダーで開く」の処理を待っている間 true。二重に開かないための印。
    @ObservationIgnored private var isOpeningInCalendar = false

    var today: Date { DateUtil.startOfDay(now) }

    // MARK: - 起動

    func start() {
        // AI クライアントからの接続を、カレンダーへのアクセスの要求より前に受けられるようにする。
        startMCP()

        let controller = DesktopWindowController(model: self)
        windowController = controller
        controller.show()

        editor.onPresentationChange = { [weak self] in self?.windowController?.syncEventPopover() }
        store.onEventsReload = { [weak self] in
            guard let self else { return }
            editor.storeDidReload(events: store.events, using: store)
        }

        observeSystemEvents()

        globalHotKey.onPress = { [weak self] in self?.togglePeek() }
        registerHotKey(settings.hotKey)

        Task {
            await store.requestAccessIfNeeded()
            reloadEvents()
        }
    }

    // MARK: - AI 連携(F12)

    /// 待ち受けを始める。
    private func startMCP() {
        let handler = MCPToolHandler(settings: settings, source: store)
        mcpToolHandler = handler
        let server = MCPBridgeServer { request in
            await handler.handle(request)
        }
        mcpServer = server
        mcpStatus = server.start()
    }

    /// 毎分の見直し。「ほかの decalendar が受け持っている」「失敗」のときは試し直し(受け持っていた方が終了したら、引き継ぐ)、
    /// 待ち受け中でもソケットのファイルが消えた・置き換わったときは作り直す。
    private func retryMCPIfNeeded() {
        guard let mcpServer else { return }
        let status = mcpServer.refresh()
        if status != mcpStatus { mcpStatus = status }
    }

    /// 終了時に待ち受けを止め、ソケットのファイルを消す。
    func stopMCP() {
        mcpServer?.stop()
    }

    /// AI クライアントに登録するヘルパー(`decalendar-mcp`)のパス。シンボリックリンクは解決する。
    var mcpHelperPath: String? {
        Bundle.main.url(forAuxiliaryExecutable: "decalendar-mcp")?.resolvingSymlinksInPath().path
    }

    /// アプリが一時的な場所(DMG から直接起動、App Translocation)で動いているか。登録しても、次の起動で使えなくなる。
    var isRunningFromTemporaryLocation: Bool {
        MCPRegistration.isTemporaryLocation(appURL: Bundle.main.bundleURL)
    }

    /// 設定画面のピッカーの候補。書き込めるカレンダー(祝日を除く)。
    var mcpWritableCalendars: [CalendarInfo] {
        MCPCalendarChoice.candidates(from: store.calendars)
    }

    /// 「予定を作るカレンダー」の選択の状態。
    var mcpCalendarPickerState: MCPCalendarChoice.PickerState {
        MCPCalendarChoice.pickerState(settingID: settings.aiNewEventCalendarID, writableCalendars: mcpWritableCalendars)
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

    // MARK: - 予定の作成・変更・削除(F11)

    /// 入り口の可否とキーの振り分けに使う状態。
    var interactionState: EventInteractionRules.State {
        EventInteractionRules.State(
            mode: interactionMode,
            isAccessGranted: store.access == .granted,
            content: editor.contentKind,
            hasConfirmation: editor.confirmation != nil,
            canSave: currentValidation?.canSave ?? false
        )
    }

    /// 「+」ボタンと ⌘N で新規作成を開けるか。
    var canCreateEvent: Bool {
        EventInteractionRules.canOpen(interactionState)
    }

    /// 新規作成で選べるカレンダー。
    var newEventCalendarCandidates: [CalendarInfo] {
        EventCalendarChoice.candidates(from: store.calendars, hiddenInMain: settings.hiddenCalendarIDs)
    }

    /// 今開いているフォームの検証の結果。フォームを出していなければ nil。
    var currentValidation: EventFormLogic.Validation? {
        guard let form = editor.form else { return nil }
        return EventFormLogic.validate(
            form.draft,
            isNew: form.mode == .new,
            candidateIDs: newEventCalendarCandidates.map(\.id)
        )
    }

    /// 指定日の新規作成のフォームを開く。
    func openNewEvent(on day: Date, anchor: PopoverAnchor) {
        guard canCreateEvent else { return }
        let calendarID = EventCalendarChoice.initialCalendarID(
            candidates: newEventCalendarCandidates,
            lastUsedID: settings.lastCreatedEventCalendarID,
            systemDefaultID: store.defaultCalendarID
        )
        editor.openNew(EventFormLogic.newDraft(for: day, now: Date(), calendarID: calendarID), anchor: anchor)
    }

    /// 「+」ボタンと ⌘N。今日の新規作成のフォームを開く。
    func openNewEventForToday() {
        openNewEvent(on: today, anchor: .plusButton)
    }

    func showEventDetail(_ event: CalendarEvent, anchor: PopoverAnchor) {
        guard canCreateEvent else { return }
        editor.showDetail(event, anchor: anchor)
    }

    func showDayList(_ day: Date, anchor: PopoverAnchor) {
        guard canCreateEvent else { return }
        editor.showDayList(day, anchor: anchor)
    }

    /// 詳細の「カレンダーで開く」。標準のカレンダーアプリで予定を開き、開けたら壁紙表示に戻す(ポップオーバーも閉じる)。
    /// 開けなかったときは、詳細を閉じずに文言を出す。
    func openInCalendar(_ event: CalendarEvent) async {
        guard isPeeking, !isOpeningInCalendar else { return }
        isOpeningInCalendar = true
        defer { isOpeningInCalendar = false }
        let link = CalendarAppLink.eventURL(
            itemID: event.itemID,
            occurrenceDate: event.occurrenceDate ?? event.startDate,
            isAllDay: event.isAllDay
        )
        switch await CalendarOpenFlow.run(link: link, opener: calendarOpener) {
        case .openedEvent, .openedAppOnly:
            endInteraction()
        case .failed:
            editor.showOpenFailure(for: event)
        }
    }

    /// 「保存」ボタンと Return・⌘Return。入力を確定させてから、検証して保存する。
    func saveEventForm() {
        guard editor.isFormOpen else { return }
        let commit: () -> Void = { [weak self] in
            guard let self, let validation = currentValidation else { return }
            let result = editor.requestSave(validation: validation, using: store)
            if case .saved(let createdCalendarID?) = result {
                settings.lastCreatedEventCalendarID = createdCalendarID
            }
        }
        if let windowController {
            windowController.commitPopoverEditing(then: commit)
        } else {
            commit()
        }
    }

    /// 繰り返しの予定の保存で、範囲を選んだとき(nil はキャンセル)。
    func chooseSaveSpan(_ span: EventSpan?) {
        _ = editor.chooseSaveSpan(span, validation: currentValidation ?? .init(canSave: false, message: nil), using: store)
    }

    /// 削除の確認で、「削除」を選んだとき(nil はキャンセル)。
    func confirmDeleteEvent(span: EventSpan?) {
        editor.confirmDelete(span: span, using: store)
    }

    /// 新規のフォームで、選んでいるカレンダーが候補になければ選び直す。
    func reconcileNewEventCalendar() {
        guard let form = editor.form, form.mode == .new else { return }
        let id = reconciledCalendarID(for: form.draft.calendarID)
        if id != form.draft.calendarID {
            editor.setCalendarIDAutomatically(id)
        }
    }

    private func reconciledCalendarID(for selectedID: String?) -> String? {
        EventCalendarChoice.reconcile(
            selectedID: selectedID,
            candidates: newEventCalendarCandidates,
            lastUsedID: settings.lastCreatedEventCalendarID,
            systemDefaultID: store.defaultCalendarID
        )
    }

    /// キー入力を処理する。イベントを消費するなら true。
    func handleKeyCommand(_ command: EditorKeyCommand, context: EventInteractionRules.KeyContext) -> Bool {
        perform(EventInteractionRules.keyAction(for: command, state: interactionState, context: context))
    }

    private func perform(_ action: EventInteractionRules.KeyAction) -> Bool {
        switch action {
        case .passThrough:
            return false
        case .ignore:
            return true
        case .editorEscape:
            if !editor.handleEscape() { finishInteraction() }
            return true
        case .finishInteraction:
            finishInteraction()
            return true
        case .openNewEventForToday:
            openNewEventForToday()
            return true
        case .saveForm:
            saveEventForm()
            return true
        }
    }

    /// ポップオーバーの位置の基準になるビューの矩形。
    func setPopoverAnchorRects(_ rects: [PopoverAnchor: CGRect]) {
        windowController?.setPopoverAnchorRects(rects)
    }

    /// 最前面に出して配置が落ち着いたら、下書きのフォームを開き直す。
    private func scheduleResumeDraft() {
        resumeTask?.cancel()
        resumeTask = Task { [weak self] in
            // タイトルバーが出て配置が落ち着くのを待つ(表示の動き 0.18 秒より長くする)。
            try? await Task.sleep(for: .milliseconds(250))
            guard let self, !Task.isCancelled, isPeeking else { return }
            editor.resume(
                canEdit: store.access == .granted,
                writer: store,
                events: store.events,
                reconcileCalendar: { self.reconciledCalendarID(for: $0) }
            )
        }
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
            // 最前面表示中なら、そのまま配置調整モードに切り替える(ポップオーバーは閉じ、フォームは下書きにする)。
            resumeTask?.cancel()
            editor.suspend()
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
        scheduleResumeDraft()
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
        resumeTask?.cancel()
        let wasAdjusting = isAdjusting
        // 先に壁紙表示にしてから下書きにする(ポップオーバーを閉じたときに本体のウインドウをキーに戻さないため)。
        interactionMode = .desktop
        editor.suspend()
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
        retryMCPIfNeeded()
        if today != previousDay {
            goToToday()  // didSet で予定も読み込み直す
        }
    }
}
