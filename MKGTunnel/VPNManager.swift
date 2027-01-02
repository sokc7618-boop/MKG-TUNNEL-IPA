import Foundation
import NetworkExtension

struct TunnelStatsSnapshot {
    let downloadBytes: UInt64
    let uploadBytes: UInt64
    let footprintBytes: UInt64?
}

/// Host-app controller for Apple's NetworkExtension `NETunnelProviderManager`.
/// Drives the embedded `MKGTunnelPacketExtension` (`com.mkg.tunnel.PacketTunnel`),
/// which runs the bundled Xray-core + hev-socks5-tunnel data plane.
@MainActor
final class VPNManager: ObservableObject {
    static let extensionBundleID = "com.mkg.tunnel.PacketTunnel"
    static let fastDnsBundleID = "com.mkg.tunnel.FastDnsTunnel"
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
            let matching = managers.filter {
                let bundle = ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier
                return bundle == Self.extensionBundleID || bundle == Self.fastDnsBundleID
            }
            let activeStatuses: [NEVPNStatus] = [.connected, .connecting, .reconnecting]
            let active = matching.first { activeStatuses.contains($0.connection.status) }
            if let existing = active ?? matching.first {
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

    /// A NETunnelProviderManager is bound to one provider extension. Keeping a
    /// separate manager for VLESS/VMess and FastDNS avoids changing
    /// providerBundleIdentifier on an already-saved configuration when the
    /// user switches between the two bundled tunnel extensions.
    private func loadProviderManager(for bundleID: String) async throws -> NETunnelProviderManager {
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        if let existing = managers.first(where: {
            ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == bundleID
        }) {
            return existing
        }
        return NETunnelProviderManager()
    }

    func connect(server: TunnelServer, dns: DNSOption, killSwitch: Bool) async -> Bool {
        lastError = nil
        let proto: NETunnelProviderProtocol
        switch server.proto {
        case .vless, .vmess, .trojan, .shadowsocks, .socks:
            guard let config = XrayConfigBuilder.build(
                for: server,
                dnsPrimary: dns.primary,
                dnsSecondary: dns.secondary
            ) else {
                let message = "This \(server.proto.rawValue) server has an incomplete configuration."
                lastError = message
                onLog?(.error, message)
                return false
            }
            let vlessProto = NETunnelProviderProtocol()
            vlessProto.providerBundleIdentifier = Self.extensionBundleID
            vlessProto.serverAddress = server.endpointText
            vlessProto.disconnectOnSleep = false
            vlessProto.providerConfiguration = ["config": config]
            proto = vlessProto

        case .fastdns:
            do {
                proto = try FastDnsConfigBuilder.buildProtocol(
                    for: server,
                    appGroup: Self.appGroup,
                    bundleID: Self.fastDnsBundleID
                )
            } catch {
                let message = error.localizedDescription
                lastError = message
                onLog?(.error, message)
                return false
            }
            proto.disconnectOnSleep = false

        default:
            let message = "\(server.proto.rawValue) is not supported by the bundled iOS engine. Use VLESS/VMess/Trojan/Shadowsocks/SOCKS or FastDNS."
            lastError = message
            onLog?(.error, message)
            return false
        }

        let targetBundleID = server.proto == .fastdns ? Self.fastDnsBundleID : Self.extensionBundleID
        do {
            let mgr = try await loadProviderManager(for: targetBundleID)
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
            onLog?(.vpn, "NEVPNTunnel start requested for \(server.name) (\(server.proto.rawValue) \(server.network), \(proto.providerBundleIdentifier ?? ""))")
            return true
        } catch {
            lastError = error.localizedDescription
            let tail = pullExtensionLogs().suffix(4).joined(separator: " | ")
            onLog?(.error, "NetworkExtension unavailable: \(error.localizedDescription)" + (tail.isEmpty ? "" : " — \(tail)"))
            return false
        }
    }

    func disconnect() {
        manager?.connection.stopVPNTunnel()
        onLog?(.vpn, "NEVPNTunnel stop requested")
    }

    /// Reads real byte counters from the running extension (Tun2SocksKit stats).
    func fetchStats() async -> TunnelStatsSnapshot? {
        guard let session = manager?.connection as? NETunnelProviderSession else { return nil }
        let message = Data("VLESS_STATS".utf8)
        return await withCheckedContinuation { continuation in
            let lock = NSLock()
            var finished = false

            @Sendable func finish(_ value: TunnelStatsSnapshot?) {
                lock.lock()
                if finished {
                    lock.unlock()
                    return
                }
                finished = true
                lock.unlock()
                continuation.resume(returning: value)
            }

            do {
                try session.sendProviderMessage(message) { response in
                    guard let response,
                          let object = try? JSONSerialization.jsonObject(with: response) as? [String: Any] else {
                        finish(nil)
                        return
                    }
                    let down = (object["totalDownload"] as? NSNumber)?.uint64Value ?? 0
                    let up = (object["totalUpload"] as? NSNumber)?.uint64Value ?? 0
                    let footprint = (object["footprintBytes"] as? NSNumber)?.uint64Value
                    finish(TunnelStatsSnapshot(
                        downloadBytes: down,
                        uploadBytes: up,
                        footprintBytes: footprint
                    ))
                }
            } catch {
                finish(nil)
                return
            }

            DispatchQueue.global().asyncAfter(deadline: .now() + 2.0) {
                finish(nil)
            }
        }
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
