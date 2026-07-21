import Foundation

enum APIError: LocalizedError {
    case invalidURL
    case invalidResponse
    case httpError(statusCode: Int, message: String?)
    case decodingError(Error)
    case connectionRefused(Error)
    case notConnected
    case noDirectory

    var errorDescription: String? {
        switch self {
        case .invalidURL: "Invalid server URL"
        case .invalidResponse: "Invalid response from server"
        case .httpError(let code, let message): "HTTP \(code): \(message ?? "Unknown error")"
        case .decodingError(let error): "Data error: \(error.localizedDescription)"
        case .connectionRefused(let error): "Cannot connect: \(error.localizedDescription)"
        case .notConnected: "Not connected to server"
        case .noDirectory: "No project directory set"
        }
    }
}

final class APIClient {
    var connection: ServerConnection?
    var directory: String?
    private let session: URLSession
    private let decoder: JSONDecoder

    static let shared = APIClient()

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 60
        session = URLSession(configuration: config)
        decoder = JSONDecoder()
    }

    var isConnected: Bool { connection != nil }

    func connect(_ conn: ServerConnection) async throws -> Bool {
        connection = conn
        do {
            return try await healthCheck()
        } catch {
            connection = nil
            throw error
        }
    }

    func disconnect() {
        connection = nil
        directory = nil
    }

    // MARK: - Directory / Project

    func fetchProjects() async throws -> [ProjectInfo] {
        guard let conn = connection, let url = conn.url?.appendingPathComponent("/project") else {
            throw APIError.notConnected
        }
        let (data, statusCode) = try await perform(.GET, url: url, auth: conn.authHeader)
        guard statusCode == 200 else {
            throw APIError.httpError(statusCode: statusCode, message: String(data: data, encoding: .utf8))
        }
        return (try? decoder.decode([ProjectInfo].self, from: data)) ?? []
    }

    func setFirstProjectDirectory() async throws {
        let projects = try await fetchProjects()
        directory = projects.first?.worktree
    }

    // MARK: - Health

    func healthCheck() async throws -> Bool {
        guard let conn = connection, let url = conn.url?.appendingPathComponent("/global/health") else {
            throw APIError.notConnected
        }
        let (_, statusCode) = try await perform(.GET, url: url, auth: conn.authHeader)
        return statusCode == 200
    }

    // MARK: - Session

    func listSessions(directory: String? = nil) async throws -> [Session] {
        guard let conn = connection else { throw APIError.notConnected }
        guard var components = URLComponents(url: conn.url!.appendingPathComponent("/session"), resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        if let dir = directory {
            components.queryItems = [URLQueryItem(name: "directory", value: dir)]
        }
        guard let url = components.url else { throw APIError.invalidURL }

        let (data, statusCode) = try await perform(.GET, url: url, auth: conn.authHeader)
        guard statusCode == 200 else {
            throw APIError.httpError(statusCode: statusCode, message: String(data: data, encoding: .utf8))
        }
        return try decoder.decode([Session].self, from: data)
    }

    func createSession(title: String? = nil, agent: String? = nil) async throws -> Session {
        guard let conn = connection, let url = conn.url?.appendingPathComponent("/session") else {
            throw APIError.notConnected
        }
        var body: [String: Any] = [:]
        if let title { body["title"] = title }
        if let agent { body["agent"] = agent }
        let bodyData = try JSONSerialization.data(withJSONObject: body)
        let (data, statusCode) = try await perform(.POST, url: url, body: bodyData, auth: conn.authHeader)
        guard statusCode == 200 || statusCode == 201 else {
            throw APIError.httpError(statusCode: statusCode, message: String(data: data, encoding: .utf8))
        }
        return try decoder.decode(Session.self, from: data)
    }

    func deleteSession(id: String) async throws {
        guard let conn = connection, let url = conn.url?.appendingPathComponent("/session/\(id)") else {
            throw APIError.notConnected
        }
        let (_, statusCode) = try await perform(.DELETE, url: url, auth: conn.authHeader)
        guard statusCode == 200 || statusCode == 204 else {
            throw APIError.httpError(statusCode: statusCode, message: nil)
        }
    }

    // MARK: - Messages

    func listMessages(sessionID: String) async throws -> [ChatMessage] {
        guard let conn = connection else { throw APIError.notConnected }
        guard let dir = directory else { throw APIError.noDirectory }
        guard var components = URLComponents(url: conn.url!.appendingPathComponent("/session/\(sessionID)/message"), resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.queryItems = [URLQueryItem(name: "directory", value: dir)]
        guard let url = components.url else { throw APIError.invalidURL }

        let (data, statusCode) = try await perform(.GET, url: url, auth: conn.authHeader)
        guard statusCode == 200 else {
            throw APIError.httpError(statusCode: statusCode, message: String(data: data, encoding: .utf8))
        }
        let raw = try decoder.decode([MessageWithParts].self, from: data)
        return raw.map(\.toChatMessage).sorted { $0.time < $1.time }
    }

    func sendPrompt(
        sessionID: String,
        text: String,
        agent: String? = nil,
        model: ModelReference? = nil,
        variant: String? = nil,
        imageData: [(data: Data, mime: String)] = []
    ) async throws {
        guard let conn = connection else { throw APIError.notConnected }
        guard let dir = directory else { throw APIError.noDirectory }
        guard var components = URLComponents(url: conn.url!.appendingPathComponent("/session/\(sessionID)/prompt_async"), resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.queryItems = [URLQueryItem(name: "directory", value: dir)]
        guard let url = components.url else { throw APIError.invalidURL }

        var parts: [[String: Any]] = [[
            "type": "text",
            "text": text,
        ]]
        for img in imageData {
            let base64 = img.data.base64EncodedString()
            parts.append([
                "type": "file",
                "mime": img.mime,
                "url": "data:\(img.mime);base64,\(base64)",
            ])
        }

        var body: [String: Any] = ["parts": parts]
        if let agent { body["agent"] = agent }
        if let model {
            body["model"] = [
                "providerID": model.providerID,
                "modelID": model.modelID,
            ]
        }
        if let variant { body["variant"] = variant }
        let bodyData = try JSONSerialization.data(withJSONObject: body)
        DebugLogger.log("Prompt") {
            let modelText = model.map { "\($0.providerID)/\($0.modelID)" } ?? "nil"
            let imageSummary = imageData.enumerated().map { index, image in
                "#\(index + 1):\(image.mime),\(image.data.count)B"
            }.joined(separator: ",")
            return """
            POST /session/\(sessionID)/prompt_async payload={agent:\(agent ?? "nil"),model:\(modelText),variant:\(variant ?? "nil"),textLength:\(trimmedLength(text)),textPreview:"\(DebugLogger.redactedPreview(text))",images:[\(imageSummary)]}
            """
        }

        do {
            let (_, statusCode) = try await perform(.POST, url: url, body: bodyData, auth: conn.authHeader)
            DebugLogger.log("Prompt") {
                "POST /session/\(sessionID)/prompt_async status=\(statusCode)"
            }
            guard statusCode == 204 else {
                throw APIError.httpError(statusCode: statusCode, message: nil)
            }
        } catch {
            DebugLogger.log("Prompt") {
                "POST /session/\(sessionID)/prompt_async failed error=\(error.localizedDescription)"
            }
            throw error
        }
    }

    func cancelSession(sessionID: String) async throws {
        guard let conn = connection else { throw APIError.notConnected }
        guard let dir = directory else { throw APIError.noDirectory }
        guard var components = URLComponents(url: conn.url!.appendingPathComponent("/session/\(sessionID)/abort"), resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.queryItems = [URLQueryItem(name: "directory", value: dir)]
        guard let url = components.url else { throw APIError.invalidURL }

        let (_, statusCode) = try await perform(.POST, url: url, auth: conn.authHeader)
        guard statusCode == 200 else {
            throw APIError.httpError(statusCode: statusCode, message: nil)
        }
    }

    // MARK: - Agents

    func listAgents() async throws -> [AgentInfo] {
        guard let conn = connection else { throw APIError.notConnected }
        guard let dir = directory else { throw APIError.noDirectory }
        guard var components = URLComponents(url: conn.url!.appendingPathComponent("/agent"), resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.queryItems = [URLQueryItem(name: "directory", value: dir)]
        guard let url = components.url else { throw APIError.invalidURL }

        let (data, statusCode) = try await perform(.GET, url: url, auth: conn.authHeader)
        guard statusCode == 200 else {
            throw APIError.httpError(statusCode: statusCode, message: String(data: data, encoding: .utf8))
        }
        let agents = try decoder.decode([AgentInfo].self, from: data)
        return agents.filter { !($0.hidden ?? false) }
    }

    // MARK: - Models

    func listModels() async throws -> [ModelInfo] {
        guard let conn = connection else { throw APIError.notConnected }
        guard var components = URLComponents(url: conn.url!.appendingPathComponent("/api/model"), resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        // /api/model scopes its response to a project location, encoded as a
        // deepObject query param (location[directory]). With no project
        // selected the server falls back to its working directory.
        if let dir = directory {
            components.queryItems = [URLQueryItem(name: "location[directory]", value: dir)]
        }
        guard let url = components.url else { throw APIError.invalidURL }

        let (data, statusCode) = try await perform(.GET, url: url, auth: conn.authHeader)
        guard statusCode == 200 else {
            throw APIError.httpError(statusCode: statusCode, message: String(data: data, encoding: .utf8))
        }
        return try decodeModels(data)
    }

    /// Current servers wrap the model list as `{ location, data }`; earlier
    /// servers returned a bare array. Decode the wrapped shape first, then
    /// fall back so the client works across both.
    private func decodeModels(_ data: Data) throws -> [ModelInfo] {
        if let wrapped = try? decoder.decode(ModelListResponse.self, from: data) {
            return wrapped.data
        }
        return try decoder.decode([ModelInfo].self, from: data)
    }

    // MARK: - Files

    func listFiles(path: String = "") async throws -> [FileNode] {
        guard let conn = connection else { throw APIError.notConnected }
        guard let dir = directory else { throw APIError.noDirectory }
        guard var components = URLComponents(url: conn.url!.appendingPathComponent("/file"), resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.queryItems = [
            URLQueryItem(name: "directory", value: dir),
            URLQueryItem(name: "path", value: path),
        ]
        guard let url = components.url else { throw APIError.invalidURL }

        let (data, statusCode) = try await perform(.GET, url: url, auth: conn.authHeader)
        guard statusCode == 200 else {
            throw APIError.httpError(statusCode: statusCode, message: String(data: data, encoding: .utf8))
        }
        return try decoder.decode([FileNode].self, from: data)
    }

    func readFile(path: String) async throws -> FileContent {
        guard let conn = connection else { throw APIError.notConnected }
        guard let dir = directory else { throw APIError.noDirectory }
        guard var components = URLComponents(url: conn.url!.appendingPathComponent("/file/content"), resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.queryItems = [
            URLQueryItem(name: "directory", value: dir),
            URLQueryItem(name: "path", value: path),
        ]
        guard let url = components.url else { throw APIError.invalidURL }

        let (data, statusCode) = try await perform(.GET, url: url, auth: conn.authHeader)
        guard statusCode == 200 else {
            throw APIError.httpError(statusCode: statusCode, message: String(data: data, encoding: .utf8))
        }
        return try decoder.decode(FileContent.self, from: data)
    }

    // MARK: - PTY / Terminal

    func createPTY(command: String? = nil, cwd: String? = nil) async throws -> PtyInfo {
        guard let conn = connection else { throw APIError.notConnected }
        guard let dir = directory else { throw APIError.noDirectory }
        guard var components = URLComponents(url: conn.url!.appendingPathComponent("/pty"), resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.queryItems = [URLQueryItem(name: "directory", value: dir)]
        guard let url = components.url else { throw APIError.invalidURL }

        var body: [String: Any] = [:]
        if let command { body["command"] = command }
        if let cwd { body["cwd"] = cwd }
        let bodyData = try JSONSerialization.data(withJSONObject: body)

        let (data, statusCode) = try await perform(.POST, url: url, body: bodyData, auth: conn.authHeader)
        guard statusCode == 200 else {
            throw APIError.httpError(statusCode: statusCode, message: String(data: data, encoding: .utf8))
        }
        return try decoder.decode(PtyInfo.self, from: data)
    }

    func deletePTY(id: String) async throws {
        guard let conn = connection, let url = conn.url?.appendingPathComponent("/pty/\(id)") else {
            throw APIError.notConnected
        }
        let (_, statusCode) = try await perform(.DELETE, url: url, auth: conn.authHeader)
        guard statusCode == 200 else {
            throw APIError.httpError(statusCode: statusCode, message: nil)
        }
    }

    func ptyWebSocketURL(ptyID: String) -> URL? {
        guard let dir = directory else { return nil }
        guard var components = URLComponents(url: connection!.url!.appendingPathComponent("/pty/\(ptyID)/connect"), resolvingAgainstBaseURL: false) else {
            return nil
        }
        components.queryItems = [URLQueryItem(name: "directory", value: dir)]
        guard let url = components.url else { return nil }
        // Convert http(s) to ws(s)
        guard var wsComponents = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        wsComponents.scheme = wsComponents.scheme == "https" ? "wss" : "ws"
        return wsComponents.url
    }

    // MARK: - SSE URL

    func sseURL() -> URL? {
        connection?.url?.appendingPathComponent("/global/event")
    }

    // MARK: - HTTP

    private enum HTTPMethod: String {
        case GET, POST, DELETE
    }

    private func perform(_ method: HTTPMethod, url: URL, body: Data? = nil, auth: String) async throws -> (Data, Int) {
        var request = URLRequest(url: url)
        request.httpMethod = method.rawValue
        request.setValue("Basic \(auth)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = body
        }
        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw APIError.invalidResponse
            }
            return (data, httpResponse.statusCode)
        } catch let error as APIError {
            throw error
        } catch {
            throw APIError.connectionRefused(error)
        }
    }

    private func trimmedLength(_ text: String) -> Int {
        text.trimmingCharacters(in: .whitespacesAndNewlines).count
    }
}

/// Wraps the v2 `/api/model` response shape: `{ location, data }`.
private struct ModelListResponse: Codable {
    let data: [ModelInfo]
}

// MARK: - Model conversion

private extension MessageWithParts {
    var toChatMessage: ChatMessage {
        let role: MessageRole = info.role == "user" ? .user : .assistant
        let date = Date(timeIntervalSince1970: Double(info.time?.created ?? 0) / 1000)

        var textParts: [String] = []
        var reasoningParts: [String] = []
        var toolCalls: [ToolCallInfo] = []

        for part in parts {
            switch part.type {
            case "text":
                if let text = part.text { textParts.append(text) }
            case "reasoning":
                if let text = part.text { reasoningParts.append(text) }
            case "tool":
                let status: ToolCallStatus
                let state = part.state
                if state?.status == "completed" {
                    let output = state?.output ?? ""
                    let title = state?.title ?? part.tool ?? ""
                    status = .completed(output: output, title: title)
                } else if state?.status == "error" {
                    status = .failed(error: state?.error ?? "Error")
                } else if state?.status == "running" || state?.status == "pending" {
                    status = .running(title: state?.title)
                } else {
                    status = .pending
                }
                let callID = part.callID ?? part.id
                toolCalls.append(ToolCallInfo(
                    id: callID,
                    name: part.tool ?? "",
                    status: status,
                    output: (state?.output ?? "").isEmpty ? (state?.error ?? "") : (state?.output ?? "")
                ))
            default:
                break
            }
        }

        return ChatMessage(
            id: info.id,
            role: role,
            time: date,
            text: textParts.joined(separator: "\n"),
            reasoning: reasoningParts.isEmpty ? nil : reasoningParts.joined(separator: "\n"),
            toolCalls: toolCalls,
            tokenInfo: info.tokens,
            agent: info.agent,
            images: nil
        )
    }
}
