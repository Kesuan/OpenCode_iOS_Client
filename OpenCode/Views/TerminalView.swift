import SwiftUI

struct TerminalView: View {
    @State private var vm = TerminalViewModel()
    @FocusState private var inputFocused: Bool

    var body: some View {
        content
        .navigationTitle("Terminal")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if vm.isConnected {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        vm.disconnect()
                    } label: {
                        Label("Disconnect", systemImage: "power")
                    }
                        .tint(.red)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if showsInputBar {
                inputBar
            }
        }
        .task { await vm.connect() }
    }

    @ViewBuilder
    private var content: some View {
        if vm.isLoading {
            VStack {
                Spacer()
                ProgressView("Starting terminal...")
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemBackground))
        } else if let error = vm.error {
            VStack {
                Spacer()
                InlineErrorView(message: error) {
                    Task { await vm.connect() }
                }
                .padding()
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(.systemBackground))
        } else {
            scrollView
        }
    }

    private var scrollView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(vm.output.enumerated()), id: \.offset) { index, line in
                        Text(line)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.primary)
                            .textSelection(.enabled)
                            .id(index)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemBackground))
            .onChange(of: vm.output) { _, output in
                guard !output.isEmpty else { return }
                withAnimation(.easeOut(duration: 0.15)) {
                    proxy.scrollTo(output.count - 1, anchor: .bottom)
                }
            }
            .onTapGesture { inputFocused = false }
        }
    }

    private var inputBar: some View {
        GlassComposerContainer {
            HStack(spacing: 8) {
                TextField("Enter command", text: $vm.inputText)
                    .textFieldStyle(.plain)
                    .focused($inputFocused)
                    .font(.system(.body, design: .monospaced))
                    .submitLabel(.send)
                    .onSubmit {
                        if canSendCommand {
                            vm.sendCommand()
                        }
                    }
                    .disabled(!vm.isConnected)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .opencodeComposerFieldBackground(cornerRadius: 8)

                sendButton
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .opencodeComposerChrome()
    }

    @ViewBuilder
    private var sendButton: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            Button {
                vm.sendCommand()
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(canSendCommand ? Color.white : Color.secondary)
                    .frame(width: 36, height: 36)
                    .contentShape(Circle())
            }
            .glassEffect(canSendCommand ? Glass.regular.interactive().tint(.accentColor) : Glass.regular.interactive(), in: Circle())
            .disabled(!canSendCommand)
            .accessibilityLabel("Send Command")
        } else {
            legacySendButton
        }
        #else
        legacySendButton
        #endif
    }

    private var legacySendButton: some View {
        Button {
            vm.sendCommand()
        } label: {
            Image(systemName: "arrow.up.circle.fill")
                .font(.system(size: 28))
        }
        .buttonStyle(.plain)
        .foregroundStyle(canSendCommand ? Color.accentColor : Color.secondary)
        .frame(width: 36, height: 36)
        .disabled(!canSendCommand)
        .accessibilityLabel("Send Command")
    }

    private var showsInputBar: Bool {
        !vm.isLoading && vm.error == nil
    }

    private var canSendCommand: Bool {
        vm.isConnected && !vm.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

#Preview {
    NavigationStack { TerminalView() }
}
