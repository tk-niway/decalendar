import Foundation

/// アプリ側で AI からの要求を処理する(F12)。設定の判定、引数の解釈、予定の読み書きを行う。
/// 要求の処理はメインスレッドで 1 つずつ行う(EventKit の状態と表示の更新を、画面の操作と同じスレッドで扱うため)。
/// 断ったときは、どの段階でも書き込まない。
final class MCPToolHandler {
    private let settings: AppSettings
    private let source: any MCPCalendarSource
    private let calendarProvider: () -> Calendar

    init(
        settings: AppSettings,
        source: any MCPCalendarSource,
        calendar: @escaping () -> Calendar = { DateUtil.calendar }
    ) {
        self.settings = settings
        self.source = source
        self.calendarProvider = calendar
    }

    /// 要求を処理して返事を返す。判定の順: 版 → ツール名 → AI 連携がオフ → 許可していない操作 → アクセスなし → 引数。
    func handle(_ request: MCPBridgeRequest) -> MCPBridgeResponse {
        guard request.v == MCPBridgeRequest.currentVersion else {
            return .failure(id: request.id, message: MCPMessages.versionMismatch)
        }
        guard let tool = MCPToolName(rawValue: request.tool) else {
            return .failure(id: request.id, message: MCPMessages.unknownTool(request.tool))
        }
        guard settings.aiIntegrationEnabled else {
            return .failure(id: request.id, message: MCPMessages.integrationOff)
        }
        if let permission = tool.writePermission, !settings.isAIWriteAllowed(permission) {
            return .failure(id: request.id, message: MCPMessages.permissionDenied(permission))
        }
        source.refreshAuthorization()
        guard source.access == .granted else {
            return .failure(id: request.id, message: MCPMessages.accessDenied)
        }
        do {
            let result = try perform(tool, arguments: request.arguments)
            return .success(id: request.id, result: result)
        } catch let failure as MCPFailure {
            return .failure(id: request.id, message: failure.message)
        } catch {
            return .failure(id: request.id, message: error.localizedDescription)
        }
    }

    private func perform(_ tool: MCPToolName, arguments: JSONValue?) throws -> JSONValue {
        switch tool {
        case .listCalendars: listCalendars()
        case .listEvents: try listEvents(arguments)
        case .getEvent: try getEvent(arguments)
        case .createEvent: try createEvent(arguments)
        case .updateEvent: try updateEvent(arguments)
        case .deleteEvent: try deleteEvent(arguments)
        }
    }

    // MARK: - 読み取り

    private func listCalendars() -> JSONValue {
        let calendars = source.mcpCalendars()
        let defaultID = MCPCalendarChoice.defaultCalendarID(
            calendars: calendars,
            settingID: settings.aiNewEventCalendarID,
            systemDefaultID: source.defaultCalendarID
        )
        return ["calendars": .array(calendars.map { MCPEventJSON.calendar($0, isDefaultForNewEvents: $0.id == defaultID) })]
    }

    private func listEvents(_ arguments: JSONValue?) throws -> JSONValue {
        let args = try MCPArguments.decode(MCPListEventsArguments.self, from: arguments)
        guard let startText = args.start else { throw MCPFailure(MCPMessages.missing("start")) }
        guard let endText = args.end else { throw MCPFailure(MCPMessages.missing("end")) }
        let calendar = calendarProvider()
        let period = try MCPEventQuery.period(start: startText, end: endText, calendar: calendar)

        // 空の配列は「指定なし」と同じ(EventKit の述語は、空の配列で全カレンダーになる)。
        var calendarIDs = args.calendarIDs
        if calendarIDs?.isEmpty == true { calendarIDs = nil }
        if let calendarIDs {
            let known = Set(source.mcpCalendars().map(\.id))
            guard calendarIDs.allSatisfy(known.contains) else { throw MCPFailure(MCPMessages.calendarNotFound) }
        }

        let candidates = source.mcpEvents(start: period.start, end: period.end, calendarIDs: calendarIDs)
        let sorted = MCPEventQuery.sorted(MCPEventQuery.filter(candidates, keyword: args.keyword))
        let fingerprint = MCPEventQuery.fingerprint(period: period, calendarIDs: calendarIDs, keyword: args.keyword)
        let page = try MCPEventQuery.page(of: sorted, cursor: args.cursor, fingerprint: fingerprint)
        // 返す分だけを `CalendarEvent` にする。
        let events = page.events.compactMap { $0.makeEvent() }

        var titles: [String: JSONValue] = [:]
        for event in events { titles[event.calendarID] = .string(event.calendarTitle) }
        var result: [String: JSONValue] = [
            "calendars": .object(titles),
            "events": .array(events.map { MCPEventJSON.listItem($0, calendar: calendar) }),
            "count": .number(Double(events.count)),
            "total_count": .number(Double(page.totalCount)),
        ]
        if let next = page.nextCursor {
            result["next_cursor"] = .string(next)
            result["message"] = .string(MCPMessages.hasMore)
        }
        return .object(result)
    }

    private func getEvent(_ arguments: JSONValue?) throws -> JSONValue {
        let args = try MCPArguments.decode(MCPGetEventArguments.self, from: arguments)
        let event = try findEvent(args.eventID)
        return ["event": MCPEventJSON.detail(event, calendar: calendarProvider())]
    }

    // MARK: - 書き込み

    private func createEvent(_ arguments: JSONValue?) throws -> JSONValue {
        let args = try MCPArguments.decode(MCPCreateEventArguments.self, from: arguments)
        let calendar = calendarProvider()
        var draft = try MCPEventPatch.makeCreateDraft(args, calendar: calendar)
        let calendarID = try MCPCalendarChoice.resolveForCreation(
            requestedID: args.calendarID,
            calendars: source.mcpCalendars(),
            settingID: settings.aiNewEventCalendarID,
            systemDefaultID: source.defaultCalendarID
        )
        draft.calendarID = calendarID
        let values = try MCPEventPatch.validatedValues(draft, calendar: calendar)
        do {
            let saved = try source.createEventForMCP(values, calendarID: calendarID)
            return ["event": MCPEventJSON.detail(saved, calendar: calendar)]
        } catch {
            throw MCPFailure(MCPMessages.saveFailed(error.localizedDescription))
        }
    }

    private func updateEvent(_ arguments: JSONValue?) throws -> JSONValue {
        let args = try MCPArguments.decode(MCPUpdateEventArguments.self, from: arguments)
        let event = try findEvent(args.eventID)
        try requireEditable(event)
        let span = try requireSpan(args.scope, for: event)
        guard args.hasChanges else { throw MCPFailure(MCPMessages.noChanges) }
        let calendar = calendarProvider()
        let draft = try MCPEventPatch.makeUpdateDraft(args, current: event, calendar: calendar)
        let values = try MCPEventPatch.validatedValues(draft, calendar: calendar)
        do {
            let saved = try source.updateEventForMCP(event.ref, with: values, span: span)
            return ["updated": true, "event": MCPEventJSON.detail(saved, calendar: calendar)]
        } catch {
            throw MCPFailure(MCPMessages.saveFailed(error.localizedDescription))
        }
    }

    private func deleteEvent(_ arguments: JSONValue?) throws -> JSONValue {
        let args = try MCPArguments.decode(MCPDeleteEventArguments.self, from: arguments)
        let event = try findEvent(args.eventID)
        try requireEditable(event)
        let span = try requireSpan(args.scope, for: event)
        do {
            try source.deleteEvent(event.ref, span: span)
        } catch {
            throw MCPFailure(MCPMessages.deleteFailed(error.localizedDescription))
        }
        return ["deleted": true]
    }

    // MARK: - 共通

    /// ID で予定を探す。ID がない、形が違う、見つからないときは「予定が見つかりません」(ID がないときは、指定を求める)。
    private func findEvent(_ idText: String?) throws -> CalendarEvent {
        guard let idText else { throw MCPFailure(MCPMessages.missing("event_id")) }
        guard let id = MCPEventID(idText), let event = source.mcpEvent(id: id) else {
            throw MCPFailure(MCPMessages.eventNotFound)
        }
        return event
    }

    /// 変更・削除できない予定は、F11 と同じ理由の文で断る。
    private func requireEditable(_ event: CalendarEvent) throws {
        if let message = event.editRestriction.message { throw MCPFailure(message) }
    }

    /// 繰り返しの予定では範囲が要る。繰り返しでない予定は、範囲を無視する。
    private func requireSpan(_ scope: MCPScope?, for event: CalendarEvent) throws -> EventSpan {
        guard event.isRecurring else { return .thisEvent }
        guard let scope else { throw MCPFailure(MCPMessages.scopeRequired) }
        return scope.span
    }
}
