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
        let lines = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)

        let filtered = lines.filter { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let lower = trimmed.lowercased()
            if lower == "compress" || lower.hasPrefix("compress ") { return false }
            if lower == "comp-lzo" || lower.hasPrefix("comp-lzo ") { return false }
            if lower.hasPrefix("route ") && lower.contains("net_gateway") { return false }
            return true
        }
        return filtered.joined(separator: "\n")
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
