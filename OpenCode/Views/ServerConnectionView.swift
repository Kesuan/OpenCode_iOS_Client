import SwiftUI

struct ServerConnectionView: View {
    @State private var vm = ServerConnectionViewModel()
    @FocusState private var focusedField: Field?
    @Environment(AppState.self) private var appState

    enum Field {
        case url, username, password
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                header
                formFields
                statusSection
                connectButton
            }
            .frame(maxWidth: .infinity, alignment: .top)
            .padding(.horizontal, 16)
            .padding(.vertical, 32)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Connect to Server")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focusedField = nil }
            }
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Image(systemName: "network")
                .font(.system(size: 48))
                .foregroundStyle(.tint)
            Text("OpenCode")
                .font(.title.bold())
            Text("Connect to your OpenCode server")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
    }

    private var formFields: some View {
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Server URL").font(.caption).foregroundStyle(.secondary)
                TextField("http://192.0.2.10:4096", text: $vm.baseURL)
                    .textContentType(.URL)
                    .keyboardType(.URL)
                    .autocapitalization(.none)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .url)
                    .textFieldStyle(.roundedBorder)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text("Username").font(.caption).foregroundStyle(.secondary)
                TextField("opencode", text: $vm.username)
                    .textContentType(.username)
                    .autocapitalization(.none)
                    .autocorrectionDisabled()
                    .focused($focusedField, equals: .username)
                    .textFieldStyle(.roundedBorder)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 4) {
                Text("Password").font(.caption).foregroundStyle(.secondary)
                SecureField("Server password", text: $vm.password)
                    .textContentType(.password)
                    .focused($focusedField, equals: .password)
                    .textFieldStyle(.roundedBorder)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusSection: some View {
        Group {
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
                VStack(spacing: 4) {
                    Label("Connection Failed", systemImage: "xmark.circle.fill")
                        .foregroundStyle(.red)
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding()
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private var connectButton: some View {
        Button {
            focusedField = nil
            Task {
                await vm.connect()
                if vm.state == .connected {
                    let server = ServerConnection(
                        baseURL: vm.baseURL,
                        username: vm.username,
                        password: vm.password,
                        lastUsed: Date()
                    )
                    appState.addServer(server)
                    appState.isConnected = true
                }
            }
        } label: {
            if vm.state == .connecting {
                ProgressView()
                    .tint(.white)
                    .frame(maxWidth: .infinity)
            } else {
                Text("Connect")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
        }
        .disabled(!vm.canConnect || vm.state == .connecting)
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }
}
