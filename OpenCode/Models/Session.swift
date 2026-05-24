import Foundation

struct SessionTime: Codable {
    let created: Int
    let updated: Int?
    let archived: Int?
}

struct SessionSummary: Codable {
    let additions: Int?
    let deletions: Int?
    let files: Int?
}

struct Session: Codable, Identifiable, Hashable {
    let id: String
    let projectID: String?
    let directory: String?
    let parentID: String?
    let title: String
    let agent: String?
    let version: String?
    let time: SessionTime?
    let summary: SessionSummary?

    static func == (lhs: Session, rhs: Session) -> Bool {
        lhs.id == rhs.id
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    var displayTitle: String {
        title.isEmpty ? "Session \(id.prefix(8))" : title
    }

    var formattedDate: String {
        guard let created = time?.created else { return "" }
        let date = Date(timeIntervalSince1970: Double(created) / 1000)
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

struct CreateSessionPayload: Codable {
    let title: String?
    let agent: String?
}
