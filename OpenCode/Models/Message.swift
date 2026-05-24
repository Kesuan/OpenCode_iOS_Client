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

struct ServerEvent: Codable {
    let id: String
    let type: String
    let data: EventData?
    let properties: [String: AnyCodable]?

    var sessionID: String? {
        data?.sessionID ?? properties?["sessionID"]?.value as? String
    }
}

struct EventData: Codable {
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
