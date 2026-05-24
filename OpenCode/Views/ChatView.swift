import SwiftUI
import PhotosUI

struct ChatView: View {
    @State private var vm: ChatViewModel
    @State private var inputText = ""
    @FocusState private var inputFocused: Bool
    @State private var selectedPhotos: [PhotosPickerItem] = []
    @State private var attachedImages: [AttachedImage] = []
    @State private var showPhotoPicker = false

    init(sessionID: String, title: String) {
        _vm = State(initialValue: ChatViewModel(sessionID: sessionID, title: title))
    }

    var body: some View {
        VStack(spacing: 0) {
            connectionBanner
            scrollView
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
                        isSelected: { $0.id == vm.selectedModel },
                        onModelChange: { vm.setModel($0) }
                    )
                }

                if !vm.agents.isEmpty {
                    SimpleAgentPicker(
                        currentName: vm.selectedAgent ?? "Agent",
                        agentNames: vm.agents.map(\.name),
                        onSelect: { vm.selectedAgent = $0 }
                    )
                }

                if vm.isStreaming {
                    Button("Stop") {
                        Task { await vm.cancelStreaming() }
                    }
                    .tint(.red)
                    .font(.caption)
                }
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .task { await vm.connect() }
    }

    @ViewBuilder
    private var connectionBanner: some View {
        switch vm.connectionStatus {
        case .connected:
            EmptyView()
        case .connecting:
            HStack(spacing: 6) {
                ProgressView().scaleEffect(0.6)
                Text("Connecting...").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(Color.gray.opacity(0.15))
        case .reconnecting(let attempt):
            HStack(spacing: 6) {
                ProgressView().scaleEffect(0.6)
                Text("Reconnecting (\(attempt))...").font(.caption).foregroundStyle(.orange)
                Spacer()
            }
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(Color.orange.opacity(0.1))
        case .disconnected:
            HStack(spacing: 6) {
                Image(systemName: "wifi.slash").font(.caption).foregroundStyle(.red)
                Text("Disconnected").font(.caption).foregroundStyle(.red)
                Spacer()
            }
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(Color.red.opacity(0.08))
        }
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
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text(error)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Spacer()
                            Button("Retry") {
                                vm.error = nil
                                Task { await vm.loadMessages() }
                            }
                            .font(.caption)
                        }
                        .padding(10)
                        .background(Color.orange.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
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
            Divider()
            HStack(alignment: .bottom, spacing: 8) {
                photoButton
                TextField("Message", text: $inputText, axis: .vertical)
                    .textFieldStyle(.plain)
                    .focused($inputFocused)
                    .lineLimit(1...6)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color.gray.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 20))

                Button {
                    send()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle((inputText.trimmingCharacters(in: .whitespaces).isEmpty && attachedImages.isEmpty) ? .gray : .accentColor)
                }
                .disabled((inputText.trimmingCharacters(in: .whitespaces).isEmpty && attachedImages.isEmpty) || vm.isStreaming)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(.ultraThinMaterial)
    }

    private var photoButton: some View {
        PhotosPicker(selection: $selectedPhotos, matching: .images, photoLibrary: .shared()) {
            Image(systemName: "photo.on.rectangle")
                .font(.system(size: 20))
                .foregroundStyle(.secondary)
        }
        .onChange(of: selectedPhotos) { _, items in
            Task { await loadPhotos(items) }
        }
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
                            .clipShape(RoundedRectangle(cornerRadius: 8))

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
        .background(Color(.systemGray6))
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
