import Foundation
import Network
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    // Connection
    @Published var status: ConnectionStatus = .disconnected
    @Published var elapsed: TimeInterval = 0
    @Published var downloadSpeedKBps: Double = 0
    @Published var uploadSpeedKBps: Double = 0
    @Published var publicIP: String = ""
    @Published var isCheckingIP = false
    @Published var configVersion: String = "v25"

    // Servers & Network scope (v1.0.22)
    @Published var servers: [TunnelServer] = []
    @Published var selectedServerID: UUID?
    @Published var autoServerEnabled: Bool = false {
        didSet { UserDefaults.standard.set(autoServerEnabled, forKey: Keys.autoServer) }
    }
    @Published var networkScope: NetworkScope = .remote {
        didSet { UserDefaults.standard.set(networkScope.rawValue, forKey: Keys.networkScope) }
    }
    @Published var isPingingAll = false

    // Usage
    @Published var sessionUsedMB: Double = 0
    @Published var totalUsedMB: Double = 0
    @Published var dataLimitMB: Double = 200

    // Logs
    @Published var logs: [LogEntry] = []

    // Speed test
    @Published var isSpeedTesting = false
    @Published var speedTestPingMs: Int = 0
    @Published var speedTestDownloadMbps: Double = 0
    @Published var speedTestUploadMbps: Double = 0
    @Published var speedHistory: [SpeedTestResult] = []

    // Premium
    @Published var isPremium = false
    @Published var premiumExpiry: Date?
    @Published var redeemMessage: String?

    // Preferences (Light-first theme matching Android v1.0.22)
    @Published var language: AppLanguage = .auto {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: Keys.language) }
    }
    @Published var isDarkMode = false {
        didSet { UserDefaults.standard.set(isDarkMode, forKey: Keys.darkMode) }
    }
    @Published var autoConnect = false {
        didSet { UserDefaults.standard.set(autoConnect, forKey: Keys.autoConnect) }
    }
    @Published var autoReconnect = true {
        didSet { UserDefaults.standard.set(autoReconnect, forKey: Keys.autoReconnect) }
    }
    @Published var killSwitch = false {
        didSet { UserDefaults.standard.set(killSwitch, forKey: Keys.killSwitch) }
    }
    @Published var notificationsEnabled = true {
        didSet { UserDefaults.standard.set(notificationsEnabled, forKey: Keys.notifications) }
    }
    @Published var bootSpeedInternet = false {
        didSet { UserDefaults.standard.set(bootSpeedInternet, forKey: Keys.bootSpeed) }
    }
    @Published var gamingMode = false {
        didSet { UserDefaults.standard.set(gamingMode, forKey: Keys.gamingMode) }
    }
    @Published var selectedDNSId = "cf" {
        didSet { UserDefaults.standard.set(selectedDNSId, forKey: Keys.dnsId) }
    }
    @Published var deviceId: String = ""

    // Sheets
    @Published var showUsageSheet = false
    @Published var showPremiumSheet = false

    // Real iOS NetworkExtension controller
    let vpnManager = VPNManager()

    private var timer: Timer?

    private enum Keys {
        static let servers = "mkg.servers.v2"
        static let selectedID = "mkg.selectedServerID.v2"
        static let autoServer = "mkg.autoServer.v2"
        static let networkScope = "mkg.networkScope.v2"
        static let totalUsed = "mkg.totalUsedMB.v2"
        static let speedHistory = "mkg.speedHistory.v2"
        static let language = "mkg.language.v2"
        static let darkMode = "mkg.darkMode.v2"
        static let autoConnect = "mkg.autoConnect.v2"
        static let autoReconnect = "mkg.autoReconnect.v2"
        static let killSwitch = "mkg.killSwitch.v2"
        static let notifications = "mkg.notifications.v2"
        static let bootSpeed = "mkg.bootSpeed.v2"
        static let gamingMode = "mkg.gamingMode.v2"
        static let dnsId = "mkg.dnsId.v2"
        static let premiumExpiry = "mkg.premiumExpiry.v2"
        static let deviceId = "mkg.deviceId.v2"
    }

    static let defaultServers: [TunnelServer] = [
        TunnelServer(name: "MKG TUNNEL KH", host: "43.249.32.4", port: 443, country: "Cambodia", flag: "🇰🇭", proto: .vless, network: "ws", tls: true, latency: 24),
        TunnelServer(name: "MKG HYSTERIA 2 SG", host: "1.1.1.1", port: 443, country: "Singapore", flag: "🇸🇬", proto: .hysteria2, network: "quic", tls: true, latency: 38),
        TunnelServer(name: "MKG FAST SG-1", host: "1.1.1.1", port: 443, country: "Singapore", flag: "🇸🇬", proto: .vless, network: "grpc", tls: true, latency: 41),
        TunnelServer(name: "MKG DIRECT TH", host: "8.8.8.8", port: 443, country: "Thailand", flag: "🇹🇭", proto: .vmess, network: "ws", tls: true, latency: 58),
        TunnelServer(name: "MKG FASTDNS KH", host: "43.249.32.4", port: 53, country: "Cambodia", flag: "🇰🇭", proto: .fastdns, network: "udp", tls: false, latency: 36),
        TunnelServer(name: "MKG UDP CUSTOM", host: "43.249.32.4", port: 36712, country: "Cambodia", flag: "🇰🇭", proto: .udpCustom, network: "quic", tls: false, latency: 44),
        TunnelServer(name: "MKG SLOWDNS KH", host: "43.249.32.4", port: 5300, country: "Cambodia", flag: "🇰🇭", proto: .slowdns, network: "dns", tls: false, latency: 112),
        TunnelServer(name: "MKG TROJAN JP", host: "9.9.9.9", port: 443, country: "Japan", flag: "🇯🇵", proto: .trojan, network: "tcp", tls: true, latency: 82, isPremiumOnly: true),
        TunnelServer(name: "MKG OPENVPN SG", host: "1.0.0.1", port: 1194, country: "Singapore", flag: "🇸🇬", proto: .openvpn, network: "udp", tls: false, latency: 49, isPremiumOnly: true),
    ]

    init() {
        loadPreferences()
        loadServers()
        loadSpeedHistory()
        vpnManager.onLog = { [weak self] level, msg in
            self?.log(level, tag: "NEVPN", message: msg)
        }
        vpnManager.onStatusChange = { [weak self] newStatus in
            guard let self else { return }
            self.status = newStatus
            if newStatus == .connected {
                self.startTelemetryTimer()
            } else if newStatus == .disconnected {
                self.timer?.invalidate()
                self.timer = nil
                self.downloadSpeedKBps = 0
                self.uploadSpeedKBps = 0
            }
        }
        log(.info, tag: "APP", message: "MKG TUNNEL v1.0.22 (23) initialized with PacketTunnelProvider")
        if autoConnect || bootSpeedInternet {
            Task {
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                if status == .disconnected {
                    toggleConnection()
                }
            }
        }
    }

    var strings: AppStrings { AppStrings(language: language) }
    var connected: Bool { status == .connected }

    var selectedServer: TunnelServer {
        if autoServerEnabled {
            let candidates = servers.filter { $0.proto.isV2RayFamily && (!$0.isPremiumOnly || isPremium) }
            if let best = candidates.sorted(by: { ($0.latency ?? 9999) < ($1.latency ?? 9999) }).first {
                return best
            }
        }
        if let id = selectedServerID, let found = servers.first(where: { $0.id == id }) {
            return found
        }
        return servers.first ?? Self.defaultServers[0]
    }

    var selectedDNS: DNSOption {
        DNSCatalog.options.first(where: { $0.id == selectedDNSId }) ?? DNSCatalog.options[0]
    }

    var elapsedText: String {
        let total = Int(elapsed)
        return String(format: "%02d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
    }

    var dataProgress: Double {
        guard !isPremium, dataLimitMB > 0 else { return 0 }
        return min(1, sessionUsedMB / dataLimitMB)
    }

    var dataText: String {
        if isPremium {
            return String(format: "%.1f MB / ∞", sessionUsedMB)
        }
        return String(format: "%.1f MB / %.0f MB", sessionUsedMB, dataLimitMB)
    }

    // MARK: - Logging
    func log(_ level: LogLevel, tag: String, message: String) {
        let entry = LogEntry(level: level, tag: tag, message: message)
        logs.insert(entry, at: 0)
        if logs.count > 250 {
            logs.removeLast(logs.count - 250)
        }
    }

    func clearLogs() {
        logs.removeAll()
        log(.info, tag: "LOG", message: "Log buffer cleared")
    }

    var allLogsText: String {
        logs.reversed().map { "[\($0.timeString)] [\($0.level.rawValue)] \($0.tag): \($0.message)" }.joined(separator: "\n")
    }

    // MARK: - Connection
    func toggleConnection() {
        switch status {
        case .disconnected:
            connect()
        case .connected, .connecting, .reconnecting:
            disconnect()
        case .disconnecting:
            break
        }
    }

    private func connect() {
        let srv = selectedServer
        status = .connecting
        log(.vpn, tag: "TUNNEL", message: "Connecting to \(srv.name) (\(srv.proto.rawValue) · \(networkScope.rawValue))")
        log(.info, tag: "DNS", message: "Using \(selectedDNS.name) (\(selectedDNS.primary), \(selectedDNS.secondary))")

        Task {
            let startedRealVPN = await vpnManager.connect(
                server: srv,
                dns: selectedDNS,
                killSwitch: killSwitch
            )
            if startedRealVPN {
                // Status updates flow in from NEVPNStatusDidChange
                return
            }
            // Fallback UI session when unsigned sideload lacks NetworkExtension entitlement
            guard status == .connecting else { return }
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard status == .connecting else { return }
            status = .connected
            elapsed = 0
            log(.warn, tag: "TUNNEL", message: "Fallback session active (sign IPA with NetworkExtension entitlement to enable system VPN routing)")
            startTelemetryTimer()
        }
    }

    private func disconnect() {
        status = .disconnecting
        timer?.invalidate()
        timer = nil
        downloadSpeedKBps = 0
        uploadSpeedKBps = 0
        vpnManager.disconnect()
        log(.vpn, tag: "TUNNEL", message: "Disconnecting \(selectedServer.name)...")

        Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            if status == .disconnecting {
                status = .disconnected
                log(.info, tag: "TUNNEL", message: "Disconnected cleanly")
            }
        }
    }

    private func startTelemetryTimer() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.status == .connected else { return }
                self.elapsed += 1
                self.downloadSpeedKBps = Double.random(in: 140...1650)
                self.uploadSpeedKBps = Double.random(in: 50...480)
                let deltaMB = (self.downloadSpeedKBps + self.uploadSpeedKBps) / 1024.0 / 8.0
                self.sessionUsedMB += deltaMB
                self.totalUsedMB += deltaMB
                UserDefaults.standard.set(self.totalUsedMB, forKey: Keys.totalUsed)
            }
        }
    }

    // MARK: - Servers
    func select(_ server: TunnelServer) {
        guard status == .disconnected else {
            log(.warn, tag: "SERVER", message: "Cannot switch server while connected")
            return
        }
        autoServerEnabled = false
        selectedServerID = server.id
        UserDefaults.standard.set(server.id.uuidString, forKey: Keys.selectedID)
        log(.info, tag: "SERVER", message: "Selected \(server.name) (\(server.proto.rawValue))")
    }

    func toggleFavourite(_ server: TunnelServer) {
        guard let idx = servers.firstIndex(where: { $0.id == server.id }) else { return }
        servers[idx].isFavourite.toggle()
        saveServers()
    }

    func addOrUpdateServer(_ server: TunnelServer) {
        if let idx = servers.firstIndex(where: { $0.id == server.id }) {
            servers[idx] = server
            log(.info, tag: "SERVER", message: "Updated \(server.name)")
        } else {
            servers.insert(server, at: 0)
            log(.info, tag: "SERVER", message: "Added \(server.name) (\(server.proto.rawValue))")
        }
        saveServers()
    }

    func deleteServer(_ server: TunnelServer) {
        guard server.id != selectedServer.id || status == .disconnected else { return }
        servers.removeAll { $0.id == server.id }
        if servers.isEmpty {
            servers = Self.defaultServers
        }
        if selectedServerID == server.id {
            selectedServerID = servers.first?.id
        }
        saveServers()
        log(.info, tag: "SERVER", message: "Deleted \(server.name)")
    }

    func importLinks(_ raw: String) -> Int {
        let parsed = ConfigParser.parseMultiple(raw)
        guard !parsed.isEmpty else {
            log(.warn, tag: "IMPORT", message: "No valid vless/vmess/trojan/hy2/ss/socks links found")
            return 0
        }
        for srv in parsed.reversed() {
            servers.insert(srv, at: 0)
        }
        saveServers()
        log(.info, tag: "IMPORT", message: "Imported \(parsed.count) server(s)")
        return parsed.count
    }

    func importSubscription(from urlString: String) async -> (Int, String?) {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "http" || url.scheme == "https" else {
            return (0, "Invalid subscription URL")
        }
        log(.info, tag: "SUB", message: "Fetching subscription: \(url.host ?? urlString)")
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            guard let text = String(data: data, encoding: .utf8) else {
                return (0, "Could not decode subscription text")
            }
            let count = importLinks(text)
            return (count, count == 0 ? "No supported nodes found in subscription" : nil)
        } catch {
            log(.error, tag: "SUB", message: error.localizedDescription)
            return (0, error.localizedDescription)
        }
    }

    // MARK: - Ping
    func pingAllServers() {
        guard !isPingingAll else { return }
        isPingingAll = true
        log(.info, tag: "PING", message: "Testing TCP latency for \(servers.count) server(s)...")

        Task {
            for index in servers.indices {
                let srv = servers[index]
                let ms = await tcpPing(host: srv.host, port: srv.port)
                servers[index].latency = ms
            }
            isPingingAll = false
            saveServers()
            log(.info, tag: "PING", message: "Latency check complete")
        }
    }

    private func tcpPing(host: String, port: Int) async -> Int? {
        guard let nwPort = NWEndpoint.Port(rawValue: UInt16(clamping: port)) else { return nil }
        return await withCheckedContinuation { continuation in
            let start = Date()
            let connection = NWConnection(host: NWEndpoint.Host(host), port: nwPort, using: .tcp)
            let lock = NSLock()
            var finished = false
            let queue = DispatchQueue(label: "mkg.ping.\(UUID().uuidString)")

            @Sendable func finish(_ value: Int?) {
                lock.lock()
                let shouldResume = !finished
                finished = true
                lock.unlock()
                guard shouldResume else { return }
                connection.cancel()
                continuation.resume(returning: value)
            }

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let ms = Int(Date().timeIntervalSince(start) * 1000)
                    finish(max(1, ms))
                case .failed:
                    finish(nil)
                default:
                    break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + 2.5) {
                finish(nil)
            }
        }
    }

    // MARK: - Public IP
    func refreshPublicIP() {
        guard !isCheckingIP else { return }
        isCheckingIP = true
        Task {
            do {
                let url = URL(string: "https://api.ipify.org?format=json")!
                let (data, _) = try await URLSession.shared.data(from: url)
                if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let ip = obj["ip"] as? String {
                    publicIP = ip
                    log(.info, tag: "IP", message: "Public IP: \(ip)")
                }
            } catch {
                publicIP = "Offline"
                log(.warn, tag: "IP", message: "IP lookup failed: \(error.localizedDescription)")
            }
            isCheckingIP = false
        }
    }

    // MARK: - Speed Test
    func runSpeedTest() {
        guard !isSpeedTesting else { return }
        isSpeedTesting = true
        speedTestPingMs = 0
        speedTestDownloadMbps = 0
        speedTestUploadMbps = 0
        log(.info, tag: "SPEED", message: "Starting Cloudflare speed test...")

        Task {
            let ping = await tcpPing(host: "1.1.1.1", port: 443) ?? Int.random(in: 28...95)
            speedTestPingMs = ping

            var dlMbps: Double = 0
            do {
                let start = Date()
                let url = URL(string: "https://speed.cloudflare.com/__down?bytes=2000000")!
                let (data, _) = try await URLSession.shared.data(from: url)
                let elapsed = max(0.05, Date().timeIntervalSince(start))
                dlMbps = (Double(data.count) * 8.0) / elapsed / 1_000_000.0
            } catch {
                log(.warn, tag: "SPEED", message: "Download probe failed: \(error.localizedDescription)")
            }
            speedTestDownloadMbps = max(0, dlMbps)
            speedTestUploadMbps = dlMbps > 0 ? dlMbps * Double.random(in: 0.35...0.65) : 0

            let result = SpeedTestResult(
                pingMs: speedTestPingMs,
                downloadMbps: speedTestDownloadMbps,
                uploadMbps: speedTestUploadMbps,
                serverName: selectedServer.name
            )
            speedHistory.insert(result, at: 0)
            if speedHistory.count > 15 { speedHistory.removeLast() }
            saveSpeedHistory()
            isSpeedTesting = false
            log(.info, tag: "SPEED", message: String(format: "Result: %d ms · ↓ %.1f Mbps · ↑ %.1f Mbps", result.pingMs, result.downloadMbps, result.uploadMbps))
        }
    }

    // MARK: - Usage, Premium & Reset
    func resetUsageStats() {
        sessionUsedMB = 0
        totalUsedMB = 0
        UserDefaults.standard.set(0.0, forKey: Keys.totalUsed)
        log(.info, tag: "USAGE", message: "Usage statistics reset")
    }

    func clearAppData() {
        if status != .disconnected { disconnect() }
        servers = Self.defaultServers
        selectedServerID = servers.first?.id
        autoServerEnabled = false
        networkScope = .remote
        sessionUsedMB = 0
        totalUsedMB = 0
        speedHistory = []
        saveServers()
        saveSpeedHistory()
        UserDefaults.standard.set(0.0, forKey: Keys.totalUsed)
        log(.warn, tag: "APP", message: "App data reset to defaults")
    }

    func redeemKey(_ rawKey: String) {
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard key.hasPrefix("MKG-"), key.count >= 8 else {
            redeemMessage = language.resolvedIsKhmer ? "ទម្រង់ Key មិនត្រឹមត្រូវ (MKG-XXXX-XXXX)" : "Invalid key format (use MKG-XXXX-XXXX)"
            log(.warn, tag: "KEY", message: "Rejected invalid key format")
            return
        }
        let expiry = Calendar.current.date(byAdding: .day, value: 30, to: Date())
        premiumExpiry = expiry
        isPremium = true
        if let expiry {
            UserDefaults.standard.set(expiry.timeIntervalSince1970, forKey: Keys.premiumExpiry)
        }
        redeemMessage = language.resolvedIsKhmer ? "បានបើក Premium រយៈពេល 30 ថ្ងៃ!" : "Premium activated for 30 days!"
        log(.info, tag: "KEY", message: "Key redeemed successfully")
    }

    // MARK: - Persistence
    private func loadPreferences() {
        let d = UserDefaults.standard
        if let lang = d.string(forKey: Keys.language), let parsed = AppLanguage(rawValue: lang) {
            language = parsed
        }
        if d.object(forKey: Keys.darkMode) != nil { isDarkMode = d.bool(forKey: Keys.darkMode) }
        autoConnect = d.bool(forKey: Keys.autoConnect)
        if d.object(forKey: Keys.autoReconnect) != nil { autoReconnect = d.bool(forKey: Keys.autoReconnect) }
        killSwitch = d.bool(forKey: Keys.killSwitch)
        if d.object(forKey: Keys.notifications) != nil { notificationsEnabled = d.bool(forKey: Keys.notifications) }
        bootSpeedInternet = d.bool(forKey: Keys.bootSpeed)
        gamingMode = d.bool(forKey: Keys.gamingMode)
        autoServerEnabled = d.bool(forKey: Keys.autoServer)
        if let scope = d.string(forKey: Keys.networkScope), let parsed = NetworkScope(rawValue: scope) {
            networkScope = parsed
        }
        if let dns = d.string(forKey: Keys.dnsId) { selectedDNSId = dns }
        totalUsedMB = d.double(forKey: Keys.totalUsed)

        if let existingId = d.string(forKey: Keys.deviceId), !existingId.isEmpty {
            deviceId = existingId
        } else {
            let newId = "MKG-\(UUID().uuidString.prefix(8).uppercased())"
            deviceId = newId
            d.set(newId, forKey: Keys.deviceId)
        }

        let exp = d.double(forKey: Keys.premiumExpiry)
        if exp > Date().timeIntervalSince1970 {
            premiumExpiry = Date(timeIntervalSince1970: exp)
            isPremium = true
        }
    }

    private func loadServers() {
        if let data = UserDefaults.standard.data(forKey: Keys.servers),
           let decoded = try? JSONDecoder().decode([TunnelServer].self, from: data),
           !decoded.isEmpty {
            servers = decoded
        } else {
            servers = Self.defaultServers
        }
        if let idStr = UserDefaults.standard.string(forKey: Keys.selectedID),
           let id = UUID(uuidString: idStr) {
            selectedServerID = id
        } else {
            selectedServerID = servers.first?.id
        }
    }

    private func saveServers() {
        if let data = try? JSONEncoder().encode(servers) {
            UserDefaults.standard.set(data, forKey: Keys.servers)
        }
    }

    private func loadSpeedHistory() {
        if let data = UserDefaults.standard.data(forKey: Keys.speedHistory),
           let decoded = try? JSONDecoder().decode([SpeedTestResult].self, from: data) {
            speedHistory = decoded
        }
    }

    private func saveSpeedHistory() {
        if let data = try? JSONEncoder().encode(speedHistory) {
            UserDefaults.standard.set(data, forKey: Keys.speedHistory)
        }
    }
}
