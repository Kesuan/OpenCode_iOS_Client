import SwiftUI

@Observable
final class AppState {
    var servers: [ServerConnection] = []
    var activeServerID: String?
    var isConnected = false
    var selectedSessionID: String?
    var selectedSessionTitle: String?
    var newSessionRequest = 0
    var localProjects: [String: [String]] = [:]
    var expandedProjectIDs: [String: Set<String>] = [:]

    init() {
        loadServers()
        loadLocalProjects()
        loadExpandedProjects()
        activeServerID = UserDefaults.standard.string(forKey: Self.activeServerKey)
    }

    var activeConnection: ServerConnection? {
        guard let id = activeServerID else { return nil }
        return servers.first { $0.id == id }
    }

    var activeServer: ServerConnection? { activeConnection }

    func addServer(_ server: ServerConnection) {
        servers.removeAll { $0.normalizedURL == server.normalizedURL }
        servers.append(server)
        saveServers()
    }

    func removeServer(_ server: ServerConnection) {
        servers.removeAll { $0.id == server.id }
        saveServers()
        if activeServerID == server.id {
            activeServerID = servers.first?.id
            UserDefaults.standard.set(activeServerID, forKey: Self.activeServerKey)
        }
    }

    func connect(_ server: ServerConnection) async -> Bool {
        let api = APIClient.shared
        do {
            _ = try await api.connect(server)
            try await api.setFirstProjectDirectory()
            isConnected = true
            activeServerID = server.id
            UserDefaults.standard.set(server.id, forKey: Self.activeServerKey)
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

    /// Switch the active server. Tears down the previous connection and
    /// establishes a new one against `server`.
    func switchServer(_ server: ServerConnection) async -> Bool {
        if isConnected {
            disconnect()
        }
        return await connect(server)
    }

    func requestNewSession() {
        newSessionRequest += 1
    }

    func connectPrevious() async {
        guard !servers.isEmpty, !isConnected else { return }
        if let id = activeServerID,
           let recent = servers.first(where: { $0.id == id }) {
            _ = await connect(recent)
            return
        }
        let sorted = servers.sorted { $0.lastUsed > $1.lastUsed }
        if let recent = sorted.first {
            _ = await connect(recent)
        }
    }

    // MARK: - Expanded projects

    func isProjectExpanded(_ projectID: String) -> Bool {
        guard let serverID = activeServerID else { return false }
        return expandedProjectIDs[serverID]?.contains(projectID) ?? false
    }

    func setProjectExpanded(_ projectID: String, expanded: Bool) {
        guard let serverID = activeServerID else { return }
        var set = expandedProjectIDs[serverID] ?? []
        if expanded {
            set.insert(projectID)
        } else {
            set.remove(projectID)
        }
        if set.isEmpty {
            expandedProjectIDs.removeValue(forKey: serverID)
        } else {
            expandedProjectIDs[serverID] = set
        }
        saveExpandedProjects()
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

    // MARK: - Local projects

    private static let localProjectsKey = "local_projects"
    private static let activeServerKey = "active_server_id"
    private static let expandedProjectsKey = "expanded_projects"

    private func loadLocalProjects() {
        guard let data = UserDefaults.standard.data(forKey: Self.localProjectsKey),
              let decoded = try? JSONDecoder().decode([String: [String]].self, from: data) else { return }
        localProjects = decoded
    }

    private func saveLocalProjects() {
        guard let data = try? JSONEncoder().encode(localProjects) else { return }
        UserDefaults.standard.set(data, forKey: Self.localProjectsKey)
    }

    func addLocalProject(serverURL: String, worktree: String) {
        var list = localProjects[serverURL] ?? []
        guard !list.contains(worktree) else { return }
        list.append(worktree)
        localProjects[serverURL] = list
        saveLocalProjects()
    }

    func removeLocalProject(serverURL: String, worktree: String) {
        guard var list = localProjects[serverURL] else { return }
        list.removeAll { $0 == worktree }
        if list.isEmpty {
            localProjects.removeValue(forKey: serverURL)
        } else {
            localProjects[serverURL] = list
        }
        saveLocalProjects()
    }

    func localWorktrees(for serverURL: String) -> [String] {
        localProjects[serverURL] ?? []
    }

    /// Replace the entire local project list for a server. Used by the
    /// reorder UI in `AddProjectSheet` to persist drag-and-drop changes.
    func setLocalWorktrees(serverURL: String, worktrees: [String]) {
        let cleaned = worktrees.filter { !$0.isEmpty }
        if cleaned.isEmpty {
            localProjects.removeValue(forKey: serverURL)
        } else {
            localProjects[serverURL] = cleaned
        }
        saveLocalProjects()
    }

    private func loadExpandedProjects() {
        guard let data = UserDefaults.standard.data(forKey: Self.expandedProjectsKey),
              let decoded = try? JSONDecoder().decode([String: [String]].self, from: data) else { return }
        expandedProjectIDs = decoded.mapValues { Set($0) }
    }

    private func saveExpandedProjects() {
        let dict = expandedProjectIDs.mapValues { Array($0) }
        guard let data = try? JSONEncoder().encode(dict) else { return }
        UserDefaults.standard.set(data, forKey: Self.expandedProjectsKey)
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
