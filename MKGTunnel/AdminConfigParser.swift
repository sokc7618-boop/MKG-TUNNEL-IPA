import Foundation

struct AdminCatalogue {
    let version: String?
    let updatedAt: String?
    let name: String?
    let servers: [TunnelServer]
    let networks: [NetworkProfile]
    let problems: [String]
}

enum AdminConfigError: LocalizedError {
    case invalidJSON(String)
    case missingServers
    case empty

    var errorDescription: String? {
        switch self {
        case .invalidJSON(let detail): return "Invalid server JSON: \(detail)"
        case .missingServers: return "Server JSON is missing the servers array"
        case .empty: return "Server JSON has no usable servers"
        }
    }
}

/// Parses the operator catalogue (`config.json`) with FastDNS (OpenVPN over DNS)
/// and V2Ray entries (VLESS, VMess, Trojan, Shadowsocks, SOCKS), plus the legacy
/// `server_type: V2RAY` share-link feed.
enum AdminConfigParser {
    static let catalogueURL = "https://raw.githubusercontent.com/CHEA-MC/Bot/refs/heads/main/config.json"

    static func parse(data: Data, local: Bool = false) throws -> AdminCatalogue {
        guard let text = String(data: data, encoding: .utf8) else {
            throw AdminConfigError.invalidJSON("not UTF-8")
        }
        return try parse(text: text, local: local)
    }

    static func parse(text: String, local: Bool = false) throws -> AdminCatalogue {
        let source = escapeRawStringControls(text.trimmingCharacters(in: CharacterSet(charactersIn: "\u{FEFF}").union(.whitespacesAndNewlines)))
        guard let root = try? JSONSerialization.jsonObject(with: Data(source.utf8)) as? [String: Any] else {
            throw AdminConfigError.invalidJSON("top-level object expected")
        }
        guard let array = root["servers"] as? [[String: Any]] else {
            throw AdminConfigError.missingServers
        }

        var servers: [TunnelServer] = []
        var problems: [String] = []
        for (index, item) in array.enumerated() {
            if let enabled = item["enabled"] as? Bool, !enabled { continue }
            let label = "servers[\(index)]"

            if let legacyType = string(item["server_type"])?.uppercased(), legacyType == "V2RAY" {
                if let link = string(item["config"]), let parsed = ConfigParser.parseURI(link) {
                    var server = parsed
                    server.isCustom = local
                    server.isPremiumOnly = false
                    servers.append(server)
                } else {
                    problems.append("\(label): invalid V2RAY share link")
                }
                continue
            }

            do {
                let server = try parseServer(item, local: local)
                servers.append(server)
            } catch {
                problems.append("\(label): \(error.localizedDescription)")
            }
        }
        if servers.isEmpty {
            throw AdminConfigError.empty
        }
        let version = string(root["config_version"]) ?? string(root["version"])
        return AdminCatalogue(
            version: version,
            updatedAt: string(root["updated_at"]),
            name: string(root["name"]),
            servers: servers,
            networks: parseNetworks(root["networks"]),
            problems: problems
        )
    }

    private static func parseServer(_ item: [String: Any], local: Bool) throws -> TunnelServer {
        guard let id = string(item["id"]) else { throw AdminConfigError.invalidJSON("missing id") }
        let protocolRaw = (string(item["protocol"]) ?? "").lowercased()
        guard let proto = tunnelProtocol(protocolRaw) else {
            throw AdminConfigError.invalidJSON("\(id): protocol '\(protocolRaw)' is not supported on iOS")
        }
        guard let address = string(item["address"]), !address.isEmpty else {
            throw AdminConfigError.invalidJSON("\(id): missing address")
        }
        let port = int(item["port"]) ?? defaultPort(for: proto)
        guard (1...65535).contains(port) else { throw AdminConfigError.invalidJSON("\(id): invalid port") }

        var config: [String: String] = [:]
        if let cfg = item["config"] as? [String: Any] {
            for (key, value) in cfg {
                if let s = value as? String { config[key] = s }
                else if let n = value as? NSNumber { config[key] = n.stringValue }
                else if let b = value as? Bool { config[key] = b ? "true" : "false" }
            }
        } else if let link = string(item["config"]) {
            config["link"] = link
        }

        let name = string(item["name"]) ?? id
        let country = string(item["country"]) ?? string(item["location"]) ?? "Unknown"
        let code = (string(item["country_code"]) ?? "").uppercased()
        let flag = flagFromCode(code) ?? ConfigParser.inferFlag("\(name) \(country)")
        let network: String
        let tls: Bool
        let credential: String
        let sni: String
        let path: String
        let serviceName: String?
        let authority: String?
        let flow: String?
        let fingerprint: String?
        let hostHeader: String?

        switch proto {
        case .fastdns:
            guard config["ovpn"] != nil || config["ovpn_base64"] != nil else {
                throw AdminConfigError.invalidJSON("\(id): FastDNS requires config.ovpn or config.ovpn_base64")
            }
            network = "udp"
            tls = false
            credential = ""
            sni = address
            path = ""
            serviceName = nil
            authority = nil
            flow = nil
            fingerprint = nil
            hostHeader = nil

        case .vless:
            let security = (config["security"] ?? "none").lowercased()
            guard security == "none" || security == "tls" || security == "reality" else {
                throw AdminConfigError.invalidJSON("\(id): unsupported VLESS security '\(security)'")
            }
            guard let uuid = config["uuid"], !uuid.isEmpty else {
                throw AdminConfigError.invalidJSON("\(id): VLESS is missing uuid")
            }
            network = config["network"] ?? config["net"] ?? "tcp"
            tls = security == "tls" || security == "reality"
            credential = uuid
            sni = config["sni"] ?? config["host"] ?? address
            path = config["path"] ?? ""
            serviceName = config["service_name"] ?? config["serviceName"] ?? (network == "grpc" ? "mekong" : nil)
            authority = config["authority"] ?? sni
            flow = config["flow"]
            fingerprint = config["fingerprint"] ?? config["fp"]
            hostHeader = config["host"]

        case .vmess:
            let security = (config["security"] ?? "none").lowercased()
            guard let uuid = config["uuid"] ?? config["id"], !uuid.isEmpty else {
                throw AdminConfigError.invalidJSON("\(id): VMess is missing uuid")
            }
            network = config["network"] ?? config["net"] ?? "ws"
            tls = security == "tls"
            credential = uuid
            sni = config["sni"] ?? config["host"] ?? address
            path = config["path"] ?? ""
            serviceName = config["service_name"] ?? config["serviceName"] ?? (network == "grpc" ? "mekong" : nil)
            authority = config["authority"] ?? sni
            flow = config["flow"]
            fingerprint = config["fingerprint"] ?? config["fp"]
            hostHeader = config["host"]

        case .trojan:
            guard let password = config["password"] ?? config["uuid"], !password.isEmpty else {
                throw AdminConfigError.invalidJSON("\(id): Trojan is missing password")
            }
            let security = (config["security"] ?? "tls").lowercased()
            network = config["network"] ?? config["net"] ?? "tcp"
            tls = security == "tls" || security == "reality"
            credential = password
            sni = config["sni"] ?? config["host"] ?? address
            path = config["path"] ?? ""
            serviceName = config["service_name"] ?? config["serviceName"] ?? (network == "grpc" ? "mekong" : nil)
            authority = config["authority"] ?? sni
            flow = config["flow"]
            fingerprint = config["fingerprint"] ?? config["fp"]
            hostHeader = config["host"]

        case .shadowsocks:
            guard let method = config["method"] ?? config["cipher"], !method.isEmpty else {
                throw AdminConfigError.invalidJSON("\(id): Shadowsocks is missing method")
            }
            guard let password = config["password"], !password.isEmpty else {
                throw AdminConfigError.invalidJSON("\(id): Shadowsocks is missing password")
            }
            config["method"] = method
            config["password"] = password
            network = "tcp"
            tls = false
            credential = password
            sni = address
            path = ""
            serviceName = nil
            authority = nil
            flow = nil
            fingerprint = nil
            hostHeader = nil

        case .socks:
            let username = config["username"] ?? config["user"] ?? ""
            let password = config["password"] ?? config["pass"] ?? ""
            config["username"] = username
            config["password"] = password
            network = "tcp"
            tls = false
            credential = username
            sni = address
            path = ""
            serviceName = nil
            authority = nil
            flow = nil
            fingerprint = nil
            hostHeader = nil

        default:
            throw AdminConfigError.invalidJSON("\(id): \(proto.rawValue) is not supported by the iOS engine")
        }

        let iconUrl = string(item["icon"]).flatMap { raw -> String? in
            raw.lowercased().hasPrefix("https://") && raw.count <= 2048 ? raw : nil
        }
        var server = TunnelServer(
            name: name,
            host: address,
            port: port,
            country: country,
            flag: flag,
            proto: proto,
            network: network,
            tls: tls,
            uuidOrPassword: credential,
            sni: sni,
            path: path,
            serviceName: serviceName,
            authority: authority,
            flow: flow,
            fingerprint: fingerprint,
            hostHeader: hostHeader,
            rawConfig: config,
            iconUrl: iconUrl,
            isCustom: local,
            isPremiumOnly: false
        )
        server.rawUri = V2RayShareUri.build(from: server) ?? ""
        return server
    }

    private static func parseNetworks(_ value: Any?) -> [NetworkProfile] {
        guard let array = value as? [[String: Any]] else { return [] }
        var result: [NetworkProfile] = []
        var seen = Set<String>()
        for item in array {
            if let enabled = item["enabled"] as? Bool, !enabled { continue }
            guard let id = string(item["id"]) else { continue }
            guard id.range(of: "^[A-Za-z0-9._-]{1,64}$", options: .regularExpression) != nil else { continue }
            if seen.contains(id) { continue }
            let address = string(item["address"])
            let host = string(item["host"])
            let sni = string(item["sni"])
            guard address != nil || host != nil || sni != nil else { continue }
            let port = int(item["port"]).flatMap { (1...65535).contains($0) ? $0 : nil }
            let iconUrl = string(item["icon"]).flatMap { raw -> String? in
                raw.lowercased().hasPrefix("https://") && raw.count <= 2048 ? raw : nil
            }
            seen.insert(id)
            result.append(NetworkProfile(
                id: id,
                name: string(item["name"]) ?? id,
                address: address,
                host: host,
                sni: sni,
                port: port,
                iconUrl: iconUrl,
                note: string(item["note"])
            ))
        }
        return result
    }

    private static func tunnelProtocol(_ raw: String) -> TunnelProtocol? {
        switch raw {
        case "vless": return .vless
        case "vmess": return .vmess
        case "trojan": return .trojan
        case "shadowsocks", "ss": return .shadowsocks
        case "socks", "socks5": return .socks
        case "hysteria2", "hy2": return .hysteria2
        case "openvpn", "ovpn": return .openvpn
        case "fastdns": return .fastdns
        case "udp_custom", "udp-custom", "udpcustom": return .udpCustom
        case "slowdns", "dnstt": return .slowdns
        default: return nil
        }
    }

    private static func defaultPort(for proto: TunnelProtocol) -> Int {
        switch proto {
        case .fastdns, .slowdns: return 53
        case .openvpn: return 1194
        case .socks: return 1080
        default: return 443
        }
    }

    private static func flagFromCode(_ code: String) -> String? {
        let flags: [String: String] = [
            "KH": "🇰🇭", "TH": "🇹🇭", "SG": "🇸🇬", "VN": "🇻🇳",
            "US": "🇺🇸", "JP": "🇯🇵", "KR": "🇰🇷", "HK": "🇭🇰",
            "MY": "🇲🇾", "ID": "🇮🇩", "PH": "🇵🇭", "IN": "🇮🇳",
            "CN": "🇨🇳", "TW": "🇹🇼", "GB": "🇬🇧", "DE": "🇩🇪",
            "FR": "🇫🇷", "NL": "🇳🇱", "AE": "🇦🇪", "AU": "🇦🇺",
        ]
        return flags[code.uppercased()]
    }

    private static func string(_ value: Any?) -> String? {
        guard let s = value as? String else { return nil }
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func int(_ value: Any?) -> Int? {
        if let n = value as? NSNumber, !(value is Bool) { return n.intValue }
        if let s = value as? String { return Int(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    /// Allows literal line breaks/tabs inside JSON strings (common when an operator
    /// pastes a .ovpn profile into config.ovpn).
    private static func escapeRawStringControls(_ text: String) -> String {
        var out = String()
        out.reserveCapacity(text.count + 32)
        var inString = false
        var escaped = false
        for ch in text {
            if !inString {
                if ch == "\"" { inString = true }
                out.append(ch)
                continue
            }
            if escaped {
                out.append(ch)
                escaped = false
                continue
            }
            switch ch {
            case "\\":
                out.append(ch)
                escaped = true
            case "\"":
                out.append(ch)
                inString = false
            case "\n":
                out.append("\\n")
            case "\r":
                out.append("\\n")
            case "\t":
                out.append("\\t")
            default:
                if let scalar = ch.unicodeScalars.first, scalar.value < 0x20 {
                    out.append(String(format: "\\u%04x", scalar.value))
                } else {
                    out.append(ch)
                }
            }
        }
        return out
    }
}
