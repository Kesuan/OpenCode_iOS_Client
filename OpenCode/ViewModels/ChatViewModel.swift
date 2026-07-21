import Foundation

@Observable
final class ChatViewModel {
    let sessionID: String
    var messages: [ChatMessage] = []
    var streamingMessage: StreamingAssistantMessage?
    var isLoading = false
    var isLoadingMore = false
    var isStreaming = false
    var error: String?
    var connectionStatus: SSEConnectionStatus = .disconnected
    var agents: [AgentInfo] = []
    var selectedAgent: String?
    var models: [ModelInfo] = []
    var selectedProviderID: String?
    var selectedModel: String?
    var selectedVariant: String?
    var canLoadMore = true

    private let api: APIClient
    private let sse: SSEService
    private let sessionTitle: String
    private var loadedMessageIDs = Set<String>()
    private var modelSelection: ModelSelection
    /// The server-assigned messageID of the assistant message currently being
    /// streamed. Parts belonging to other messages (e.g. the user echo) are
    /// ignored so they don't pollute the streaming bubble.
    private var streamingAssistantMessageID: String?

    init(sessionID: String, title: String, api: APIClient = .shared) {
        self.sessionID = sessionID
        self.sessionTitle = title
        self.api = api
        self.sse = SSEService()
        self.modelSelection = ModelSelection.load()
        self.selectedProviderID = modelSelection.providerID
        self.selectedModel = modelSelection.modelID
        self.selectedVariant = modelSelection.variant
        setupSSE()
    }

    var title: String { sessionTitle }

    var filteredModels: [ModelInfo] {
        let enabled = EnabledModels.load()
        if enabled.enabledIDs.isEmpty {
            return models
        }
        return models.filter { enabled.enabledIDs.contains($0.id) }
    }

    var groupedModelsByProvider: [String: [ModelInfo]] {
        Dictionary(grouping: filteredModels, by: { $0.providerID })
    }

    var sortedProviderNames: [String] {
        groupedModelsByProvider.keys.sorted()
    }

    var availableVariants: [String] {
        currentModel?.variantIDs ?? []
    }

    var currentModelName: String {
        currentModel?.name ?? "Model"
    }

    var currentVariantName: String {
        guard let selectedVariant, selectedVariant != "default" else { return "Default" }
        return selectedVariant
    }

    @MainActor
    func connect() async {
        connectSSE()
        await loadAgents()
        await loadModels()
        await loadMessages()
    }

    @MainActor
    func loadMessages() async {
        isLoading = true
        error = nil
        do {
            let msgs = try await api.listMessages(sessionID: sessionID)
            messages = msgs
            loadedMessageIDs = Set(msgs.map(\.id))
            canLoadMore = msgs.count >= 50
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }

    @MainActor
    func loadMoreMessages() async {
        guard canLoadMore, !isLoadingMore, messages.first != nil else { return }
        isLoadingMore = true
        do {
            let msgs = try await api.listMessages(sessionID: sessionID)
            let newMsgs = msgs.filter { !loadedMessageIDs.contains($0.id) }
            if newMsgs.isEmpty {
                canLoadMore = false
            } else {
                messages.insert(contentsOf: newMsgs, at: 0)
                for m in newMsgs { loadedMessageIDs.insert(m.id) }
            }
        } catch {
            self.error = error.localizedDescription
        }
        isLoadingMore = false
    }

    @MainActor
    func loadAgents() async {
        do {
            agents = try await api.listAgents()
            if selectedAgent == nil, let first = agents.first {
                selectedAgent = first.name
            }
        } catch {
            // non-critical
        }
    }

    @MainActor
    func loadModels() async {
        do {
            models = try await api.listModels()
            if selectedModel == nil, let first = models.first {
                selectedModel = first.id
                selectedProviderID = first.providerID
            } else if selectedProviderID == nil, let model = currentModel {
                selectedProviderID = model.providerID
            }
            saveModelSelection()
        } catch {
            // non-critical
        }
    }

    @MainActor
    func setModel(_ model: ModelInfo) {
        selectedProviderID = model.providerID
        selectedModel = model.id
        selectedVariant = nil
        saveModelSelection()
    }

    @MainActor
    func setVariant(_ variantID: String?) {
        selectedVariant = variantID
        saveModelSelection()
    }

    private func saveModelSelection() {
        modelSelection.providerID = selectedProviderID
        modelSelection.modelID = selectedModel
        modelSelection.variant = selectedVariant
        modelSelection.save()
    }

    func isSelectedModel(_ model: ModelInfo) -> Bool {
        guard model.id == selectedModel else { return false }
        guard let selectedProviderID else { return true }
        return model.providerID == selectedProviderID
    }

    private var currentModel: ModelInfo? {
        guard let modelID = selectedModel else { return nil }
        if let selectedProviderID,
           let model = models.first(where: { $0.id == modelID && $0.providerID == selectedProviderID }) {
            return model
        }
        return models.first { $0.id == modelID }
    }

    private var selectedModelReference: ModelReference? {
        if let model = currentModel {
            return ModelReference(providerID: model.providerID, modelID: model.id)
        }
        guard let providerID = selectedProviderID, let modelID = selectedModel else { return nil }
        return ModelReference(providerID: providerID, modelID: modelID)
    }

    private var selectedVariantForRequest: String? {
        if let selectedVariant { return selectedVariant }
        guard currentModel?.variantIDs.isEmpty == false else { return nil }
        return "default"
    }

    @MainActor
    func sendMessage(_ text: String, images: [AttachedImageSend] = []) async {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || !images.isEmpty else { return }

        let id = "local_\(UUID().uuidString.prefix(8))"
        let userMsg = ChatMessage(
            id: id, role: .user, time: Date(), text: trimmed,
            reasoning: nil, toolCalls: [], tokenInfo: nil, agent: selectedAgent,
            images: nil
        )
        messages.append(userMsg)
        loadedMessageIDs.insert(id)
        isStreaming = true
        streamingMessage = StreamingAssistantMessage(id: UUID().uuidString)
        let requestModel = selectedModelReference
        let requestVariant = selectedVariantForRequest
        DebugLogger.log("ChatSend") {
            "start sessionID=\(sessionID) agent=\(selectedAgent ?? "nil") model=\(modelDescription(requestModel)) variant=\(requestVariant ?? "nil") textLength=\(trimmed.count) images=\(images.count)"
        }

        do {
            try await api.sendPrompt(
                sessionID: sessionID,
                text: trimmed,
                agent: selectedAgent,
                model: requestModel,
                variant: requestVariant,
                imageData: images.map { (data: $0.data, mime: $0.mime) }
            )
            DebugLogger.log("ChatSend") { "prompt accepted sessionID=\(sessionID)" }
        } catch {
            DebugLogger.log("ChatSend") {
                "prompt failed sessionID=\(sessionID) error=\(error.localizedDescription)"
            }
            self.error = error.localizedDescription
            streamingMessage?.isComplete = true
            streamingAssistantMessageID = nil
            isStreaming = false
            finalizeStreaming(reason: "sendPrompt failed")
        }
    }

    @MainActor
    func cancelStreaming() async {
        DebugLogger.log("ChatSend") { "cancel requested sessionID=\(sessionID)" }
        isStreaming = false
        streamingMessage?.isComplete = true
        streamingAssistantMessageID = nil
        do {
            try await api.cancelSession(sessionID: sessionID)
        } catch {
            self.error = error.localizedDescription
            DebugLogger.log("ChatSend") {
                "cancel failed sessionID=\(sessionID) error=\(error.localizedDescription)"
            }
        }
        finalizeStreaming(reason: "cancel")
        streamingMessage = nil
    }

    @MainActor
    func retrySend() {
        error = nil
    }

    // MARK: - SSE

    private func setupSSE() {
        sse.onStatusChange = { [weak self] status in
            Task { @MainActor in
                self?.connectionStatus = status
            }
        }
    }

    private func connectSSE() {
        guard let url = api.sseURL(), let conn = api.connection else {
            DebugLogger.log("ChatSSE") { "connect skipped sessionID=\(sessionID) reason=missing connection or URL" }
            return
        }
        DebugLogger.log("ChatSSE") { "connect sessionID=\(sessionID) url=\(url.absoluteString)" }
        sse.connect(url: url, auth: conn.authHeader)

        Task { [weak self] in
            guard let self else { return }
            DebugLogger.log("ChatSSE") { "consumer started sessionID=\(self.sessionID)" }
            do {
                for try await event in (self.sse.stream ?? AsyncThrowingStream {
                    $0.finish()
                }) {
                    await self.handleEvent(event)
                }
                DebugLogger.log("ChatSSE") { "consumer ended sessionID=\(self.sessionID)" }
            } catch {
                DebugLogger.log("ChatSSE") {
                    "consumer failed sessionID=\(self.sessionID) error=\(error.localizedDescription)"
                }
                await MainActor.run { /* reconnection handled by SSEService */ }
            }
        }
    }

    @MainActor
    private func handleEvent(_ event: ServerEvent) {
        DebugLogger.log("ChatEvent") {
            "received type=\(event.type) id=\(event.id) eventSession=\(event.sessionID ?? "nil") currentSession=\(sessionID) model=\(eventModelDescription(event.data?.model))"
        }

        if event.type == "server.connected" || event.type == "server.heartbeat" {
            DebugLogger.log("ChatIgnore") { "reason=server lifecycle type=\(event.type) id=\(event.id)" }
            return
        }

        guard event.sessionID == sessionID else {
            let reason = event.sessionID == nil ? "missing sessionID" : "session mismatch"
            DebugLogger.log("ChatIgnore") {
                "reason=\(reason) type=\(event.type) id=\(event.id) eventSession=\(event.sessionID ?? "nil") currentSession=\(sessionID)"
            }
            return
        }

        switch event.type {
        case "session.next.step.started":
            let created = streamingMessage == nil
            if streamingMessage == nil {
                streamingMessage = StreamingAssistantMessage(id: UUID().uuidString)
            }
            DebugLogger.log("ChatStream") { "step.started id=\(event.id) createdStreaming=\(created)" }

        case "session.next.text.delta":
            if streamingMessage == nil { streamingMessage = StreamingAssistantMessage(id: UUID().uuidString) }
            guard let delta = event.data?.delta else {
                DebugLogger.log("ChatIgnore") { "reason=missing delta type=\(event.type) id=\(event.id)" }
                return
            }
            streamingMessage?.text += delta
            DebugLogger.log("ChatStream") {
                "text.delta id=\(event.id) deltaLength=\(delta.count) totalLength=\(streamingMessage?.text.count ?? 0)"
            }

        case "session.next.text.ended":
            if let text = event.data?.text { streamingMessage?.text = text }
            streamingMessage?.isComplete = true
            DebugLogger.log("ChatStream") {
                "text.ended id=\(event.id) textLength=\(streamingMessage?.text.count ?? 0)"
            }
            finalizeStreaming(reason: "text ended")

        case "session.next.reasoning.delta":
            if streamingMessage == nil { streamingMessage = StreamingAssistantMessage(id: UUID().uuidString) }
            guard let delta = event.data?.delta else {
                DebugLogger.log("ChatIgnore") { "reason=missing delta type=\(event.type) id=\(event.id)" }
                return
            }
            streamingMessage?.reasoning += delta
            DebugLogger.log("ChatStream") {
                "reasoning.delta id=\(event.id) deltaLength=\(delta.count) totalLength=\(streamingMessage?.reasoning.count ?? 0)"
            }

        case "session.next.reasoning.ended":
            if let text = event.data?.text { streamingMessage?.reasoning = text }
            DebugLogger.log("ChatStream") {
                "reasoning.ended id=\(event.id) reasoningLength=\(streamingMessage?.reasoning.count ?? 0)"
            }

        case "session.next.tool.called":
            guard let callID = event.data?.callID else {
                DebugLogger.log("ChatIgnore") { "reason=missing callID type=\(event.type) id=\(event.id)" }
                return
            }
            if streamingMessage == nil { streamingMessage = StreamingAssistantMessage(id: UUID().uuidString) }
            let call = ToolCallState(id: callID, name: event.data?.tool ?? "tool", status: .running(title: nil))
            streamingMessage?.toolCalls[callID] = call
            DebugLogger.log("ChatStream") {
                "tool.called id=\(event.id) callID=\(callID) tool=\(event.data?.tool ?? "tool")"
            }

        case "session.next.tool.input.delta":
            guard let delta = event.data?.delta, let callID = event.data?.callID else {
                DebugLogger.log("ChatIgnore") { "reason=missing tool input delta fields type=\(event.type) id=\(event.id)" }
                return
            }
            streamingMessage?.toolCalls[callID]?.output += delta
            DebugLogger.log("ChatStream") {
                "tool.input.delta id=\(event.id) callID=\(callID) deltaLength=\(delta.count)"
            }

        case "session.next.tool.input.ended":
            guard let text = event.data?.text, let callID = event.data?.callID else {
                DebugLogger.log("ChatIgnore") { "reason=missing tool input ended fields type=\(event.type) id=\(event.id)" }
                return
            }
            streamingMessage?.toolCalls[callID]?.output = text
            DebugLogger.log("ChatStream") {
                "tool.input.ended id=\(event.id) callID=\(callID) textLength=\(text.count)"
            }

        case "session.next.tool.success":
            guard let callID = event.data?.callID else {
                DebugLogger.log("ChatIgnore") { "reason=missing callID type=\(event.type) id=\(event.id)" }
                return
            }
            var output = ""
            if let content = event.data?.content {
                for item in content {
                    if item["type"]?.value as? String == "text",
                       let text = item["text"]?.value as? String { output += text }
                }
            }
            streamingMessage?.toolCalls[callID]?.status = .completed(output: output, title: event.data?.tool ?? "")
            DebugLogger.log("ChatStream") {
                "tool.success id=\(event.id) callID=\(callID) outputLength=\(output.count)"
            }

        case "session.next.tool.failed":
            guard let callID = event.data?.callID else {
                DebugLogger.log("ChatIgnore") { "reason=missing callID type=\(event.type) id=\(event.id)" }
                return
            }
            let message = event.data?.error?.message ?? "Tool failed"
            streamingMessage?.toolCalls[callID]?.status = .failed(error: message)
            DebugLogger.log("ChatStream") {
                "tool.failed id=\(event.id) callID=\(callID) error=\(message)"
            }

        case "session.next.step.ended":
            if let tokens = event.data?.tokens { streamingMessage?.tokenInfo = tokens }
            streamingMessage?.isComplete = true
            DebugLogger.log("ChatStream") {
                "step.ended id=\(event.id) tokens=\(tokenDescription(event.data?.tokens))"
            }
            finalizeStreaming(reason: "step ended")

        case "session.next.step.failed":
            let message = event.data?.error?.message ?? "Step failed"
            streamingMessage?.error = message
            streamingMessage?.isComplete = true
            self.error = message
            DebugLogger.log("ChatStream") { "step.failed id=\(event.id) error=\(message)" }
            finalizeStreaming(reason: "step failed")

        case "session.error":
            let message = sessionErrorMessage(from: event)
            streamingMessage?.error = message
            streamingMessage?.isComplete = true
            self.error = message
            DebugLogger.log("ChatStream") { "session.error id=\(event.id) error=\(message)" }
            finalizeStreaming(reason: "session error")

        // MARK: - v1 instance SSE events (the /global/event stream actually
        // emits these, not session.next.*). They carry the part/message model
        // in `properties` rather than the flat `data` used by v2 events.

        case "session.status":
            let statusType = (event.properties?["status"]?.value as? [String: Any])?["type"] as? String
            DebugLogger.log("ChatStream") { "session.status id=\(event.id) status=\(statusType ?? "nil")" }
            if statusType == "idle" {
                finishStreamingIfRunning(reason: "session idle")
            }

        case "session.idle":
            finishStreamingIfRunning(reason: "session.idle event")
            DebugLogger.log("ChatStream") { "session.idle id=\(event.id)" }

        case "message.updated":
            guard let info = event.properties?["info"]?.value as? [String: Any] else {
                DebugLogger.log("ChatIgnore") { "reason=missing info type=\(event.type) id=\(event.id)" }
                return
            }
            let role = info["role"] as? String
            let messageID = info["id"] as? String
            DebugLogger.log("ChatStream") { "message.updated id=\(event.id) role=\(role ?? "nil") messageID=\(messageID ?? "nil")" }
            // Seed the streaming bubble when the assistant message is created.
            // Only the assistant message drives the streaming bubble; user
            // message parts (echoed back by the server) are ignored.
            if role == "assistant", let messageID {
                streamingAssistantMessageID = messageID
                if streamingMessage == nil {
                    streamingMessage = StreamingAssistantMessage(id: messageID)
                } else {
                    streamingMessage?.id = messageID
                }
            }

        case "message.part.updated":
            handlePartUpdated(event)

        case "message.part.delta":
            handlePartDelta(event)

        case "message.removed":
            guard let messageID = event.properties?["messageID"]?.value as? String else {
                DebugLogger.log("ChatIgnore") { "reason=missing messageID type=\(event.type) id=\(event.id)" }
                return
            }
            removeMessageLocally(messageID)
            DebugLogger.log("ChatStream") { "message.removed id=\(event.id) messageID=\(messageID)" }

        case "message.part.removed":
            guard let messageID = event.properties?["messageID"]?.value as? String,
                  let partID = event.properties?["partID"]?.value as? String else {
                DebugLogger.log("ChatIgnore") { "reason=missing messageID/partID type=\(event.type) id=\(event.id)" }
                return
            }
            removePartLocally(messageID: messageID, partID: partID)
            DebugLogger.log("ChatStream") { "message.part.removed id=\(event.id) messageID=\(messageID) partID=\(partID)" }

        case "session.deleted":
            DebugLogger.log("ChatStream") { "session.deleted id=\(event.id) sessionID=\(sessionID)" }

        default:
            DebugLogger.log("ChatIgnore") { "reason=unhandled type=\(event.type) id=\(event.id)" }
            break
        }
    }

    /// Extract the `part` object from a `message.part.updated` event's
    /// properties. The part is a nested dict with `type`, `id`, `text`,
    /// `tool`, `callID`, `state`, `time`, etc.
    private func partDict(from event: ServerEvent) -> [String: Any]? {
        event.properties?["part"]?.value as? [String: Any]
    }

    @MainActor
    private func handlePartUpdated(_ event: ServerEvent) {
        guard let part = partDict(from: event),
              let partType = part["type"] as? String,
              let partID = part["id"] as? String else {
            DebugLogger.log("ChatIgnore") { "reason=missing part fields type=\(event.type) id=\(event.id)" }
            return
        }
        let messageID = part["messageID"] as? String
        // Only apply parts that belong to the assistant message being
        // streamed. The server first echoes the user's text part (before the
        // assistant message is even created); without this guard that user
        // text would be written into the assistant streaming bubble. We
        // require streamingAssistantMessageID to be set (via a prior
        // message.updated with role=assistant) AND to match this part's
        // messageID.
        guard let assistantID = streamingAssistantMessageID, messageID == assistantID else {
            DebugLogger.log("ChatIgnore") { "reason=part not for streaming assistant partMsg=\(messageID ?? "nil") streamingID=\(streamingAssistantMessageID ?? "nil") type=\(event.type) id=\(event.id)" }
            return
        }
        // Skip lifecycle parts that don't carry displayable content.
        let skipTypes: Set<String> = ["step-start", "step-finish", "snapshot", "patch", "agent", "retry", "compaction"]
        guard !skipTypes.contains(partType) else {
            DebugLogger.log("ChatStream") { "part.updated skip type=\(partType) id=\(event.id) partID=\(partID)" }
            return
        }

        switch partType {
        case "text":
            let text = (part["text"] as? String) ?? ""
            // Only overwrite if the incoming text is at least as long; deltas
            // may still be in flight and a stale shorter snapshot would erase
            // the accumulated buffer.
            if text.count >= (streamingMessage?.text.count ?? 0) {
                streamingMessage?.text = text
            }
            DebugLogger.log("ChatStream") { "part.updated text id=\(event.id) partID=\(partID) len=\(text.count)" }

        case "reasoning":
            let text = (part["text"] as? String) ?? ""
            if text.count >= (streamingMessage?.reasoning.count ?? 0) {
                streamingMessage?.reasoning = text
            }
            DebugLogger.log("ChatStream") { "part.updated reasoning id=\(event.id) partID=\(partID) len=\(text.count)" }

        case "tool":
            guard let callID = (part["callID"] as? String) ?? partID as String? else { return }
            let toolName = (part["tool"] as? String) ?? "tool"
            let state = (part["state"] as? [String: Any]) ?? [:]
            let statusStr = (state["status"] as? String) ?? "pending"
            let title = (state["title"] as? String) ?? toolName
            let status: ToolCallStatus
            switch statusStr {
            case "completed":
                let output = (state["output"] as? String) ?? ""
                status = .completed(output: output, title: title)
            case "error":
                let errMsg = (state["error"] as? String) ?? "Tool failed"
                status = .failed(error: errMsg)
            case "running":
                status = .running(title: title)
            default:
                status = .pending
            }
            let existing = streamingMessage?.toolCalls[callID]
            let output = existing?.output ?? ((state["output"] as? String) ?? "")
            streamingMessage?.toolCalls[callID] = ToolCallState(
                id: callID, name: toolName, status: status, output: output
            )
            DebugLogger.log("ChatStream") { "part.updated tool id=\(event.id) partID=\(partID) callID=\(callID) tool=\(toolName) status=\(statusStr)" }

        default:
            DebugLogger.log("ChatIgnore") { "reason=unhandled part type=\(partType) id=\(event.id)" }
        }
    }

    @MainActor
    private func handlePartDelta(_ event: ServerEvent) {
        guard let partID = event.properties?["partID"]?.value as? String,
              let field = event.properties?["field"]?.value as? String,
              let delta = event.properties?["delta"]?.value as? String else {
            DebugLogger.log("ChatIgnore") { "reason=missing delta fields type=\(event.type) id=\(event.id)" }
            return
        }
        let messageID = event.properties?["messageID"]?.value as? String
        // Only apply deltas for the assistant message being streamed. The
        // server may also emit deltas for the user message echo; without this
        // guard they would be appended to the assistant streaming bubble.
        guard let assistantID = streamingAssistantMessageID, messageID == assistantID else {
            DebugLogger.log("ChatIgnore") { "reason=delta not for streaming assistant deltaMsg=\(messageID ?? "nil") streamingID=\(streamingAssistantMessageID ?? "nil") type=\(event.type) id=\(event.id)" }
            return
        }
        switch field {
        case "text":
            streamingMessage?.text += delta
        case "reasoning":
            streamingMessage?.reasoning += delta
        default:
            // Other fields (e.g. tool input) are not streamed into the bubble.
            DebugLogger.log("ChatIgnore") { "reason=unhandled delta field=\(field) id=\(event.id)" }
            return
        }
        DebugLogger.log("ChatStream") {
            "part.delta id=\(event.id) partID=\(partID) field=\(field) deltaLen=\(delta.count) textLen=\(streamingMessage?.text.count ?? 0)"
        }
    }

    /// Finalize streaming when the session returns to idle. This is the v1
    /// equivalent of session.next.step.ended: the server signals completion
    /// via `session.status: idle` / `session.idle` rather than an explicit
    /// step-ended event.
    @MainActor
    private func finishStreamingIfRunning(reason: String) {
        guard isStreaming, streamingMessage != nil else {
            DebugLogger.log("ChatFinalize") { "skip reason=\(reason) not streaming sessionID=\(sessionID)" }
            return
        }
        streamingMessage?.isComplete = true
        finalizeStreaming(reason: reason)
    }

    /// Remove a message from the local list when the server reports it was
    /// deleted (e.g. via `/undo` revert cleanup or an explicit delete). Without
    /// this the local cache stays out of sync with the server.
    @MainActor
    private func removeMessageLocally(_ messageID: String) {
        if let index = messages.firstIndex(where: { $0.id == messageID }) {
            messages.remove(at: index)
            loadedMessageIDs.remove(messageID)
        }
        if streamingMessage?.id == messageID {
            streamingMessage = nil
            isStreaming = false
        }
    }

    /// Remove a single part from a message. Used by partial revert cleanup.
    /// Currently a no-op for the flat ChatMessage model (parts are merged at
    /// load time), but kept for completeness and future part-level UI.
    @MainActor
    private func removePartLocally(messageID: String, partID: String) {
        guard let index = messages.firstIndex(where: { $0.id == messageID }) else { return }
        let msg = messages[index]
        let filtered = msg.toolCalls.filter { $0.id != partID }
        if filtered.count != msg.toolCalls.count {
            messages[index] = ChatMessage(
                id: msg.id, role: msg.role, time: msg.time, text: msg.text,
                reasoning: msg.reasoning, toolCalls: filtered, tokenInfo: msg.tokenInfo,
                agent: msg.agent, images: msg.images
            )
        }
    }

    private func sessionErrorMessage(from event: ServerEvent) -> String {
        if let message = event.data?.error?.message {
            return message
        }
        guard let errDict = event.properties?["error"]?.value as? [String: Any] else {
            return "Session failed"
        }
        if let message = errDict["message"] as? String {
            return message
        }
        if let data = errDict["data"] as? [String: Any],
           let message = data["message"] as? String {
            return message
        }
        return "Session failed"
    }

    private func finalizeStreaming(reason: String) {
        guard let streaming = streamingMessage else {
            DebugLogger.log("ChatFinalize") { "skip reason=\(reason) no streamingMessage sessionID=\(sessionID)" }
            return
        }
        // Keep the streaming bubble only if there is something to show:
        // completed content, partial text, reasoning, tool calls, or an
        // error. Dropping an error here would silently swallow server-side
        // failures (session.error / step.failed), making the chat appear to
        // terminate without reason.
        let hasError = !(streaming.error?.isEmpty ?? true)
        let hasContent = !streaming.text.isEmpty
            || !streaming.reasoning.isEmpty
            || !streaming.toolCalls.isEmpty
        guard streaming.isComplete || hasContent || hasError else {
            DebugLogger.log("ChatFinalize") {
                "drop reason=\(reason) incomplete empty sessionID=\(sessionID)"
            }
            streamingMessage = nil
            isStreaming = false
            streamingAssistantMessageID = nil
            return
        }
        DebugLogger.log("ChatFinalize") {
            "append reason=\(reason) sessionID=\(sessionID) textLength=\(streaming.text.count) reasoningLength=\(streaming.reasoning.count) tools=\(streaming.toolCalls.count) complete=\(streaming.isComplete) error=\(streaming.error ?? "nil")"
        }
        // Surface the error as the assistant text so it persists in history
        // and is visible in MessageBubbleView, not only in the live bubble.
        let messageText: String
        if streaming.text.isEmpty, let error = streaming.error, !error.isEmpty {
            messageText = error
        } else {
            messageText = streaming.text
        }
        let msg = ChatMessage(
            id: streaming.id, role: .assistant, time: Date(),
            text: messageText,
            reasoning: streaming.reasoning.isEmpty ? nil : streaming.reasoning,
            toolCalls: streaming.displayToolCalls.map {
                ToolCallInfo(id: $0.id, name: $0.name, status: $0.status, output: $0.output)
            },
            tokenInfo: streaming.tokenInfo,
            agent: nil,
            images: nil
        )
        messages.append(msg)
        loadedMessageIDs.insert(msg.id)
        streamingMessage = nil
        isStreaming = false
        streamingAssistantMessageID = nil
    }

    private func modelDescription(_ model: ModelReference?) -> String {
        guard let model else { return "nil" }
        return "\(model.providerID)/\(model.modelID)"
    }

    private func eventModelDescription(_ model: EventModel?) -> String {
        guard let model else { return "nil" }
        return "\(model.providerID ?? "nil")/\(model.id ?? "nil") variant=\(model.variant ?? "nil")"
    }

    private func tokenDescription(_ tokens: TokenInfo?) -> String {
        guard let tokens else { return "nil" }
        return "input:\(tokens.input),output:\(tokens.output),reasoning:\(tokens.reasoning)"
    }

    deinit { sse.disconnect() }
}
