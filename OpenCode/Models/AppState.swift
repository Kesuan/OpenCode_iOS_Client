import SwiftUI

@Observable
final class AppState {
    var servers: [ServerConnection] = []
    var isConnected = false
    var selectedSessionID: String?
    var selectedSessionTitle: String?
    var newSessionRequest = 0

    init() {
        loadServers()
    }

    var activeConnection: ServerConnection? {
        isConnected ? APIClient.shared.connection : nil
    }

    func addServer(_ server: ServerConnection) {
        servers.removeAll { $0.normalizedURL == server.normalizedURL }
        servers.append(server)
        saveServers()
    }

    func removeServer(_ server: ServerConnection) {
        servers.removeAll { $0.id == server.id }
        saveServers()
    }

    func connect(_ server: ServerConnection) async -> Bool {
        let api = APIClient.shared
        do {
            _ = try await api.connect(server)
            try await api.setFirstProjectDirectory()
            isConnected = true
            return true
        } catch {
            isConnected = false
            return false
        }
    }

    func disconnect() {
        APIClient.shared.disconnect()
        isConnected = false
        selectedSessionID = nil
    }

    func requestNewSession() {
        newSessionRequest += 1
    }

    func connectPrevious() async {
        guard !servers.isEmpty, !isConnected else { return }
        let sorted = servers.sorted { $0.lastUsed > $1.lastUsed }
        if let recent = sorted.first {
            _ = await connect(recent)
        }
    }

    // MARK: - Persistence

    private func saveServers() {
        guard let data = try? JSONEncoder().encode(servers) else { return }
        UserDefaults.standard.set(data, forKey: "saved_servers")
    }

    private func loadServers() {
        guard let data = UserDefaults.standard.data(forKey: "saved_servers"),
              let decoded = try? JSONDecoder().decode([ServerConnection].self, from: data) else { return }
        servers = decoded
    }
}

enum DebugLogger {
    private static let enabledKey = "debug_streaming_trace_enabled"
    private static let maxLength = 2_000

    static var isEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: enabledKey) }
        set {
            UserDefaults.standard.set(newValue, forKey: enabledKey)
            if newValue {
                log("Debug", "Streaming trace enabled")
            } else {
                print("[OpenCodeDebug][Debug] Streaming trace disabled")
            }
        }
    }

    static func log(_ category: String, _ message: String) {
        log(category) { message }
    }

    static func log(_ category: String, _ message: () -> String) {
        guard isEnabled else { return }
        print("[OpenCodeDebug][\(category)] \(timestamp()) \(message())")
    }

    static func redactedPreview(_ text: String, limit: Int = 120) -> String {
        let singleLine = text.replacingOccurrences(of: "\n", with: "\\n")
        if singleLine.count <= limit {
            return singleLine
        }
        return "\(singleLine.prefix(limit))..."
    }

    static func truncated(_ text: String, limit: Int = maxLength) -> String {
        if text.count <= limit {
            return text
        }
        return "\(text.prefix(limit))...[truncated \(text.count - limit) chars]"
    }

    private static func timestamp() -> String {
        ISO8601DateFormatter().string(from: Date())
    }
}
