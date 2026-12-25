import SwiftUI

struct SettingsView: View {
    @AppStorage("autoConnect") private var autoConnect = false
    @AppStorage("autoReconnect") private var autoReconnect = true
    @AppStorage("notifications") private var notifications = true

    var body: some View {
        NavigationStack {
            List {
                Section("Connection") {
                    Toggle("Auto connect", isOn: $autoConnect)
                    Toggle("Auto reconnect", isOn: $autoReconnect)
                    Toggle("Notifications", isOn: $notifications)
                }

                Section("About") {
                    LabeledContent("App", value: "MKG TUNNEL")
                    LabeledContent("Version", value: "1.0.0")
                }
            }
            .scrollContentBackground(.hidden)
            .background(MKGTheme.background)
            .navigationTitle("Settings")
            .toolbarBackground(MKGTheme.background, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
        .tint(MKGTheme.orange)
    }
}
