import SwiftUI

private let speedDownlinkColor = Color(hex: "22D3EE")
private let speedUplinkColor = Color(hex: "F59E0B")

struct HomeView: View {
    @EnvironmentObject private var state: AppState
    @Binding var selectedTab: Int
    var onOpenMenu: () -> Void = {}

    @State private var showServerPicker = false
    @State private var showNetworkPicker = false
    @State private var stopPromptFor: String? = nil
    @State private var downSamples: [CGFloat] = Array(repeating: 0, count: 60)
    @State private var upSamples: [CGFloat] = Array(repeating: 0, count: 60)

    private var isDark: Bool { state.isDarkMode }

    var body: some View {
        ZStack {
            MKGTheme.bg(isDark).ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 10) {
                        heroSection
                        publicIpCard
                        if state.networkCardServer == nil {
                            serverCard
                        }
                        networkCard
                        timeLeftCard
                        powerSection
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 18)
                }
            }
        }
        .onAppear {
            if state.publicIP.isEmpty {
                state.refreshPublicIP()
            }
        }
        .task {
            while !Task.isCancelled {
                let down = CGFloat(state.downloadSpeedKBps * 8.0 / 1000.0)
                let up = CGFloat(state.uploadSpeedKBps * 8.0 / 1000.0)
                downSamples.removeFirst()
                upSamples.removeFirst()
                downSamples.append(down)
                upSamples.append(up)
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
        }
        .sheet(isPresented: $showServerPicker) {
            ServerPickerSheet().environmentObject(state)
        }
        .sheet(isPresented: $showNetworkPicker) {
            NetworkPickerSheet().environmentObject(state)
        }
        .alert("Stop VPN first", isPresented: Binding(
            get: { stopPromptFor != nil },
            set: { if !$0 { stopPromptFor = nil } }
        )) {
            Button("Stop VPN", role: .destructive) {
                stopPromptFor = nil
                state.disconnect()
            }
            Button("Cancel", role: .cancel) {
                stopPromptFor = nil
            }
        } message: {
            Text("Stop VPN before changing \(stopPromptFor ?? "Server or Network").")
        }
    }

    private var selectionLocked: Bool {
        state.status != .disconnected
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 8) {
            MKGLogo(size: 22)
            Text("Mekong Technology")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(MKGTheme.primaryText(isDark))
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                state.refreshPublicIP()
                Task { await state.refreshCatalogue() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MKGTheme.primaryText(isDark))
                    .frame(width: 36, height: 36)
            }

            Button(action: onOpenMenu) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(MKGTheme.primary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    // MARK: - Hero (v1.0.23)

    private var heroSection: some View {
        VStack(spacing: 0) {
            Button {
                openPicker(.server)
            } label: {
                ZStack {
                    WorldMapBackdrop(isDark: isDark)
                        .padding(10)
                    SpeedLineGraph(downlink: downSamples, uplink: upSamples)
                        .padding(10)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 154)
            }
            .buttonStyle(.plain)
            .frame(maxWidth: .infinity)
            .frame(height: 154)
            .background(MKGTheme.card(isDark))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .stroke(MKGTheme.outline(isDark), lineWidth: 1.5)
            )

            HStack(spacing: 4) {
                Image(systemName: "icloud.and.arrow.down")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(MKGTheme.primaryText(isDark))
                Text(formatBytes(state.downloadBytes))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MKGTheme.primaryText(isDark))

                Spacer(minLength: 4)

                Text(statusTitle)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(statusColor)

                Spacer(minLength: 4)

                Text(formatBytes(state.uploadBytes))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MKGTheme.primaryText(isDark))
                Image(systemName: "icloud.and.arrow.up")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(MKGTheme.primaryText(isDark))
            }
            .padding(.top, 12)

            HStack(alignment: .top, spacing: 8) {
                homeMetric(
                    title: state.strings.totalDataUsed,
                    value: formatBytes(state.downloadBytes + state.uploadBytes),
                    color: MKGTheme.primaryText(isDark)
                )
                homeMetric(
                    title: state.strings.downlinkLabel,
                    value: formatMbps(state.downloadSpeedKBps),
                    color: speedDownlinkColor
                )
                homeMetric(
                    title: state.strings.uplinkLabel,
                    value: formatMbps(state.uploadSpeedKBps),
                    color: speedUplinkColor
                )
            }
            .padding(.top, 10)

            Text("Config Version : \(state.configVersion) | \(state.strings.vpnDuration) : \(state.elapsedText)")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(MKGTheme.primaryText(isDark))
                .padding(.top, 4)

            Text(heroDetailText)
                .font(.system(size: 10))
                .foregroundStyle(MKGTheme.secondaryText(isDark))
                .lineLimit(1)
                .padding(.top, 1)
        }
    }

    private var statusTitle: String {
        switch state.status {
        case .disconnected: return "Disconnected"
        case .connecting: return "Connecting…"
        case .connected: return "Connected"
        case .reconnecting: return "Reconnecting…"
        case .disconnecting: return "Disconnecting…"
        }
    }

    private var statusColor: Color {
        switch state.status {
        case .connected: return Color(hex: "12A150")
        case .connecting, .reconnecting, .disconnecting: return Color(hex: "E08A00")
        case .disconnected: return Color(hex: "D83A2E")
        }
    }

    private var heroDetailText: String {
        let server = state.selectedServer?.name ?? "No server"
        let network = state.networkCardServer?.name
            ?? state.selectedNetwork?.name
            ?? state.strings.defaultNoOverride
        return "\(server) · \(network)"
    }

    private func homeMetric(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(MKGTheme.secondaryText(isDark))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(value)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(color)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Public IP

    private var publicIpCard: some View {
        Button {
            state.refreshPublicIP()
        } label: {
            HStack(spacing: 8) {
                if let srv = state.selectedServer {
                    ServerIconView(
                        iconUrl: srv.iconUrl,
                        countryCode: nil,
                        flag: srv.flag,
                        size: 26,
                        isDark: isDark
                    )
                } else {
                    Image(systemName: "globe")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                        .frame(width: 26, height: 26)
                        .background(MKGTheme.elevated(isDark), in: RoundedRectangle(cornerRadius: 7))
                }

                Text("IP")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(MKGTheme.secondaryText(isDark))
                Text(publicIPText)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(MKGTheme.primaryText(isDark))
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(maxWidth: .infinity)
            .background(MKGTheme.card(isDark))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(MKGTheme.outline(isDark), lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private var publicIPText: String {
        if !state.publicIP.isEmpty { return state.publicIP }
        if state.isCheckingIP { return state.strings.checkingIP }
        return state.connected ? state.strings.unavailableIP : state.strings.notConnectedIP
    }

    // MARK: - Server card

    private var serverCard: some View {
        Button {
            openPicker(.server)
        } label: {
            HStack(spacing: 10) {
                if let srv = state.serverCardServer, !state.autoServerEnabled {
                    ServerIconView(
                        iconUrl: srv.iconUrl,
                        countryCode: nil,
                        flag: srv.flag,
                        size: 30,
                        isDark: isDark
                    )
                } else {
                    iconBubble(systemName: "server.rack", size: 30)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(serverCardTitle)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(MKGTheme.primaryText(isDark))
                        .lineLimit(1)
                    Text(serverCardSubtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let srv = state.serverCardServer, let latency = srv.latency,
                   !state.autoServerEnabled {
                    Text("\(latency) ms")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(latency < 60 ? MKGTheme.connected : (latency < 120 ? MKGTheme.busy : MKGTheme.error))
                }

                if selectionLocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                }
                if state.connected && state.serverCardServer != nil {
                    Circle()
                        .fill(Color(hex: "12A150"))
                        .frame(width: 7, height: 7)
                }
            }
            .padding(10)
            .background(MKGTheme.card(isDark))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(MKGTheme.outline(isDark), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private var serverCardTitle: String {
        if state.autoServerEnabled { return state.strings.autoServerLabel }
        if let srv = state.serverCardServer { return srv.name }
        return state.adminVlessServers.isEmpty ? state.strings.noServersYet : state.strings.selectServer
    }

    private var serverCardSubtitle: String {
        if state.autoServerEnabled { return state.strings.autoServerSubtitle }
        if let srv = state.serverCardServer { return srv.country.isEmpty ? "Unknown" : srv.country }
        return state.adminVlessServers.isEmpty ? state.strings.noServersSubtitle : state.strings.selectServerSubtitle
    }

    // MARK: - Network card

    private var networkCard: some View {
        Button {
            openPicker(.network)
        } label: {
            HStack(spacing: 10) {
                let srv = state.networkCardServer
                let net = state.selectedNetwork
                if let srv {
                    ServerIconView(
                        iconUrl: srv.iconUrl,
                        countryCode: nil,
                        flag: srv.flag,
                        size: 30,
                        isDark: isDark
                    )
                } else if let iconUrl = net?.iconUrl, !iconUrl.isEmpty {
                    ServerIconView(
                        iconUrl: iconUrl,
                        countryCode: nil,
                        flag: nil,
                        size: 30,
                        isDark: isDark
                    )
                } else {
                    iconBubble(systemName: "globe", size: 30)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(networkCardTitle)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(MKGTheme.primaryText(isDark))
                        .lineLimit(1)
                    Text(networkCardSubtitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if selectionLocked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                }

                VStack(spacing: 0) {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                    Text(state.strings.createLabel)
                        .font(.system(size: 8, weight: .bold))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                }
                .padding(.leading, 4)
            }
            .padding(10)
            .background(MKGTheme.card(isDark))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(MKGTheme.outline(isDark), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }

    private var networkCardTitle: String {
        if let srv = state.networkCardServer { return srv.name }
        if let net = state.selectedNetwork { return net.name }
        return state.strings.selectNetwork
    }

    private var networkCardSubtitle: String {
        if let srv = state.networkCardServer {
            return srv.isCustom ? state.strings.localLabel : state.strings.nodeLabel
        }
        if state.selectedNetwork != nil { return state.strings.nodeLabel }
        return state.strings.defaultNoOverride
    }

    // MARK: - Time left / data limit

    private var timeLeftCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "clock.badge.checkmark")
                .font(.system(size: 23, weight: .semibold))
                .foregroundStyle(MKGTheme.primaryText(isDark))

            VStack(alignment: .leading, spacing: 1) {
                Text(state.strings.dataLimitLabel)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(MKGTheme.primaryText(isDark))
                Text(dataLimitText)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(MKGTheme.primaryText(isDark))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if state.isPremium {
                Text("Premium")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(MKGTheme.primaryText(isDark), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            } else {
                Button(state.strings.getPremium) {
                    state.showPremiumSheet = true
                }
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(MKGTheme.primary)
            }
        }
        .padding(10)
        .background(MKGTheme.card(isDark))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(MKGTheme.outline(isDark), lineWidth: 1)
        )
    }

    private var dataLimitText: String {
        if state.isPremium { return "Unlimited" }
        let remaining = max(0, state.dataLimitMB - state.sessionUsedMB)
        return remaining >= 1 ? String(format: "%.0f MB", remaining) : "0 MB"
    }

    // MARK: - Power button

    private var powerSection: some View {
        MekongPowerButton(status: state.status, isDark: isDark) {
            withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
                state.toggleConnection()
            }
        }
        .padding(.top, 4)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Helpers

    private enum PickerTarget { case server, network }

    private func openPicker(_ target: PickerTarget) {
        if selectionLocked {
            stopPromptFor = target == .server ? "Server" : "Network"
            return
        }
        switch target {
        case .server: showServerPicker = true
        case .network: showNetworkPicker = true
        }
    }

    private func iconBubble(systemName: String, size: CGFloat) -> some View {
        Image(systemName: systemName)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(MKGTheme.primary)
            .frame(width: size, height: size)
            .background(MKGTheme.elevated(isDark), in: RoundedRectangle(cornerRadius: size * 0.35, style: .continuous))
    }

    private func formatBytes(_ bytes: UInt64) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        let kb = Double(bytes) / 1024.0
        if kb < 1024 { return String(format: "%.1f KB", kb) }
        let mb = kb / 1024.0
        if mb < 1024 { return String(format: "%.1f MB", mb) }
        return String(format: "%.2f GB", mb / 1024.0)
    }

    private func formatMbps(_ kBps: Double) -> String {
        String(format: "%.1f Mbps", kBps * 8.0 / 1000.0)
    }
}

// MARK: - Speed graph

private struct SpeedLineGraph: View {
    let downlink: [CGFloat]
    let uplink: [CGFloat]

    var body: some View {
        Canvas { context, size in
            let maxValue = max(1, max(downlink.max() ?? 0, uplink.max() ?? 0))
            let bottom = size.height - 6
            let chartHeight = max(1, bottom - 6)
            var baseline = Path()
            baseline.move(to: CGPoint(x: 0, y: bottom))
            baseline.addLine(to: CGPoint(x: size.width, y: bottom))
            context.stroke(baseline, with: .color(Color.gray.opacity(0.22)), lineWidth: 1)

            drawLine(context, samples: downlink, color: speedDownlinkColor, maxValue: maxValue, bottom: bottom, height: chartHeight, width: size.width)
            drawLine(context, samples: uplink, color: speedUplinkColor, maxValue: maxValue, bottom: bottom, height: chartHeight, width: size.width)
        }
        .allowsHitTesting(false)
    }

    private func drawLine(
        _ context: GraphicsContext,
        samples: [CGFloat],
        color: Color,
        maxValue: CGFloat,
        bottom: CGFloat,
        height: CGFloat,
        width: CGFloat
    ) {
        guard samples.count >= 2 else { return }
        let stepX = width / CGFloat(max(1, samples.count - 1))
        var path = Path()
        for (index, value) in samples.enumerated() {
            let x = CGFloat(index) * stepX
            let ratio = min(max(0, value / maxValue), 1)
            let y = bottom - ratio * height
            if index == 0 { path.move(to: CGPoint(x: x, y: y)) }
            else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        context.stroke(
            path,
            with: .color(color),
            style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
        )
        if let last = samples.last {
            let ratio = min(max(0, last / maxValue), 1)
            let center = CGPoint(x: CGFloat(samples.count - 1) * stepX, y: bottom - ratio * height)
            context.fill(Path(ellipseIn: CGRect(x: center.x - 2.5, y: center.y - 2.5, width: 5, height: 5)), with: .color(color))
        }
    }
}

// MARK: - Server picker (admin VLESS + Auto Server)

private struct ServerPickerSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    private var isDark: Bool { state.isDarkMode }

    private var filtered: [TunnelServer] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return state.adminVlessServers.filter { srv in
            q.isEmpty
                || srv.name.lowercased().contains(q)
                || srv.country.lowercased().contains(q)
                || srv.proto.rawValue.lowercased().contains(q)
        }
    }

    var body: some View {
        AppNavigationStack {
            VStack(spacing: 0) {
                searchField(text: $query, placeholder: state.strings.searchServers)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)

                List {
                    Button {
                        state.selectAutoServer()
                        dismiss()
                    } label: {
                        pickerRow(
                            icon: AnyView(iconBubble("server.rack")),
                            title: state.strings.autoServerLabel,
                            subtitle: state.strings.autoServerSubtitle,
                            selected: state.autoServerEnabled
                        )
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(MKGTheme.card(isDark))

                    ForEach(filtered) { srv in
                        Button {
                            state.select(srv)
                            dismiss()
                        } label: {
                            pickerRow(
                                icon: AnyView(ServerIconView(
                                    iconUrl: srv.iconUrl,
                                    countryCode: nil,
                                    flag: srv.flag,
                                    size: 38,
                                    isDark: isDark
                                )),
                                title: srv.name,
                                subtitle: srv.country.isEmpty ? "Unknown" : srv.country,
                                selected: !state.autoServerEnabled && state.selectedServerID == srv.id
                            )
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(MKGTheme.card(isDark))
                    }

                    if filtered.isEmpty {
                        Text("No servers match.")
                            .font(.system(size: 12))
                            .foregroundStyle(MKGTheme.secondaryText(isDark))
                            .listRowBackground(MKGTheme.card(isDark))
                    }
                }
                .mkgScrollContentBackgroundHidden()
                .listStyle(.insetGrouped)
            }
            .background(MKGTheme.bg(isDark))
            .navigationTitle(state.strings.selectServer)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .tint(MKGTheme.primary)
    }

    private func iconBubble(_ systemName: String) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(MKGTheme.primary)
            .frame(width: 38, height: 38)
            .background(MKGTheme.elevated(isDark), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

// MARK: - Network picker (Node: networks + FastDNS | Local: local imports)

private struct NetworkPickerSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var remoteScope = true
    private var isDark: Bool { state.isDarkMode }

    private var filteredNetworks: [NetworkProfile] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return state.networks.filter { q.isEmpty || $0.name.lowercased().contains(q) }
    }

    private var filteredRemoteServers: [TunnelServer] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return state.adminFastDnsServers.filter { q.isEmpty || $0.name.lowercased().contains(q) }
    }

    private var filteredLocalServers: [TunnelServer] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return state.localNetworkServers.filter { q.isEmpty || $0.name.lowercased().contains(q) }
    }

    var body: some View {
        AppNavigationStack {
            VStack(spacing: 0) {
                searchField(text: $query, placeholder: state.strings.selectNetwork)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)

                HStack(spacing: 8) {
                    scopeChip(state.strings.localLabel, active: !remoteScope) { remoteScope = false }
                    scopeChip(state.strings.nodeLabel, active: remoteScope) { remoteScope = true }
                    Spacer()
                    Button("Refresh") {
                        Task { await state.refreshCatalogue() }
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MKGTheme.primary)
                    .disabled(state.isUpdatingCatalogue)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

                List {
                    if remoteScope {
                        ForEach(filteredNetworks) { network in
                            Button {
                                state.selectNetwork(network.id)
                                dismiss()
                            } label: {
                                pickerRow(
                                    icon: AnyView(
                                        ServerIconView(
                                            iconUrl: network.iconUrl,
                                            countryCode: nil,
                                            flag: nil,
                                            size: 38,
                                            isDark: isDark
                                        )
                                    ),
                                    title: network.name,
                                    subtitle: state.strings.nodeLabel,
                                    selected: state.selectedNetworkId == network.id
                                )
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(MKGTheme.card(isDark))
                        }
                        ForEach(filteredRemoteServers) { srv in
                            Button {
                                state.selectNetworkServer(srv)
                                dismiss()
                            } label: {
                                pickerRow(
                                    icon: AnyView(ServerIconView(
                                        iconUrl: srv.iconUrl,
                                        countryCode: nil,
                                        flag: srv.flag,
                                        size: 38,
                                        isDark: isDark
                                    )),
                                    title: srv.name,
                                    subtitle: state.strings.nodeLabel,
                                    selected: !state.autoServerEnabled && state.selectedServerID == srv.id
                                )
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(MKGTheme.card(isDark))
                        }
                    } else {
                        ForEach(filteredLocalServers) { srv in
                            Button {
                                state.selectNetworkServer(srv)
                                dismiss()
                            } label: {
                                pickerRow(
                                    icon: AnyView(ServerIconView(
                                        iconUrl: srv.iconUrl,
                                        countryCode: nil,
                                        flag: srv.flag,
                                        size: 38,
                                        isDark: isDark
                                    )),
                                    title: srv.name,
                                    subtitle: state.strings.localLabel,
                                    selected: state.selectedServerID == srv.id
                                )
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(MKGTheme.card(isDark))
                        }
                    }

                    if (remoteScope ? (filteredNetworks.isEmpty && filteredRemoteServers.isEmpty) : filteredLocalServers.isEmpty) {
                        Text(remoteScope ? "No entries match." : "No local networks.")
                            .font(.system(size: 12))
                            .foregroundStyle(MKGTheme.secondaryText(isDark))
                            .listRowBackground(MKGTheme.card(isDark))
                    }
                }
                .mkgScrollContentBackgroundHidden()
                .listStyle(.insetGrouped)
            }
            .background(MKGTheme.bg(isDark))
            .navigationTitle(state.strings.selectNetwork)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .task {
                if state.networks.isEmpty {
                    _ = await state.refreshCatalogue()
                }
            }
        }
        .tint(MKGTheme.primary)
    }

    private func scopeChip(_ title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(active ? .white : MKGTheme.primaryText(isDark))
                .padding(.horizontal, 13)
                .padding(.vertical, 6)
                .background(active ? MKGTheme.primary : MKGTheme.card(isDark), in: Capsule())
                .overlay(Capsule().stroke(active ? Color.clear : MKGTheme.outline(isDark), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Shared picker pieces

private func searchField(text: Binding<String>, placeholder: String) -> some View {
    HStack(spacing: 8) {
        Image(systemName: "magnifyingglass")
            .foregroundStyle(.secondary)
        TextField(placeholder, text: text)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        if !text.wrappedValue.isEmpty {
            Button {
                text.wrappedValue = ""
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
        }
    }
    .padding(.horizontal, 14)
    .padding(.vertical, 10)
    .background(Color.secondary.opacity(0.10), in: Capsule())
}

private func pickerRow(
    icon: AnyView,
    title: String,
    subtitle: String,
    selected: Bool
) -> some View {
    HStack(spacing: 11) {
        icon
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Text(subtitle)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        Spacer()
        if selected {
            Image(systemName: "checkmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(MKGTheme.primary)
        }
    }
    .padding(.horizontal, 8)
    .padding(.vertical, 7)
    .background(
        selected ? MKGTheme.primary.opacity(0.08) : Color.clear,
        in: RoundedRectangle(cornerRadius: 14, style: .continuous)
    )
    .overlay(
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .stroke(selected ? MKGTheme.primary.opacity(0.35) : Color.clear, lineWidth: 1.2)
    )
}
