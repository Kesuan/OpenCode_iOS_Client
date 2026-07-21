import SwiftUI

struct AddProjectSheet: View {
    /// The server this sheet is editing. The local project list is keyed by
    /// the server's `normalizedURL`.
    let serverURL: String

    @State private var path: String = ""
    @State private var serverProjects: [ProjectInfo] = []
    @State private var isLoadingServer = false
    @State private var serverError: String?
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState

    private var trimmed: String {
        path.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var localWorktrees: [String] {
        appState.localWorktrees(for: serverURL)
    }

    private var existingWorktrees: Set<String> {
        Set(localWorktrees).union(Set(serverProjects.map(\.worktree)))
    }

    var body: some View {
        NavigationStack {
            Form {
                serverSection
                manualSection
                localSection
            }
            .navigationTitle("Add Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    EditButton()
                        .disabled(localWorktrees.count < 2)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .task {
            await loadServerProjects()
        }
    }

    @ViewBuilder
    private var serverSection: some View {
        Section {
            if isLoadingServer {
                HStack {
                    Spacer()
                    ProgressView()
                        .padding(.vertical, 4)
                    Spacer()
                }
            } else if let serverError {
                Text(serverError)
                    .font(.caption)
                    .foregroundStyle(.red)
            } else if serverProjects.isEmpty {
                Text("No more projects on the server.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(serverProjects) { project in
                    ServerProjectRow(
                        project: project,
                        onAdd: { addFromServer(project) }
                    )
                }
            }
        } header: {
            HStack {
                Text("From server")
                Spacer()
                if isLoadingServer {
                    ProgressView()
                        .scaleEffect(0.7)
                } else {
                    Button {
                        Task { await loadServerProjects(force: true) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.tint)
                }
            }
        } footer: {
            Text("Projects the server already knows about. Tap + to add them to this device's list.")
        }
    }

    @ViewBuilder
    private var manualSection: some View {
        Section {
            TextField("/path/to/project", text: $path)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .submitLabel(.done)
                .onSubmit(submitManual)
        } header: {
            Text("Manual path")
        } footer: {
            if !trimmed.isEmpty, existingWorktrees.contains(trimmed) {
                Text("This path is already in the list.")
                    .foregroundStyle(.secondary)
            } else {
                Text("Enter the absolute path of a directory you've previously opened in OpenCode.")
            }
        }

        if !trimmed.isEmpty, !existingWorktrees.contains(trimmed) {
            Section {
                Button {
                    submitManual()
                } label: {
                    Label("Add \"\(trimmed)\"", systemImage: "plus.circle.fill")
                }
            }
        }
    }

    @ViewBuilder
    private var localSection: some View {
        Section {
            if localWorktrees.isEmpty {
                Text("No local projects yet.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(localWorktrees, id: \.self) { worktree in
                    LocalProjectRow(
                        worktree: worktree,
                        onRemove: { removeLocal(worktree) }
                    )
                }
                .onMove(perform: moveLocal)
            }
        } header: {
            HStack {
                Text("Local projects")
                Spacer()
                Text("\(localWorktrees.count)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        } footer: {
            Text("Drag to reorder. Swipe left to remove. The order here is the order shown in the project list.")
        }
    }

    // MARK: - Actions

    private func submitManual() {
        guard !trimmed.isEmpty, !existingWorktrees.contains(trimmed) else { return }
        addLocal(trimmed)
        path = ""
    }

    private func addFromServer(_ project: ProjectInfo) {
        addLocal(project.worktree)
    }

    private func addLocal(_ worktree: String) {
        appState.addLocalProject(serverURL: serverURL, worktree: worktree)
        // Drop the just-added project from the "From server" suggestions.
        serverProjects.removeAll { $0.worktree == worktree }
    }

    private func removeLocal(_ worktree: String) {
        appState.removeLocalProject(serverURL: serverURL, worktree: worktree)
        // If the server still reports it, put it back into the suggestions.
        if let recovered = serverProjects.first(where: { $0.worktree == worktree }) {
            serverProjects.append(recovered)
        } else {
            // Re-fetch to repopulate in case it was missing from the snapshot.
            Task { await loadServerProjects(force: true) }
        }
    }

    private func moveLocal(from source: IndexSet, to destination: Int) {
        var list = localWorktrees
        list.move(fromOffsets: source, toOffset: destination)
        appState.setLocalWorktrees(serverURL: serverURL, worktrees: list)
    }

    private func loadServerProjects(force: Bool = false) async {
        if isLoadingServer, !force { return }
        isLoadingServer = true
        serverError = nil
        defer { isLoadingServer = false }
        do {
            let fetched = try await APIClient.shared.fetchProjects()
            // Only suggest projects the user hasn't added yet.
            let added = Set(localWorktrees)
            serverProjects = fetched
                .filter { !added.contains($0.worktree) }
                .reduce(into: [ProjectInfo]()) { acc, project in
                    // Deduplicate by worktree (the server can return duplicates).
                    if !acc.contains(where: { $0.worktree == project.worktree }) {
                        acc.append(project)
                    }
                }
        } catch {
            serverError = error.localizedDescription
        }
    }
}

private struct ServerProjectRow: View {
    let project: ProjectInfo
    let onAdd: () -> Void

    private var displayName: String {
        project.name ?? project.worktree.components(separatedBy: "/").last ?? project.worktree
    }

    var body: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(colorForProject(project.id))
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text(displayName)
                    .font(.body)
                Text(project.worktree)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Button(action: onAdd) {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(.tint)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add \(displayName)")
        }
    }
}

private struct LocalProjectRow: View {
    let worktree: String
    let onRemove: () -> Void

    private var displayName: String {
        worktree.components(separatedBy: "/").last ?? worktree
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder")
                .foregroundStyle(.tertiary)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(displayName)
                    .font(.body)
                Text(worktree)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
            Button(role: .destructive, action: onRemove) {
                Label("Remove", systemImage: "trash")
            }
        }
    }
}

struct ProjectTabBar: View {
    let projects: [ProjectInfo]
    let selectedID: String?
    let onSelect: (String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(projects) { project in
                    ProjectTab(
                        project: project,
                        isSelected: project.id == selectedID,
                        onTap: { onSelect(project.id) }
                    )
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 8)
        .background(.bar)
    }
}

struct ProjectTab: View {
    let project: ProjectInfo
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Circle()
                    .fill(projectColor)
                    .frame(width: 10, height: 10)

                Text(displayName)
                    .font(.subheadline)
                    .fontWeight(isSelected ? .semibold : .regular)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(isSelected ? Color(.secondarySystemBackground) : Color(.tertiarySystemBackground))
            .clipShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private var displayName: String {
        projectDisplayName(project)
    }

    private var projectColor: Color {
        colorForProject(project.id)
    }
}

private func projectDisplayName(_ project: ProjectInfo) -> String {
    if let name = project.name, !name.isEmpty {
        return name
    }
    if let last = project.worktree
        .components(separatedBy: "/")
        .last(where: { !$0.isEmpty })
    {
        return last
    }
    // Server returns worktree="/" for the fallback "global" project when
    // the user launched OpenCode outside a git repo. Give it a readable
    // label instead of an empty string.
    if project.id == "global" {
        return "Global"
    }
    return project.worktree.isEmpty ? "Untitled" : project.worktree
}

private func colorForProject(_ projectID: String) -> Color {
    let colors: [Color] = [.pink, .mint, .orange, .purple, .cyan, .green]
    let hash = abs(projectID.hashValue)
    return colors[hash % colors.count]
}

// MARK: - Server tabs

struct ServerTabBar: View {
    let servers: [ServerConnection]
    let activeServerID: String?
    let onSelect: (String) -> Void
    let onAdd: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(servers) { server in
                    ServerTab(
                        server: server,
                        isActive: server.id == activeServerID,
                        onTap: { onSelect(server.id) }
                    )
                }

                Button(action: onAdd) {
                    Image(systemName: "plus")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color(.tertiarySystemBackground))
                        .clipShape(Capsule(style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add server")
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 8)
        .background(.bar)
    }
}

struct ServerTab: View {
    let server: ServerConnection
    let isActive: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 6) {
                Image(systemName: "desktopcomputer")
                    .font(.caption)
                    .foregroundStyle(isActive ? Color.accentColor : .secondary)
                Text(server.displayName)
                    .font(.subheadline)
                    .fontWeight(isActive ? .semibold : .regular)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(isActive ? Color.accentColor.opacity(0.15) : Color(.tertiarySystemBackground))
            .clipShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Project section

struct ProjectSection: View {
    let project: ProjectInfo
    let sessions: [Session]
    let isExpanded: Bool
    let isLoading: Bool
    let onToggle: () -> Void
    let onSelectSession: (Session) -> Void
    let onNewSession: (() -> Void)?

    private var displayName: String {
        projectDisplayName(project)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onToggle) {
                HStack(spacing: 10) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12)

                    Circle()
                        .fill(colorForProject(project.id))
                        .frame(width: 10, height: 10)

                    Text(displayName)
                        .font(.headline)
                        .lineLimit(1)

                    Spacer()

                    if isLoading {
                        ProgressView()
                            .scaleEffect(0.75)
                    } else if !sessions.isEmpty {
                        Text("\(sessions.count)")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Color(.tertiarySystemBackground))
                            .clipShape(Capsule(style: .continuous))
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isExpanded {
                Divider()
                    .padding(.leading, 38)

                if sessions.isEmpty {
                    if isLoading {
                        HStack {
                            Spacer()
                            ProgressView()
                                .padding(.vertical, 12)
                            Spacer()
                        }
                    } else {
                        HStack {
                            Spacer()
                            Text("No sessions")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                                .padding(.vertical, 12)
                            Spacer()
                        }
                    }
                } else {
                    ForEach(sessions) { session in
                        SessionListRow(session: session)
                            .contentShape(Rectangle())
                            .onTapGesture { onSelectSession(session) }
                    }

                    if let onNewSession {
                        Button(action: onNewSession) {
                            HStack(spacing: 6) {
                                Image(systemName: "plus.bubble")
                                Text("New session")
                            }
                            .font(.caption)
                            .foregroundStyle(.tint)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }
}

struct SessionListRow: View {
    let session: Session
    let isSelected: Bool

    init(session: Session, isSelected: Bool = false) {
        self.session = session
        self.isSelected = isSelected
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bubble.left.and.bubble.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 3) {
                Text(session.displayTitle)
                    .font(.subheadline)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    if let agent = session.agent {
                        Label(agent, systemImage: "terminal")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    if !session.formattedDate.isEmpty {
                        Text(session.formattedDate)
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(isSelected ? Color.accentColor.opacity(0.08) : Color.clear)
    }
}
