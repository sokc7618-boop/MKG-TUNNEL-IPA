import Foundation

/// Swift port of Android V2RayShareUri.kt — rebuilds share URIs from TunnelServer fields.
enum V2RayShareUri {
    static func build(from server: TunnelServer) -> String? {
        if !server.rawUri.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return server.rawUri
        }
        let host = server.host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty, (1...65535).contains(server.port) else { return nil }
        let authority = host.contains(":") && !host.hasPrefix("[") ? "[\(host)]:\(server.port)" : "\(host):\(server.port)"
        let fragment = encode(server.name.isEmpty ? host : server.name)

        switch server.proto {
        case .vless:
            let uuid = server.uuidOrPassword.isEmpty ? UUID().uuidString.lowercased() : server.uuidOrPassword
            var params: [(String, String)] = [
                ("type", server.network.isEmpty ? "tcp" : server.network),
                ("security", server.tls ? "tls" : "none"),
                ("encryption", "none"),
            ]
            if !server.sni.isEmpty { params.append(("sni", server.sni)) }
            if !server.path.isEmpty { params.append(("path", server.path)) }
            if let service = server.serviceName, !service.isEmpty { params.append(("serviceName", service)) }
            if let auth = server.authority, !auth.isEmpty { params.append(("authority", auth)) }
            if let flow = server.flow, !flow.isEmpty { params.append(("flow", flow)) }
            return "vless://\(encode(uuid))@\(authority)?\(query(params))#\(fragment)"

        case .trojan:
            let pass = server.uuidOrPassword
            guard !pass.isEmpty else { return nil }
            var params: [(String, String)] = [
                ("type", server.network.isEmpty ? "tcp" : server.network),
                ("security", "tls"),
            ]
            if !server.sni.isEmpty { params.append(("sni", server.sni)) }
            if !server.path.isEmpty { params.append(("path", server.path)) }
            return "trojan://\(encode(pass))@\(authority)?\(query(params))#\(fragment)"

        case .vmess:
            let payload: [String: Any] = [
                "v": "2",
                "ps": server.name.isEmpty ? host : server.name,
                "add": host,
                "port": server.port,
                "id": server.uuidOrPassword,
                "aid": 0,
                "scy": "auto",
                "net": server.network.isEmpty ? "ws" : server.network,
                "type": "none",
                "host": server.sni,
                "path": server.path,
                "tls": server.tls ? "tls" : "",
                "sni": server.sni,
            ]
            guard let data = try? JSONSerialization.data(withJSONObject: payload) else { return nil }
            let encoded = data.base64EncodedString().replacingOccurrences(of: "=", with: "")
            return "vmess://\(encoded)#\(fragment)"

        case .shadowsocks:
            guard !server.uuidOrPassword.isEmpty else { return nil }
            let userInfo = Data(server.uuidOrPassword.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")
            return "ss://\(userInfo)@\(authority)#\(fragment)"

        case .hysteria2:
            var params: [(String, String)] = []
            if !server.sni.isEmpty { params.append(("sni", server.sni)) }
            let q = params.isEmpty ? "" : "?\(query(params))"
            return "hysteria2://\(encode(server.uuidOrPassword))@\(authority)\(q)#\(fragment)"

        case .socks:
            let auth = server.uuidOrPassword.isEmpty ? "" : "\(encode(server.uuidOrPassword))@"
            return "socks://\(auth)\(authority)#\(fragment)"

        default:
            return nil
        }
    }

    private static func query(_ params: [(String, String)]) -> String {
        params.map { "\(encode($0.0))=\(encode($0.1))" }.joined(separator: "&")
    }

    private static func encode(_ value: String) -> String {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&=?#/")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
