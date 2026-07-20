import Foundation

struct ModelInfo: Codable, Identifiable {
    let id: String
    let name: String
    let providerID: String
    let status: String
    let enabled: Bool
    let variants: [ModelVariant]
    let family: String?
    let capabilities: ModelCapabilities
    let limit: ModelLimit

    var displayName: String {
        "\(providerID)/\(name)"
    }

    var variantIDs: [String] {
        variants.map { $0.id }
    }
}

struct ModelVariant: Codable, Identifiable {
    let id: String
    let headers: [String: String]?
    let body: [String: AnyCodable]?

    var displayName: String {
        id == "default" ? "Default" : id
    }
}

struct ModelCapabilities: Codable {
    let tools: Bool
    let input: [String]
    let output: [String]
}

struct ModelLimit: Codable {
    let context: Int
    let input: Int?
    let output: Int
}

struct ModelReference: Codable, Equatable {
    let providerID: String
    let modelID: String
}

struct ModelSelection: Codable {
    var providerID: String?
    var modelID: String?
    var variant: String?

    static func load() -> ModelSelection {
        guard let data = UserDefaults.standard.data(forKey: "model_selection"),
              let selection = try? JSONDecoder().decode(ModelSelection.self, from: data) else {
            return ModelSelection(providerID: nil, modelID: nil, variant: nil)
        }
        return selection
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: "model_selection")
        }
    }
}

struct EnabledModels: Codable {
    var enabledIDs: Set<String>

    static func load() -> EnabledModels {
        guard let data = UserDefaults.standard.data(forKey: "enabled_models"),
              let models = try? JSONDecoder().decode(EnabledModels.self, from: data) else {
            return EnabledModels(enabledIDs: [])
        }
        return models
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: "enabled_models")
        }
    }

    mutating func toggle(_ modelID: String, enabled: Bool) {
        if enabled {
            enabledIDs.insert(modelID)
        } else {
            enabledIDs.remove(modelID)
        }
        save()
    }
}
