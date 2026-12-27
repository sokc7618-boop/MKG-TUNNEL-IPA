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
            completionHandler(Self.configurationError("Missing FastDNS tunnel configuration"))
            return
        }
        let localPort = (providerConfiguration["local_port"] as? NSNumber)?.intValue ?? 8080
        guard let resolver = providerConfiguration["dns_resolver"] as? String, !resolver.isEmpty else {
            completionHandler(Self.configurationError("FastDNS dns_resolver is missing"))
            return
        }
        let relayDomain = providerConfiguration["relay_domain"] as? String

        do {
            let newRelay = try FastDnsRelay(resolver: resolver, localPort: localPort, relayDomain: relayDomain)
            try newRelay.start()
            relay = newRelay
        } catch {
            completionHandler(error)
            return
        }

        super.startTunnel(options: options) { [weak self] error in
            if error != nil {
                self?.relay?.stop()
                self?.relay = nil
            }
            completionHandler(error)
        }
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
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
            ]
            completionHandler?(try? JSONSerialization.data(withJSONObject: payload))
        } else {
            super.handleAppMessage(messageData, completionHandler: completionHandler)
        }
    }

    private static func configurationError(_ message: String) -> NSError {
        NSError(domain: "com.mkg.fastdns", code: 1, userInfo: [NSLocalizedDescriptionKey: message])
    }
}
