import SwiftUI

@Observable
final class SettingsViewModel {
    var servers: [ServerConnection] = []

    var baseURL = ""
    var username = "opencode"
    var password = ""
    var connectionError: String?
    var addServerError: String?
    var isConnecting = false

    var models: [ModelInfo] = []
    var isLoadingModels = false
    var didLoadModels = false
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
            connectionError = "Could not connect to \(server.displayName)."
        }
        isConnecting = false
        return ok
    }

    var canAddServer: Bool {
        !baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func prepareAddServerForm() {
        baseURL = ""
        username = "opencode"
        password = ""
        addServerError = nil
    }

    func addCurrent() -> Bool {
        guard canAddServer else {
            addServerError = "Enter a server URL."
            return false
        }

        let server = ServerConnection(
            baseURL: baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
            username: username.trimmingCharacters(in: .whitespacesAndNewlines),
            password: password,
            lastUsed: Date()
        )
        appState.addServer(server)
        servers = appState.servers
        baseURL = ""
        username = "opencode"
        password = ""
        addServerError = nil
        return true
    }

    func disconnect() {
        appState.disconnect()
    }

    @MainActor
    func loadModels() async {
        guard !isLoadingModels else { return }
        isLoadingModels = true
        defer {
            isLoadingModels = false
            didLoadModels = true
        }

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
