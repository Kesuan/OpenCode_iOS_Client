import SwiftUI

@Observable
final class SettingsViewModel {
    var servers: [ServerConnection] = []
    var isEditing = false
    var editingServer: ServerConnection?
    var showAddSheet = false

    var baseURL = ""
    var username = "opencode"
    var password = ""
    var connectionError: String?
    var isConnecting = false

    var models: [ModelInfo] = []
    var enabledModels: EnabledModels

    private let appState: AppState
    private let api: APIClient

    init(appState: AppState, api: APIClient = .shared) {
        self.appState = appState
        self.api = api
        self.servers = appState.servers
        self.enabledModels = EnabledModels.load()
    }

    func delete(_ server: ServerConnection) {
        appState.removeServer(server)
        servers = appState.servers
    }

    func connect(_ server: ServerConnection) async -> Bool {
        isConnecting = true
        connectionError = nil
        var s = server
        s.lastUsed = Date()
        let ok = await appState.connect(s)
        if ok {
            appState.addServer(s)
            servers = appState.servers
            await loadModels()
        } else {
            connectionError = "Connection failed"
        }
        isConnecting = false
        return ok
    }

    func addCurrent() {
        let server = ServerConnection(baseURL: baseURL, username: username, password: password, lastUsed: Date())
        appState.addServer(server)
        servers = appState.servers
        baseURL = ""
        password = ""
    }

    func disconnect() {
        appState.disconnect()
    }

    @MainActor
    func loadModels() async {
        do {
            models = try await api.listModels()
        } catch {
            // non-critical
        }
    }

    func toggleModel(_ modelID: String, enabled: Bool) {
        enabledModels.toggle(modelID, enabled: enabled)
    }

    func isModelEnabled(_ modelID: String) -> Bool {
        if enabledModels.enabledIDs.isEmpty {
            return true
        }
        return enabledModels.enabledIDs.contains(modelID)
    }

    var groupedModels: [String: [ModelInfo]] {
        Dictionary(grouping: models, by: { $0.providerID })
    }
}