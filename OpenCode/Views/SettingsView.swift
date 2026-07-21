import SwiftUI

struct SettingsView: View {
    @Environment(AppState.self) private var appState
    @State private var vm: SettingsViewModel?
    @State private var showAdd = false

    var body: some View {
        Group {
            if let vm {
                settingsList(vm)
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if vm == nil {
                vm = SettingsViewModel(appState: appState)
            }
        }
        .sheet(isPresented: $showAdd) {
            addServerSheet
        }
    }

    private func settingsList(_ vm: SettingsViewModel) -> some View {
        List {
            connectionSection(vm)
            debugSection
            serversSection(vm)
            if appState.isConnected {
                modelsSection(vm)
            }
        }
    }

    private func connectionSection(_ vm: SettingsViewModel) -> some View {
        Section("Active Connection") {
            if appState.isConnected, let conn = appState.activeConnection {
                ServerConnectionInfoRow(
                    server: conn,
                    statusTitle: "Connected",
                    statusImage: "checkmark.circle.fill",
                    statusTint: .green
                )

                Button(role: .destructive) {
                    vm.disconnect()
                } label: {
                    Label("Disconnect", systemImage: "rectangle.portrait.and.arrow.right")
                }
            } else {
                Label("Not Connected", systemImage: "wifi.slash")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var debugSection: some View {
        Section("Debug") {
            Toggle(isOn: Binding(
                get: { DebugLogger.isEnabled },
                set: { DebugLogger.isEnabled = $0 }
            )) {
                Label("Streaming Trace", systemImage: "waveform.path.ecg")
            }
        }
    }

    private func serversSection(_ vm: SettingsViewModel) -> some View {
        Section("Saved Servers") {
            if vm.servers.isEmpty {
                Label("No Saved Servers", systemImage: "tray")
                    .foregroundStyle(.secondary)
            }

            if let error = vm.connectionError {
                InlineErrorView(message: error, retryTitle: "Dismiss") {
                    vm.connectionError = nil
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                .listRowSeparator(.hidden)
            }

            ForEach(vm.servers) { server in
                HStack(spacing: 12) {
                    ServerConnectionInfoRow(
                        server: server,
                        statusTitle: activeStatusTitle(for: server),
                        statusImage: activeStatusTitle(for: server) == nil ? nil : "checkmark.circle.fill",
                        statusTint: .green
                    )

                    Spacer()

                    if !appState.isConnected {
                        Button("Connect") {
                            Task { await vm.connect(server) }
                        }
                        .controlSize(.small)
                        .opencodeAccessoryControlStyle()
                        .disabled(vm.isConnecting)
                    }
                }
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) {
                        vm.delete(server)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }

            Button {
                vm.prepareAddServerForm()
                showAdd = true
            } label: {
                Label("Add Server", systemImage: "plus")
            }
        }
    }

    private func modelsSection(_ vm: SettingsViewModel) -> some View {
        Section("Models") {
            NavigationLink {
                ModelSettingsView(vm: vm)
            } label: {
                Label {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Enabled Models")
                            .font(.subheadline)
                        Text(modelsSummary(vm))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } icon: {
                    Image(systemName: "cpu")
                }
            }
        }
    }

    private var addServerSheet: some View {
        NavigationStack {
            Form {
                Section("New Server") {
                    TextField("IP Address", text: Binding(
                        get: { vm?.serverIP ?? "" },
                        set: { vm?.serverIP = $0 }
                    ))
                    .textContentType(.URL)
                    .keyboardType(.numbersAndPunctuation)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                    TextField("Port", text: Binding(
                        get: { vm?.serverPort ?? "4096" },
                        set: { vm?.serverPort = $0 }
                    ))
                    .textContentType(.URL)
                    .keyboardType(.numberPad)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                    TextField("Username", text: Binding(
                        get: { vm?.username ?? "opencode" },
                        set: { vm?.username = $0 }
                    ))
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()

                    SecureField("Password", text: Binding(
                        get: { vm?.password ?? "" },
                        set: { vm?.password = $0 }
                    ))
                    .textContentType(.password)
                }

                if let error = vm?.addServerError {
                    Section {
                        InlineErrorView(message: error, retryTitle: "Dismiss") {
                            vm?.addServerError = nil
                        }
                    }
                }
            }
            .navigationTitle("Add Server")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showAdd = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        if vm?.addCurrent() == true {
                            showAdd = false
                        }
                    }
                    .disabled(!(vm?.canAddServer ?? false))
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func activeStatusTitle(for server: ServerConnection) -> String? {
        guard appState.activeConnection?.normalizedURL == server.normalizedURL else { return nil }
        return "Connected"
    }

    private func modelsSummary(_ vm: SettingsViewModel) -> String {
        if vm.isLoadingModels {
            return "Loading..."
        }
        if vm.models.isEmpty {
            return "Configure model availability"
        }
        return "\(vm.models.count) available"
    }
}

private struct ModelSettingsView: View {
    let vm: SettingsViewModel

    var body: some View {
        List {
            if vm.models.isEmpty {
                if vm.isLoadingModels || !vm.didLoadModels {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("Loading models...")
                            .foregroundStyle(.secondary)
                    }
                } else {
                    ContentUnavailableView("No Models", systemImage: "cpu")
                        .frame(maxWidth: .infinity, minHeight: 240)
                        .listRowSeparator(.hidden)
                }
            } else {
                ForEach(vm.groupedModels.keys.sorted(), id: \.self) { provider in
                    Section(provider) {
                        ForEach(vm.groupedModels[provider] ?? []) { model in
                            Toggle(isOn: Binding(
                                get: { vm.isModelEnabled(model.id) },
                                set: { vm.toggleModel(model.id, enabled: $0) }
                            )) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(model.name)
                                        .font(.subheadline)
                                        .fontWeight(.medium)
                                        .lineLimit(1)

                                    Text(modelMetadata(model))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Models")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if vm.models.isEmpty {
                await vm.loadModels()
            }
        }
    }

    private func modelMetadata(_ model: ModelInfo) -> String {
        var parts: [String] = []
        if !model.variants.isEmpty {
            parts.append("\(model.variants.count) variants")
        }
        if let family = model.family, !family.isEmpty {
            parts.append(family)
        }
        if model.status != "available" {
            parts.append(model.status)
        }
        return parts.isEmpty ? model.providerID : parts.joined(separator: " / ")
    }
}

private struct ServerConnectionInfoRow: View {
    let server: ServerConnection
    var statusTitle: String?
    var statusImage: String?
    var statusTint: Color = .secondary

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: server.isSecure ? "lock.circle.fill" : "network")
                .font(.body)
                .foregroundStyle(server.isSecure ? .green : .secondary)
                .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(server.displayName)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .lineLimit(1)

                    if let statusTitle, let statusImage {
                        Label(statusTitle, systemImage: statusImage)
                            .font(.caption2)
                            .foregroundStyle(statusTint)
                    }
                }

                Text(server.normalizedURL)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(lastUsedDescription)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
    }

    private var lastUsedDescription: String {
        guard server.lastUsed > Date.distantPast.addingTimeInterval(1) else {
            return "Never used"
        }
        return "Last used \(server.lastUsed.formatted(date: .abbreviated, time: .shortened))"
    }

    private var accessibilityLabel: String {
        [server.displayName, server.normalizedURL, statusTitle, lastUsedDescription]
            .compactMap { $0 }
            .joined(separator: ", ")
    }
}
