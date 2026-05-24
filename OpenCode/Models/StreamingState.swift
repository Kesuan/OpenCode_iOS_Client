import Foundation

@Observable
final class StreamingAssistantMessage {
    let id: String
    var text: String = ""
    var reasoning: String = ""
    var toolCalls: [String: ToolCallState] = [:]
    var tokenInfo: TokenInfo?
    var isComplete = false
    var error: String?

    init(id: String) {
        self.id = id
    }

    var displayToolCalls: [ToolCallState] {
        Array(toolCalls.values)
    }
}
