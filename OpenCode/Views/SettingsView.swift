import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var vm: SettingsViewModel?
    @State private var showAdd = false

    var body: some View {
        List {
            if let vm {
                connectionSection(vm)
                serversSection(vm)
                if appState.isConnected {
                    modelsSection(vm)
                }
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { vm = SettingsViewModel(appState: appState) }
        .sheet(isPresented: $showAdd) {
            addServerSheet
        }
    }

    private func connectionSection(_ vm: SettingsViewModel) -> some View {
        Section("Active Connection") {
            if appState.isConnected, let conn = appState.activeConnection {
                HStack {
                    Circle().fill(.green).frame(width: 10, height: 10)
                    Text(conn.displayName).font(.subheadline)
                }
                Button("Disconnect", role: .destructive) {
                    vm.disconnect()
                }
            } else {
                Text("Not connected")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func serversSection(_ vm: SettingsViewModel) -> some View {
        Section("Saved Servers") {
            if vm.servers.isEmpty {
                Text("No saved servers").foregroundStyle(.secondary)
            }
            ForEach(vm.servers) { server in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(server.displayName).font(.subheadline).fontWeight(.medium)
                        Text(server.normalizedURL).font(.caption).foregroundStyle(.tertiary)
                    }
                    Spacer()
                    if !appState.isConnected {
                        Button("Connect") {
                            Task { await vm.connect(server) }
                        }
                        .font(.caption)
                        .disabled(vm.isConnecting)
                    }
                }
                .swipeActions(edge: .trailing) {
                    Button("Delete", role: .destructive) { vm.delete(server) }
                }
            }

            Button {
                showAdd = true
            } label: {
                Label("Add Server", systemImage: "plus")
            }
        }
    }

    private func modelsSection(_ vm: SettingsViewModel) -> some View {
        Section("Models") {
            if vm.models.isEmpty {
                HStack {
                    ProgressView().scaleEffect(0.8)
                    Text("Loading models...")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .task { await vm.loadModels() }
            } else {
                ForEach(vm.groupedModels.keys.sorted(), id: \.self) { provider in
                    Section(header: Text(provider).foregroundStyle(.secondary)) {
                        ForEach(vm.groupedModels[provider] ?? []) { model in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(model.name)
                                        .font(.subheadline)
                                        .fontWeight(.medium)
                                    if !model.variants.isEmpty {
                                        Text("\(model.variants.count) variants")
                                            .font(.caption)
                                            .foregroundStyle(.tertiary)
                                    }
                                }

                                Spacer()

                                Toggle("", isOn: Binding(
                                    get: { vm.isModelEnabled(model.id) },
                                    set: { vm.toggleModel(model.id, enabled: $0) }
                                ))
                                .labelsHidden()
                            }
                        }
                    }
                }
            }
        }
    }

    private var addServerSheet: some View {
        NavigationStack {
            Form {
                Section("New Server") {
                    TextField("URL", text: Binding(
                        get: { vm?.baseURL ?? "" },
                        set: { vm?.baseURL = $0 }
                    ))
                    .autocapitalization(.none)
                    .keyboardType(.URL)
                    TextField("Username", text: Binding(
                        get: { vm?.username ?? "opencode" },
                        set: { vm?.username = $0 }
                    ))
                    .autocapitalization(.none)
                    SecureField("Password", text: Binding(
                        get: { vm?.password ?? "" },
                        set: { vm?.password = $0 }
                    ))
                }
                if let error = vm?.connectionError {
                    Section { Text(error).foregroundStyle(.red).font(.caption) }
                }
                Section {
                    Button("Add") {
                        vm?.addCurrent()
                        showAdd = false
                    }
                    .disabled((vm?.baseURL ?? "").isEmpty)
                }
            }
            .navigationTitle("Add Server")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showAdd = false }
                }
            }
        }
        .presentationDetents([.medium])
    }
}