import SwiftUI

@main
struct AgentPilotApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(appState)
        }
    }

    init() {
        // Server start and permission check are done in onAppear of ContentView
        // to ensure the main run loop is ready. See ContentView.swift.
    }
}
