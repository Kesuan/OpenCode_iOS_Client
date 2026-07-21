import SwiftUI

struct ServerConnectionView: View {
    @State private var vm = ServerConnectionViewModel()
    @FocusState private var focusedField: Field?
    @Environment(AppState.self) private var appState
    @Environment(\.dismiss) private var dismiss

    enum Field {
        case ip, port, username, password
    }

    var body: some View {
        Form {
            Section {
                header
            }

            Section("Server") {
                formFields
            }

            if showsStatus {
                Section("Status") {
                    statusSection
                }
            }

            Section {
                connectButton
            }
        }
        .navigationTitle("Connect to Server")
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            }
        }
    }

    private var header: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text("OpenCode")
                    .font(.headline)
                Text("Connect to your OpenCode server")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: "network")
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28, height: 28)
        }
    }

    @ViewBuilder
    private var formFields: some View {
        TextField("IP Address", text: $vm.serverIP)
            .textContentType(.URL)
            .keyboardType(.numbersAndPunctuation)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focusedField, equals: .ip)

        TextField("Port", text: $vm.serverPort)
            .keyboardType(.numberPad)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focusedField, equals: .port)

        TextField("Username", text: $vm.username)
            .textContentType(.username)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .focused($focusedField, equals: .username)

        SecureField("Password", text: $vm.password)
            .textContentType(.password)
            .focused($focusedField, equals: .password)
    }

    @ViewBuilder
    private var statusSection: some View {
        switch vm.state {
        case .disconnected:
            EmptyView()
        case .connecting:
            HStack(spacing: 8) {
                ProgressView()
                Text("Connecting...")
                    .foregroundStyle(.secondary)
            }
        case .connected:
            Label("Connected", systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .failed(let message):
            InlineErrorView(message: message, retryTitle: "Try Again") {
                focusedField = nil
                Task { await connect() }
            }
        }
    }

    private var connectButton: some View {
        Button {
            focusedField = nil
            Task { await connect() }
        } label: {
            HStack {
                Spacer()
                if vm.state == .connecting {
                    ProgressView()
                    Text("Connecting...")
                } else {
                    Label("Connect", systemImage: "network")
                        .font(.headline)
                }
                Spacer()
            }
        }
        .disabled(!vm.canConnect || vm.state == .connecting)
        .opencodeProminentActionStyle()
        .controlSize(.large)
    }

    private var showsStatus: Bool {
        vm.state != .disconnected
    }

    @MainActor
    private func connect() async {
        await vm.connect()
        if vm.state == .connected {
            let server = ServerConnection(
                baseURL: vm.baseURL,
                username: vm.username,
                password: vm.password,
                lastUsed: Date()
            )
            appState.addServer(server)
            // Use AppState.connect so `activeServerID` and the persisted
            // active server id are also set, not just `isConnected`.
            _ = await appState.connect(server)
            dismiss()
        }
    }
}
