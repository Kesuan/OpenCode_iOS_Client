import Foundation

struct ServerConnection: Codable, Equatable, Identifiable {
    var id: String { normalizedURL }
    var baseURL: String
    var username: String
    var password: String
    var lastUsed: Date = .distantPast

    var normalizedURL: String {
        var url = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !url.hasPrefix("http://") && !url.hasPrefix("https://") {
            url = "http://\(url)"
        }
        if url.hasSuffix("/") {
            url = String(url.dropLast())
        }
        return url
    }

    var url: URL? {
        URL(string: normalizedURL)
    }

    var authHeader: String {
        let combined = "\(username):\(password)"
        return Data(combined.utf8).base64EncodedString()
    }

    var isSecure: Bool {
        normalizedURL.hasPrefix("https://")
    }

    var displayName: String {
        if let host = URL(string: normalizedURL)?.host {
            return "\(host)\(URL(string: normalizedURL)?.port.map { ":\($0)" } ?? "")"
        }
        return baseURL
    }

    static let `default` = ServerConnection(
        baseURL: "http://192.0.2.10:4096",
        username: "opencode",
        password: ""
    )
}
