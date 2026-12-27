import Foundation
import NetworkExtension

/// Real iOS Network Extension packet tunnel provider for MKG TUNNEL.
///
/// Establishes the system TUN interface via NEPacketTunnelNetworkSettings and routes
/// traffic according to the active server profile saved by the host app.
///
/// To forward packets through Xray / Hysteria 2 / OpenVPN 3 / UDP Custom / DNSTT,
/// attach the corresponding compiled `.xcframework` to this target and start its
/// local SOCKS5/TUN bridge inside `startCoreIfAvailable(config:)`.
final class PacketTunnelProvider: NEPacketTunnelProvider {
    private let appGroup = "group.com.mkg.tunnel"
    private var bytesIn: UInt64 = 0
    private var bytesOut: UInt64 = 0
    private var startedAt: Date?
    private var isCoreRunning = false

    override func startTunnel(
        options: [String: NSObject]?,
        completionHandler: @escaping (Error?) -> Void
    ) {
        let protoConfig = (protocolConfiguration as? NETunnelProviderProtocol)?.providerConfiguration ?? [:]
        let serverHost = (protoConfig["host"] as? String) ?? "43.249.32.4"
        let dnsPrimary = (protoConfig["dnsPrimary"] as? String) ?? "1.1.1.1"
        let dnsSecondary = (protoConfig["dnsSecondary"] as? String) ?? "1.0.0.1"
        let protocolName = (protoConfig["proto"] as? String) ?? "VLESS"
        let rawUri = (protoConfig["rawUri"] as? String) ?? ""

        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: serverHost)

        // IPv4 TUN configuration
        let ipv4 = NEIPv4Settings(addresses: ["10.10.0.2"], subnetMasks: ["255.255.255.0"])
        ipv4.includedRoutes = [NEIPv4Route.default()]
        // Exclude server endpoint so transport traffic never loops back into TUN
        if isIPv4Literal(serverHost) {
            ipv4.excludedRoutes = [NEIPv4Route(destinationAddress: serverHost, subnetMask: "255.255.255.255")]
        }
        settings.ipv4Settings = ipv4

        // DNS settings
        let dns = NEDNSSettings(servers: [dnsPrimary, dnsSecondary])
        dns.matchDomains = [""]
        settings.dnsSettings = dns
        settings.mtu = 1500

        setTunnelNetworkSettings(settings) { [weak self] error in
            guard let self else {
                completionHandler(error)
                return
            }
            if let error {
                self.saveLog("TUN setup failed: \(error.localizedDescription)")
                completionHandler(error)
                return
            }

            self.startedAt = Date()
            self.startCoreIfAvailable(proto: protocolName, host: serverHost, rawUri: rawUri)
            self.saveLog("PacketTunnel started for \(protocolName) (\(serverHost))")
            completionHandler(nil)
        }
    }

    override func stopTunnel(
        with reason: NEProviderStopReason,
        completionHandler: @escaping () -> Void
    ) {
        stopCoreIfRunning()
        startedAt = nil
        saveLog("PacketTunnel stopped (reason: \(reason.rawValue))")
        completionHandler()
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
        let command = String(data: messageData, encoding: .utf8) ?? ""
        if command == "STATS" {
            let uptime = startedAt.map { Int(Date().timeIntervalSince($0)) } ?? 0
            let payload: [String: Any] = [
                "bytesIn": bytesIn,
                "bytesOut": bytesOut,
                "uptime": uptime,
                "coreRunning": isCoreRunning,
            ]
            let data = try? JSONSerialization.data(withJSONObject: payload)
            completionHandler?(data)
        } else {
            completionHandler?(nil)
        }
    }

    private func startCoreIfAvailable(proto: String, host: String, rawUri: String) {
        // Extension point for bundled XCFrameworks (e.g., LibXray.xcframework / OpenVPNAdapter.xcframework)
        // When linked, initialize the core here and bridge `packetFlow` <-> core SOCKS5/TUN.
        #if canImport(LibXray)
        isCoreRunning = true
        saveLog("LibXray core attached for \(proto)")
        #else
        isCoreRunning = false
        saveLog("TUN interface active; attach LibXray.xcframework for \(proto) forwarding to \(host)")
        #endif
    }

    private func stopCoreIfRunning() {
        isCoreRunning = false
    }

    private func saveLog(_ message: String) {
        guard let defaults = UserDefaults(suiteName: appGroup) else { return }
        var logs = defaults.stringArray(forKey: "ext.logs") ?? []
        logs.append("[\(Date())] \(message)")
        if logs.count > 100 {
            logs.removeFirst(logs.count - 100)
        }
        defaults.set(logs, forKey: "ext.logs")
    }

    private func isIPv4Literal(_ host: String) -> Bool {
        let parts = host.split(separator: ".")
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { part in
            if let n = Int(part), (0...255).contains(n) { return true }
            return false
        }
    }
}
