import SwiftUI

enum ConnectionState: Equatable {
    case disconnected
    case connecting
    case connected
    case failed(String)
}

@Observable
final class ServerConnectionViewModel {
    var baseURL = ""
    var username = "opencode"
    var password = ""
    var state: ConnectionState = .disconnected

    private let api: APIClient
    private let keychain: KeychainManager.Type

    init(api: APIClient = .shared, keychain: KeychainManager.Type = KeychainManager.self) {
        self.api = api
        self.keychain = keychain
        loadSaved()
    }

    var canConnect: Bool {
        !baseURL.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func connect() async {
        let conn = ServerConnection(
            baseURL: baseURL,
            username: username,
            password: password
        )
        state = .connecting
        do {
            _ = try await api.connect(conn)
            try await api.setFirstProjectDirectory()
            try keychain.save(connection: conn)
            state = .connected
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    func disconnect() {
        api.disconnect()
        state = .disconnected
    }

    func loadSaved() {
        guard let saved = try? keychain.load() else { return }
        baseURL = saved.baseURL
        username = saved.username
        password = saved.password
    }
}
