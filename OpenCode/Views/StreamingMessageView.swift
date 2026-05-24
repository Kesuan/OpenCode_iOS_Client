import SwiftUI

struct StreamingMessageView: View {
    let streaming: StreamingAssistantMessage

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                if !streaming.reasoning.isEmpty {
                    ThinkingBlockView(text: streaming.reasoning)
                }

                if !streaming.text.isEmpty {
                    Text(streaming.text)
                        .textSelection(.enabled)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color.gray.opacity(0.2))
                        .foregroundStyle(.primary)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                }

                if !streaming.displayToolCalls.isEmpty {
                    toolCallsView
                }

                if !streaming.isComplete {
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

            Spacer(minLength: 60)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var toolCallsView: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(streaming.displayToolCalls) { call in
                HStack(spacing: 4) {
                    switch call.status {
                    case .running:
                        Image(systemName: "arrow.triangle.swap")
                            .font(.caption)
                            .foregroundStyle(.blue)
                        Text(call.name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    case .completed(_, let title):
                        Image(systemName: "checkmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.green)
                        Text(title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    case .failed:
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(.red)
                        Text(call.name)
                            .font(.caption)
                            .foregroundStyle(.red)
                    case .pending:
                        ProgressView()
                            .scaleEffect(0.5)
                        Text(call.name)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(.horizontal, 4)
    }
}
