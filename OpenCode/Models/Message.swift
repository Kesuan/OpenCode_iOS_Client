import Foundation

// MARK: - Decoded ChatMessage (from GET /session/:sessionID/message)

struct ChatMessage: Identifiable, Equatable {
    let id: String
    let role: MessageRole
    let time: Date
    let text: String
    let reasoning: String?
    let toolCalls: [ToolCallInfo]
    let tokenInfo: TokenInfo?
    let agent: String?
    let images: [MessageImage]?

    static func == (lhs: ChatMessage, rhs: ChatMessage) -> Bool {
        lhs.id == rhs.id
    }
}

struct MessageImage: Identifiable, Equatable {
    let id: String
    let url: String
    let mime: String
    let filename: String?
}

enum MessageRole: String, Codable {
    case user
    case assistant
}

struct ToolCallInfo: Identifiable, Equatable {
    let id: String
    let name: String
    let status: ToolCallStatus
    var output: String?

    static func == (lhs: ToolCallInfo, rhs: ToolCallInfo) -> Bool {
        lhs.id == rhs.id
    }
}

struct ToolCallState: Identifiable, Equatable {
    let id: String
    let name: String
    var status: ToolCallStatus
    var output: String = ""

    static func == (lhs: ToolCallState, rhs: ToolCallState) -> Bool {
        lhs.id == rhs.id
    }
}

enum ToolCallStatus: Equatable {
    case pending
    case running(title: String?)
    case completed(output: String, title: String)
    case failed(error: String)
}

struct TokenInfo: Codable, Equatable {
    let input: Int
    let output: Int
    let reasoning: Int

    private enum CodingKeys: String, CodingKey {
        case input
        case output
        case reasoning
    }

    init(input: Int, output: Int, reasoning: Int) {
        self.input = input
        self.output = output
        self.reasoning = reasoning
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        input = container.decodeLossyIntIfPresent(forKey: .input) ?? 0
        output = container.decodeLossyIntIfPresent(forKey: .output) ?? 0
        reasoning = container.decodeLossyIntIfPresent(forKey: .reasoning) ?? 0
    }
}

// MARK: - Raw API response types (MessageV2.WithParts)

struct MessageWithParts: Codable {
    let info: MessageInfo
    let parts: [MessagePartRaw]
}

struct MessageInfo: Codable {
    let id: String
    let role: String
    let agent: String?
    let time: MessageTimeInfo?
    let modelID: String?
    let tokens: TokenInfo?
    let cost: Double?
    let error: MessageErrorRaw?
}

struct MessageTimeInfo: Codable {
    let created: Int
    let completed: Int?
}

struct MessageErrorRaw: Codable {
    let name: String?
    let message: String?
}

struct MessagePartRaw: Codable {
    let id: String
    let type: String
    let text: String?
    let tool: String?
    let callID: String?
    let state: ToolStateRaw?
    let status: String?
    let title: String?
    let output: String?
    let error: String?
    let input: [String: AnyCodable]?
    let metadata: [String: AnyCodable]?
    let time: PartTimeRaw?
}

struct ToolStateRaw: Codable {
    let status: String
    let input: [String: AnyCodable]?
    let title: String?
    let output: String?
    let error: String?
    let time: PartTimeRaw?
}

struct PartTimeRaw: Codable {
    let start: Int?
    let end: Int?
}

// MARK: - SSE Event

struct ServerEvent: Decodable {
    let id: String
    let type: String
    let data: EventData?
    let properties: [String: AnyCodable]?

    var sessionID: String? {
        data?.sessionID ?? properties?["sessionID"]?.value as? String
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case type
        case data
        case properties
        case payload
    }

    init(from decoder: Decoder) throws {
        let root = try decoder.container(keyedBy: CodingKeys.self)
        let eventContainer: KeyedDecodingContainer<CodingKeys>
        if root.contains(.payload) {
            eventContainer = try root.nestedContainer(keyedBy: CodingKeys.self, forKey: .payload)
        } else {
            eventContainer = root
        }

        id = try eventContainer.decode(String.self, forKey: .id)
        type = try eventContainer.decode(String.self, forKey: .type)
        properties = eventContainer.decodeSafely([String: AnyCodable].self, forKey: .properties)
        data = eventContainer.decodeSafely(EventData.self, forKey: .data)
            ?? eventContainer.decodeSafely(EventData.self, forKey: .properties)
    }
}

struct EventData: Decodable {
    let timestamp: Int?
    let sessionID: String?
    let delta: String?
    let text: String?
    let reasoningID: String?
    let callID: String?
    let tool: String?
    let finish: String?
    let cost: Double?
    let agent: String?
    let tokens: TokenInfo?
    let input: [String: AnyCodable]?
    let provider: [String: AnyCodable]?
    let content: [[String: AnyCodable]]?
    let error: ToolEventError?
    let model: EventModel?

    private enum CodingKeys: String, CodingKey {
        case timestamp
        case sessionID
        case delta
        case text
        case reasoningID
        case callID
        case tool
        case name
        case finish
        case cost
        case agent
        case tokens
        case input
        case provider
        case content
        case error
        case model
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        timestamp = container.decodeLossyIntIfPresent(forKey: .timestamp)
        sessionID = container.decodeSafely(String.self, forKey: .sessionID)
        delta = container.decodeSafely(String.self, forKey: .delta)
        text = container.decodeSafely(String.self, forKey: .text)
        reasoningID = container.decodeSafely(String.self, forKey: .reasoningID)
        callID = container.decodeSafely(String.self, forKey: .callID)
        tool = container.decodeSafely(String.self, forKey: .tool)
            ?? container.decodeSafely(String.self, forKey: .name)
        finish = container.decodeSafely(String.self, forKey: .finish)
        cost = container.decodeSafely(Double.self, forKey: .cost)
        agent = container.decodeSafely(String.self, forKey: .agent)
        tokens = container.decodeSafely(TokenInfo.self, forKey: .tokens)
        input = container.decodeSafely([String: AnyCodable].self, forKey: .input)
        provider = container.decodeSafely([String: AnyCodable].self, forKey: .provider)
        content = container.decodeSafely([[String: AnyCodable]].self, forKey: .content)
        error = container.decodeSafely(ToolEventError.self, forKey: .error)
        model = container.decodeSafely(EventModel.self, forKey: .model)
    }
}

struct EventModel: Codable {
    let id: String?
    let providerID: String?
    let variant: String?
}

struct ToolEventError: Codable {
    let type: String?
    let message: String?
}

private extension KeyedDecodingContainer {
    func decodeSafely<T: Decodable>(_ type: T.Type, forKey key: Key) -> T? {
        try? decodeIfPresent(type, forKey: key)
    }

    func decodeLossyIntIfPresent(forKey key: Key) -> Int? {
        if let value = try? decodeIfPresent(Int.self, forKey: key) {
            return value
        }
        if let value = try? decodeIfPresent(Double.self, forKey: key) {
            return Int(value)
        }
        if let value = try? decodeIfPresent(String.self, forKey: key) {
            return Int(value)
        }
        return nil
    }
}

// MARK: - Prompt payload

struct PromptPayload: Codable {
    let parts: [PromptPart]
    let agent: String?
}

struct PromptPart: Codable {
    let type: String
    let text: String
}

// MARK: - Projects

struct ProjectInfo: Codable, Identifiable {
    let id: String
    let worktree: String
    let name: String?
}

// MARK: - Agents

struct AgentInfo: Codable, Identifiable {
    let name: String
    let description: String?
    let mode: String?
    let native: Bool?
    let hidden: Bool?
    let color: String?
    let model: AgentModelInfo?

    var id: String { name }
}

struct AgentModelInfo: Codable {
    let modelID: String?
    let providerID: String?
}

// MARK: - Files

struct FileNode: Codable, Identifiable {
    let name: String
    let path: String
    let absolute: String?
    let type: String
    let ignored: Bool?

    var id: String { path }
    var isDirectory: Bool { type == "directory" }
}

struct FileContent: Codable {
    let type: String
    let content: String
    let encoding: String?
    let mimeType: String?
}

// MARK: - PTY

struct PtyInfo: Codable, Identifiable {
    let id: String
    let title: String?
    let command: String?
    let cwd: String?
    let status: String?
    let pid: Int?
}
