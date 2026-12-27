import Foundation
import NetworkExtension

/// Host-app controller for Apple's NetworkExtension `NETunnelProviderManager`.
/// Drives the embedded `MKGTunnelPacketExtension` (`com.mkg.tunnel.PacketTunnel`).
@MainActor
final class VPNManager: ObservableObject {
    static let extensionBundleID = "com.mkg.tunnel.PacketTunnel"
    static let appGroup = "group.com.mkg.tunnel"

    @Published var isExtensionInstalled = false
    @Published var lastError: String?

    private var manager: NETunnelProviderManager?
    private var statusObserver: NSObjectProtocol?

    var onStatusChange: ((ConnectionStatus) -> Void)?
    var onLog: ((LogLevel, String) -> Void)?

    init() {
        statusObserver = NotificationCenter.default.addObserver(
            forName: .NEVPNStatusDidChange,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  let connection = notification.object as? NEVPNConnection else { return }
            Task { @MainActor in
                let mapped = Self.mapStatus(connection.status)
                self.onStatusChange?(mapped)
            }
        }
        Task {
            await loadManager()
        }
    }

    deinit {
        if let statusObserver {
            NotificationCenter.default.removeObserver(statusObserver)
        }
    }

    func loadManager() async {
        do {
            let managers = try await NETunnelProviderManager.loadAllFromPreferences()
            if let existing = managers.first(where: {
                ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == Self.extensionBundleID
            }) {
                self.manager = existing
                self.isExtensionInstalled = true
                onStatusChange?(Self.mapStatus(existing.connection.status))
            } else {
                self.isExtensionInstalled = false
            }
        } catch {
            // Expected on unsigned sideloads without the NetworkExtension entitlement
            self.lastError = error.localizedDescription
            self.isExtensionInstalled = false
        }
    }

    func connect(server: TunnelServer, dns: DNSOption, killSwitch: Bool) async -> Bool {
        lastError = nil
        do {
            let mgr = manager ?? NETunnelProviderManager()
            let proto = NETunnelProviderProtocol()
            proto.providerBundleIdentifier = Self.extensionBundleID
            proto.serverAddress = server.endpointText
            proto.disconnectOnSleep = false
            proto.providerConfiguration = [
                "name": server.name,
                "host": server.host,
                "port": server.port,
                "proto": server.proto.rawValue,
                "network": server.network,
                "tls": server.tls,
                "uuidOrPassword": server.uuidOrPassword,
                "sni": server.sni,
                "path": server.path,
                "rawUri": V2RayShareUri.build(from: server) ?? server.rawUri,
                "dnsPrimary": dns.primary,
                "dnsSecondary": dns.secondary,
            ]

            mgr.protocolConfiguration = proto
            mgr.localizedDescription = "MKG TUNNEL (\(server.name))"
            mgr.isEnabled = true

            if killSwitch {
                mgr.isOnDemandEnabled = true
                mgr.onDemandRules = [NEOnDemandRuleConnect()]
            } else {
                mgr.isOnDemandEnabled = false
                mgr.onDemandRules = []
            }

            try await mgr.saveToPreferences()
            try await mgr.loadFromPreferences()
            self.manager = mgr
            self.isExtensionInstalled = true

            try mgr.connection.startVPNTunnel()
            onLog?(.vpn, "NEVPNTunnel start requested for \(server.name) (\(server.proto.rawValue))")
            return true
        } catch {
            lastError = error.localizedDescription
            onLog?(.warn, "NetworkExtension unavailable: \(error.localizedDescription)")
            return false
        }
    }

    func disconnect() {
        manager?.connection.stopVPNTunnel()
        onLog?(.vpn, "NEVPNTunnel stop requested")
    }

    func pullExtensionLogs() -> [String] {
        guard let defaults = UserDefaults(suiteName: Self.appGroup) else { return [] }
        return defaults.stringArray(forKey: "ext.logs") ?? []
    }

    private static func mapStatus(_ status: NEVPNStatus) -> ConnectionStatus {
        switch status {
        case .invalid, .disconnected: return .disconnected
        case .connecting: return .connecting
        case .connected: return .connected
        case .reasserting: return .reconnecting
        case .disconnecting: return .disconnecting
        @unknown default: return .disconnected
        }
    }
}
