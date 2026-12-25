import Foundation
import SwiftUI

struct TunnelServer: Identifiable {
    let id = UUID()
    let name: String
    let country: String
    let flag: String
    let protocolName: String
    let latency: Int?
}

@MainActor
final class AppState: ObservableObject {
    @Published var connected = false
    @Published var elapsed: TimeInterval = 0
    @Published var selectedServer = TunnelServer(
        name: "MKG TUNNEL",
        country: "Cambodia",
        flag: "🇰🇭",
        protocolName: "V2Ray / Xray",
        latency: 24
    )
    @Published var dataUsedMB: Double = 0
    @Published var dataLimitMB: Double = 200

    let servers = [
        TunnelServer(name: "MKG TUNNEL", country: "Cambodia", flag: "🇰🇭", protocolName: "V2Ray / Xray", latency: 24),
        TunnelServer(name: "MKG FAST", country: "Singapore", flag: "🇸🇬", protocolName: "VLESS", latency: 41),
        TunnelServer(name: "MKG DIRECT", country: "Thailand", flag: "🇹🇭", protocolName: "VMess", latency: 58),
    ]

    private var timer: Timer?

    var elapsedText: String {
        let total = Int(elapsed)
        return String(format: "%02d:%02d:%02d", total / 3600, (total % 3600) / 60, total % 60)
    }

    var dataProgress: Double {
        guard dataLimitMB > 0 else { return 0 }
        return min(1, dataUsedMB / dataLimitMB)
    }

    var dataText: String {
        String(format: "%.1f MB / %.0f MB", dataUsedMB, dataLimitMB)
    }

    func toggleConnection() {
        connected.toggle()
        if connected {
            elapsed = 0
            timer?.invalidate()
            timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
                Task { @MainActor in
                    self?.elapsed += 1
                    self?.dataUsedMB = min(self?.dataLimitMB ?? 200, (self?.dataUsedMB ?? 0) + 0.02)
                }
            }
        } else {
            timer?.invalidate()
            timer = nil
        }
    }

    func select(_ server: TunnelServer) {
        guard !connected else { return }
        selectedServer = server
    }
}
