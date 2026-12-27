import Foundation

enum ConfigParser {
    static func parseMultiple(_ input: String) -> [TunnelServer] {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        if trimmed.hasPrefix("{") {
            if let catalogue = try? AdminConfigParser.parse(text: trimmed, local: true) {
                return catalogue.servers
            }
        }

        var content = trimmed
        if !trimmed.contains("://"),
           let data = decodeBase64Padded(trimmed),
           let decoded = String(data: data, encoding: .utf8),
           decoded.contains("://") {
            content = decoded
        }

        return content
            .components(separatedBy: .newlines)
            .compactMap { parseURI($0.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    static func parseURI(_ raw: String) -> TunnelServer? {
        let lower = raw.lowercased()
        if lower.hasPrefix("vless://") {
            return parseURLBased(raw, proto: .vless)
        } else if lower.hasPrefix("trojan://") {
            return parseURLBased(raw, proto: .trojan)
        } else if lower.hasPrefix("hysteria2://") || lower.hasPrefix("hy2://") {
            return parseURLBased(raw, proto: .hysteria2)
        } else if lower.hasPrefix("socks://") || lower.hasPrefix("socks5://") {
            return parseURLBased(raw, proto: .socks)
        } else if lower.hasPrefix("vmess://") {
            return parseVMess(raw)
        } else if lower.hasPrefix("ss://") {
            return parseShadowsocks(raw)
        }
        return nil
    }

    private static func parseURLBased(_ raw: String, proto: TunnelProtocol) -> TunnelServer? {
        guard let components = URLComponents(string: raw),
              let host = components.host, !host.isEmpty else {
            return nil
        }
        let port = components.port ?? (proto == .socks ? 1080 : 443)
        let queryItems = components.queryItems ?? []
        func q(_ key: String) -> String {
            queryItems.first(where: { $0.name.lowercased() == key.lowercased() })?.value ?? ""
        }
        let name = components.fragment?.removingPercentEncoding?.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = (name?.isEmpty == false) ? name! : "\(proto.rawValue) \(host)"
        let security = q("security").lowercased()
        let tls = proto == .hysteria2 || security == "tls" || security == "reality" || port == 443
        let net = proto == .hysteria2 ? "quic" : (q("type").isEmpty ? "tcp" : q("type"))
        let sni = q("sni").isEmpty ? (q("authority").isEmpty ? q("peer") : q("authority")) : q("sni")
        let serviceName = q("serviceName").isEmpty ? q("path") : q("serviceName")
        let authority = q("authority").isEmpty ? sni : q("authority")

        return TunnelServer(
            name: displayName,
            host: host,
            port: port,
            country: inferCountry(displayName),
            flag: inferFlag(displayName),
            proto: proto,
            network: net,
            tls: tls,
            uuidOrPassword: components.user ?? "",
            sni: sni,
            path: q("path"),
            serviceName: serviceName.isEmpty ? nil : serviceName,
            authority: authority.isEmpty ? nil : authority,
            flow: q("flow").isEmpty ? nil : q("flow"),
            fingerprint: q("fp").isEmpty ? nil : q("fp"),
            hostHeader: q("host").isEmpty ? nil : q("host"),
            isCustom: true,
            rawUri: raw
        )
    }

    private static func parseVMess(_ raw: String) -> TunnelServer? {
        let payload = String(raw.dropFirst("vmess://".count))
        guard let data = decodeBase64Padded(payload),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let host = obj["add"] as? String, !host.isEmpty else {
            return nil
        }
        let port: Int
        if let p = obj["port"] as? Int {
            port = p
        } else if let ps = obj["port"] as? String, let p = Int(ps) {
            port = p
        } else {
            port = 443
        }
        let name = (obj["ps"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = (name?.isEmpty == false) ? name! : "VMess \(host)"
        let tls = ((obj["tls"] as? String)?.lowercased() == "tls")

        return TunnelServer(
            name: displayName,
            host: host,
            port: port,
            country: inferCountry(displayName),
            flag: inferFlag(displayName),
            proto: .vmess,
            network: (obj["net"] as? String) ?? "ws",
            tls: tls,
            uuidOrPassword: (obj["id"] as? String) ?? "",
            sni: (obj["sni"] as? String) ?? (obj["host"] as? String) ?? "",
            path: (obj["path"] as? String) ?? "",
            isCustom: true,
            rawUri: raw
        )
    }

    private static func parseShadowsocks(_ raw: String) -> TunnelServer? {
        var remainder = String(raw.dropFirst("ss://".count))
        var remark = ""
        if let hashIndex = remainder.firstIndex(of: "#") {
            remark = String(remainder[remainder.index(after: hashIndex)...]).removingPercentEncoding ?? ""
            remainder = String(remainder[..<hashIndex])
        }
        if let atIndex = remainder.lastIndex(of: "@") {
            let userInfo = String(remainder[..<atIndex])
            let hostPort = String(remainder[remainder.index(after: atIndex)...])
            let parts = hostPort.split(separator: ":")
            guard parts.count >= 2, let port = Int(parts[1]) else { return nil }
            let host = String(parts[0])
            let name = remark.isEmpty ? "SS \(host)" : remark
            return TunnelServer(
                name: name,
                host: host,
                port: port,
                country: inferCountry(name),
                flag: inferFlag(name),
                proto: .shadowsocks,
                network: "tcp",
                tls: false,
                uuidOrPassword: userInfo,
                isCustom: true,
                rawUri: raw
            )
        } else if let data = decodeBase64Padded(remainder),
                  let decoded = String(data: data, encoding: .utf8) {
            return parseShadowsocks("ss://\(decoded)#\(remark)")
        }
        return nil
    }

    private static func decodeBase64Padded(_ input: String) -> Data? {
        var str = input
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let rem = str.count % 4
        if rem > 0 {
            str += String(repeating: "=", count: 4 - rem)
        }
        return Data(base64Encoded: str)
    }

    static func inferFlag(_ text: String) -> String {
        let lower = text.lowercased()
        if lower.contains("cambodia") || lower.contains("kh") || lower.contains("phnom") || lower.contains("mkg") { return "🇰🇭" }
        if lower.contains("singapore") || lower.contains("sg") { return "🇸🇬" }
        if lower.contains("thailand") || lower.contains("th") || lower.contains("bkk") { return "🇹🇭" }
        if lower.contains("vietnam") || lower.contains("vn") { return "🇻🇳" }
        if lower.contains("japan") || lower.contains("jp") || lower.contains("tokyo") { return "🇯🇵" }
        if lower.contains("korea") || lower.contains("kr") || lower.contains("seoul") { return "🇰🇷" }
        if lower.contains("usa") || lower.contains("us") || lower.contains("united states") { return "🇺🇸" }
        if lower.contains("hong kong") || lower.contains("hk") { return "🇭🇰" }
        if lower.contains("germany") || lower.contains("de") { return "🇩🇪" }
        return "🌐"
    }

    static func inferCountry(_ text: String) -> String {
        let lower = text.lowercased()
        if lower.contains("cambodia") || lower.contains("kh") || lower.contains("mkg") { return "Cambodia" }
        if lower.contains("singapore") || lower.contains("sg") { return "Singapore" }
        if lower.contains("thailand") || lower.contains("th") { return "Thailand" }
        if lower.contains("vietnam") || lower.contains("vn") { return "Vietnam" }
        if lower.contains("japan") || lower.contains("jp") { return "Japan" }
        if lower.contains("korea") || lower.contains("kr") { return "South Korea" }
        if lower.contains("usa") || lower.contains("us") { return "United States" }
        if lower.contains("hong kong") || lower.contains("hk") { return "Hong Kong" }
        return "Global"
    }
}
