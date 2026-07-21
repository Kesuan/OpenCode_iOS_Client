import SwiftUI

enum ConnectionState: Equatable {
    case disconnected
    case connecting
    case connected
    case failed(String)
}

@Observable
final class ServerConnectionViewModel {
    var serverIP = ""
    var serverPort = "4096"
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
        !serverIP.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var baseURL: String {
        let ip = serverIP.trimmingCharacters(in: .whitespacesAndNewlines)
        let port = serverPort.trimmingCharacters(in: .whitespacesAndNewlines)
        if port.isEmpty || port == "80" {
            return "http://\(ip)"
        }
        return "http://\(ip):\(port)"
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
        if let host = URL(string: saved.baseURL)?.host {
            serverIP = host
        } else {
            serverIP = saved.baseURL
        }
        if let port = URL(string: saved.baseURL)?.port {
            serverPort = String(port)
        } else {
            serverPort = "4096"
        }
        username = saved.username
        password = saved.password
    }
}
