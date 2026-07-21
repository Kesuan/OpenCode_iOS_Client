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

    @ViewBuilder
    private func strip(icon: String, title: String, tint: Color, showsProgress: Bool) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            // iOS 26+: floating glass pill, matching Liquid Glass status banners
            HStack {
                Spacer(minLength: 0)
                stripLabel(icon: icon, title: title, tint: tint, showsProgress: showsProgress)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .glassEffect(.regular, in: Capsule())
                Spacer(minLength: 0)
            }
            .padding(.top, 4)
        } else {
            legacyStrip(icon: icon, title: title, tint: tint, showsProgress: showsProgress)
        }
        #else
        legacyStrip(icon: icon, title: title, tint: tint, showsProgress: showsProgress)
        #endif
    }

    private func stripLabel(icon: String, title: String, tint: Color, showsProgress: Bool) -> some View {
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
        }
    }

    private func legacyStrip(icon: String, title: String, tint: Color, showsProgress: Bool) -> some View {
        HStack(spacing: 8) {
            stripLabel(icon: icon, title: title, tint: tint, showsProgress: showsProgress)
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

    /// Style for pickers placed in a toolbar. On iOS 26+ the toolbar already
    /// renders items in glass, so applying another glass style would double up.
    @ViewBuilder
    func opencodeToolbarPickerStyle() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.controlSize(.small)
        } else {
            self.controlSize(.small)
                .buttonStyle(.bordered)
        }
        #else
        self.controlSize(.small)
            .buttonStyle(.bordered)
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

    /// Chrome behind a bottom composer bar. Floating (transparent) on iOS 26+,
    /// classic material bar with a hairline divider before that.
    @ViewBuilder
    func opencodeComposerChrome() -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self
        } else {
            self.background(.bar)
                .overlay(alignment: .top) { Divider() }
        }
        #else
        self.background(.bar)
            .overlay(alignment: .top) { Divider() }
        #endif
    }

    /// Background for a composer text field: glass capsule on iOS 26+,
    /// filled rounded rectangle before that.
    @ViewBuilder
    func opencodeComposerFieldBackground(cornerRadius: CGFloat = 20) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular, in: Capsule())
        } else {
            self.background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        #else
        self.background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        #endif
    }
}

/// Groups glass composer controls so iOS 26+ renders them as one unioned
/// Liquid Glass surface; a plain pass-through before that.
struct GlassComposerContainer<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            GlassEffectContainer(spacing: 8) {
                content
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}
