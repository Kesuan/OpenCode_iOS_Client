import SwiftUI

struct StreamingMessageView: View {
    let streaming: StreamingAssistantMessage
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                if !streaming.reasoning.isEmpty {
                    ThinkingBlockView(text: streaming.reasoning)
                }

                if !streaming.text.isEmpty {
                    Text(streaming.text)
                        .textSelection(.enabled)
                        .padding(.vertical, 4)
                        .foregroundStyle(.primary)
                }

                if let error = streaming.error, !error.isEmpty {
                    Label {
                        Text(error)
                            .font(.callout)
                            .foregroundStyle(.red)
                    } icon: {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.red)
                    }
                    .padding(.vertical, 4)
                }

                if !streaming.displayToolCalls.isEmpty {
                    toolCallsView
                }

                if !streaming.isComplete && (streaming.error?.isEmpty ?? true) {
                    HStack(spacing: 4) {
                        ProgressView()
                            .scaleEffect(0.7)
                        Text("Generating...")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 4)
                }
            }
            .frame(maxWidth: maxMessageWidth, alignment: .leading)

            Spacer(minLength: 48)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var toolCallsView: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(streaming.displayToolCalls) { call in
                ToolCallRow(name: call.name, status: call.status)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
        }
        .padding(.horizontal, 4)
    }

    private var maxMessageWidth: CGFloat? {
        horizontalSizeClass == .regular ? 720 : nil
    }
}
