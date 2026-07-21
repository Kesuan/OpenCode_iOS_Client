import SwiftUI

@Observable
final class SessionListViewModel {
    var sessionsByProject: [String: [Session]] = [:]
    var loadingProjectIDs: Set<String> = []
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

    /// Flat list of every loaded session across all projects, filtered and
    /// sorted for the search experience.
    var allLoadedSessions: [Session] {
        sessionsByProject.values
            .flatMap { $0 }
            .filter { session in
                session.parentID == nil && session.time?.archived == nil
            }
            .sorted { lhs, rhs in
                let l = lhs.time?.updated ?? lhs.time?.created ?? 0
                let r = rhs.time?.updated ?? rhs.time?.created ?? 0
                return l > r
            }
    }

    var filteredSessions: [Session] {
        let visibleSessions = allLoadedSessions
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
    func loadProjects(localWorktrees: [String] = []) async {
        do {
            let fetched = try await api.fetchProjects()
            // The visible project list should match the user's curated local list.
            // Fetch server metadata to enrich server-known worktrees, then compose
            // the visible list from `localWorktrees` so order and membership are
            // controlled by the Add Project sheet.
            var serverByWorktree: [String: ProjectInfo] = [:]
            for project in fetched {
                guard serverByWorktree[project.worktree] == nil else { continue }
                serverByWorktree[project.worktree] = project
            }
            var deduped: [ProjectInfo] = []
            var seen = Set<String>()
            for worktree in localWorktrees {
                guard !seen.contains(worktree) else { continue }
                let project = serverByWorktree[worktree] ?? ProjectInfo(
                    id: "local-\(worktree)",
                    worktree: worktree,
                    name: nil
                )
                deduped.append(project)
                seen.insert(worktree)
            }
            projects = deduped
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

    /// Load sessions for a single project. Safe to call repeatedly – already
    /// loaded projects and in-flight loads are short-circuited.
    @MainActor
    func loadSessions(for project: ProjectInfo) async {
        if sessionsByProject[project.id] != nil { return }
        if loadingProjectIDs.contains(project.id) { return }

        loadingProjectIDs.insert(project.id)
        defer { loadingProjectIDs.remove(project.id) }

        do {
            let sessions = try await api.listSessions(directory: project.worktree)
            sessionsByProject[project.id] = sessions
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Convenience used by the search experience to force-load every known
    /// project so `filteredSessions` can be computed without lazy gaps.
    @MainActor
    func loadAllSessions() async {
        for project in projects {
            await loadSessions(for: project)
        }
    }

    /// Drop every cached session. Called when switching servers.
    @MainActor
    func clearSessions() {
        sessionsByProject = [:]
        loadingProjectIDs = []
    }

    @MainActor
    func createSession(title: String? = nil, agent: String? = nil) async -> Session? {
        let project = selectedProject
        isLoading = true
        error = nil
        do {
            let session = try await api.createSession(title: title, agent: agent)
            isLoading = false
            if let project {
                var list = sessionsByProject[project.id] ?? []
                list.insert(session, at: 0)
                sessionsByProject[project.id] = list
            }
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
            for (projectID, var list) in sessionsByProject {
                list.removeAll { $0.id == session.id }
                sessionsByProject[projectID] = list
            }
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
