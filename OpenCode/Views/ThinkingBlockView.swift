import SwiftUI

struct ThinkingBlockView: View {
    let text: String
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                withAnimation(.snappy) { expanded.toggle() }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "brain")
                        .font(.caption)
                    Text("Thinking")
                        .font(.caption)
                        .fontWeight(.medium)
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)

            if expanded {
                Text(text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .padding(8)
                    .background(Color.gray.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        .padding(.horizontal, 4)
    }
}

extension View {
    func thinkingStyle() -> some View {
        environment(\.thinkingExpanded, false)
    }
}

private struct ThinkingExpandedKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var thinkingExpanded: Bool {
        get { self[ThinkingExpandedKey.self] }
        set { self[ThinkingExpandedKey.self] = newValue }
    }
}
