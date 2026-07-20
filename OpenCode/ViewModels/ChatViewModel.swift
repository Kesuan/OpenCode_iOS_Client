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
            isStreaming = false
            finalizeStreaming(reason: "sendPrompt failed")
        }
    }

    @MainActor
    func cancelStreaming() async {
        DebugLogger.log("ChatSend") { "cancel requested sessionID=\(sessionID)" }
        isStreaming = false
        streamingMessage?.isComplete = true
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
            DebugLogger.log("ChatStream") { "step.failed id=\(event.id) error=\(message)" }
            finalizeStreaming(reason: "step failed")

        case "session.error":
            let message = sessionErrorMessage(from: event)
            streamingMessage?.error = message
            streamingMessage?.isComplete = true
            DebugLogger.log("ChatStream") { "session.error id=\(event.id) error=\(message)" }
            finalizeStreaming(reason: "session error")

        default:
            DebugLogger.log("ChatIgnore") { "reason=unhandled type=\(event.type) id=\(event.id)" }
            break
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
        guard streaming.isComplete || !streaming.text.isEmpty else {
            DebugLogger.log("ChatFinalize") {
                "drop reason=\(reason) incomplete empty sessionID=\(sessionID)"
            }
            streamingMessage = nil
            isStreaming = false
            return
        }
        DebugLogger.log("ChatFinalize") {
            "append reason=\(reason) sessionID=\(sessionID) textLength=\(streaming.text.count) reasoningLength=\(streaming.reasoning.count) tools=\(streaming.toolCalls.count) complete=\(streaming.isComplete)"
        }
        let msg = ChatMessage(
            id: streaming.id, role: .assistant, time: Date(),
            text: streaming.text,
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
