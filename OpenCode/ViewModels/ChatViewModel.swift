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
        guard let modelID = selectedModel,
              let model = models.first(where: { $0.id == modelID }) else {
            return []
        }
        return model.variantIDs
    }

    var currentModelName: String {
        guard let modelID = selectedModel,
              let model = models.first(where: { $0.id == modelID }) else {
            return "Model"
        }
        return model.name
    }

    var currentVariantName: String {
        selectedVariant ?? "Default"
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
            }
        } catch {
            // non-critical
        }
    }

    @MainActor
    func setModel(_ modelID: String) {
        selectedModel = modelID
        selectedVariant = nil
        saveModelSelection()
    }

    @MainActor
    func setVariant(_ variantID: String?) {
        selectedVariant = variantID
        saveModelSelection()
    }

    private func saveModelSelection() {
        modelSelection.modelID = selectedModel
        modelSelection.variant = selectedVariant
        modelSelection.save()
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

        do {
            try await api.sendPrompt(sessionID: sessionID, text: trimmed, agent: selectedAgent, imageData: images.map { (data: $0.data, mime: $0.mime) })
        } catch {
            self.error = error.localizedDescription
            streamingMessage?.isComplete = true
            isStreaming = false
            finalizeStreaming()
        }
    }

    @MainActor
    func cancelStreaming() async {
        isStreaming = false
        streamingMessage?.isComplete = true
        do {
            try await api.cancelSession(sessionID: sessionID)
        } catch {
            self.error = error.localizedDescription
        }
        finalizeStreaming()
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
        guard let url = api.sseURL(), let conn = api.connection else { return }
        sse.connect(url: url, auth: conn.authHeader)

        Task { [weak self] in
            guard let self else { return }
            do {
                for try await event in (self.sse.stream ?? AsyncThrowingStream {
                    $0.finish()
                }) {
                    handleEvent(event)
                }
            } catch {
                await MainActor.run { /* reconnection handled by SSEService */ }
            }
        }
    }

    private func handleEvent(_ event: ServerEvent) {
        guard event.sessionID == sessionID else { return }

        switch event.type {
        case "server.connected", "server.heartbeat":
            break

        case "session.next.step.started":
            if streamingMessage == nil {
                streamingMessage = StreamingAssistantMessage(id: UUID().uuidString)
            }

        case "session.next.text.delta":
            if streamingMessage == nil { streamingMessage = StreamingAssistantMessage(id: UUID().uuidString) }
            if let delta = event.data?.delta { streamingMessage?.text += delta }

        case "session.next.text.ended":
            if let text = event.data?.text { streamingMessage?.text = text }
            streamingMessage?.isComplete = true
            finalizeStreaming()

        case "session.next.reasoning.delta":
            if streamingMessage == nil { streamingMessage = StreamingAssistantMessage(id: UUID().uuidString) }
            if let delta = event.data?.delta { streamingMessage?.reasoning += delta }

        case "session.next.reasoning.ended":
            if let text = event.data?.text { streamingMessage?.reasoning = text }

        case "session.next.tool.called":
            guard let callID = event.data?.callID else { return }
            let call = ToolCallState(id: callID, name: event.data?.tool ?? "tool", status: .running(title: nil))
            streamingMessage?.toolCalls[callID] = call

        case "session.next.tool.input.delta":
            if let delta = event.data?.delta, let callID = event.data?.callID {
                streamingMessage?.toolCalls[callID]?.output += delta
            }

        case "session.next.tool.input.ended":
            if let text = event.data?.text, let callID = event.data?.callID {
                streamingMessage?.toolCalls[callID]?.output = text
            }

        case "session.next.tool.success":
            guard let callID = event.data?.callID else { return }
            var output = ""
            if let content = event.data?.content {
                for item in content {
                    if item["type"]?.value as? String == "text",
                       let text = item["text"]?.value as? String { output += text }
                }
            }
            streamingMessage?.toolCalls[callID]?.status = .completed(output: output, title: event.data?.tool ?? "")

        case "session.next.tool.failed":
            guard let callID = event.data?.callID else { return }
            streamingMessage?.toolCalls[callID]?.status = .failed(error: event.data?.error?.message ?? "Tool failed")

        case "session.next.step.ended":
            if let tokens = event.data?.tokens { streamingMessage?.tokenInfo = tokens }
            streamingMessage?.isComplete = true
            finalizeStreaming()

        case "session.next.step.failed":
            streamingMessage?.error = event.data?.error?.message ?? "Step failed"
            streamingMessage?.isComplete = true
            finalizeStreaming()

        case "session.error":
            if let errDict = event.properties?["error"]?.value as? [String: Any],
               let msg = errDict["message"] as? String {
                streamingMessage?.error = msg
            }
            streamingMessage?.isComplete = true
            finalizeStreaming()

        default:
            break
        }
    }

    private func finalizeStreaming() {
        guard let streaming = streamingMessage else { return }
        guard streaming.isComplete || !streaming.text.isEmpty else {
            streamingMessage = nil
            isStreaming = false
            return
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

    deinit { sse.disconnect() }
}
