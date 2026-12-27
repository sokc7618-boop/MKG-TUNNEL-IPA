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
        let tls = proto == .hysteria2 || security == "tls" || security == "reality"
            || (security.isEmpty && (proto == .vless || proto == .trojan) && port == 443)
        let net = proto == .hysteria2 ? "quic" : (q("type").isEmpty ? "tcp" : q("type"))
        let sni = q("sni").isEmpty ? (q("authority").isEmpty ? q("peer") : q("authority")) : q("sni")
        let serviceName = q("serviceName").isEmpty ? q("path") : q("serviceName")
        let authority = q("authority").isEmpty ? sni : q("authority")
        let effectiveSecurity = q("security").isEmpty ? (tls ? "tls" : "none") : security
        var rawConfig: [String: String] = [
            "security": effectiveSecurity,
            "network": net,
            "sni": sni,
            "path": q("path"),
            "authority": authority,
        ]
        if !serviceName.isEmpty { rawConfig["service_name"] = serviceName }
        if !q("flow").isEmpty { rawConfig["flow"] = q("flow") }
        if !q("fp").isEmpty { rawConfig["fingerprint"] = q("fp") }
        if !q("pbk").isEmpty { rawConfig["public_key"] = q("pbk") }
        if !q("sid").isEmpty { rawConfig["short_id"] = q("sid") }
        if !q("spx").isEmpty { rawConfig["spider_x"] = q("spx") }
        if !q("alpn").isEmpty { rawConfig["alpn"] = q("alpn") }
        if !q("host").isEmpty { rawConfig["host"] = q("host") }
        if !q("mode").isEmpty { rawConfig["mode"] = q("mode") }
        if !q("headerType").isEmpty { rawConfig["header_type"] = q("headerType") }
        if proto == .socks {
            rawConfig["username"] = components.user?.removingPercentEncoding ?? components.user ?? ""
            rawConfig["password"] = components.password?.removingPercentEncoding ?? components.password ?? ""
        }
        if proto == .trojan {
            rawConfig["password"] = components.user?.removingPercentEncoding ?? components.user ?? ""
        }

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
            rawConfig: rawConfig,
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
        let net = (obj["net"] as? String) ?? "ws"
        let hostHeader = (obj["host"] as? String) ?? ""
        let sni = (obj["sni"] as? String) ?? hostHeader
        let path = (obj["path"] as? String) ?? ""
        let uuid = (obj["id"] as? String) ?? ""
        let aid = (obj["aid"] as? Int).map(String.init) ?? (obj["aid"] as? String) ?? "0"
        let cipher = (obj["scy"] as? String) ?? "auto"
        var rawConfig: [String: String] = [
            "id": uuid,
            "uuid": uuid,
            "alterId": aid,
            "security": tls ? "tls" : "none",
            "network": net,
            "path": path,
            "host": hostHeader,
            "sni": sni,
            "cipher": cipher,
        ]
        if let type = obj["type"] as? String, !type.isEmpty { rawConfig["header_type"] = type }

        return TunnelServer(
            name: displayName,
            host: host,
            port: port,
            country: inferCountry(displayName),
            flag: inferFlag(displayName),
            proto: .vmess,
            network: net,
            tls: tls,
            uuidOrPassword: uuid,
            sni: sni,
            path: path,
            serviceName: net.lowercased() == "grpc" ? path : nil,
            hostHeader: hostHeader.isEmpty ? nil : hostHeader,
            rawConfig: rawConfig,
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
            let hostOnly = hostPort.split(separator: "?", maxSplits: 1).first.map(String.init) ?? hostPort
            let portPart = hostOnly.split(separator: "/", maxSplits: 1).first.map(String.init) ?? hostOnly
            let parts = portPart.split(separator: ":")
            guard parts.count >= 2, let port = Int(parts[1]) else { return nil }
            let host = String(parts[0])
            let name = remark.isEmpty ? "SS \(host)" : remark
            let decodedUser = decodeBase64Padded(userInfo).flatMap { String(data: $0, encoding: .utf8) }
                ?? userInfo.removingPercentEncoding
                ?? userInfo
            let methodPassword = decodedUser.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            let method = methodPassword.first.map(String.init) ?? ""
            let password = methodPassword.count > 1 ? String(methodPassword[1]) : ""
            var rawConfig: [String: String] = [
                "method": method,
                "password": password,
                "network": "tcp",
                "security": "none",
            ]
            if let query = remainder.split(separator: "?", maxSplits: 1).dropFirst().first {
                for pair in query.split(separator: "&") {
                    let kv = pair.split(separator: "=", maxSplits: 1)
                    if kv.count == 2, kv[0].lowercased() == "plugin" {
                        rawConfig["plugin"] = String(kv[1]).removingPercentEncoding ?? String(kv[1])
                    }
                }
            }
            return TunnelServer(
                name: name,
                host: host,
                port: port,
                country: inferCountry(name),
                flag: inferFlag(name),
                proto: .shadowsocks,
                network: "tcp",
                tls: false,
                uuidOrPassword: password,
                sni: host,
                rawConfig: rawConfig,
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
