import SwiftUI

@Observable
final class SessionListViewModel {
    var sessions: [Session] = []
    var projects: [ProjectInfo] = []
    var selectedProjectID: String?
    var agents: [AgentInfo] = []
    var isLoading = false
    var error: String?
    var showNewSession = false
    var searchText = ""

    private let api: APIClient

    init(api: APIClient = .shared) {
        self.api = api
    }

    var selectedProject: ProjectInfo? {
        guard let id = selectedProjectID else { return nil }
        return projects.first { $0.id == id }
    }

    var filteredSessions: [Session] {
        let visibleSessions = sessions.filter { session in
            session.parentID == nil && session.time?.archived == nil
        }

        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return visibleSessions }

        return visibleSessions.filter { session in
            [
                session.displayTitle,
                session.agent ?? "",
                session.formattedDate,
                session.directory ?? "",
                session.version ?? ""
            ]
            .contains { $0.lowercased().contains(query) }
        }
    }

    var agentNames: [String] {
        agents.map(\.name)
    }

    @MainActor
    func loadProjects() async {
        do {
            projects = try await api.fetchProjects()
            if selectedProjectID == nil {
                selectedProjectID = projects.first?.id
            }
        } catch {
            // non-critical
        }
    }

    @MainActor
    func loadAgents() async {
        do {
            agents = try await api.listAgents()
        } catch {
            // non-critical
        }
    }

    @MainActor
    func loadSessions(for project: ProjectInfo? = nil) async {
        isLoading = true
        error = nil
        do {
            let directory = project?.worktree ?? selectedProject?.worktree
            sessions = try await api.listSessions(directory: directory)
        } catch {
            self.error = error.localizedDescription
        }
        isLoading = false
    }

    @MainActor
    func createSession(title: String? = nil, agent: String? = nil) async -> Session? {
        isLoading = true
        error = nil
        do {
            let session = try await api.createSession(title: title, agent: agent)
            sessions.insert(session, at: 0)
            isLoading = false
            return session
        } catch {
            self.error = error.localizedDescription
            isLoading = false
            return nil
        }
    }

    @MainActor
    func deleteSession(_ session: Session) async {
        error = nil
        do {
            try await api.deleteSession(id: session.id)
            sessions.removeAll { $0.id == session.id }
        } catch {
            self.error = error.localizedDescription
        }
    }

    func projectColor(for projectID: String) -> Color {
        let colors: [Color] = [.pink, .mint, .orange, .purple, .cyan, .green]
        let hash = abs(projectID.hashValue)
        return colors[hash % colors.count]
    }
}
