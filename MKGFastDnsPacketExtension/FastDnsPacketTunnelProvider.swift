import Foundation
import NetworkExtension
import TunnelKitOpenVPNAppExtension

/// Packet tunnel extension for FastDNS: OpenVPN (TunnelKit) carried through the
/// fastdns-server UDP-over-DNS relay. The relay listens on the loopback port the
/// imported .ovpn profile points at (`remote 127.0.0.1 8080`).
final class FastDnsPacketTunnelProvider: OpenVPNTunnelProvider {
    private var relay: FastDnsRelay?

    override func startTunnel(
        options: [String: NSObject]? = nil,
        completionHandler: @escaping (Error?) -> Void
    ) {
        guard let protocolConfiguration = protocolConfiguration as? NETunnelProviderProtocol,
              let providerConfiguration = protocolConfiguration.providerConfiguration else {
            let error = Self.configurationError("Missing FastDNS tunnel configuration")
            debugLog("start failed: \(error.localizedDescription)")
            completionHandler(error)
            return
        }
        let localPort = Self.intValue(providerConfiguration["local_port"]) ?? 8080
        guard let resolver = providerConfiguration["dns_resolver"] as? String, !resolver.isEmpty else {
            let error = Self.configurationError("FastDNS dns_resolver is missing")
            debugLog("start failed: \(error.localizedDescription)")
            completionHandler(error)
            return
        }
        let relayDomain = providerConfiguration["relay_domain"] as? String
        debugLog("start relay port=\(localPort) resolver=\(resolver) relayDomain=\(relayDomain ?? "-")")

        var lastError: Error?
        for attempt in 1...3 {
            do {
                let newRelay = try FastDnsRelay(resolver: resolver, localPort: localPort, relayDomain: relayDomain)
                try newRelay.start()
                relay = newRelay
                lastError = nil
                debugLog("relay bound 127.0.0.1:\(localPort) (attempt \(attempt))")
                break
            } catch {
                lastError = error
                debugLog("relay start attempt \(attempt) failed: \(error.localizedDescription)")
                if attempt < 3 { Thread.sleep(forTimeInterval: 0.15) }
            }
        }
        if let lastError {
            completionHandler(lastError)
            return
        }

        super.startTunnel(options: options) { [weak self] error in
            if let error {
                self?.debugLog("OpenVPN start failed: \(error.localizedDescription)")
                self?.relay?.stop()
                self?.relay = nil
            } else {
                self?.debugLog("OpenVPN tunnel up")
            }
            completionHandler(error)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        debugLog("stopTunnel reason=\(reason.rawValue)")
        relay?.stop()
        relay = nil
        super.stopTunnel(with: reason, completionHandler: completionHandler)
    }

    override func handleAppMessage(_ messageData: Data, completionHandler: ((Data?) -> Void)?) {
        let command = String(data: messageData, encoding: .utf8) ?? ""
        if command == "VLESS_STATS" || command == "FASTDNS_STATS" {
            let snapshot = relay?.snapshot()
            let payload: [String: Any] = [
                "totalDownload": snapshot?.bytesDown ?? 0,
                "totalUpload": snapshot?.bytesUp ?? 0,
                "packetsDown": snapshot?.packetsDown ?? 0,
                "packetsUp": snapshot?.packetsUp ?? 0,
                "dnsFailures": snapshot?.dnsFailures ?? 0,
                "relayRunning": relay != nil,
                "lastError": snapshot?.lastError ?? "",
            ]
            completionHandler?(try? JSONSerialization.data(withJSONObject: payload))
        } else if command == "FASTDNS_LOGS" {
            let logs = Self.sharedDefaults()?.stringArray(forKey: "ext.logs") ?? []
            completionHandler?(try? JSONSerialization.data(withJSONObject: ["logs": logs]))
        } else {
            super.handleAppMessage(messageData, completionHandler: completionHandler)
        }
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return number.intValue }
        if let intValue = value as? Int { return intValue }
        if let text = value as? String { return Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    private static func sharedDefaults() -> UserDefaults? {
        UserDefaults(suiteName: "group.com.mkg.tunnel")
    }

    private func debugLog(_ message: String) {
        NSLog("[MKG FastDNS] %@", message)
        guard let defaults = Self.sharedDefaults() else { return }
        var logs = defaults.stringArray(forKey: "ext.logs") ?? []
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        logs.append("[\(formatter.string(from: Date()))] [FASTDNS] \(message)")
        if logs.count > 120 { logs.removeFirst(logs.count - 120) }
        defaults.set(logs, forKey: "ext.logs")
    }

    private static func configurationError(_ message: String) -> NSError {
        NSError(domain: "com.mkg.fastdns", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
