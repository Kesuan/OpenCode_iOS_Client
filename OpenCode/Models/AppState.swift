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
