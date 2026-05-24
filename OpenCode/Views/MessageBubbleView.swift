import SwiftUI

struct MessageBubbleView: View {
    let message: ChatMessage
    @State private var expandedToolOutput = Set<String>()
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if message.role == .user { Spacer(minLength: 48) }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 4) {
                if let images = message.images, !images.isEmpty {
                    imageGrid(images)
                }

                if !message.text.isEmpty {
                    messageText
                }

                if let reasoning = message.reasoning, !reasoning.isEmpty {
                    ThinkingBlockView(text: reasoning)
                }

                if !message.toolCalls.isEmpty {
                    toolCallsView
                }

                metaLine
            }
            .frame(maxWidth: maxMessageWidth, alignment: message.role == .user ? .trailing : .leading)

            if message.role == .assistant { Spacer(minLength: 48) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var messageText: some View {
        if message.role == .user {
            Text(message.text)
                .textSelection(.enabled)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.accentColor)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        } else {
            Text(message.text)
                .textSelection(.enabled)
                .padding(.vertical, 4)
                .foregroundStyle(.primary)
        }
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
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    case .failure:
                        Image(systemName: "photo.badge.exclamationmark")
                            .foregroundStyle(.secondary)
                            .frame(height: 120)
                    case .empty:
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(Color(.secondarySystemFill))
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
                VStack(alignment: .leading, spacing: 6) {
                    ToolCallRow(name: call.name, status: call.status)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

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
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(.secondarySystemBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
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

    private var maxMessageWidth: CGFloat? {
        horizontalSizeClass == .regular ? 720 : nil
    }
}
