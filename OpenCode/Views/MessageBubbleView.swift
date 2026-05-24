import SwiftUI

struct MessageBubbleView: View {
    let message: ChatMessage
    @State private var expandedToolOutput = Set<String>()

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if message.role == .user { Spacer(minLength: 0) }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 4) {
                if let images = message.images, !images.isEmpty {
                    imageGrid(images)
                }

                if !message.text.isEmpty {
                    Text(message.text)
                        .textSelection(.enabled)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(message.role == .user ? Color.accentColor : Color.gray.opacity(0.2))
                        .foregroundStyle(message.role == .user ? .white : .primary)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                }

                if let reasoning = message.reasoning, !reasoning.isEmpty {
                    ThinkingBlockView(text: reasoning)
                }

                if !message.toolCalls.isEmpty {
                    toolCallsView
                }

                metaLine
            }

            if message.role == .assistant { Spacer(minLength: 0) }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func imageGrid(_ images: [MessageImage]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 120))], spacing: 4) {
            ForEach(images) { img in
                AsyncImage(url: URL(string: img.url)) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                            .frame(height: 120)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    case .failure:
                        Image(systemName: "photo.badge.exclamationmark")
                            .foregroundStyle(.secondary)
                            .frame(height: 120)
                    case .empty:
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.gray.opacity(0.15))
                            .frame(height: 120)
                            .overlay(ProgressView().scaleEffect(0.5))
                    @unknown default:
                        EmptyView()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var toolCallsView: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(message.toolCalls) { call in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        switch call.status {
                        case .pending:
                            ProgressView().scaleEffect(0.5)
                            Text(call.name).font(.caption).foregroundStyle(.secondary)
                        case .running(let title):
                            ProgressView().scaleEffect(0.5)
                            Text(title ?? call.name).font(.caption).foregroundStyle(.secondary)
                        case .completed(_, let title):
                            Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(.green)
                            Text(title).font(.caption).fontWeight(.medium).foregroundStyle(.secondary)
                        case .failed(let error):
                            Image(systemName: "xmark.circle.fill").font(.caption).foregroundStyle(.red)
                            Text(error).font(.caption).foregroundStyle(.red)
                        }
                        Spacer()
                    }

                    if let output = call.output, !output.isEmpty {
                        let isExpanded = expandedToolOutput.contains(call.id)
                        Button {
                            withAnimation(.snappy) {
                                if isExpanded { expandedToolOutput.remove(call.id) }
                                else { expandedToolOutput.insert(call.id) }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                                    .font(.caption2)
                                Text(isExpanded ? "Hide output" : "Show output")
                                    .font(.caption)
                            }
                            .foregroundStyle(.tertiary)
                        }
                        .buttonStyle(.plain)

                        if isExpanded {
                            Text(output)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color.gray.opacity(0.15))
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private var metaLine: some View {
        HStack(spacing: 4) {
            Text(message.time, style: .time).font(.caption2).foregroundStyle(.tertiary)
            if let tokens = message.tokenInfo {
                Text("· \(tokens.input + tokens.output) tokens").font(.caption2).foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 4)
    }
}
