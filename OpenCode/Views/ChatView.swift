import SwiftUI
import PhotosUI

struct ChatView: View {
    @State private var vm: ChatViewModel
    @State private var inputText = ""
    @FocusState private var inputFocused: Bool
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var attachedImages: [AttachedImage] = []

    init(sessionID: String, title: String) {
        _vm = State(initialValue: ChatViewModel(sessionID: sessionID, title: title))
    }

    var body: some View {
        VStack(spacing: 0) {
            connectionBanner
            scrollView
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            inputBar
        }
        .navigationTitle(vm.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !vm.filteredModels.isEmpty {
                    ModelPickerView(
                        currentModelName: vm.currentModelName,
                        currentVariantName: vm.currentVariantName,
                        hasVariants: !vm.availableVariants.isEmpty,
                        groupedModels: vm.groupedModelsByProvider,
                        sortedProviders: vm.sortedProviderNames,
                        isSelected: { vm.isSelectedModel($0) },
                        onModelChange: { vm.setModel($0) }
                    )
                }

                if !vm.availableVariants.isEmpty {
                    VariantPickerView(
                        currentVariant: vm.currentVariantName,
                        variants: vm.availableVariants,
                        onVariantChange: { vm.setVariant($0) }
                    )
                }

                if !vm.agents.isEmpty {
                    SimpleAgentPicker(
                        currentName: vm.selectedAgent ?? "Agent",
                        agentNames: vm.agents.map(\.name),
                        onSelect: { vm.selectedAgent = $0 }
                    )
                }

            }
        }
        .task { await vm.connect() }
    }

    @ViewBuilder
    private var connectionBanner: some View {
        ConnectionStatusStrip(status: vm.connectionStatus)
    }

    private var scrollView: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    if vm.canLoadMore && !vm.messages.isEmpty {
                        Button {
                            Task { await vm.loadMoreMessages() }
                        } label: {
                            HStack {
                                if vm.isLoadingMore {
                                    ProgressView().scaleEffect(0.7)
                                }
                                Text("Load more")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 8)
                        }
                    }

                    if vm.isLoading && vm.messages.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView().padding()
                            Spacer()
                        }
                    }

                    if let error = vm.error {
                        InlineErrorView(message: error) {
                            vm.error = nil
                            Task { await vm.loadMessages() }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                    }

                    ForEach(vm.messages) { message in
                        MessageBubbleView(message: message)
                            .id(message.id)
                    }

                    if let streaming = vm.streamingMessage {
                        StreamingMessageView(streaming: streaming)
                            .id("streaming")
                    }
                }
            }
            .refreshable {
                await vm.loadMessages()
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: vm.messages.count) { _, _ in
                scrollToLast(proxy)
            }
            .onChange(of: vm.streamingMessage?.text.count) { _, _ in
                withAnimation { proxy.scrollTo("streaming", anchor: .bottom) }
            }
            .onTapGesture { inputFocused = false }
        }
    }

    private func scrollToLast(_ proxy: ScrollViewProxy) {
        if let last = vm.messages.last {
            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
        }
    }

    private var inputBar: some View {
        VStack(spacing: 0) {
            if !attachedImages.isEmpty {
                imageAttachmentStrip
            }

            GlassComposerContainer {
                HStack(alignment: .bottom, spacing: 8) {
                    photoButton

                    TextField("Message", text: $inputText, axis: .vertical)
                        .textFieldStyle(.plain)
                        .focused($inputFocused)
                        .lineLimit(1...6)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .opencodeComposerFieldBackground()

                    composerActionButton
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .opencodeComposerChrome()
    }

    @ViewBuilder
    private var photoButton: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            photoPickerLabel
                .frame(width: 36, height: 36)
                .glassEffect(.regular.interactive(), in: Circle())
        } else {
            photoPickerLabel
                .frame(width: 32, height: 32)
        }
        #else
        photoPickerLabel
            .frame(width: 32, height: 32)
        #endif
    }

    private var photoPickerLabel: some View {
        PhotosPicker(selection: $selectedPhotos, matching: .images, photoLibrary: .shared()) {
            Image(systemName: "photo.on.rectangle")
                .font(.system(size: 20))
                .foregroundStyle(.secondary)
                .contentShape(Circle())
        }
        .onChange(of: selectedPhotos) { _, items in
            Task { await loadPhotos(items) }
        }
    }

    @ViewBuilder
    private var composerActionButton: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            glassComposerActionButton
        } else {
            legacyComposerActionButton
        }
        #else
        legacyComposerActionButton
        #endif
    }

    #if compiler(>=6.2)
    @available(iOS 26.0, *)
    private var glassComposerActionButton: some View {
        Button {
            if vm.isStreaming {
                Task { await vm.cancelStreaming() }
            } else {
                send()
            }
        } label: {
            Image(systemName: vm.isStreaming ? "stop.fill" : "arrow.up")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(glassActionTint == nil ? Color.secondary : Color.white)
                .frame(width: 36, height: 36)
                .contentShape(Circle())
                .contentTransition(.symbolEffect(.replace))
        }
        .glassEffect(glassActionGlass, in: Circle())
        .disabled(!vm.isStreaming && !canSend)
        .accessibilityLabel(vm.isStreaming ? "Stop" : "Send")
    }

    @available(iOS 26.0, *)
    private var glassActionTint: Color? {
        vm.isStreaming ? .red : (canSend ? .accentColor : nil)
    }

    @available(iOS 26.0, *)
    private var glassActionGlass: Glass {
        let base = Glass.regular.interactive()
        if let tint = glassActionTint {
            return base.tint(tint)
        }
        return base
    }
    #endif

    private var legacyComposerActionButton: some View {
        Button {
            if vm.isStreaming {
                Task { await vm.cancelStreaming() }
            } else {
                send()
            }
        } label: {
            Image(systemName: vm.isStreaming ? "stop.circle.fill" : "arrow.up.circle.fill")
                .font(.system(size: 30))
                .foregroundStyle(vm.isStreaming ? .red : (canSend ? .accentColor : .gray))
                .frame(width: 32, height: 32)
                .contentShape(Circle())
                .contentTransition(.symbolEffect(.replace))
        }
        .disabled(!vm.isStreaming && !canSend)
        .accessibilityLabel(vm.isStreaming ? "Stop" : "Send")
    }

    private var imageAttachmentStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(attachedImages) { img in
                    ZStack(alignment: .topTrailing) {
                        Image(uiImage: img.image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 60, height: 60)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                        Button {
                            attachedImages.removeAll { $0.id == img.id }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.white)
                                .background(Circle().fill(.black.opacity(0.5)))
                        }
                        .offset(x: 4, y: -4)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
    }

    private func loadPhotos(_ items: [PhotosPickerItem]) async {
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                attachedImages.append(AttachedImage(id: UUID().uuidString, image: image, data: data, mime: "image/jpeg"))
            }
        }
        selectedPhotos = []
    }

    private func send() {
        let text = inputText
        let images = attachedImages.map { AttachedImageSend(data: $0.data, mime: $0.mime) }
        inputText = ""
        attachedImages = []
        Task { await vm.sendMessage(text, images: images) }
    }

    private var canSend: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !attachedImages.isEmpty
    }
}

private struct AttachedImage: Identifiable {
    let id: String
    let image: UIImage
    let data: Data
    let mime: String
}

struct AttachedImageSend {
    let data: Data
    let mime: String
}
