import SwiftUI

@main
struct MKGTunnelApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(state)
                .preferredColorScheme(state.isDarkMode ? .dark : .light)
                .onOpenURL { url in
                    state.handleImportURL(url)
                }
        }
    }
}
