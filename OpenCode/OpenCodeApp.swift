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
                    Label {
                        Text(conn.displayName)
                            .font(.subheadline)
                            .lineLimit(1)
                    } icon: {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                    Button(role: .destructive) {
                        appState.disconnect()
                    } label: {
                        Label("Disconnect", systemImage: "rectangle.portrait.and.arrow.right")
                    }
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
            ContentUnavailableView {
                Label("Not Connected", systemImage: "wifi.slash")
            } description: {
                Text("Connect to a server in Settings")
            } actions: {
                NavigationLink {
                    SettingsView()
                } label: {
                    Label("Open Settings", systemImage: "gearshape")
                }
                .opencodeProminentActionStyle()
            }
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        if !appState.isConnected {
            ContentUnavailableView("Connect to Begin", systemImage: "network", description: Text("Open Settings to choose an OpenCode server"))
        } else if let id = appState.selectedSessionID {
            ChatView(sessionID: id, title: appState.selectedSessionTitle ?? "Chat")
        } else {
            ContentUnavailableView {
                Label("Select a Session", systemImage: "message")
            } description: {
                Text("Choose an existing session or create a new one")
            } actions: {
                Button {
                    appState.requestNewSession()
                } label: {
                    Label("New Session", systemImage: "plus")
                }
                .opencodeProminentActionStyle()
            }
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
                            Menu {
                                NavigationLink {
                                    FileBrowserView()
                                } label: {
                                    Label("Files", systemImage: "folder")
                                }

                                NavigationLink {
                                    TerminalView()
                                } label: {
                                    Label("Terminal", systemImage: "terminal")
                                }

                                Divider()

                                Button(role: .destructive) {
                                    appState.disconnect()
                                } label: {
                                    Label("Disconnect", systemImage: "rectangle.portrait.and.arrow.right")
                                }
                            } label: {
                                Image(systemName: "ellipsis.circle")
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
