import SwiftUI

/// Root view with a tab-based layout: Logs and Settings.
struct ContentView: View {
    @Environment(AppState.self) private var appState

    var body: some View {
        TabView {
            ChatView()
                .tabItem {
                    Label("Chat", systemImage: "bubble.left.and.bubble.right")
                }

            LogView()
                .tabItem {
                    Label("Logs", systemImage: "list.bullet.rectangle")
                }

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gear")
                }
        }
        .frame(minWidth: 600, minHeight: 400)
        .onAppear {
            appState.permissionManager.checkAccessibility()
            appState.permissionManager.checkScreenRecording()
            appState.startServer()
            appState.setupGlobalHotkey()
        }
    }
}
