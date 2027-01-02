import Foundation
import NetworkExtension
import TunnelKitOpenVPN
import Darwin

enum FastDnsConfigError: LocalizedError {
    case missingProfile
    case invalidBase64
    case profileParse(String)
    case protocolSetup(String)

    var errorDescription: String? {
        switch self {
        case .missingProfile: return "FastDNS server is missing its OpenVPN profile"
        case .invalidBase64: return "FastDNS ovpn_base64 is not valid Base64"
        case .profileParse(let detail): return "FastDNS OpenVPN profile error: \(detail)"
        case .protocolSetup(let detail): return "FastDNS tunnel setup error: \(detail)"
        }
    }
}

/// Builds the TunnelKit provider configuration for a FastDNS server from the
/// operator JSON (`config.ovpn` / `config.ovpn_base64`, `local_port`,
/// `dns_resolver`, optional `relay_domain`). The extension runs the DNS relay
/// on `local_port` and OpenVPN connects to `remote 127.0.0.1 local_port`.
enum FastDnsConfigBuilder {
    static func buildProtocol(
        for server: TunnelServer,
        appGroup: String,
        bundleID: String
    ) throws -> NETunnelProviderProtocol {
        let config = server.rawConfig ?? [:]
        let profileText = try profileText(from: config)
        let requestedPort = int(config["local_port"]) ?? 8080
        guard (1024...65535).contains(requestedPort) else {
            throw FastDnsConfigError.profileParse("local_port \(requestedPort) is out of range")
        }
        let localPort = freeUDPPort(preferred: requestedPort)
        let resolver = nonEmpty(config["dns_resolver"]) ?? "\(server.host):\(server.port)"
        let relayDomain = nonEmpty(config["relay_domain"])
        let cleaned = sanitizeProfile(profileText, localPort: localPort, resolver: resolver)

        let parsed: OpenVPN.ConfigurationParser.Result
        do {
            parsed = try OpenVPN.ConfigurationParser.parsed(fromContents: cleaned)
        } catch {
            throw FastDnsConfigError.profileParse(error.localizedDescription)
        }

        var providerConfig = OpenVPN.ProviderConfiguration(
            server.name,
            appGroup: appGroup,
            configuration: parsed.configuration
        )
        providerConfig.shouldDebug = false
        providerConfig.masksPrivateData = true

        let proto: NETunnelProviderProtocol
        do {
            proto = try providerConfig.asTunnelProtocol(withBundleIdentifier: bundleID, extra: nil)
        } catch {
            throw FastDnsConfigError.protocolSetup(error.localizedDescription)
        }
        proto.disconnectOnSleep = false
        var dictionary = proto.providerConfiguration ?? [:]
        dictionary["local_port"] = NSNumber(value: localPort)
        dictionary["dns_resolver"] = resolver
        if let relayDomain { dictionary["relay_domain"] = relayDomain }
        proto.providerConfiguration = dictionary
        proto.serverAddress = "127.0.0.1:\(localPort)"
        return proto
    }

    /// Reserves an available loopback UDP port in the host app. The extension
    /// then binds the same port, avoiding collisions with other local proxies.
    private static func freeUDPPort(preferred: Int) -> Int {
        for candidate in [preferred, 0] {
            let fd = Darwin.socket(AF_INET, Int32(SOCK_DGRAM), 0)
            guard fd >= 0 else { continue }
            var address = sockaddr_in()
            address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            address.sin_family = sa_family_t(AF_INET)
            address.sin_port = in_port_t(UInt16(candidate).bigEndian)
            let parsed = "127.0.0.1".withCString { host in
                withUnsafeMutablePointer(to: &address.sin_addr) { pointer in
                    pointer.withMemoryRebound(to: UInt8.self, capacity: MemoryLayout<in_addr>.size) { raw in
                        inet_pton(AF_INET, host, raw)
                    }
                }
            }
            guard parsed == 1 else {
                Darwin.close(fd)
                continue
            }
            let bound = withUnsafePointer(to: &address) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            if bound != 0 {
                Darwin.close(fd)
                continue
            }
            if candidate != 0 {
                Darwin.close(fd)
                return candidate
            }
            var actual = sockaddr_in()
            var length = socklen_t(MemoryLayout<sockaddr_in>.size)
            let named = withUnsafeMutablePointer(to: &actual) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    Darwin.getsockname(fd, $0, &length)
                }
            }
            Darwin.close(fd)
            if named == 0 {
                let port = Int(UInt16(bigEndian: actual.sin_port))
                if (1024...65535).contains(port) { return port }
            }
        }
        return preferred
    }

    private static func profileText(from config: [String: String]) throws -> String {
        if let inline = nonEmpty(config["ovpn"]) {
            return inline
        }
        if let encoded = nonEmpty(config["ovpn_base64"]) {
            let compact = encoded.filter { !$0.isWhitespace }
            guard let data = Data(base64Encoded: compact, options: [.ignoreUnknownCharacters]) else {
                throw FastDnsConfigError.invalidBase64
            }
            guard let text = String(data: data, encoding: .utf8), !text.isEmpty else {
                throw FastDnsConfigError.invalidBase64
            }
            return text
        }
        throw FastDnsConfigError.missingProfile
    }

    private static func sanitizeProfile(_ raw: String, localPort: Int, resolver: String) -> String {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let cleaned = cleanInlineBlocks(normalized)
        let lineList = cleaned
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)

        let resolverHost = resolver.split(separator: ":", maxSplits: 1).first.map(String.init) ?? resolver
        let resolverHostLower = resolverHost.lowercased()

        var filtered: [String] = []
        var hasDNS = false
        var hasRedirect = false
        var hasTunMtu = false
        var hasMssFix = false
        var hasKeepAlive = false
        var hasRoute = false
        var hasCipher = false
        var hasAuth = false

        for line in lineList {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let lower = trimmed.lowercased()
            if lower == "compress" || lower.hasPrefix("compress ") { continue }
            if lower == "comp-lzo" || lower.hasPrefix("comp-lzo ") { continue }
            if lower == "remote" || lower.hasPrefix("remote ") { continue }
            if lower == "proto" || lower.hasPrefix("proto ") { continue }
            if lower.hasPrefix("ca ") || lower.hasPrefix("cert ") || lower.hasPrefix("key ")
                || lower.hasPrefix("tls-auth ") || lower.hasPrefix("tls-crypt ") { continue }
            if lower.hasPrefix("dhcp-option dns") { hasDNS = true }
            if lower.hasPrefix("redirect-gateway") { hasRedirect = true }
            if lower.hasPrefix("tun-mtu") { hasTunMtu = true }
            if lower.hasPrefix("mssfix") { hasMssFix = true }
            if lower.hasPrefix("keepalive ") || lower.hasPrefix("ping ") || lower.hasPrefix("ping-restart ") {
                hasKeepAlive = true
            }
            if lower.hasPrefix("route "), !resolverHostLower.isEmpty,
               lower.contains(resolverHostLower), lower.contains("net_gateway") {
                hasRoute = true
            }
            if lower.hasPrefix("data-ciphers") || lower.hasPrefix("cipher ") { hasCipher = true }
            if lower.hasPrefix("auth ") { hasAuth = true }
            filtered.append(line)
        }

        var prefix: [String] = [
            "proto udp",
            "remote 127.0.0.1 \(localPort)",
        ]
        if !hasDNS {
            prefix.append("dhcp-option DNS 1.0.0.1")
            prefix.append("dhcp-option DNS 1.1.1.1")
        }
        if !hasRedirect { prefix.append("redirect-gateway def1") }
        if !hasTunMtu { prefix.append("tun-mtu 1300") }
        if !hasMssFix { prefix.append("mssfix 1000") }
        if !hasKeepAlive { prefix.append("keepalive 10 60") }
        if !hasCipher { prefix.append("data-ciphers AES-128-GCM:AES-256-GCM") }
        if !hasAuth { prefix.append("auth SHA512") }

        var output = prefix + filtered
        if !hasRoute, !resolverHost.isEmpty, resolverHost.contains(".") {
            output.append("route \(resolverHost) 255.255.255.255 net_gateway")
        }
        return output.joined(separator: "\n")
    }

    private static func cleanInlineBlocks(_ text: String) -> String {
        let blockPattern = #"(?is)<(ca|cert|key|tls-crypt|tls-auth)>\s*(.*?)\s*</\1>"#
        let pemPattern = #"(?s)-----BEGIN ([A-Za-z0-9 ]+?)-----.*?-----END \1-----"#
        guard let blockRegex = try? NSRegularExpression(pattern: blockPattern),
              let pemRegex = try? NSRegularExpression(pattern: pemPattern) else {
            return text
        }
        let source = text as NSString
        let output = NSMutableString(string: text)
        let matches = blockRegex.matches(in: text, range: NSRange(location: 0, length: source.length))
        for match in matches.reversed() {
            let tag = source.substring(with: match.range(at: 1)).lowercased()
            let body = source.substring(with: match.range(at: 2))
            let bodySource = body as NSString
            let pemMatches = pemRegex.matches(in: body, range: NSRange(location: 0, length: bodySource.length))
            let found = pemMatches.first { candidate in
                let label = bodySource.substring(with: candidate.range(at: 1)).uppercased()
                switch tag {
                case "ca", "cert": return label == "CERTIFICATE"
                case "key": return label.contains("PRIVATE KEY")
                case "tls-crypt", "tls-auth": return label == "OPENVPN STATIC KEY V1"
                default: return false
                }
            }
            guard let found else { continue }
            let pem = bodySource.substring(with: found.range)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            output.replaceCharacters(in: match.range, with: "<\(tag)>\n\(pem)\n</\(tag)>")
        }
        return output as String
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func int(_ value: String?) -> Int? {
        guard let value else { return nil }
        return Int(value.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
