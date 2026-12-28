import Foundation
import NetworkExtension
import TunnelKitOpenVPN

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
        let cleaned = sanitizeProfile(profileText)

        let parsed: OpenVPN.ConfigurationParser.Result
        do {
            parsed = try OpenVPN.ConfigurationParser.parsed(fromContents: cleaned)
        } catch {
            throw FastDnsConfigError.profileParse(error.localizedDescription)
        }

        let localPort = int(config["local_port"]) ?? 8080
        guard (1024...65535).contains(localPort) else {
            throw FastDnsConfigError.profileParse("local_port \(localPort) is out of range")
        }
        let resolver = nonEmpty(config["dns_resolver"]) ?? "\(server.host):\(server.port)"
        let relayDomain = nonEmpty(config["relay_domain"])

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
        dictionary["local_port"] = localPort
        dictionary["dns_resolver"] = resolver
        if let relayDomain { dictionary["relay_domain"] = relayDomain }
        proto.providerConfiguration = dictionary
        proto.serverAddress = "127.0.0.1:\(localPort)"
        return proto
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

    private static func sanitizeProfile(_ raw: String) -> String {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let cleaned = cleanInlineBlocks(normalized)
        let lineList = cleaned
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)

        let filtered = lineList.filter { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let lower = trimmed.lowercased()
            if lower == "compress" || lower.hasPrefix("compress ") { return false }
            if lower == "comp-lzo" || lower.hasPrefix("comp-lzo ") { return false }
            return true
        }
        // FastDNS profile must route all traffic through OpenVPN. Keep the
        // resolver's `route ... net_gateway` line so TunnelKit can translate it
        // into an excluded route and keep the DNS relay off the tunnel.
        let hasRedirect = lineList.contains { line in
            line.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("redirect-gateway")
        }
        let hasDNS = lineList.contains { line in
            line.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("dhcp-option dns")
        }
        let hasTunMtu = lineList.contains { line in
            let lower = line.trimmingCharacters(in: .whitespaces).lowercased()
            return lower == "tun-mtu" || lower.hasPrefix("tun-mtu ")
        }
        let hasMssFix = lineList.contains { line in
            let lower = line.trimmingCharacters(in: .whitespaces).lowercased()
            return lower == "mssfix" || lower.hasPrefix("mssfix ")
        }
        let hasKeepAlive = lineList.contains { line in
            let lower = line.trimmingCharacters(in: .whitespaces).lowercased()
            return lower.hasPrefix("keepalive ") || lower.hasPrefix("ping ") || lower.hasPrefix("ping-restart ")
        }
        var output = filtered
        if !hasDNS {
            output.insert("dhcp-option DNS 1.0.0.1", at: 0)
            output.insert("dhcp-option DNS 1.1.1.1", at: 0)
        }
        if !hasRedirect { output.insert("redirect-gateway def1", at: 0) }
        if !hasTunMtu { output.insert("tun-mtu 1300", at: 0) }
        if !hasMssFix { output.insert("mssfix 1000", at: 0) }
        if !hasKeepAlive { output.insert("keepalive 10 60", at: 0) }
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
