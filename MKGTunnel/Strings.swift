import Foundation

struct AppStrings {
    let language: AppLanguage

    private var km: Bool { language.resolvedIsKhmer }

    // Tabs
    var tabHome: String { km ? "ទំព័រដើម" : "Home" }
    var tabServers: String { km ? "ម៉ាស៊ីនមេ" : "Servers" }
    var tabSpeed: String { km ? "ល្បឿន" : "Speed" }
    var tabLogs: String { km ? "កំណត់ហេតុ" : "Logs" }
    var tabSettings: String { km ? "ការកំណត់" : "Settings" }

    // Home
    var disconnected: String { km ? "មិនទាន់ភ្ជាប់" : "NOT CONNECTED" }
    var connecting: String { km ? "កំពុងភ្ជាប់..." : "CONNECTING..." }
    var connected: String { km ? "កំពុងភ្ជាប់" : "CONNECTED TIME" }
    var disconnecting: String { km ? "កំពុងផ្តាច់..." : "DISCONNECTING..." }
    var readyText: String { km ? "រួចរាល់សម្រាប់ភ្ជាប់" : "Ready when you are" }
    var protectedText: String { km ? "ការតភ្ជាប់ត្រូវបានការពារ" : "Protected connection active" }
    var iosEngineNote: String {
        km ? "រួមបញ្ចូល PacketTunnelProvider Network Extension · Sign ដោយ Apple Developer Profile ដើម្បីបើក VPN ពេញប្រព័ន្ធ"
           : "PacketTunnelProvider Network Extension included · sign with Apple Developer profile for system VPN"
    }
    var serverLabel: String { km ? "ម៉ាស៊ីនមេ" : "Server" }
    var autoServerLabel: String { km ? "ម៉ាស៊ីនមេស្វ័យប្រវត្តិ" : "Auto Server" }
    var networkLabel: String { km ? "បណ្តាញ" : "Network" }
    var configVersionLabel: String { km ? "កំណែកំណត់រចនាសម្ព័ន្ធ" : "Config Version" }
    var downloadLabel: String { km ? "ទាញយក" : "Download" }
    var uploadLabel: String { km ? "បង្ហោះ" : "Upload" }
    var dataUsage: String { km ? "ការប្រើប្រាស់ទិន្នន័យ" : "Data usage" }
    var allowanceResetNote: String { km ? "កូតាឥតគិតថ្លៃកំណត់ឡើងវិញរៀងរាល់ 2 ម៉ោង។" : "Free allowance resets every 2 hours." }
    var unlimitedActive: String { km ? "គម្រោង Premium គ្មានដែនកំណត់កំពុងដំណើរការ" : "Unlimited Premium access active" }
    var publicIp: String { km ? "IP សាធារណៈ" : "Public IP" }
    var tapToCheck: String { km ? "ចុចពិនិត្យ" : "Tap to check" }

    // Servers
    var searchServers: String { km ? "ស្វែងរកម៉ាស៊ីនមេ..." : "Search servers..." }
    var pingAll: String { km ? "ពិនិត្យ Ping" : "Ping All" }
    var importLinks: String { km ? "នាំចូល Link" : "Import" }
    var addServer: String { km ? "បន្ថែម" : "Add" }
    var allProtocols: String { km ? "ទាំងអស់" : "All" }
    var favourites: String { km ? "ចូលចិត្ត" : "Favs" }
    var customBadge: String { km ? "ផ្ទាល់ខ្លួន" : "LOCAL" }
    var adminBadge: String { km ? "ADMIN" : "ADMIN" }
    var disconnectToSwitch: String { km ? "សូមផ្តាច់ VPN ជាមុនដើម្បីប្តូរម៉ាស៊ីនមេ" : "Disconnect first to switch servers" }

    // Speed
    var speedTitle: String { km ? "តេស្តល្បឿន" : "Speed Test" }
    var startTest: String { km ? "ចាប់ផ្តើមតេស្ត" : "Start Test" }
    var testing: String { km ? "កំពុងតេស្ត..." : "Testing..." }
    var ping: String { km ? "Ping" : "Ping" }
    var recentTests: String { km ? "ប្រវត្តិតេស្ត" : "Recent Tests" }

    // Logs
    var logsTitle: String { km ? "កំណត់ហេតុ" : "Logs" }
    var copyLogs: String { km ? "ចម្លង" : "Copy" }
    var clearLogs: String { km ? "សម្អាត" : "Clear" }
    var noLogs: String { km ? "មិនទាន់មានកំណត់ហេតុទេ" : "No log entries yet" }

    // Usage
    var usageTitle: String { km ? "ទិន្នន័យប្រើប្រាស់" : "Usage" }
    var sessionUsage: String { km ? "វគ្គបច្ចុប្បន្ន" : "Current Session" }
    var totalUsage: String { km ? "សរុប" : "Total Usage" }
    var resetUsage: String { km ? "កំណត់ឡើងវិញ" : "Reset Stats" }

    // Premium
    var premiumTitle: String { km ? "MKG Premium" : "MKG Premium" }
    var redeemTitle: String { km ? "បញ្ចូល Key ដើម្បីបើក Premium" : "Redeem Access Key" }
    var redeemPlaceholder: String { km ? "MKG-XXXX-XXXX" : "MKG-XXXX-XXXX" }
    var redeemButton: String { km ? "បើកប្រើ Key" : "Redeem Key" }
    var activePremium: String { km ? "Premium កំពុងដំណើរការ" : "Premium Active" }

    // Settings
    var connectionSection: String { km ? "ការតភ្ជាប់" : "Connection" }
    var performanceSection: String { km ? "ដំណើរការ" : "Performance" }
    var appearanceSection: String { km ? "រូបរាង និងភាសា" : "Appearance & Language" }
    var moreSection: String { km ? "ផ្សេងៗ" : "More" }
    var aboutSection: String { km ? "អំពីកម្មវិធី" : "About" }
    var autoConnect: String { km ? "ភ្ជាប់ស្វ័យប្រវត្តិ" : "Auto connect" }
    var autoReconnect: String { km ? "ភ្ជាប់ឡើងវិញស្វ័យប្រវត្តិ" : "Auto reconnect" }
    var killSwitch: String { km ? "Kill Switch" : "Kill switch" }
    var notifications: String { km ? "ការជូនដំណឹង" : "Notifications" }
    var bootSpeedInternet: String { km ? "បង្កើនល្បឿនពេលបើក" : "Boot Speed Internet" }
    var gamingMode: String { km ? "របៀបលេងហ្គេម" : "Gaming Mode" }
    var dnsServer: String { km ? "ម៉ាស៊ីនមេ DNS" : "DNS Server" }
    var languageLabel: String { km ? "ភាសា" : "Language" }
    var darkMode: String { km ? "របៀបងងឹត" : "Dark mode" }
    var deviceId: String { km ? "លេខសម្គាល់ឧបករណ៍" : "Device ID" }
    var protocolMatrix: String { km ? "ស្ថានភាព Protocol" : "Protocol Support" }
    var clearAppData: String { km ? "សម្អាតទិន្នន័យកម្មវិធី" : "Clear App Data" }
    var version: String { km ? "កំណែ" : "Version" }
    var engine: String { km ? "ម៉ាស៊ីន" : "Engine" }

    // Home v1.0.23
    var selectServer: String { km ? "ជ្រើសរើសម៉ាស៊ីនមេ" : "Select server" }
    var selectNetwork: String { km ? "ជ្រើសរើសបណ្តាញ" : "Select network" }
    var autoServerSubtitle: String { km ? "ម៉ាស៊ីនមេល្បឿនល្អបំផុត" : "Lowest-latency available server" }
    var selectServerSubtitle: String { km ? "ចុចដើម្បីជ្រើសម៉ាស៊ីនមេ" : "Tap to choose a server" }
    var noServersYet: String { km ? "មិនទាន់មានម៉ាស៊ីនមេ" : "No servers yet" }
    var noServersSubtitle: String { km ? "បើក Servers ដើម្បីទាញ Server JSON" : "Open Servers to load the catalogue" }
    var defaultNoOverride: String { km ? "លំនាំដើម (គ្មាន override)" : "Default (no override)" }
    var nodeLabel: String { km ? "Node" : "Node" }
    var localLabel: String { km ? "មូលដ្ឋាន" : "Local" }
    var createLabel: String { km ? "បង្កើត" : "CREATE" }
    var dataLimitLabel: String { km ? "ដែនកំណត់ទិន្នន័យ" : "DATA LIMIT" }
    var getPremium: String { km ? "ទាញយក Premium" : "Get Premium" }
    var totalDataUsed: String { km ? "ទិន្នន័យសរុប" : "TOTAL DATA USED" }
    var downlinkLabel: String { km ? "DOWNLINK" : "DOWNLINK" }
    var uplinkLabel: String { km ? "UPLINK" : "UPLINK" }
    var vpnDuration: String { km ? "រយៈពេល VPN" : "VPN Duration" }
    var notConnectedIP: String { km ? "មិនទាន់ភ្ជាប់" : "not connected" }
    var checkingIP: String { km ? "កំពុងពិនិត្យ…" : "checking…" }
    var unavailableIP: String { km ? "មិនអាចប្រើបាន" : "unavailable" }
    var subscriptionsTitle: String { km ? "Subscription" : "Subscriptions" }
    var noServersTitle: String { km ? "គ្មានម៉ាស៊ីនមេ" : "No servers" }
    var noServersMessage: String { km ? "នាំចូល Link ឬ Import Sub ដើម្បីបន្ថែម Server" : "Import v2ray links or use Import Sub to add servers." }
}
