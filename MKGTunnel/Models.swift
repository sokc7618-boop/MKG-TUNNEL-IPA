import Foundation

enum AppLanguage: String, CaseIterable, Codable, Identifiable {
    case auto = "auto"
    case english = "en"
    case khmer = "km"

    var id: String { rawValue }
    var displayName: String {
        switch self {
        case .auto: return "Auto (System)"
        case .english: return "English"
        case .khmer: return "ភាសាខ្មែរ"
        }
    }

    var resolvedIsKhmer: Bool {
        switch self {
        case .khmer: return true
        case .english: return false
        case .auto:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            return preferred.hasPrefix("km")
        }
    }
}

enum NetworkScope: String, CaseIterable, Codable, Identifiable {
    case remote = "Remote"
    case local = "Local"

    var id: String { rawValue }
}

enum TunnelProtocol: String, CaseIterable, Codable, Identifiable {
    case vless = "VLESS"
    case vmess = "VMess"
    case trojan = "Trojan"
    case shadowsocks = "Shadowsocks"
    case hysteria2 = "Hysteria 2"
    case openvpn = "OpenVPN"
    case fastdns = "FastDNS"
    case udpCustom = "UDP Custom"
    case slowdns = "SlowDNS"
    case socks = "SOCKS5"

    var id: String { rawValue }
    var badgeColorHex: String {
        switch self {
        case .vless: return "FF6A00"
        case .vmess: return "FF9500"
        case .trojan: return "C85D77"
        case .shadowsocks: return "C69A4B"
        case .hysteria2: return "7A5AF8"
        case .openvpn: return "34C759"
        case .fastdns: return "5FD57A"
        case .udpCustom: return "2E90FA"
        case .slowdns: return "FFB020"
        case .socks: return "8A8A8E"
        }
    }

    var isV2RayFamily: Bool {
        switch self {
        case .vless, .vmess, .trojan, .shadowsocks, .socks: return true
        default: return false
        }
    }

    var iosCoreStatus: String {
        switch self {
        case .vless: return "Xray-core (bundled gRPC/WS + TLS)"
        case .fastdns: return "FastDNS relay + OpenVPN (TunnelKit, bundled)"
        case .vmess, .trojan, .shadowsocks, .socks: return "Not supported by the bundled iOS engine yet"
        case .hysteria2: return "Not supported by the bundled iOS engine yet"
        case .openvpn: return "OpenVPN (TunnelKit, bundled)"
        case .udpCustom: return "Not supported by the bundled iOS engine yet"
        case .slowdns: return "Not supported by the bundled iOS engine yet"
        }
    }
}

enum ConnectionStatus: String, Codable {
    case disconnected
    case connecting
    case connected
    case reconnecting
    case disconnecting
}

struct TunnelServer: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var host: String
    var port: Int
    var country: String
    var flag: String
    var proto: TunnelProtocol
    var network: String = "ws"
    var tls: Bool = true
    var uuidOrPassword: String = ""
    var sni: String = ""
    var path: String = ""
    var serviceName: String? = nil
    var authority: String? = nil
    var flow: String? = nil
    var fingerprint: String? = nil
    var hostHeader: String? = nil
    var rawConfig: [String: String]? = nil
    var iconUrl: String? = nil
    var latency: Int? = nil
    var isCustom: Bool = false
    var isFavourite: Bool = false
    var isPremiumOnly: Bool = false
    var rawUri: String = ""

    var endpointText: String {
        "\(host):\(port)"
    }
}

enum WebsiteCarrier: String, CaseIterable, Identifiable {
    case metfone
    case cellcard
    case smart

    var id: String { rawValue }

    var title: String {
        switch self {
        case .metfone: return "Metfone"
        case .cellcard: return "Cellcard"
        case .smart: return "Smart Axiata"
        }
    }

    var fileSuffix: String {
        switch self {
        case .metfone: return ""
        case .cellcard: return "_cellcard"
        case .smart: return "_smart"
        }
    }
}

/// Selectable Network route from the operator JSON (`networks` array). It
/// overrides the endpoint Address/Port and Host/SNI of VLESS servers without
/// mutating the stored server entry.
struct NetworkProfile: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var address: String? = nil
    var host: String? = nil
    var sni: String? = nil
    var port: Int? = nil
    var iconUrl: String? = nil
    var note: String? = nil

    func apply(to server: TunnelServer) -> TunnelServer {
        guard server.proto == .vless else { return server }
        var updated = server
        if let address, !address.isEmpty { updated.host = address }
        if let port { updated.port = port }
        if let host, !host.isEmpty {
            updated.hostHeader = host
        }
        if let sni, !sni.isEmpty {
            updated.sni = sni
            updated.authority = sni
        }
        return updated
    }
}

enum LogLevel: String, CaseIterable, Codable, Identifiable {
    case all = "ALL"
    case info = "INFO"
    case vpn = "VPN"
    case warn = "WARN"
    case error = "ERROR"

    var id: String { rawValue }
}

struct LogEntry: Identifiable, Codable {
    var id: UUID = UUID()
    var timestamp: Date = Date()
    var level: LogLevel
    var tag: String
    var message: String

    var timeString: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: timestamp)
    }
}

struct SpeedTestResult: Identifiable, Codable {
    var id: UUID = UUID()
    var date: Date = Date()
    var pingMs: Int
    var downloadMbps: Double
    var uploadMbps: Double
    var serverName: String
}

struct PremiumPlan: Identifiable {
    let id: String
    let days: Int
    let title: String
    let price: String
    let amountUsd: Double
    let detail: String
    let badge: String?
}

enum PremiumCatalog {
    static let plans: [PremiumPlan] = [
        PremiumPlan(
            id: "7d",
            days: 7,
            title: "7 days",
            price: "$0.29",
            amountUsd: 0.29,
            detail: "7 days · unlimited",
            badge: nil
        ),
        PremiumPlan(
            id: "15d",
            days: 15,
            title: "15 days",
            price: "$0.59",
            amountUsd: 0.59,
            detail: "15 days · unlimited",
            badge: nil
        ),
        PremiumPlan(
            id: "30d",
            days: 30,
            title: "30 days",
            price: "$1.09",
            amountUsd: 1.09,
            detail: "30 days · unlimited",
            badge: "BEST VALUE"
        ),
    ]
}

struct DNSOption: Identifiable, Hashable {
    let id: String
    let name: String
    let primary: String
    let secondary: String
}

enum DNSCatalog {
    static let options: [DNSOption] = [
        DNSOption(id: "cf", name: "Cloudflare", primary: "1.1.1.1", secondary: "1.0.0.1"),
        DNSOption(id: "google", name: "Google DNS", primary: "8.8.8.8", secondary: "8.8.4.4"),
        DNSOption(id: "quad9", name: "Quad9", primary: "9.9.9.9", secondary: "149.112.112.112"),
        DNSOption(id: "adguard", name: "AdGuard DNS", primary: "94.140.14.14", secondary: "94.140.15.15"),
    ]
}
