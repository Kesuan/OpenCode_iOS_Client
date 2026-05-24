import SwiftUI

struct SessionListView: View {
    @State private var vm = SessionListViewModel()
    @State private var showNewSession = false
    @State private var newSessionTitle = ""
    @State private var selectedAgent: String?
    @Environment(AppState.self) private var appState

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    var body: some View {
        VStack(spacing: 0) {
            if !vm.projects.isEmpty {
                ProjectTabBar(
                    projects: vm.projects,
                    selectedID: vm.selectedProjectID,
                    onSelect: { vm.selectedProjectID = $0 }
                )
                Divider()
            }

            sessionList
        }
        .navigationTitle("Sessions")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showNewSession = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .refreshable {
            await vm.loadProjects()
            await vm.loadSessions()
        }
        .sheet(isPresented: $showNewSession) {
            newSessionSheet
        }
        .task {
            await vm.loadProjects()
            await vm.loadAgents()
            await vm.loadSessions()
        }
        .onChange(of: vm.selectedProjectID) { _, _ in
            Task { await vm.loadSessions() }
        }
    }

    private var sessionList: some View {
        List {
            if vm.isLoading && vm.sessions.isEmpty {
                Section {
                    HStack {
                        Spacer()
                        ProgressView()
                            .padding()
                        Spacer()
                    }
                }
            }

            if let error = vm.error {
                Section {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            if vm.filteredSessions.isEmpty && !vm.isLoading {
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "message")
                            .font(.system(size: 36))
                            .foregroundStyle(.secondary)
                        Text("No sessions")
                            .font(.headline)
                        Text(vm.projects.isEmpty ? "Connect to a server" : "Tap + to create a session")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 32)
                }
            }

            Section {
                ForEach(vm.filteredSessions) { session in
                    if isPad {
                        Button {
                            appState.selectedSessionID = session.id
                            appState.selectedSessionTitle = session.displayTitle
                        } label: {
                            SessionRowView(session: session)
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(
                            appState.selectedSessionID == session.id
                                ? Color.accentColor.opacity(0.12) : nil
                        )
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                Task { await vm.deleteSession(session) }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    } else {
                        NavigationLink {
                            ChatView(sessionID: session.id, title: session.displayTitle)
                        } label: {
                            SessionRowView(session: session)
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button(role: .destructive) {
                                Task { await vm.deleteSession(session) }
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
    }

    private var newSessionSheet: some View {
        NavigationStack {
            Form {
                Section("New Session") {
                    TextField("Title (optional)", text: $newSessionTitle)
                }

                agentSection

                Section {
                    Button("Create") {
                        let title = newSessionTitle.trimmingCharacters(in: .whitespaces)
                        Task {
                            await vm.createSession(title: title.isEmpty ? nil : title, agent: selectedAgent)
                            newSessionTitle = ""
                            selectedAgent = nil
                            showNewSession = false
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

    @ViewBuilder
    private func agentIcon(_ name: String) -> some View {
        let lower = name.lowercased()
        if lower.contains("plan") {
            Image(systemName: "map")
                .foregroundStyle(.blue)
        } else if lower.contains("build") {
            Image(systemName: "hammer")
                .foregroundStyle(.orange)
        } else if lower.contains("ask") {
            Image(systemName: "questionmark.circle")
                .foregroundStyle(.green)
        } else if lower.contains("docs") {
            Image(systemName: "doc.text")
                .foregroundStyle(.purple)
        } else {
            Image(systemName: "terminal")
                .foregroundStyle(.secondary)
        }
    }
}

private struct SessionRowView: View {
    let session: Session

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(session.displayTitle)
                    .font(.headline)
                    .lineLimit(1)
                HStack(spacing: 8) {
                    if let agent = session.agent {
                        Label(agent, systemImage: "terminal")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if !session.formattedDate.isEmpty {
                        Text(session.formattedDate)
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
    }
}