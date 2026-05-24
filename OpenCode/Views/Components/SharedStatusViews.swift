import SwiftUI

struct ConnectionStatusStrip: View {
    let status: SSEConnectionStatus

    var body: some View {
        switch status {
        case .connected:
            EmptyView()
        case .connecting:
            strip(
                icon: "antenna.radiowaves.left.and.right",
                title: "Connecting...",
                tint: .secondary,
                showsProgress: true
            )
        case .reconnecting(let attempt):
            strip(
                icon: "arrow.clockwise",
                title: "Reconnecting (\(attempt))...",
                tint: .orange,
                showsProgress: true
            )
        case .disconnected:
            strip(
                icon: "wifi.slash",
                title: "Disconnected",
                tint: .red,
                showsProgress: false
            )
        }
    }

    private func strip(icon: String, title: String, tint: Color, showsProgress: Bool) -> some View {
        HStack(spacing: 8) {
            if showsProgress {
                ProgressView()
                    .scaleEffect(0.7)
            } else {
                Image(systemName: icon)
                    .font(.caption)
            }

            Text(title)
                .font(.caption)
                .foregroundStyle(tint)

            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(.secondarySystemBackground))
    }
}

struct InlineErrorView: View {
    let message: String
    var retryTitle = "Retry"
    var onRetry: (() -> Void)?

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)

            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 8)

            if let onRetry {
                Button(retryTitle, action: onRetry)
                    .font(.caption)
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
        }
        .padding(10)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct AccessoryPickerLabel: View {
    let title: String
    var subtitle: String?
    let systemImage: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.caption)

            Text(title)
                .font(.caption)
                .fontWeight(.medium)
                .lineLimit(1)

            if let subtitle {
                Text("/")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .foregroundStyle(.primary)
        .labelStyle(.titleAndIcon)
    }
}

struct ToolCallRow: View {
    let name: String
    let status: ToolCallStatus

    var body: some View {
        HStack(spacing: 6) {
            statusIcon

            Text(title)
                .font(.caption)
                .fontWeight(isComplete ? .medium : .regular)
                .foregroundStyle(statusTint)
                .lineLimit(1)

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var statusIcon: some View {
        switch status {
        case .pending:
            ProgressView()
                .scaleEffect(0.55)
                .frame(width: 16, height: 16)
        case .running:
            ProgressView()
                .scaleEffect(0.55)
                .frame(width: 16, height: 16)
        case .completed:
            Image(systemName: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
                .frame(width: 16, height: 16)
        case .failed:
            Image(systemName: "xmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.red)
                .frame(width: 16, height: 16)
        }
    }

    private var title: String {
        switch status {
        case .pending:
            name
        case .running(let title):
            title ?? name
        case .completed(_, let title):
            title
        case .failed(let error):
            error
        }
    }

    private var statusTint: Color {
        switch status {
        case .failed:
            .red
        default:
            .secondary
        }
    }

    private var isComplete: Bool {
        if case .completed = status { return true }
        return false
    }
}

extension View {
    @ViewBuilder
    func opencodeAccessoryControlStyle() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glass)
        } else {
            self.buttonStyle(.bordered)
        }
        #else
        self.buttonStyle(.bordered)
        #endif
    }

    @ViewBuilder
    func opencodeProminentActionStyle() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.buttonStyle(.glassProminent)
        } else {
            self.buttonStyle(.borderedProminent)
        }
        #else
        self.buttonStyle(.borderedProminent)
        #endif
    }
}
