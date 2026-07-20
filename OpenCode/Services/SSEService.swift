import Foundation

enum SSEConnectionStatus: Equatable {
    case disconnected
    case connecting
    case connected
    case reconnecting(attempt: Int)
}

final class SSEService: NSObject {
    private var url: URL?
    private var authHeader: String?
    private var session: URLSession?
    private var task: URLSessionDataTask?
    private var continuation: AsyncThrowingStream<ServerEvent, Error>.Continuation?
    private var buffer = ""
    private let decoder = JSONDecoder()
    private var reconnectAttempt = 0
    private let maxReconnectDelay: TimeInterval = 30
    private let baseReconnectDelay: TimeInterval = 1
    private var reconnectTask: Task<Void, Never>?
    private var isActive = false

    private(set) var connectionStatus: SSEConnectionStatus = .disconnected {
        didSet {
            DebugLogger.log("SSEStatus") { "\(connectionStatus)" }
            onStatusChange?(connectionStatus)
        }
    }
    var onStatusChange: ((SSEConnectionStatus) -> Void)?

    var stream: AsyncThrowingStream<ServerEvent, Error>?

    func connect(url: URL, auth: String) {
        self.url = url
        self.authHeader = auth
        isActive = true
        reconnectAttempt = 0
        DebugLogger.log("SSE") { "connect url=\(url.absoluteString)" }
        performConnect()
    }

    private func performConnect() {
        guard isActive, let url, let auth = authHeader else { return }

        disconnectSession()
        connectionStatus = reconnectAttempt > 0 ? .reconnecting(attempt: reconnectAttempt) : .connecting
        DebugLogger.log("SSE") { "performConnect attempt=\(reconnectAttempt) url=\(url.absoluteString)" }

        var request = URLRequest(url: url)
        request.setValue("Basic \(auth)", forHTTPHeaderField: "Authorization")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        request.timeoutInterval = .infinity
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let (stream, continuation) = AsyncThrowingStream<ServerEvent, Error>.makeStream()
        self.stream = stream
        self.continuation = continuation

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = .infinity
        config.timeoutIntervalForResource = .infinity
        config.httpAdditionalHeaders = request.allHTTPHeaderFields
        config.requestCachePolicy = .reloadIgnoringLocalCacheData

        session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        task = session?.dataTask(with: request)
        task?.resume()
    }

    private func disconnectSession() {
        task?.cancel()
        session?.invalidateAndCancel()
        task = nil
        session = nil
        continuation?.finish()
        continuation = nil
        stream = nil
        buffer = ""
    }

    func disconnect() {
        isActive = false
        reconnectTask?.cancel()
        reconnectTask = nil
        disconnectSession()
        connectionStatus = .disconnected
    }

    private func scheduleReconnect() {
        guard isActive else { return }
        let delay = min(baseReconnectDelay * pow(2, Double(reconnectAttempt)), maxReconnectDelay)
        reconnectAttempt += 1
        DebugLogger.log("SSE") { "scheduleReconnect attempt=\(reconnectAttempt) delay=\(delay)s" }
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard let self, isActive, !Task.isCancelled else { return }
            performConnect()
        }
    }

    deinit {
        disconnect()
    }
}

// MARK: - URLSessionDataDelegate

extension SSEService: URLSessionDataDelegate {
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard let text = String(data: data, encoding: .utf8) else { return }
        DebugLogger.log("SSERaw") { "chunk bytes=\(data.count) text=\(DebugLogger.truncated(text))" }
        buffer += text
        processBuffer()
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        if let httpResponse = response as? HTTPURLResponse {
            DebugLogger.log("SSE") { "response status=\(httpResponse.statusCode)" }
        } else {
            DebugLogger.log("SSE") { "response received" }
        }
        connectionStatus = .connected
        reconnectAttempt = 0
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        DebugLogger.log("SSE") { "completed error=\(error?.localizedDescription ?? "nil") isActive=\(isActive)" }
        if isActive {
            scheduleReconnect()
        } else {
            if let error {
                continuation?.finish(throwing: error)
            } else {
                continuation?.finish()
            }
            connectionStatus = .disconnected
        }
    }

    private func processBuffer() {
        while let lineEnd = buffer.firstIndex(of: "\n") {
            let line = String(buffer[..<lineEnd])
            buffer = String(buffer[buffer.index(after: lineEnd)...])

            let normalizedLine = line.trimmingCharacters(in: CharacterSet(charactersIn: "\r"))

            if normalizedLine.hasPrefix("event: ") {
                // event type from SSE - we ignore it since we decode from data
            } else if normalizedLine.hasPrefix("data:") {
                let data = String(normalizedLine.dropFirst(5)).trimmingCharacters(in: .whitespaces)
                DebugLogger.log("SSERaw") { "data=\(DebugLogger.truncated(data))" }
                guard let jsonData = data.data(using: .utf8) else {
                    DebugLogger.log("SSEDecode") { "failed reason=invalidUTF8 data=\(DebugLogger.truncated(data))" }
                    continue
                }
                do {
                    let event = try decoder.decode(ServerEvent.self, from: jsonData)
                    DebugLogger.log("SSEDecode") {
                        "success type=\(event.type) id=\(event.id) sessionID=\(event.sessionID ?? "nil")"
                    }
                    continuation?.yield(event)
                } catch {
                    DebugLogger.log("SSEDecode") {
                        "failed error=\(error.localizedDescription) data=\(DebugLogger.truncated(data))"
                    }
                }
            }
        }
    }
}
