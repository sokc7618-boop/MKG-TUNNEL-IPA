import Network
import SwiftUI
import UIKit

struct DiagnosticsView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var networkStatus = "Checking..."
    @State private var interfaceType = "Unknown"
    @State private var copied = false
    private var isDark: Bool { state.isDarkMode }

    var body: some View {
        AppNavigationStack {
            List {
                Section("Network") {
                    MKGLabeledContent("Path Status", value: networkStatus)
                    MKGLabeledContent("Interface", value: interfaceType)
                    MKGLabeledContent("Public IP", value: state.publicIP.isEmpty ? "Tap refresh" : state.publicIP)
                    MKGLabeledContent("Active DNS", value: "\(state.selectedDNS.name) (\(state.selectedDNS.primary))")
                }
                .listRowBackground(MKGTheme.card(isDark))

                Section("App & Device") {
                    MKGLabeledContent("App Version", value: "1.1.1 (25)")
                    MKGLabeledContent("Config Version", value: state.configVersion)
                    MKGLabeledContent("iOS Version", value: UIDevice.current.systemVersion)
                    MKGLabeledContent("Device Model", value: UIDevice.current.model)
                    MKGLabeledContent("Device ID", value: state.deviceId)
                }
                .listRowBackground(MKGTheme.card(isDark))

                Section("Catalogue Stats") {
                    MKGLabeledContent("Total Servers", value: "\(state.servers.count)")
                    MKGLabeledContent("Custom / Local", value: "\(state.servers.filter(\.isCustom).count)")
                    MKGLabeledContent("Favourites", value: "\(state.servers.filter(\.isFavourite).count)")
                    MKGLabeledContent("Logs Buffered", value: "\(state.logs.count)")
                }
                .listRowBackground(MKGTheme.card(isDark))

                Section {
                    Button {
                        UIPasteboard.general.string = diagnosticReport
                        copied = true
                        Task {
                            try? await Task.sleep(nanoseconds: 1_500_000_000)
                            copied = false
                        }
                    } label: {
                        Label(copied ? "Report Copied!" : "Copy Diagnostic Report", systemImage: copied ? "checkmark" : "doc.on.doc")
                            .foregroundStyle(MKGTheme.primary)
                    }
                }
                .listRowBackground(MKGTheme.card(isDark))
            }
            .mkgScrollContentBackgroundHidden()
            .background(MKGTheme.bg(isDark))
            .navigationTitle("Diagnostics")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .onAppear(perform: checkNetworkPath)
        }
        .tint(MKGTheme.primary)
    }

    private var diagnosticReport: String {
        """
        MKG TUNNEL Diagnostic Report
        Version: 1.1.1 (25)
        Config: \(state.configVersion)
        iOS: \(UIDevice.current.systemVersion) (\(UIDevice.current.model))
        Device ID: \(state.deviceId)
        Network: \(networkStatus) (\(interfaceType))
        Public IP: \(state.publicIP)
        DNS: \(state.selectedDNS.name) \(state.selectedDNS.primary)
        Servers: \(state.servers.count) total, \(state.servers.filter(\.isCustom).count) local
        Logs: \(state.logs.count) entries
        """
    }

    private func checkNetworkPath() {
        let monitor = NWPathMonitor()
        let queue = DispatchQueue(label: "mkg.diag")
        monitor.pathUpdateHandler = { path in
            let statusText: String
            switch path.status {
            case .satisfied: statusText = "Online"
            case .unsatisfied: statusText = "Offline"
            case .requiresConnection: statusText = "Requires Connection"
            @unknown default: statusText = "Unknown"
            }
            let iface: String
            if path.usesInterfaceType(.wifi) { iface = "Wi-Fi" }
            else if path.usesInterfaceType(.cellular) { iface = "Cellular" }
            else if path.usesInterfaceType(.wiredEthernet) { iface = "Ethernet" }
            else { iface = "Other" }

            DispatchQueue.main.async {
                networkStatus = statusText
                interfaceType = iface
            }
            monitor.cancel()
        }
        monitor.start(queue: queue)
    }
}
