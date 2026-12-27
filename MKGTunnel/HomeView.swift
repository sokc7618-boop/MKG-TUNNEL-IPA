import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var state: AppState
    @Binding var selectedTab: Int
    var onOpenMenu: () -> Void = {}

    @State private var showServerPicker = false
    @State private var showNetworkPicker = false

    private var isDark: Bool { state.isDarkMode }

    var body: some View {
        ZStack {
            MKGTheme.bg(isDark).ignoresSafeArea()

            VStack(spacing: 0) {
                topBar

                ScrollView(showsIndicators: false) {
                    VStack(spacing: 12) {
                        heroSection
                        publicIpCard
                        networkCard
                        serverCard
                        throughputRow
                        dataCard
                        Spacer(minLength: 14)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 20)
                }
            }
        }
        .onAppear {
            if state.publicIP.isEmpty {
                state.refreshPublicIP()
            }
        }
        .sheet(isPresented: $showServerPicker) {
            serverPickerSheet
        }
        .sheet(isPresented: $showNetworkPicker) {
            networkPickerSheet
        }
    }

    // Mekong top bar: brand mark + "Mekong Technology" + refresh + blue menu button
    private var topBar: some View {
        HStack(spacing: 10) {
            MKGLogo(size: 30)
            VStack(alignment: .leading, spacing: 0) {
                Text("Mekong Technology")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(MKGTheme.primaryText(isDark))
                Text("MKG TUNNEL · \(state.configVersion)")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(MKGTheme.secondaryText(isDark))
            }

            Spacer()

            Button {
                state.refreshPublicIP()
                state.pingAllServers()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MKGTheme.primaryText(isDark))
                    .frame(width: 36, height: 36)
            }

            Button(action: onOpenMenu) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(MKGTheme.primary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private var heroSection: some View {
        ZStack {
            WorldMapBackdrop(isDark: isDark)
                .frame(height: 220)
                .offset(y: 12)

            VStack(spacing: 4) {
                Text(statusHeaderText)
                    .font(.system(size: 10.5, weight: .bold))
                    .tracking(1.6)
                    .foregroundStyle(statusColor)

                Text(state.elapsedText)
                    .font(.system(size: 38, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(MKGTheme.primaryText(isDark))

                MekongPowerButton(status: state.status, isDark: isDark) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
                        state.toggleConnection()
                    }
                }

                HStack(spacing: 7) {
                    Circle()
                        .fill(statusColor)
                        .frame(width: 7, height: 7)
                    Text(state.connected ? state.strings.protectedText : state.strings.readyText)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                }

                Text(state.strings.iosEngineNote)
                    .font(.system(size: 9.5))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(MKGTheme.secondaryText(isDark).opacity(0.8))
                    .padding(.top, 2)
                    .padding(.horizontal, 8)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var publicIpCard: some View {
        Button {
            state.refreshPublicIP()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "network")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(MKGTheme.primary)
                    .frame(width: 38, height: 38)
                    .background(MKGTheme.primary.opacity(0.11), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(state.strings.publicIp)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                    Text(state.publicIP.isEmpty ? state.strings.tapToCheck : state.publicIP)
                        .font(.system(size: 13.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(MKGTheme.primaryText(isDark))
                }

                Spacer()

                if state.isCheckingIP {
                    ProgressView().scaleEffect(0.8)
                } else {
                    Text(state.connected ? "VPN" : "DIRECT")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(state.connected ? MKGTheme.connected : MKGTheme.secondaryText(isDark))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            (state.connected ? MKGTheme.connected : MKGTheme.secondaryText(isDark)).opacity(0.12),
                            in: Capsule()
                        )
                }
            }
            .padding(13)
            .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var networkCard: some View {
        Button {
            showNetworkPicker = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "globe.asia.australia.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(MKGTheme.navy)
                    .frame(width: 40, height: 40)
                    .background(MKGTheme.primary.opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(state.strings.networkLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(MKGTheme.primary)
                    Text(state.networkScope.rawValue)
                        .font(.system(size: 14.5, weight: .bold))
                        .foregroundStyle(MKGTheme.primaryText(isDark))
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MKGTheme.secondaryText(isDark))
            }
            .padding(13)
            .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var serverCard: some View {
        Button {
            if state.status == .disconnected {
                showServerPicker = true
            } else {
                selectedTab = 1
            }
        } label: {
            Group {
                if let server = state.selectedServer {
                    HStack(spacing: 12) {
                        Text(server.flag)
                            .font(.system(size: 22))
                            .frame(width: 42, height: 42)
                            .background(MKGTheme.elevated(isDark), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(state.autoServerEnabled ? state.strings.autoServerLabel : state.strings.serverLabel)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundStyle(MKGTheme.primary)
                                Text(server.proto.rawValue)
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Color(hex: server.proto.badgeColorHex), in: Capsule())
                            }
                            Text(server.name)
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundStyle(MKGTheme.primaryText(isDark))
                            Text(server.country)
                                .font(.system(size: 11))
                                .foregroundStyle(MKGTheme.secondaryText(isDark))
                        }

                        Spacer()

                        if let latency = server.latency {
                            Text("\(latency) ms")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(latency < 60 ? MKGTheme.connected : (latency < 120 ? MKGTheme.busy : MKGTheme.error))
                        }
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(MKGTheme.secondaryText(isDark))
                    }
                } else {
                    HStack(spacing: 12) {
                        Image(systemName: "server.rack")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(MKGTheme.primary)
                            .frame(width: 42, height: 42)
                            .background(MKGTheme.elevated(isDark), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(state.strings.serverLabel)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(MKGTheme.primary)
                            Text("No server selected")
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundStyle(MKGTheme.primaryText(isDark))
                            Text("Import Sub from mkg.khmer.qzz.io")
                                .font(.system(size: 11))
                                .foregroundStyle(MKGTheme.secondaryText(isDark))
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(MKGTheme.secondaryText(isDark))
                    }
                }
            }
            .padding(13)
            .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var throughputRow: some View {
        HStack(spacing: 10) {
            speedMiniCard(
                title: state.strings.downloadLabel,
                value: formatSpeed(state.downloadSpeedKBps),
                icon: "arrow.down.circle.fill",
                color: MKGTheme.connected
            )
            speedMiniCard(
                title: state.strings.uploadLabel,
                value: formatSpeed(state.uploadSpeedKBps),
                icon: "arrow.up.circle.fill",
                color: MKGTheme.primary
            )
        }
    }

    private func speedMiniCard(title: String, value: String, icon: String, color: Color) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(MKGTheme.secondaryText(isDark))
                Text(value)
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(MKGTheme.primaryText(isDark))
            }
            Spacer()
        }
        .padding(12)
        .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))
    }

    private var dataCard: some View {
        Button {
            state.showUsageSheet = true
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(state.strings.dataUsage, systemImage: "chart.bar.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MKGTheme.primaryText(isDark))
                    Spacer()
                    Text(state.dataText)
                        .font(.system(size: 11, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                }
                ProgressView(value: state.isPremium ? 1.0 : state.dataProgress)
                    .tint(state.isPremium ? MKGTheme.connected : MKGTheme.primary)
                Text(state.isPremium ? state.strings.unlimitedActive : state.strings.allowanceResetNote)
                    .font(.system(size: 10))
                    .foregroundStyle(MKGTheme.secondaryText(isDark))
            }
            .padding(13)
            .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    // In-page pickers matching MekongHomeScreen
    private var serverPickerSheet: some View {
        NavigationStack {
            List {
                Button {
                    state.autoServerEnabled = true
                    showServerPicker = false
                } label: {
                    HStack {
                        Label(state.strings.autoServerLabel, systemImage: "bolt.shield.fill")
                            .foregroundStyle(MKGTheme.primary)
                        Spacer()
                        if state.autoServerEnabled {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(MKGTheme.primary)
                        }
                    }
                }

                ForEach(state.servers) { srv in
                    Button {
                        if srv.isPremiumOnly && !state.isPremium {
                            showServerPicker = false
                            state.showPremiumSheet = true
                        } else {
                            state.select(srv)
                            showServerPicker = false
                        }
                    } label: {
                        HStack(spacing: 10) {
                            Text(srv.flag)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(srv.name).font(.system(size: 14, weight: .semibold))
                                Text("\(srv.proto.rawValue) · \(srv.country)").font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let ms = srv.latency {
                                Text("\(ms) ms").font(.system(size: 11, weight: .semibold)).foregroundStyle(MKGTheme.connected)
                            }
                            if !state.autoServerEnabled && state.selectedServer?.id == srv.id {
                                Image(systemName: "checkmark.circle.fill").foregroundStyle(MKGTheme.primary)
                            }
                        }
                    }
                }
            }
            .navigationTitle(state.strings.serverLabel)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { showServerPicker = false }
                }
            }
        }
        .tint(MKGTheme.primary)
    }

    private var networkPickerSheet: some View {
        NavigationStack {
            List(NetworkScope.allCases) { scope in
                Button {
                    state.networkScope = scope
                    showNetworkPicker = false
                } label: {
                    HStack {
                        Text(scope.rawValue)
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        if state.networkScope == scope {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(MKGTheme.primary)
                        }
                    }
                }
            }
            .navigationTitle(state.strings.networkLabel)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { showNetworkPicker = false }
                }
            }
        }
        .tint(MKGTheme.primary)
    }

    private var statusHeaderText: String {
        switch state.status {
        case .disconnected: return state.strings.disconnected
        case .connecting, .reconnecting: return state.strings.connecting
        case .connected: return state.strings.connected
        case .disconnecting: return state.strings.disconnecting
        }
    }

    private var statusColor: Color {
        switch state.status {
        case .disconnected: return MKGTheme.secondaryText(isDark)
        case .connecting, .reconnecting, .disconnecting: return MKGTheme.busy
        case .connected: return MKGTheme.connected
        }
    }

    private func formatSpeed(_ kbps: Double) -> String {
        if kbps >= 1024 {
            return String(format: "%.2f MB/s", kbps / 1024.0)
        }
        return String(format: "%.0f KB/s", kbps)
    }
}
