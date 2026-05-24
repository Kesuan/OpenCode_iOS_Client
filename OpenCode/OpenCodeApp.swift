import SwiftUI

@main
struct OpenCodeApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appState)
        }
    }
}

private struct ContentView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        Group {
            if UIDevice.current.userInterfaceIdiom == .pad {
                iPadLayout
            } else {
                phoneLayout
            }
        }
        .task { await appState.connectPrevious() }
    }

    // MARK: - iPad Layout

    private var iPadLayout: some View {
        NavigationSplitView {
            sidebarContent
                .navigationTitle("OpenCode")
        } content: {
            sessionListContent
                .navigationTitle("Sessions")
        } detail: {
            detailContent
        }
    }

    @ViewBuilder
    private var sidebarContent: some View {
        List {
            Section("Server") {
                if appState.isConnected, let conn = appState.activeConnection {
                    HStack {
                        Circle().fill(.green).frame(width: 8, height: 8)
                        Text(conn.displayName).font(.subheadline)
                    }
                    Button("Disconnect", role: .destructive) {
                        appState.disconnect()
                    }
                    .font(.caption)
                } else {
                    NavigationLink(value: NavDestination.settings) {
                        Label("Connect", systemImage: "network")
                    }
                }
            }

            Section("Tools") {
                NavigationLink(value: NavDestination.files) {
                    Label("Files", systemImage: "folder")
                }
                NavigationLink(value: NavDestination.terminal) {
                    Label("Terminal", systemImage: "terminal")
                }
                NavigationLink(value: NavDestination.settings) {
                    Label("Settings", systemImage: "gearshape")
                }
            }
        }
        .navigationDestination(for: NavDestination.self) { dest in
            switch dest {
            case .settings: SettingsView()
            case .files: FileBrowserView()
            case .terminal: TerminalView()
            }
        }
    }

    @ViewBuilder
    private var sessionListContent: some View {
        if appState.isConnected {
            SessionListView()
        } else {
            ContentUnavailableView("Not Connected", systemImage: "wifi.slash", description: Text("Connect to a server in Settings"))
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        if let id = appState.selectedSessionID {
            ChatView(sessionID: id, title: appState.selectedSessionTitle ?? "Chat")
        } else {
            ContentUnavailableView("Select a Session", systemImage: "message", description: Text("Choose a session from the list"))
        }
    }

    // MARK: - Phone Layout

    private var phoneLayout: some View {
        NavigationStack {
            if appState.isConnected {
                SessionListView()
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            NavigationLink { SettingsView() } label: { Image(systemName: "gearshape") }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button {
                                appState.disconnect()
                            } label: {
                                Image(systemName: "rectangle.portrait.and.arrow.right")
                            }
                        }
                    }
            } else {
                ServerConnectionView()
            }
        }
    }
}

private enum NavDestination: Hashable {
    case settings, files, terminal
}
