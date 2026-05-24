import Foundation

@Observable
final class TerminalViewModel {
    var output: [String] = []
    var inputText = ""
    var isConnected = false
    var isLoading = false
    var error: String?
    var ptyID: String?

    private let api: APIClient
    private var webSocket: URLSessionWebSocketTask?
    private var session: URLSession?

    init(api: APIClient = .shared) {
        self.api = api
    }

    @MainActor
    func connect() async {
        isLoading = true
        error = nil
        do {
            let pty = try await api.createPTY()
            ptyID = pty.id
            output.append("$ \(pty.command ?? "shell")")
            try await connectWebSocket(ptyID: pty.id)
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }

    @MainActor
    func sendCommand() {
        let cmd = inputText.trimmingCharacters(in: .whitespaces)
        guard !cmd.isEmpty, let ptyID else { return }
        output.append("$ \(cmd)")
        inputText = ""
        let message = URLSessionWebSocketTask.Message.string(cmd + "\n")
        webSocket?.send(message) { _ in }
    }

    @MainActor
    func disconnect() {
        webSocket?.cancel(with: .normalClosure, reason: nil)
        webSocket = nil
        session?.invalidateAndCancel()
        session = nil
        isConnected = false
        if let ptyID {
            Task { try? await api.deletePTY(id: ptyID) }
        }
    }

    private func connectWebSocket(ptyID: String) async throws {
        guard let url = api.ptyWebSocketURL(ptyID: ptyID) else {
            throw APIError.invalidURL
        }
        var request = URLRequest(url: url)
        if let conn = api.connection {
            request.setValue("Basic \(conn.authHeader)", forHTTPHeaderField: "Authorization")
        }

        let queue = OperationQueue()
        session = URLSession(configuration: .default, delegate: nil, delegateQueue: queue)
        webSocket = session?.webSocketTask(with: request)
        webSocket?.resume()
        isConnected = true
        receiveMessage()
    }

    private func receiveMessage() {
        webSocket?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let message):
                if case .string(let text) = message {
                    let cleaned = text.removingANSICodes
                    Task { @MainActor in
                        if let last = self.output.last {
                            self.output[self.output.count - 1] = last + cleaned
                        } else {
                            self.output.append(cleaned)
                        }
                    }
                }
                self.receiveMessage()
            case .failure:
                Task { @MainActor in
                    self.isConnected = false
                }
            }
        }
    }

    deinit {
        let ws = webSocket
        let s = session
        ws?.cancel(with: .normalClosure, reason: nil)
        s?.invalidateAndCancel()
    }
}

private extension String {
    var removingANSICodes: String {
        replacingOccurrences(of: #"\e\[[0-9;]*[a-zA-Z]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\e\][0-9;]*[a-zA-Z]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "")
    }
}
