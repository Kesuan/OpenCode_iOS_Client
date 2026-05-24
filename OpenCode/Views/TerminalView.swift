import SwiftUI

struct TerminalView: View {
    @State private var vm = TerminalViewModel()
    @FocusState private var inputFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if vm.isLoading {
                Spacer()
                ProgressView("Starting terminal...")
                Spacer()
            } else if let error = vm.error {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundStyle(.orange)
                    Text(error).font(.caption).foregroundStyle(.secondary)
                    Button("Retry") { Task { await vm.connect() } }
                        .buttonStyle(.bordered)
                }
                Spacer()
            } else {
                scrollView
                inputBar
            }
        }
        .navigationTitle("Terminal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if vm.isConnected {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Disconnect") { vm.disconnect() }
                        .font(.caption)
                        .tint(.red)
                }
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .task { await vm.connect() }
    }

    private var scrollView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(vm.output.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                            .id(line.hashValue)
                    }
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color.gray.opacity(0.15))
            .onChange(of: vm.output.count) { _, _ in
                if let last = vm.output.last {
                    withAnimation { proxy.scrollTo(last.hashValue, anchor: .bottom) }
                }
            }
            .onTapGesture { inputFocused = false }
        }
    }

    private var inputBar: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 8) {
                TextField("Enter command", text: $vm.inputText)
                    .textFieldStyle(.plain)
                    .focused($inputFocused)
                    .font(.system(.body, design: .monospaced))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.gray.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 8))

                Button("Send") {
                    vm.sendCommand()
                }
                .font(.caption)
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(vm.inputText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(.ultraThinMaterial)
    }
}

#Preview {
    NavigationStack { TerminalView() }
}
