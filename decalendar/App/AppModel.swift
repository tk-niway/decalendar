import AppKit
import Observation

/// カレンダーの操作状態。
enum InteractionMode {
    /// 通常時(壁紙レイヤー)。月送りなどのボタン(表示する設定のとき)以外はクリックを受け付けない。
    case desktop
    /// ホットキーで最前面に表示している。カレンダー全体を操作でき、今後の予定もスクロールできる。
    /// タイトルバーのドラッグでの移動、端と隅でのサイズ変更、仕切りでの幅の変更もできる(F7)。
    case peek
}

/// アプリ全体の状態。設定、カレンダーの読み込み、表示中の日付、操作状態をまとめて持つ。
@Observable
final class AppModel {
    let settings: AppSettings
    let store: CalendarStore

    /// 現在時刻。定期的に更新し、日付の変化や終了した予定の判定に使う。
    private(set) var now: Date

    /// 今日の 0 時。日付が変わったとき(とタイムゾーンが変わって今日の 0 時が変わったとき)にだけ代入する。
    /// 保存するプロパティにして、毎分の `now` の更新で、`today` だけを読む画面を描き直さないようにする。
    private(set) var today: Date

    /// メインカレンダーが表示する基準日。月送り・週送りやミニカレンダーの日付クリックで変わる。
    var focusDate = Date() {
        didSet { reloadEventsIfNotSuspended() }
    }

    /// ミニカレンダーが表示する月(その月に含まれる日付)。
    var miniMonthDate = Date() {
        didSet { reloadEventsIfNotSuspended() }
    }

    /// 予定のポップオーバーに何を出しているか、フォームの入力値などを持つ(F11)。
    let editor = EventEditor()

    private(set) var interactionMode: InteractionMode = .desktop

    /// ホットキーで最前面に表示しているか。
    var isPeeking: Bool { interactionMode == .peek }

    /// 最前面表示の間の配置(F7)。壁紙表示中は nil。
    private(set) var peekLayout: PeekLayoutSession?

    /// 画面に使うサブカレンダーの幅。最前面表示中は仮の幅(設定の値は変えない)。
    var sidebarWidth: Double { peekLayout?.sidebarWidth ?? settings.sidebarWidth }

    /// 最前面表示中に、位置・サイズ・幅のどれかを変えたか(「この配置で壁紙に戻す」を出すか)。
    var isPeekLayoutChanged: Bool { peekLayout?.isChanged ?? false }

    /// 使い方の案内の進み方。
    private(set) var usageGuide = UsageGuideFlow()

    /// 今、登録できているホットキー。登録できなかった・未設定なら nil(案内の文はこれを使う)。
    /// 設定画面でキーを入力している間の一時的な解除では変えない。
    private(set) var registeredHotKey: HotKeyShortcut?

    /// ホットキーの登録に失敗したときの理由(設定画面に表示する)。
    private(set) var hotKeyError: String?

    /// 言語の変更のための再起動を始められなかったとき true(設定画面に文を出す)。
    private(set) var relaunchFailed = false

    /// AI クライアントからの接続を受けるサーバーと、要求の処理(F12)。
    @ObservationIgnored private var mcpServer: MCPBridgeServer?
    /// 待ち受けの確認(裏で行う)の途中か。毎分の見直しが重ならないようにする。
    @ObservationIgnored private var isCheckingMCP = false
    @ObservationIgnored private var mcpToolHandler: MCPToolHandler?
    /// 待ち受けの状態。設定画面の「AI 連携」に、待ち受け中以外のときだけ出す。
    private(set) var mcpStatus: MCPBridgeServer.Status = .listening

    @ObservationIgnored private var windowController: (any DesktopWindowControlling)?
    @ObservationIgnored private var tasks: [Task<Void, Never>] = []
    @ObservationIgnored private let hotKeyRegistrar: any HotKeyRegistering
    @ObservationIgnored private var resumeTask: Task<Void, Never>?
    /// 標準のカレンダーアプリを開く実装。テストでは差し替える。
    @ObservationIgnored var calendarOpener: CalendarAppOpening = WorkspaceCalendarOpener()
    /// 「カレンダーで開く」の処理を待っている間 true。二重に開かないための印。
    @ObservationIgnored private var isOpeningInCalendar = false

    /// `goToToday()` の間 true。基準日と月の代入ごとに読み直さず、最後に 1 回だけ読み直すため。
    @ObservationIgnored private var suspendsReload = false
    /// 前回の見直しで見たタイムゾーン。変わったことを見つけるために持つ。
    @ObservationIgnored private var calendarTimeZone = DateUtil.calendar.timeZone

    /// 設定とウインドウ管理は差し替えられる(テストで本物の設定を書き換えず、ウインドウ管理を偽物にするため)。
    /// ウインドウ管理を渡さないときは、`start()` で本物を作る。
    init(
        settings: AppSettings = AppSettings(),
        windowController: (any DesktopWindowControlling)? = nil,
        store: CalendarStore = CalendarStore(),
        hotKeyRegistrar: any HotKeyRegistering = GlobalHotKey()
    ) {
        self.settings = settings
        self.store = store
        self.windowController = windowController
        self.hotKeyRegistrar = hotKeyRegistrar
        let current = Date()
        now = current
        today = DateUtil.startOfDay(current)
    }

    // MARK: - 起動

    func start() {
        // AI クライアントからの接続を、カレンダーへのアクセスの要求より前に受けられるようにする。
        startMCP()
        // 新しく入れた人かの判定を保存する(以後は、保存した値だけを見る)。
        settings.saveUsageGuidePendingIfNeeded()

        if windowController == nil {
            let controller = DesktopWindowController(model: self)
            windowController = controller
            controller.show()
        }

        editor.onPresentationChange = { [weak self] in self?.windowController?.syncEventPopover() }
        store.onEventsReload = { [weak self] in
            guard let self else { return }
            editor.storeDidReload(events: store.events, using: store)
        }

        observeSystemEvents()

        registerSavedHotKey()

        Task {
            // カレンダーへのアクセスを求める画面が出たら、答えるまで待つ。
            await store.requestAccessIfNeeded()
            reloadEvents()
            if settings.usageGuidePending {
                // カレンダーが描かれるのを待つ。
                try? await Task.sleep(for: .milliseconds(500))
                // 待っている間に、メニューから案内を始めた(終えた)かもしれないので、条件を見直す。
                startUsageGuideIfPending()
            }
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
        // ほかの decalendar が待ち受けているかの確認は、メインスレッドを止めないよう、裏で行う。
        isCheckingMCP = true
        Task { [weak self] in
            let status = await server.startInBackground()
            guard let self else { return }
            isCheckingMCP = false
            if status != mcpStatus { mcpStatus = status }
        }
    }

    /// 毎分の見直し。「ほかの decalendar が受け持っている」「失敗」のときは試し直し(受け持っていた方が終了したら、引き継ぐ)、
    /// 待ち受け中でもソケットのファイルが消えた・置き換わったときは作り直す。
    private func retryMCPIfNeeded() {
        guard let mcpServer, !isCheckingMCP else { return }
        isCheckingMCP = true
        Task { [weak self] in
            let status = await mcpServer.refreshInBackground()
            guard let self else { return }
            isCheckingMCP = false
            if status != mcpStatus { mcpStatus = status }
        }
    }

    /// 終了時に待ち受けを止め、ソケットのファイルを消す。
    func stopMCP() {
        mcpServer?.stop()
    }

    // MARK: - 言語の変更

    /// 言語の変更を反映するために、アプリを終了して開き直す。
    /// 開き直す小さなシェルを起動できなければ、終了せずに `relaunchFailed` を立てる。
    /// 下書きの確認は、呼ぶ側(設定画面)が `editor.hasUnsavedDraft` を見て行う。
    /// 終了は ⌘Q と同じ(`applicationWillTerminate` で AI 連携の受け口を閉じる。下書きと配置の変更は残らない)。
    func restartForLanguageChange(waitForVersion: String? = nil) {
        do {
            try relaunchHandler(waitForVersion)
        } catch {
            relaunchFailed = true
            return
        }
        relaunchFailed = false
        terminateHandler()
    }

    /// 開き直すシェルの起動と、アプリの終了。テストでは差し替える。
    @ObservationIgnored var relaunchHandler: (String?) throws -> Void = { try AppRelauncher.spawn(waitForVersion: $0) }
    @ObservationIgnored var terminateHandler: () -> Void = { NSApp.terminate(nil) }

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

    /// 表示中の各画面が必要とする期間の予定を読み込み直す。期間が前回と同じなら読み直さない。
    /// `force` が true のときは、期間が同じでも読み直す(日付やタイムゾーンが変わったとき)。
    func reloadEvents(force: Bool = false) {
        store.reloadIfNeeded(ranges: requiredRanges, force: force)
    }

    private func reloadEventsIfNotSuspended() {
        guard !suspendsReload else { return }
        reloadEvents()
    }

    /// 指定日に表示する予定。表示先(メイン / サブ)で非表示にしたカレンダーを除き、
    /// 終日予定を先頭、その後は開始時刻順に並べる。
    func events(on day: Date, for target: CalendarTarget) -> [CalendarEvent] {
        store.dayIndex.events(on: day, hiddenCalendarIDs: settings.hiddenCalendarIDs(for: target))
    }

    /// 指定日の祝日名。表示先(メイン / サブ)で非表示にした祝日カレンダーは除く。
    /// 複数の祝日カレンダーに祝日がある場合は「・」でつなぐ(同じ名前は 1 つにまとめる)。
    func holidayName(on day: Date, for target: CalendarTarget) -> String? {
        store.dayIndex.holidayName(on: day, hiddenCalendarIDs: settings.hiddenCalendarIDs(for: target))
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
        case .setDisplayMode(let mode):
            setDisplayMode(mode)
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

    /// メインカレンダー、ミニカレンダー、今後の予定一覧の、それぞれが必要とする期間(重なる期間はまとめてある)。
    private var requiredRanges: [DateInterval] {
        EventLoadRanges.make(focusDate: focusDate, miniMonthDate: miniMonthDate, today: today)
    }

    // MARK: - 月送り・週送り

    /// メインカレンダーを前後に送る。月表示は 1 か月、週表示は 1 週間ずつ。
    func moveMain(by step: Int) {
        focusDate = FocusDate.moved(from: focusDate, mode: settings.displayMode, step: step, today: today)
    }

    /// 表示を月表示・週表示に切り替える。基準の日は変えない。
    /// 予定の読み込み範囲は、どちらの表示でも基準の日の月のマス目に収まるので、読み込み直さない。
    func setDisplayMode(_ mode: DisplayMode) {
        guard settings.displayMode != mode else { return }
        settings.displayMode = mode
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

    /// 日付が変わったとき、メインとミニの両方を今日に戻す。読み直しは 1 回だけ行う。
    /// スリープ中の変更通知を取りこぼしていても、日付が変わったときは必ず最新にするため、期間が同じでも読み直す。
    func goToToday() {
        suspendsReload = true
        defer { suspendsReload = false }
        goToTodayInMain()
        goToTodayInMini()
        suspendsReload = false
        reloadEvents(force: true)
    }

    /// メインカレンダーが今日を含む月・週を表示しているか。
    var isMainShowingToday: Bool {
        FocusDate.isShowingToday(focus: focusDate, mode: settings.displayMode, today: today)
    }

    /// ミニカレンダーが今月を表示しているか。
    var isMiniShowingToday: Bool {
        DateUtil.isSameMonth(miniMonthDate, today)
    }

    // MARK: - 最前面表示

    /// カレンダーを最前面に表示する。
    func beginPeek() {
        guard interactionMode == .desktop else { return }
        interactionMode = .peek
        windowController?.beginInteraction()
        // 最前面に出した後の枠と幅を基準にする。
        peekLayout = PeekLayoutSession(frame: windowFrame, sidebarWidth: settings.sidebarWidth)
        sendUsageGuide(.didBeginPeek(frame: windowFrame))
        scheduleResumeDraft()
    }

    /// ホットキーを押したとき。通常時なら最前面に表示し、最前面表示中なら壁紙レイヤーに戻す。
    func togglePeek() {
        if interactionMode == .desktop {
            beginPeek()
        } else {
            finishInteraction()
        }
    }

    /// 最前面表示を終えて壁紙レイヤーに戻す(ほかのアプリをクリックしたときなど)。
    /// keepingLayout が false なら、最前面に出す前の配置に戻す。
    /// true なら、今の位置・サイズ・モニターと幅を保存する(位置を保存できないときは、false と同じにする)。
    func endInteraction(keepingLayout: Bool = false) {
        guard isPeeking else { return }
        resumeTask?.cancel()
        // 先に壁紙表示にしてから下書きにする(ポップオーバーを閉じたときに本体のウインドウをキーに戻さないため)。
        interactionMode = .desktop
        editor.suspend()
        let keptWidth = peekLayout?.sidebarWidth
        peekLayout = nil
        let didKeep = windowController?.endInteraction(keepingPlacement: keepingLayout) ?? false
        // 位置を保存できたときだけ、幅も保存する。
        if keepingLayout, didKeep, let keptWidth {
            settings.sidebarWidth = keptWidth
        }
        sendUsageGuide(.didEndPeek(byPin: keepingLayout, keptLayout: keepingLayout && didKeep))
    }

    /// Esc キー、ホットキー、閉じるボタンで壁紙レイヤーに戻し(元の配置に戻る)、直前に使っていたアプリに操作を戻す。
    func finishInteraction() {
        endInteraction()
        NSApp.deactivate()
    }

    /// 「この配置で壁紙に戻す」。配置を保存して壁紙に戻し、直前に使っていたアプリに操作を戻す。
    func finishInteractionKeepingLayout() {
        endInteraction(keepingLayout: true)
        NSApp.deactivate()
    }

    // MARK: - 使い方の案内

    /// 使い方の案内を始める(メニューの「使い方…」)。最前面表示中なら手順 2、壁紙表示中なら手順 1 から。
    /// 案内の途中でも、最初からやり直す。案内を自動で出すか(`usageGuidePending`)は変えない。
    func startUsageGuide() {
        sendUsageGuide(.start(isPeeking: isPeeking, frame: windowFrame, pinVisible: isPeekLayoutChanged))
    }

    /// 起動のときの自動の開始。自動で出す印がまだあり、案内をしていないときだけ始める。
    /// 最前面表示中なら手順 2 から。
    func startUsageGuideIfPending() {
        guard settings.usageGuidePending, !usageGuide.isRunning else { return }
        startUsageGuide()
    }

    /// 案内をスキップする。最前面表示と配置は、そのまま残す。
    func skipUsageGuide() {
        sendUsageGuide(.skip)
    }

    /// 手順 5 の「閉じる」。
    func closeUsageGuide() {
        sendUsageGuide(.close)
    }

    /// 案内に入力を渡す。終わったら、自動で出す印を消す。最後に、吹き出しを合わせる。
    /// 案内をしていないときは、開始の入力のほかは何もしない(枠や幅の変化のたびに、ビューを描き直させないため)。
    private func sendUsageGuide(_ input: UsageGuideFlow.Input) {
        if !usageGuide.isRunning {
            guard case .start = input else { return }
        }
        let effect = usageGuide.handle(input)
        if effect == .finished, settings.usageGuidePending {
            settings.usageGuidePending = false
        }
        windowController?.syncUsageGuide()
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
        hotKeyError = String(localized: "\(shortcut?.displayString ?? "") はほかのアプリで使われているため設定できません。")
        return false
    }

    /// 設定画面でキーを入力している間は、今のホットキーを一時的に外す(入力した組み合わせが反応しないように)。
    func setHotKeyRecording(_ isRecording: Bool) {
        if isRecording {
            hotKeyError = nil
            hotKeyRegistrar.unregister()
        } else {
            registerHotKey(settings.hotKey)
        }
    }

    /// 起動のときに、保存したホットキーを登録する。
    func registerSavedHotKey() {
        hotKeyRegistrar.onPress = { [weak self] in self?.togglePeek() }
        registerHotKey(settings.hotKey)
    }

    @discardableResult
    private func registerHotKey(_ shortcut: HotKeyShortcut?) -> Bool {
        do {
            try hotKeyRegistrar.register(shortcut)
            hotKeyError = nil
            registeredHotKey = shortcut
            return true
        } catch {
            registeredHotKey = nil
            hotKeyError = String(localized: "\(shortcut?.displayString ?? "") はほかのアプリで使われているため設定できません。")
            return false
        }
    }

    // MARK: - 位置とサイズ

    var windowFrame: NSRect {
        windowController?.frame ?? .zero
    }

    /// タイトルバーの帯、端と隅のドラッグから枠を変える。最前面表示中だけ動かす
    /// (ドラッグの途中でホットキーで壁紙に戻ったときに、壁紙表示のまま動かないようにするため)。
    func setWindowFrame(_ frame: NSRect) {
        guard isPeeking, let windowController else { return }
        let before = windowController.frame
        windowController.setFrame(frame)
        // 枠の通知が setFrame の中で同期に届いても、後で届いても同じ結果にする。
        // 通知で先に仮の配置の枠が更新されていても、動かす前の枠に戻してから、使う人の変更として数える。
        noteFrameChange(before, byUser: false)
        // 帯の制限を当てはめた後の、実際の枠を使う。
        noteFrameChange(windowController.frame, byUser: true)
    }

    /// 仕切りのドラッグ。最前面表示中だけ、範囲に収めて仮の幅を変える(設定の値は変えない)。
    func setSidebarWidth(_ width: Double) {
        guard let layout = peekLayout else { return }
        let available = layout.frame.width - RootView.outerPadding * 2 - RootView.gap - PeekLayout.mainMinimumWidth
        peekLayout?.sidebarWidth = PeekLayout.clampedSidebarWidth(width, available: available)
        guard usageGuide.isRunning else { return }
        sendUsageGuide(.pinVisibilityChanged(isPeekLayoutChanged))
    }

    /// ウインドウの枠が変わったとき(DesktopWindowController が通知から呼ぶ)。
    /// byUser は使う人の操作か。OS の端のサイズ変更と、ほかのアプリ(ウインドウ管理のアプリなど)での移動・サイズ変更を含む。
    /// アプリ自身の変更と、OS が動かした変化(モニターの構成の変化など)は false。最前面表示中だけ、今の枠を更新する。
    func windowFrameDidChange(_ frame: CGRect, byUser: Bool) {
        noteFrameChange(frame, byUser: byUser)
    }

    /// 枠の変化を、仮の配置(「この配置で壁紙に戻す」の判定)と使い方の案内の両方に渡す。
    /// 「使う人の操作か」の判定は、ここ 1 か所にする。最前面表示中だけ受ける。
    private func noteFrameChange(_ frame: CGRect, byUser: Bool) {
        guard peekLayout != nil else { return }
        if byUser {
            peekLayout?.userDidChangeFrame(frame)
        } else {
            peekLayout?.systemDidChangeFrame(frame)
        }
        guard usageGuide.isRunning else { return }
        sendUsageGuide(.frameChanged(frame, byUser: byUser, pinVisible: isPeekLayoutChanged))
    }

    /// 帯、端と隅、仕切りのドラッグと、OS の端のサイズ変更が終わったとき。
    /// フォームを開いていれば、フォームに文字を入れられるように、ポップオーバーをキーに戻す。
    func layoutDragDidEnd() {
        guard isPeeking, editor.isFormOpen else { return }
        windowController?.restoreFormKeyIfNeeded()
    }

    /// カレンダー本体の中の月送りのボタンの位置。ボタン用の小さなウインドウをそこに重ねる。
    func setFloatingControlAnchors(_ anchors: [FloatingControlID: CGRect]) {
        windowController?.setFloatingControlAnchors(anchors)
    }

    /// 設定「壁紙表示でボタンを表示」の値を、ボタン用のウインドウの管理に伝える。
    func syncDesktopButtons() {
        windowController?.setShowsDesktopButtons(settings.showDesktopButtons)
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
                // スリープの間に届かなかった変更を取り込むため、同じ日でも読み直す。
                self?.tick(forceReload: true)
            }
        })
        // タイムゾーンが変わったら、日付と、日ごとの予定を新しいタイムゾーンで作り直す。
        tasks.append(Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: .NSSystemTimeZoneDidChange) {
                self?.tick()
            }
        })
        // 終了した予定を一覧から外し、メニューバーの残り時間を進めるため、毎分 0 秒に現在時刻を更新する。
        tasks.append(Task { [weak self] in
            while !Task.isCancelled {
                let untilNextMinute = 60 - Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 60)
                // 分の表示は最大 1 秒遅れてよい(システムがほかの処理とまとめて起こせるようにする)。
                try? await Task.sleep(for: .seconds(untilNextMinute + 0.05), tolerance: .seconds(1))
                self?.tick()
            }
        })
        // ほかのアプリをクリックしたら、最前面表示を終える。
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

    /// 現在時刻を更新し、日付やタイムゾーンが変わっていれば、それに合わせて読み直す。`forceReload` が true なら、同じ日でも読み直す。
    /// `date` はテストから時刻を渡すためのもの。
    func tick(at date: Date = Date(), forceReload: Bool = false) {
        // 前回の今日を、今のタイムゾーンで数え直す(タイムゾーンだけが変わったときに、今日へ戻さないため)。
        let previousDay = DateUtil.startOfDay(now)
        now = date
        let newToday = DateUtil.startOfDay(date)
        if today != newToday { today = newToday }
        let zone = DateUtil.calendar.timeZone
        let zoneChanged = zone != calendarTimeZone
        calendarTimeZone = zone
        store.refreshAuthorization()
        retryMCPIfNeeded()
        if newToday != previousDay {
            goToToday()  // 読み直しは 1 回
        } else if zoneChanged || forceReload {
            reloadEvents(force: true)  // 索引と祝日を作り直す。スリープの間の変更通知を取りこぼしていても、最新にする
        }
    }
}
