import Foundation

/// Builds the Xray-core JSON config consumed by the PacketTunnel extension.
/// Supports the V2Ray family: VLESS, VMess, Trojan, Shadowsocks and SOCKS,
/// over TCP, WebSocket, gRPC, HTTPUpgrade, XHTTP/SplitHTTP or mKCP with
/// TLS/REALITY/none security. The extension runs Xray locally behind an
/// authenticated SOCKS5 inbound and forwards the system TUN through
/// hev-socks5-tunnel (see Vendor/vless-core).
enum XrayConfigBuilder {
    static func build(for server: TunnelServer, dnsPrimary: String, dnsSecondary: String) -> Data? {
        guard server.proto.isV2RayFamily else { return nil }
        let host = server.host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, (1...65535).contains(server.port) else { return nil }
        let cfg = server.rawConfig ?? [:]

        guard let stream = buildStream(server: server, cfg: cfg, host: host) else { return nil }
        guard let outbound = buildOutbound(server: server, cfg: cfg, host: host, stream: stream) else { return nil }

        let config: [String: Any] = [
            "log": ["loglevel": "warning"],
            "stats": [:],
            "policy": [
                "system": [
                    "statsOutboundUplink": true,
                    "statsOutboundDownlink": true,
                ],
                "levels": [
                    "8": [
                        "handshake": 4,
                        "connIdle": 300,
                        "uplinkOnly": 1,
                        "downlinkOnly": 1,
                    ],
                ],
            ],
            "dns": [
                "servers": [dnsPrimary, dnsSecondary],
                "queryStrategy": "UseIPv4",
            ],
            "inbounds": [
                [
                    "tag": "tun-in",
                    "port": 0,
                    "protocol": "tun",
                    "settings": ["name": "utun", "MTU": 1500, "userLevel": 8],
                ],
                [
                    "tag": "socks-in",
                    "listen": "127.0.0.1",
                    "port": 10808,
                    "protocol": "socks",
                    "settings": ["auth": "noauth", "udp": true, "userLevel": 8],
                ],
            ],
            "outbounds": [
                outbound,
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
                    ["type": "field", "inboundTag": ["tun-in", "socks-in"], "port": "53", "outboundTag": "dns-out"],
                    ["type": "field", "inboundTag": ["tun-in", "socks-in"], "outboundTag": "proxy"],
                ],
            ],
        ]

        return try? JSONSerialization.data(withJSONObject: config, options: [])
    }

    private static func buildOutbound(
        server: TunnelServer,
        cfg: [String: String],
        host: String,
        stream: [String: Any]
    ) -> [String: Any]? {
        let settings: [String: Any]
        let protocolName: String

        switch server.proto {
        case .vless:
            let uuid = firstNonBlank(cfg["uuid"], cfg["id"], server.uuidOrPassword)
            guard !uuid.isEmpty else { return nil }
            var user: [String: Any] = [
                "id": uuid,
                "encryption": firstNonBlank(cfg["encryption"], "none"),
            ]
            let flow = firstNonBlank(cfg["flow"], server.flow, "")
            if !flow.isEmpty { user["flow"] = flow }
            settings = [
                "vnext": [[
                    "address": host,
                    "port": server.port,
                    "users": [user],
                ]],
            ]
            protocolName = "vless"

        case .vmess:
            let uuid = firstNonBlank(cfg["uuid"], cfg["id"], server.uuidOrPassword)
            guard !uuid.isEmpty else { return nil }
            let alterId = Int(firstNonBlank(cfg["alterId"], cfg["aid"], "0")) ?? 0
            let cipher = firstNonBlank(cfg["cipher"], cfg["scy"], cfg["method"], "auto")
            let user: [String: Any] = [
                "id": uuid,
                "alterId": alterId,
                "security": cipher,
            ]
            settings = [
                "vnext": [[
                    "address": host,
                    "port": server.port,
                    "users": [user],
                ]],
            ]
            protocolName = "vmess"

        case .trojan:
            let password = firstNonBlank(cfg["password"], server.uuidOrPassword)
            guard !password.isEmpty else { return nil }
            var entry: [String: Any] = [
                "address": host,
                "port": server.port,
                "password": password,
            ]
            let flow = firstNonBlank(cfg["flow"], server.flow, "")
            if !flow.isEmpty { entry["flow"] = flow }
            settings = ["servers": [entry]]
            protocolName = "trojan"

        case .shadowsocks:
            let method = firstNonBlank(cfg["method"], cfg["cipher"], "")
            let password = firstNonBlank(cfg["password"], server.uuidOrPassword)
            guard !method.isEmpty, !password.isEmpty else { return nil }
            settings = [
                "servers": [[
                    "address": host,
                    "port": server.port,
                    "method": method,
                    "password": password,
                ]],
            ]
            protocolName = "shadowsocks"

        case .socks:
            let username = firstNonBlank(cfg["username"], cfg["user"], "")
            let password = firstNonBlank(cfg["password"], cfg["pass"], "")
            var entry: [String: Any] = [
                "address": host,
                "port": server.port,
            ]
            if !username.isEmpty || !password.isEmpty {
                entry["users"] = [["user": username, "pass": password]]
            }
            settings = ["servers": [entry]]
            protocolName = "socks"

        default:
            return nil
        }

        return [
            "tag": "proxy",
            "protocol": protocolName,
            "settings": settings,
            "streamSettings": stream,
        ]
    }

    private static func buildStream(
        server: TunnelServer,
        cfg: [String: String],
        host: String
    ) -> [String: Any]? {
        let rawNetwork = firstNonBlank(cfg["network"], cfg["net"], server.network, "tcp").lowercased()
        let network: String
        switch rawNetwork {
        case "raw", "tcp": network = "tcp"
        case "ws", "websocket": network = "ws"
        case "grpc": network = "grpc"
        case "httpupgrade": network = "httpupgrade"
        case "xhttp", "splithttp": network = "xhttp"
        case "kcp", "mkcp": network = "kcp"
        case "quic", "h2", "h3", "http":
            return nil
        default:
            network = rawNetwork
        }

        var security = firstNonBlank(cfg["security"], server.tls ? "tls" : "none").lowercased()
        if security == "none" && server.proto == .trojan && server.tls { security = "tls" }
        guard security == "none" || security == "tls" || security == "reality" else {
            return nil
        }

        let sni = firstNonBlank(cfg["sni"], server.sni, host)
        let hostHeader = firstNonBlank(cfg["host"], server.hostHeader, sni)
        let path = firstNonBlank(cfg["path"], server.path, (network == "ws" || network == "httpupgrade" || network == "xhttp") ? "/" : "")
        let serviceName = firstNonBlank(cfg["service_name"], cfg["serviceName"], server.serviceName, network == "grpc" ? "mekong" : "")
        let authority = firstNonBlank(cfg["authority"], server.authority, sni)
        let alpn = parseALPN(firstNonBlank(cfg["alpn"], cfg["alpn_list"], ""), network: network)

        var stream: [String: Any] = [
            "network": network,
            "security": security,
        ]

        switch security {
        case "tls":
            var tls: [String: Any] = [
                "serverName": sni,
                "allowInsecure": false,
                "alpn": alpn,
            ]
            let fingerprint = firstNonBlank(cfg["fingerprint"], cfg["fp"], server.fingerprint, "")
            if !fingerprint.isEmpty { tls["fingerprint"] = fingerprint }
            stream["tlsSettings"] = tls

        case "reality":
            let fingerprint = firstNonBlank(cfg["fingerprint"], cfg["fp"], server.fingerprint, "chrome")
            let publicKey = firstNonBlank(cfg["public_key"], cfg["pbk"], cfg["publicKey"], "")
            let shortId = firstNonBlank(cfg["short_id"], cfg["sid"], cfg["shortId"], "")
            guard !publicKey.isEmpty else { return nil }
            let spiderX = firstNonBlank(cfg["spider_x"], cfg["spx"], "/")
            stream["realitySettings"] = [
                "show": false,
                "serverName": sni,
                "fingerprint": fingerprint,
                "publicKey": publicKey,
                "shortId": shortId,
                "spiderX": spiderX,
            ] as [String: Any]

        default:
            break
        }

        switch network {
        case "grpc":
            var grpc: [String: Any] = [
                "serviceName": serviceName.isEmpty ? "mekong" : serviceName,
                "multiMode": false,
            ]
            if !authority.isEmpty { grpc["authority"] = authority }
            stream["grpcSettings"] = grpc

        case "ws":
            var ws: [String: Any] = ["path": path.isEmpty ? "/" : path]
            if !hostHeader.isEmpty { ws["headers"] = ["Host": hostHeader] }
            if let early = Int(firstNonBlank(cfg["ed"], cfg["max_early_data"], "")), early > 0 {
                ws["maxEarlyData"] = early
                ws["earlyDataHeaderName"] = "Sec-WebSocket-Protocol"
            }
            stream["wsSettings"] = ws

        case "httpupgrade":
            var upgrade: [String: Any] = ["path": path.isEmpty ? "/" : path]
            if !hostHeader.isEmpty { upgrade["host"] = hostHeader }
            stream["httpupgradeSettings"] = upgrade

        case "xhttp":
            let xhttp: [String: Any] = [
                "path": path.isEmpty ? "/" : path,
                "host": hostHeader,
                "mode": normalizedXhttpMode(cfg["mode"]),
            ]
            stream["xhttpSettings"] = xhttp

        case "kcp":
            var kcp: [String: Any] = [
                "header": ["type": firstNonBlank(cfg["header_type"], "none")],
            ]
            if let mtu = Int(firstNonBlank(cfg["mtu"], "")), mtu > 0 { kcp["mtu"] = mtu }
            if let tti = Int(firstNonBlank(cfg["tti"], "")), tti > 0 { kcp["tti"] = tti }
            if let up = Int(firstNonBlank(cfg["uplink_capacity"], cfg["uplinkCapacity"], "")), up >= 0 {
                kcp["uplinkCapacity"] = up
            }
            if let down = Int(firstNonBlank(cfg["downlink_capacity"], cfg["downlinkCapacity"], "")), down >= 0 {
                kcp["downlinkCapacity"] = down
            }
            if let seed = cfg["seed"], !seed.isEmpty { kcp["seed"] = seed }
            stream["kcpSettings"] = kcp

        default:
            let headerType = firstNonBlank(cfg["header_type"], "")
            if !headerType.isEmpty && headerType.lowercased() != "none" {
                var header: [String: Any] = ["type": headerType]
                if headerType.lowercased() == "http" {
                    var request: [String: Any] = ["version": "1.1", "method": "GET"]
                    let headers: [String: Any] = ["Host": [hostHeader.isEmpty ? host : hostHeader]]
                    if !path.isEmpty { request["path"] = [path] }
                    request["headers"] = headers
                    header["request"] = request
                }
                stream["tcpSettings"] = ["header": header]
            }
        }

        return stream
    }

    private static func normalizedXhttpMode(_ raw: String?) -> String {
        let value = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch value {
        case "auto", "packet-up", "stream-up", "stream-one":
            return value
        default:
            return "auto"
        }
    }

    private static func parseALPN(_ raw: String, network: String) -> [String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let values = trimmed
                .split(separator: ",")
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if !values.isEmpty { return values }
        }
        if network == "ws" || network == "httpupgrade" { return ["http/1.1"] }
        return ["h2", "http/1.1"]
    }

    private static func firstNonBlank(_ values: String?...) -> String {
        for value in values {
            let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !trimmed.isEmpty { return trimmed }
        }
        return ""
    }
}
