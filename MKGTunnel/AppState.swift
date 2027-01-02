import Foundation
import Network
import SwiftUI
import UIKit

@MainActor
final class AppState: ObservableObject {
    // Connection
    @Published var status: ConnectionStatus = .disconnected
    @Published var elapsed: TimeInterval = 0
    @Published var downloadSpeedKBps: Double = 0
    @Published var uploadSpeedKBps: Double = 0
    @Published var downloadBytes: UInt64 = 0
    @Published var uploadBytes: UInt64 = 0
    @Published var publicIP: String = ""
    @Published var isCheckingIP = false
    @Published var configVersion: String = "v26"
    @Published var isUpdatingCatalogue = false
    @Published var catalogueStatus: String? = nil
    @Published var websiteImportNotice: String? = nil
    @Published var websiteImportSuccess = false

    // Servers & Network scope (v1.0.22)
    @Published var servers: [TunnelServer] = []
    @Published var selectedServerID: UUID?
    @Published var autoServerEnabled: Bool = false {
        didSet { UserDefaults.standard.set(autoServerEnabled, forKey: Keys.autoServer) }
    }
    @Published var networkScope: NetworkScope = .remote {
        didSet { UserDefaults.standard.set(networkScope.rawValue, forKey: Keys.networkScope) }
    }
    @Published var networks: [NetworkProfile] = []
    @Published var warpIP: String = "" {
        didSet { UserDefaults.standard.set(warpIP, forKey: Keys.warpIP) }
    }
    @Published var selectedNetworkId: String? = nil {
        didSet {
            if let id = selectedNetworkId {
                UserDefaults.standard.set(id, forKey: Keys.selectedNetwork)
            } else {
                UserDefaults.standard.removeObject(forKey: Keys.selectedNetwork)
            }
        }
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
    @Published var redeemIsError = false
    private var redeemedKeyIDs: Set<String> = []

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
        didSet {
            UserDefaults.standard.set(notificationsEnabled, forKey: Keys.notifications)
            if notificationsEnabled { NotificationService.shared.requestAuthorizationIfNeeded() }
        }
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
    @Published var hwid: String = ""

    // Sheets
    @Published var showUsageSheet = false
    @Published var showPremiumSheet = false

    // Real iOS NetworkExtension controller
    let vpnManager = VPNManager()

    private var timer: Timer?
    private var lastStatsDown: UInt64 = 0
    private var lastStatsUp: UInt64 = 0
    private var statsRequestInFlight = false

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
        static let catalogueUpdated = "mkg.catalogueUpdated.v2"
        static let catalogueVersion = "mkg.catalogueVersion.v2"
        static let networks = "mkg.networks.v2"
        static let selectedNetwork = "mkg.selectedNetworkID.v2"
        static let hwid = "mkg.hwid.v2"
        static let warpIP = "mkg.warpIP.v2"
        static let redeemedKeys = "mkg.redeemedKeyIDs.v2"
    }

    static let defaultServers: [TunnelServer] = []

    init() {
        loadPreferences()
        loadServers()
        loadNetworks()
        loadSpeedHistory()
        vpnManager.onLog = { [weak self] level, msg in
            self?.log(level, tag: "NEVPN", message: msg)
        }
        vpnManager.onStatusChange = { [weak self] newStatus in
            guard let self else { return }
            let previous = self.status
            self.status = newStatus
            if newStatus == .connected {
                self.startTelemetryTimer()
                if previous != .connected && self.notificationsEnabled {
                    NotificationService.shared.notifyConnected(
                        serverName: self.selectedServer?.name ?? "VPN",
                        networkName: self.networkCardServer?.name ?? self.selectedNetwork?.name,
                        isKhmer: self.language.resolvedIsKhmer
                    )
                }
            } else if newStatus == .disconnected {
                self.timer?.invalidate()
                self.timer = nil
                self.downloadSpeedKBps = 0
                self.uploadSpeedKBps = 0
            }
        }
        if notificationsEnabled {
            NotificationService.shared.requestAuthorizationIfNeeded()
        }
        log(.info, tag: "APP", message: "MKG TUNNEL v1.1.6 (30) initialized with Xray-core + FastDNS/OpenVPN engine")
        let currentAppVersion = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.1.6"
        let seenAppVersion = UserDefaults.standard.string(forKey: "mkg.appVersionSeen.v2")
        let appVersionChanged = seenAppVersion != currentAppVersion
        if appVersionChanged {
            UserDefaults.standard.set(currentAppVersion, forKey: "mkg.appVersionSeen.v2")
        }
        let lastCatalogueUpdate = UserDefaults.standard.double(forKey: Keys.catalogueUpdated)
        let catalogueStale = lastCatalogueUpdate <= 0 || (Date().timeIntervalSince1970 - lastCatalogueUpdate) > 3600
        if appVersionChanged || servers.filter({ !$0.isCustom }).isEmpty || networks.isEmpty || catalogueStale {
            Task { await refreshCatalogue() }
        }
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

    /// Admin V2Ray nodes (VLESS / VMess / Trojan / Shadowsocks / SOCKS) are
    /// chosen in the Home "Server" picker.
    var adminVlessServers: [TunnelServer] {
        servers.filter { $0.proto.isV2RayFamily && !$0.isCustom }
    }

    /// FastDNS admin entries are "Node" entries of the Network picker.
    var adminFastDnsServers: [TunnelServer] {
        servers.filter { $0.proto == .fastdns && !$0.isCustom }
    }

    var localNetworkServers: [TunnelServer] {
        servers.filter { $0.isCustom }
    }

    var selectedNetwork: NetworkProfile? {
        guard let id = selectedNetworkId else { return nil }
        return networks.first(where: { $0.id == id })
    }

    var selectedServer: TunnelServer? {
        let base: TunnelServer?
        if autoServerEnabled {
            let candidates = adminVlessServers.filter { !$0.isPremiumOnly || isPremium }
            base = candidates.sorted(by: { ($0.latency ?? 9999) < ($1.latency ?? 9999) }).first
                ?? adminVlessServers.first
        } else if let id = selectedServerID,
                  let found = servers.first(where: { $0.id == id }) {
            base = found
        } else {
            base = nil
        }
        guard let base else { return nil }
        var effective = base
        if base.proto.isV2RayFamily, !base.isCustom, let network = selectedNetwork {
            effective = network.apply(to: effective)
        }
        let warp = warpIP.trimmingCharacters(in: .whitespacesAndNewlines)
        if !warp.isEmpty, isWarpServer(effective) {
            effective.host = warp
        }
        return effective
    }

    func isWarpServer(_ server: TunnelServer) -> Bool {
        let name = server.name.lowercased()
        if name.contains("warp") { return true }
        let host = server.host.lowercased()
        return host == "104.18.36.89"
            || host == "172.64.151.167"
            || host == "104.16.125.32"
            || host.hasPrefix("162.159.")
    }

    var serverCardServer: TunnelServer? {
        if let srv = selectedServer, srv.proto.isV2RayFamily, !srv.isCustom { return srv }
        return nil
    }

    var networkCardServer: TunnelServer? {
        guard let srv = selectedServer else { return nil }
        return !(srv.proto.isV2RayFamily && !srv.isCustom) ? srv : nil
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
        guard let srv = selectedServer else {
            log(.warn, tag: "TUNNEL", message: "No server selected. Import a Sub link from mkg.khmer.qzz.io first.")
            return
        }
        status = .connecting
        elapsed = 0
        sessionUsedMB = 0
        downloadBytes = 0
        uploadBytes = 0
        lastStatsDown = 0
        lastStatsUp = 0
        log(.vpn, tag: "TUNNEL", message: "Connecting to \(srv.name) (\(srv.proto.rawValue) \(srv.network) · \(networkScope.rawValue))")
        log(.info, tag: "DNS", message: "Using \(selectedDNS.name) (\(selectedDNS.primary), \(selectedDNS.secondary))")

        Task {
            let startedRealVPN = await vpnManager.connect(
                server: srv,
                dns: selectedDNS,
                killSwitch: killSwitch
            )
            if startedRealVPN {
                // Status updates flow in from NEVPNStatusDidChange.
                return
            }
            if status == .connecting {
                status = .disconnected
            }
            log(.error, tag: "TUNNEL", message: "Connect failed: \(vpnManager.lastError ?? "NetworkExtension unavailable")")
        }
    }

    func disconnect() {
        status = .disconnecting
        timer?.invalidate()
        timer = nil
        downloadSpeedKBps = 0
        uploadSpeedKBps = 0
        vpnManager.disconnect()
        log(.vpn, tag: "TUNNEL", message: "Disconnecting \(selectedServer?.name ?? "server")...")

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
        lastStatsDown = 0
        lastStatsUp = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.status == .connected else { return }
                self.elapsed += 1
                await self.pollTelemetry()
            }
        }
    }

    private func pollTelemetry() async {
        guard status == .connected, !statsRequestInFlight else { return }
        statsRequestInFlight = true
        defer { statsRequestInFlight = false }
        guard let stats = await vpnManager.fetchStats() else { return }

        let down = stats.downloadBytes
        let up = stats.uploadBytes
        if down < lastStatsDown || up < lastStatsUp {
            lastStatsDown = 0
            lastStatsUp = 0
        }
        let deltaDown = down - lastStatsDown
        let deltaUp = up - lastStatsUp
        lastStatsDown = down
        lastStatsUp = up

        downloadSpeedKBps = Double(deltaDown) / 1024.0
        uploadSpeedKBps = Double(deltaUp) / 1024.0
        downloadBytes = down
        uploadBytes = up
        sessionUsedMB = Double(down + up) / 1_048_576.0
        let deltaMB = Double(deltaDown + deltaUp) / 1_048_576.0
        if deltaMB > 0 {
            totalUsedMB += deltaMB
            UserDefaults.standard.set(totalUsedMB, forKey: Keys.totalUsed)
        }
    }

    // MARK: - Servers & Network
    func select(_ server: TunnelServer) {
        guard status == .disconnected else {
            log(.warn, tag: "SERVER", message: "Cannot switch server while connected")
            return
        }
        autoServerEnabled = false
        selectedServerID = server.id
        if !(server.proto.isV2RayFamily && !server.isCustom) {
            selectedNetworkId = nil
        }
        UserDefaults.standard.set(server.id.uuidString, forKey: Keys.selectedID)
        log(.info, tag: "SERVER", message: "Selected \(server.name) (\(server.proto.rawValue))")
    }

    func selectAutoServer() {
        guard status == .disconnected else {
            log(.warn, tag: "SERVER", message: "Cannot switch server while connected")
            return
        }
        autoServerEnabled = true
        selectedServerID = nil
        log(.info, tag: "SERVER", message: "Auto Server enabled")
    }

    func selectNetwork(_ networkId: String?) {
        guard status == .disconnected else {
            log(.warn, tag: "NETWORK", message: "Cannot switch network while connected")
            return
        }
        if let networkId, !networks.contains(where: { $0.id == networkId }) {
            return
        }
        selectedNetworkId = networkId
        if let networkId {
            autoServerEnabled = true
            selectedServerID = nil
            log(.info, tag: "NETWORK", message: "Selected network \(networkId) (Auto Server)")
        } else {
            log(.info, tag: "NETWORK", message: "Network override cleared")
        }
    }

    func selectNetworkServer(_ server: TunnelServer) {
        guard status == .disconnected else {
            log(.warn, tag: "NETWORK", message: "Cannot switch network while connected")
            return
        }
        autoServerEnabled = false
        selectedNetworkId = nil
        selectedServerID = server.id
        UserDefaults.standard.set(server.id.uuidString, forKey: Keys.selectedID)
        log(.info, tag: "NETWORK", message: "Selected Network server \(server.name)")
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
        if selectedServer?.id == server.id && status != .disconnected { return }
        servers.removeAll { $0.id == server.id }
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
        if selectedServerID == nil {
            selectedServerID = parsed.first?.id
        }
        saveServers()
        log(.info, tag: "IMPORT", message: "Imported \(parsed.count) server(s)")
        return parsed.count
    }

    /// Fetches the operator server catalogue (FastDNS + VLESS) from GitHub and
    /// replaces admin servers while preserving local imports and favourites.
    @discardableResult
    func refreshCatalogue() async -> (Bool, Int) {
        guard !isUpdatingCatalogue else { return (false, 0) }
        isUpdatingCatalogue = true
        catalogueStatus = language.resolvedIsKhmer ? "កំពុង Update Server JSON..." : "Updating Server JSON..."
        defer { isUpdatingCatalogue = false }

        log(.info, tag: "NODE", message: "Fetching server JSON from operator catalogue")

        do {
            let stamp = Int(Date().timeIntervalSince1970)
            guard let url = URL(string: "\(AdminConfigParser.catalogueURL)?t=\(stamp)") else {
                throw AdminConfigError.invalidJSON("bad catalogue URL")
            }
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            request.timeoutInterval = 25
            request.setValue("MKG-TUNNEL-iOS/1.1", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                throw AdminConfigError.invalidJSON("HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)")
            }
            let catalogue = try AdminConfigParser.parse(data: data, local: false)

            let oldServers = servers
            let locals = oldServers.filter { $0.isCustom }
            let oldSelectedRaw = selectedServerID.flatMap { id in oldServers.first(where: { $0.id == id }) }
            let oldNetworkID = selectedNetworkId
            let favouriteKeys = Set(oldServers.filter { $0.isFavourite }.map { "\($0.name)|\($0.host)|\($0.port)" })

            var updated = catalogue.servers
            for index in updated.indices {
                let key = "\(updated[index].name)|\(updated[index].host)|\(updated[index].port)"
                if favouriteKeys.contains(key) { updated[index].isFavourite = true }
            }
            servers = updated + locals
            networks = catalogue.networks
            if let oldNetworkID, !networks.contains(where: { $0.id == oldNetworkID }) {
                selectedNetworkId = nil
            }

            let updatedAdminVless = updated.filter { $0.proto.isV2RayFamily && !$0.isCustom }
            if let oldSelectedRaw, oldSelectedRaw.isCustom, locals.contains(where: { $0.id == oldSelectedRaw.id }) {
                selectedServerID = oldSelectedRaw.id
            } else if let oldSelectedRaw {
                let match = updated.first(where: {
                    $0.proto == oldSelectedRaw.proto
                        && $0.host == oldSelectedRaw.host
                        && $0.port == oldSelectedRaw.port
                }) ?? updated.first(where: {
                    $0.proto == oldSelectedRaw.proto
                        && $0.name == oldSelectedRaw.name
                        && $0.flag == oldSelectedRaw.flag
                }) ?? updated.first(where: {
                    $0.proto == oldSelectedRaw.proto && $0.flag == oldSelectedRaw.flag
                })
                if let match {
                    selectedServerID = match.id
                } else if !autoServerEnabled,
                          selectedServerID == nil || !servers.contains(where: { $0.id == selectedServerID }) {
                    selectedServerID = updatedAdminVless.first?.id ?? updated.first?.id
                }
            } else if !autoServerEnabled,
                      selectedServerID == nil || !servers.contains(where: { $0.id == selectedServerID }) {
                selectedServerID = updatedAdminVless.first?.id ?? updated.first?.id
            }
            if let version = catalogue.version {
                configVersion = "v\(version)"
                UserDefaults.standard.set(configVersion, forKey: Keys.catalogueVersion)
            }
            saveServers()
            saveNetworks()
            ServerIconCache.shared.prefetch(updated.map { $0.iconUrl } + networks.map { $0.iconUrl })
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: Keys.catalogueUpdated)

            let message = language.resolvedIsKhmer
                ? "Update ជោគជ័យ — \(updated.count) Server · \(networks.count) Network (JSON v\(catalogue.version ?? "-"))"
                : "Updated — \(updated.count) server(s) · \(networks.count) network(s) (JSON v\(catalogue.version ?? "-"))"
            catalogueStatus = message
            log(.info, tag: "NODE", message: "\(message); skipped \(catalogue.problems.count)")
            return (true, updated.count)
        } catch {
            let message = error.localizedDescription
            catalogueStatus = language.resolvedIsKhmer ? "Update បរាជ័យ: \(message)" : "Update failed: \(message)"
            log(.error, tag: "NODE", message: "Server JSON update failed: \(message)")
            return (false, 0)
        }
    }

    /// Normalizes a Website import target: `mkg://import?url=...`,
    /// `https://mkg.khmer.qzz.io/app/import?url=...`, or a direct https Sub URL.
    func normalizeImportTarget(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let components = URLComponents(string: trimmed) {
            let scheme = components.scheme?.lowercased() ?? ""
            let host = components.host?.lowercased() ?? ""
            let path = components.path.lowercased()
            let isAppImport = (scheme == "mkg" && host == "import")
                || (scheme == "https" && (host == "mkg.khmer.qzz.io" || host == "www.mkg.khmer.qzz.io") && path.hasPrefix("/app/import"))
            if isAppImport {
                if var inner = components.queryItems?.first(where: { $0.name.lowercased() == "url" })?.value {
                    for _ in 0..<4 {
                        let decoded = inner.trimmingCharacters(in: .whitespacesAndNewlines)
                        if decoded.lowercased().hasPrefix("https://") { return decoded }
                        if decoded.lowercased().hasPrefix("mkg://") {
                            if let nested = normalizeImportTarget(decoded) { return nested }
                        }
                        guard let next = decoded.removingPercentEncoding, next != decoded else { break }
                        inner = next
                    }
                }
                return nil
            }
        }
        if trimmed.lowercased().hasPrefix("https://") { return trimmed }
        return nil
    }

    func importFromWebsite(input rawInput: String, carrier: WebsiteCarrier) async -> (Int, String?) {
        let raw = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return (0, "Enter a Website Sub link or UUID") }

        var subURL = normalizeImportTarget(raw)
        if subURL == nil && raw.range(of: "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$", options: .regularExpression) != nil {
            let uuid = raw.lowercased()
            // Always ask the website for the current catalogue by UUID. Smart
            // returns FastDNS JSON; Metfone/Cellcard return fresh 443 gRPC links.
            subURL = "https://mkg.khmer.qzz.io/index.php?action=appSub&uuid=\(uuid)&c=\(carrier.rawValue)"
        }
        guard let target = subURL else {
            return (0, "Paste your Website Sub Link (mkg://import or https://…/app/import?url=…) or UUID")
        }
        log(.info, tag: "WEBSITE", message: "Importing \(carrier.title) from website")
        let (count, error) = await importSubscription(from: target)
        if count > 0 {
            log(.info, tag: "WEBSITE", message: "Imported \(count) \(carrier.title) server(s) from website")
            return (count, nil)
        }
        return (0, error ?? "No servers found for \(carrier.title)")
    }

    func importSubscription(from urlString: String) async -> (Int, String?) {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme?.lowercased() == "https" else {
            return (0, "Only https:// subscription URLs are allowed")
        }
        log(.info, tag: "SUB", message: "Fetching subscription: \(url.host ?? "website")")
        do {
            var request = URLRequest(url: url)
            request.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData
            request.timeoutInterval = 30
            request.setValue("application/json, text/plain;q=0.9, */*;q=0.5", forHTTPHeaderField: "Accept")
            request.setValue("MKG-TUNNEL/1.1.6 (iOS)", forHTTPHeaderField: "User-Agent")
            request.setValue(hwid, forHTTPHeaderField: "X-HWID")
            request.setValue("iPhone", forHTTPHeaderField: "X-Device-Model")
            request.setValue("iOS", forHTTPHeaderField: "X-Device-OS")
            request.setValue(UIDevice.current.systemVersion, forHTTPHeaderField: "X-Ver-OS")

            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let body = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard (200...299).contains(status) else {
                let reason: String
                switch status {
                case 403:
                    reason = body == "hwid_limit" ? "ឧបករណ៍ពេញកំណត់ (hwid_limit)" : (body == "hwid_required" ? "ត្រូវការ X-HWID" : (body == "abuse_blocked" ? "គណនីត្រូវបានហាមឃាត់ (abuse_blocked)" : "HTTP 403 \(body)"))
                case 429:
                    reason = "Website rate limit (429) — សូមព្យាយាមម្តងទៀត"
                case 503:
                    reason = "Website Sub មិនទាន់រួចរាល់ (503) \(body)"
                default:
                    reason = "Website HTTP \(status) \(body)"
                }
                log(.error, tag: "SUB", message: "Subscription fetch failed: \(reason)")
                return (0, reason)
            }
            guard !body.isEmpty else {
                return (0, "Subscription body is empty")
            }
            let count = importLinks(body)
            return (count, count == 0 ? "No supported nodes found (Metfone/Cellcard/Smart Sub)" : nil)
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
            let ping = await tcpPing(host: "1.1.1.1", port: 443) ?? 0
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
            speedTestUploadMbps = await measureUploadMbps()

            let result = SpeedTestResult(
                pingMs: speedTestPingMs,
                downloadMbps: speedTestDownloadMbps,
                uploadMbps: speedTestUploadMbps,
                serverName: selectedServer?.name ?? "No server"
            )
            speedHistory.insert(result, at: 0)
            if speedHistory.count > 15 { speedHistory.removeLast() }
            saveSpeedHistory()
            isSpeedTesting = false
            log(.info, tag: "SPEED", message: String(format: "Result: %d ms · ↓ %.1f Mbps · ↑ %.1f Mbps", result.pingMs, result.downloadMbps, result.uploadMbps))
        }
    }

    private func measureUploadMbps() async -> Double {
        do {
            var request = URLRequest(url: URL(string: "https://speed.cloudflare.com/__up")!)
            request.httpMethod = "POST"
            request.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
            let payload = Data(count: 1_000_000)
            let start = Date()
            let (_, response) = try await URLSession.shared.upload(for: request, from: payload)
            guard (response as? HTTPURLResponse)?.statusCode ?? 0 < 400 else {
                log(.warn, tag: "SPEED", message: "Upload probe was rejected by server")
                return 0
            }
            let elapsed = max(0.05, Date().timeIntervalSince(start))
            return (Double(payload.count) * 8.0) / elapsed / 1_000_000.0
        } catch {
            log(.warn, tag: "SPEED", message: "Upload probe failed: \(error.localizedDescription)")
            return 0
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
        servers = []
        networks = []
        selectedServerID = nil
        selectedNetworkId = nil
        warpIP = ""
        autoServerEnabled = false
        networkScope = .remote
        sessionUsedMB = 0
        totalUsedMB = 0
        downloadBytes = 0
        uploadBytes = 0
        speedHistory = []
        saveServers()
        saveNetworks()
        saveSpeedHistory()
        UserDefaults.standard.set(0.0, forKey: Keys.totalUsed)
        log(.warn, tag: "APP", message: "App data reset to defaults")
    }

    func redeemKey(_ rawKey: String) {
        let value = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        redeemIsError = false
        redeemMessage = nil
        guard !value.isEmpty else {
            redeemIsError = true
            redeemMessage = language.resolvedIsKhmer ? "សូមបញ្ចូល mkg:// activation key" : "Enter a mkg:// activation key."
            return
        }
        do {
            let key = try PremiumKeyVerifier.verify(raw: value, deviceId: deviceId)
            if redeemedKeyIDs.contains(key.id) {
                redeemIsError = true
                redeemMessage = language.resolvedIsKhmer ? "Key នេះត្រូវបានប្រើលើឧបករណ៍នេះរួចហើយ" : "This key has already been used on this device."
                return
            }
            redeemedKeyIDs.insert(key.id)
            UserDefaults.standard.set(Array(redeemedKeyIDs), forKey: Keys.redeemedKeys)

            let now = Date()
            let base = max(now, premiumExpiry ?? now)
            let expiry = Calendar.current.date(byAdding: .day, value: key.days, to: base)
                ?? now.addingTimeInterval(TimeInterval(key.days * 86_400))
            premiumExpiry = expiry
            isPremium = expiry > now
            UserDefaults.standard.set(expiry.timeIntervalSince1970, forKey: Keys.premiumExpiry)

            redeemIsError = false
            redeemMessage = language.resolvedIsKhmer
                ? "បានបើក Premium រយៈពេល \(key.days) ថ្ងៃ!"
                : "Premium activated for \(key.days) days!"
            log(.info, tag: "KEY", message: "Premium activated: +\(key.days) days (\(key.id))")
        } catch {
            redeemIsError = true
            redeemMessage = error.localizedDescription
            log(.warn, tag: "KEY", message: "Premium key rejected: \(error.localizedDescription)")
        }
    }

    func handleImportURL(_ url: URL) {
        guard let sub = normalizeImportTarget(url.absoluteString), sub.lowercased().hasPrefix("https://") else {
            log(.warn, tag: "IMPORT", message: "Invalid Website import link")
            return
        }
        let detectedCarrier: WebsiteCarrier
        let lower = sub.lowercased()
        if lower.contains("fastdnssubjson") || lower.contains("_smart") || lower.contains("c=smart") {
            detectedCarrier = .smart
        } else if lower.contains("_cellcard") || lower.contains("c=cellcard") {
            detectedCarrier = .cellcard
        } else {
            detectedCarrier = .metfone
        }
        Task {
            let (count, err) = await importSubscription(from: sub)
            if let err {
                websiteImportSuccess = false
                websiteImportNotice = language.resolvedIsKhmer
                    ? "Import បរាជ័យ — \(err)"
                    : "Import failed — \(err)"
                log(.error, tag: "IMPORT", message: "Website import (\(detectedCarrier.title)) failed: \(err)")
            } else {
                websiteImportSuccess = true
                websiteImportNotice = language.resolvedIsKhmer
                    ? "បាននាំចូល \(count) Server ពី Website"
                    : "Imported \(count) server(s) from Website"
                log(.info, tag: "IMPORT", message: "Website import (\(detectedCarrier.title)): \(count) server(s)")
            }
        }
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
        selectedNetworkId = d.string(forKey: Keys.selectedNetwork)
        warpIP = d.string(forKey: Keys.warpIP) ?? ""
        if let savedVersion = d.string(forKey: Keys.catalogueVersion), !savedVersion.isEmpty {
            configVersion = savedVersion
        }
        redeemedKeyIDs = Set(d.stringArray(forKey: Keys.redeemedKeys) ?? [])
        totalUsedMB = d.double(forKey: Keys.totalUsed)

        if let existingId = d.string(forKey: Keys.deviceId), !existingId.isEmpty {
            deviceId = existingId
        } else {
            let newId = "MKG-\(UUID().uuidString.prefix(8).uppercased())"
            deviceId = newId
            d.set(newId, forKey: Keys.deviceId)
        }

        if let existingHwid = d.string(forKey: Keys.hwid), !existingHwid.isEmpty {
            hwid = existingHwid
        } else {
            let generated = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            hwid = generated
            d.set(generated, forKey: Keys.hwid)
        }

        let exp = d.double(forKey: Keys.premiumExpiry)
        if exp > Date().timeIntervalSince1970 {
            premiumExpiry = Date(timeIntervalSince1970: exp)
            isPremium = true
        }
    }

    private func loadServers() {
        if let data = UserDefaults.standard.data(forKey: Keys.servers),
           let decoded = try? JSONDecoder().decode([TunnelServer].self, from: data) {
            // Drop old demo entries; keep local imports, VLESS credentials and
            // parsed FastDNS profiles (which legitimately have no UUID).
            servers = decoded.filter { $0.isCustom || !$0.uuidOrPassword.isEmpty || $0.rawConfig != nil }
        } else {
            servers = []
        }
        if let idStr = UserDefaults.standard.string(forKey: Keys.selectedID),
           let id = UUID(uuidString: idStr) {
            selectedServerID = id
        } else {
            selectedServerID = servers.first(where: { $0.proto.isV2RayFamily && !$0.isCustom })?.id
                ?? servers.first?.id
        }
    }

    private func saveServers() {
        if let data = try? JSONEncoder().encode(servers) {
            UserDefaults.standard.set(data, forKey: Keys.servers)
        }
    }

    private func loadNetworks() {
        if let data = UserDefaults.standard.data(forKey: Keys.networks),
           let decoded = try? JSONDecoder().decode([NetworkProfile].self, from: data) {
            networks = decoded
        } else {
            networks = []
        }
        if let id = selectedNetworkId, !networks.contains(where: { $0.id == id }) {
            selectedNetworkId = nil
        }
    }

    private func saveNetworks() {
        if let data = try? JSONEncoder().encode(networks) {
            UserDefaults.standard.set(data, forKey: Keys.networks)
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
