import Foundation

/// Builds the Xray-core JSON config consumed by the PacketTunnel extension.
/// The extension runs Xray locally behind an authenticated SOCKS5 inbound and
/// forwards the system TUN through hev-socks5-tunnel (see Vendor/vless-core).
enum XrayConfigBuilder {
    static func build(for server: TunnelServer, dnsPrimary: String, dnsSecondary: String) -> Data? {
        guard server.proto == .vless else { return nil }
        let host = server.host.trimmingCharacters(in: .whitespacesAndNewlines)
        let uuid = server.uuidOrPassword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, !uuid.isEmpty, (1...65535).contains(server.port) else { return nil }

        let network = server.network.isEmpty ? "tcp" : server.network.lowercased()
        let sni = firstNonBlank(server.sni, host)
        let serviceName = firstNonBlank(server.serviceName ?? "", network == "grpc" ? "mekong" : "")
        let authority = firstNonBlank(server.authority ?? "", sni)
        let flow = firstNonBlank(server.flow ?? "", "")
        let hostHeader = firstNonBlank(server.hostHeader ?? "", sni)

        var user: [String: Any] = [
            "id": uuid,
            "encryption": "none",
        ]
        if !flow.isEmpty { user["flow"] = flow }

        var stream: [String: Any] = [
            "network": network,
            "security": server.tls ? "tls" : "none",
        ]
        if server.tls {
            stream["tlsSettings"] = [
                "serverName": sni,
                "allowInsecure": false,
                "alpn": ["h2", "http/1.1"],
            ] as [String: Any]
        }
        switch network {
        case "grpc":
            var grpc: [String: Any] = [
                "serviceName": serviceName.isEmpty ? "mekong" : serviceName,
                "multiMode": false,
            ]
            if !authority.isEmpty { grpc["authority"] = authority }
            stream["grpcSettings"] = grpc
        case "ws", "httpupgrade":
            let path = server.path.isEmpty ? "/" : server.path
            if network == "httpupgrade" {
                var upgrade: [String: Any] = ["path": path]
                if !hostHeader.isEmpty { upgrade["host"] = hostHeader }
                stream["httpupgradeSettings"] = upgrade
            } else {
                var ws: [String: Any] = ["path": path]
                if !hostHeader.isEmpty { ws["headers"] = ["Host": hostHeader] }
                stream["wsSettings"] = ws
            }
        default:
            break
        }

        let config: [String: Any] = [
            "log": ["loglevel": "warning"],
            "dns": [
                "servers": [dnsPrimary, dnsSecondary],
                "queryStrategy": "UseIPv4",
            ],
            "inbounds": [
                [
                    "tag": "socks-in",
                    "listen": "127.0.0.1",
                    "port": 10808,
                    "protocol": "socks",
                    "settings": ["auth": "noauth", "udp": true],
                ],
            ],
            "outbounds": [
                [
                    "tag": "proxy",
                    "protocol": "vless",
                    "settings": [
                        "vnext": [
                            [
                                "address": host,
                                "port": server.port,
                                "users": [user],
                            ],
                        ],
                    ],
                    "streamSettings": stream,
                ],
                [
                    "tag": "direct",
                    "protocol": "freedom",
                    "settings": ["domainStrategy": "UseIPv4"],
                ],
                [
                    "tag": "dns-out",
                    "protocol": "dns",
                    "settings": [:],
                ],
            ],
            "routing": [
                "domainStrategy": "AsIs",
                "rules": [
                    ["type": "field", "inboundTag": ["socks-in"], "port": "53", "outboundTag": "dns-out"],
                    ["type": "field", "inboundTag": ["socks-in"], "outboundTag": "proxy"],
                ],
            ],
        ]

        return try? JSONSerialization.data(withJSONObject: config, options: [])
    }

    private static func firstNonBlank(_ value: String, _ fallback: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }
}
