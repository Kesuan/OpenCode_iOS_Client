import SwiftUI

struct SessionListView: View {
    @State private var vm = SessionListViewModel()
    @State private var showNewSession = false
    @State private var newSessionTitle = ""
    @State private var selectedAgent: String?
    @State private var newSessionProject: ProjectInfo?
    @State private var showAddProject = false
    @State private var showServerList = false
    @State private var pushedSession: Session?
    @Environment(AppState.self) private var appState

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        VStack(spacing: 0) {
            ServerTabBar(
                servers: appState.servers,
                activeServerID: appState.activeServerID,
                onSelect: { id in
                    Task { await switchToServer(id: id) }
                },
                onAdd: { showServerList = true }
            )

            sessionList
        }
        .navigationTitle("Sessions")
        .searchable(text: $vm.searchText, prompt: "Search Sessions")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    if let project = vm.selectedProject ?? vm.projects.first {
                        openNewSession(for: project)
                    } else {
                        showNewSession = true
                    }
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .refreshable {
            await reloadActiveServer()
        }
        .sheet(isPresented: $showNewSession) {
            newSessionSheet
        }
        .sheet(isPresented: $showAddProject) {
            if let server = appState.activeServer {
                AddProjectSheet(serverURL: server.normalizedURL)
            }
        }
        .sheet(isPresented: $showServerList) {
            ServerConnectionView()
        }
        .task {
            await ensureConnectedAndLoaded()
        }
        .onChange(of: appState.activeServerID) { _, _ in
            // A different server became active (e.g. user tapped another tab).
            // The view model needs to be reloaded; clear cached sessions first.
            vm.clearSessions()
            Task { await reloadActiveServer() }
        }
        .onChange(of: appState.newSessionRequest) { _, _ in
            if let project = vm.selectedProject ?? vm.projects.first {
                openNewSession(for: project)
            } else {
                showNewSession = true
            }
        }
        .onChange(of: appState.localProjects) { _, _ in
            // The Add Project sheet (or selection) mutated the local list.
            // Re-merge so the visible `ProjectSection`s reflect the current
            // additions / removals / reorders.
            Task { await reloadActiveServer() }
        }
        .navigationDestination(item: $pushedSession) { session in
            ChatView(sessionID: session.id, title: session.displayTitle)
        }
    }

    private var sessionList: some View {
        List {
            if vm.projects.isEmpty && !appState.servers.isEmpty {
                Section {
                    ContentUnavailableView {
                        Label("No Projects", systemImage: "folder")
                    } description: {
                        Text("This server has no projects yet. Add one or check the server connection.")
                    } actions: {
                        Button {
                            showAddProject = true
                        } label: {
                            Label("Add Project", systemImage: "plus")
                        }
                        .opencodeProminentActionStyle()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                }
            } else if appState.servers.isEmpty {
                Section {
                    ContentUnavailableView {
                        Label("No Server", systemImage: "server.rack")
                    } description: {
                        Text("Add an OpenCode server to get started.")
                    } actions: {
                        Button {
                            showServerList = true
                        } label: {
                            Label("Add Server", systemImage: "plus")
                        }
                        .opencodeProminentActionStyle()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                }
            } else {
                if let error = vm.error {
                    Section {
                        InlineErrorView(message: error) {
                            vm.error = nil
                            Task { await reloadActiveServer() }
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
                    }
                }

                Section {
                    ForEach(vm.projects) { project in
                        ProjectSection(
                            project: project,
                            sessions: vm.sessionsByProject[project.id] ?? [],
                            isExpanded: appState.isProjectExpanded(project.id),
                            isLoading: vm.loadingProjectIDs.contains(project.id),
                            onToggle: {
                                let willExpand = !appState.isProjectExpanded(project.id)
                                appState.setProjectExpanded(project.id, expanded: willExpand)
                                if willExpand {
                                    Task { await vm.loadSessions(for: project) }
                                }
                            },
                            onSelectSession: { session in
                                selectSession(session, in: project)
                            },
                            onNewSession: { openNewSession(for: project) }
                        )
                        .listRowInsets(EdgeInsets())
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color(.systemBackground))
                    }

                    Button {
                        showAddProject = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus.circle")
                            Text("Add Project")
                        }
                        .font(.subheadline)
                        .foregroundStyle(.tint)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowSeparator(.hidden)
                }
            }
        }
        .listStyle(.plain)
    }

    private var newSessionSheet: some View {
        NavigationStack {
            Form {
                Section("New Session") {
                    if let project = newSessionProject {
                        Label(projectDisplayName(project), systemImage: "folder")
                            .font(.subheadline)
                    }
                    TextField("Title (optional)", text: $newSessionTitle)
                }

                agentSection

                if let error = vm.error {
                    Section {
                        InlineErrorView(message: error)
                    }
                }

                Section {
                    Button("Create") {
                        let title = newSessionTitle.trimmingCharacters(in: .whitespaces)
                        Task {
                            if let session = await vm.createSession(title: title.isEmpty ? nil : title, agent: selectedAgent) {
                                if isPad, let project = newSessionProject {
                                    let sessions = vm.sessionsByProject[project.id] ?? []
                                    if !sessions.contains(where: { $0.id == session.id }) {
                                        selectSession(session, in: project)
                                    }
                                } else if let project = vm.projects.first {
                                    selectSession(session, in: project)
                                }
                                newSessionTitle = ""
                                selectedAgent = nil
                                newSessionProject = nil
                                showNewSession = false
                            }
                        }
                    }
                    .disabled(vm.isLoading)
                }
            }
            .navigationTitle("New Session")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        newSessionTitle = ""
                        selectedAgent = nil
                        newSessionProject = nil
                        showNewSession = false
                    }
                }
            }
        }
        .presentationDetents([.medium])
    }

    @ViewBuilder
    private var agentSection: some View {
        if !vm.agents.isEmpty {
            Section("Agent") {
                Picker("Agent", selection: $selectedAgent) {
                    Text("None").tag(nil as String?)
                    ForEach(vm.agents) { agent in
                        Text(agent.name).tag(agent.name as String?)
                    }
                }
            }
        }
    }

    // MARK: - Helpers

    private func selectSession(_ session: Session, in project: ProjectInfo) {
        vm.selectedProjectID = project.id
        if isPad {
            appState.selectedSessionID = session.id
            appState.selectedSessionTitle = session.displayTitle
        } else {
            // On iPhone, push the chat view via navigationDestination.
            pushedSession = session
        }
    }

    private func openNewSession(for project: ProjectInfo) {
        vm.selectedProjectID = project.id
        newSessionProject = project
        showNewSession = true
    }

    private func projectDisplayName(_ project: ProjectInfo) -> String {
        project.name ?? project.worktree.components(separatedBy: "/").last ?? project.worktree
    }

    @MainActor
    private func ensureConnectedAndLoaded() async {
        guard let server = appState.activeServer ?? appState.servers.first else { return }
        if appState.activeServerID == nil {
            appState.activeServerID = server.id
        }
        if !appState.isConnected {
            _ = await appState.connect(server)
        }
        await reloadActiveServer()
    }

    @MainActor
    private func reloadActiveServer() async {
        guard let server = appState.activeServer else { return }
        await vm.loadProjects(localWorktrees: appState.localWorktrees(for: server.normalizedURL))
        await vm.loadAgents()
        // Pre-load any project the user has previously expanded on this server.
        for project in vm.projects where appState.isProjectExpanded(project.id) {
            await vm.loadSessions(for: project)
        }
    }

    @MainActor
    private func switchToServer(id: String) async {
        guard let server = appState.servers.first(where: { $0.id == id }) else { return }
        if server.id == appState.activeServerID, appState.isConnected { return }
        let ok = await appState.switchServer(server)
        if ok {
            await reloadActiveServer()
        }
    }
}
