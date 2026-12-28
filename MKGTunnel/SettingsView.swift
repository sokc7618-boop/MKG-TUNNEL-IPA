import SwiftUI
import UIKit

struct SettingsView: View {
    @EnvironmentObject private var state: AppState
    @State private var showResetConfirm = false
    @State private var copiedId = false
    private var isDark: Bool { state.isDarkMode }

    var body: some View {
        AppNavigationStack {
            List {
                Section(state.strings.connectionSection) {
                    Toggle(state.strings.autoConnect, isOn: $state.autoConnect)
                    Toggle(state.strings.autoReconnect, isOn: $state.autoReconnect)
                    Toggle(state.strings.killSwitch, isOn: $state.killSwitch)
                    Toggle(state.strings.notifications, isOn: $state.notificationsEnabled)

                    Picker(state.strings.dnsServer, selection: $state.selectedDNSId) {
                        ForEach(DNSCatalog.options) { opt in
                            Text("\(opt.name) (\(opt.primary))").tag(opt.id)
                        }
                    }
                }
                .listRowBackground(MKGTheme.card(isDark))

                Section("Cloudflare WARP") {
                    TextField("WARP IP / Host", text: $state.warpIP)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .font(.system(size: 13, design: .monospaced))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(["104.18.36.89", "172.64.151.167", "104.16.125.32", "162.159.192.1", "162.159.193.1"], id: \.self) { ip in
                                Button(ip) {
                                    state.warpIP = ip
                                }
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(state.warpIP == ip ? .white : MKGTheme.primaryText(isDark))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(state.warpIP == ip ? MKGTheme.primary : MKGTheme.elevated(isDark), in: Capsule())
                            }
                            Button("Default") {
                                state.warpIP = ""
                            }
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(MKGTheme.secondaryText(isDark))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(MKGTheme.elevated(isDark), in: Capsule())
                        }
                    }
                    Text("Applies to WARP servers (SINGAPORE WARP / Cloudflare WARP). Empty = server's own IP.")
                        .font(.system(size: 10))
                        .foregroundStyle(MKGTheme.secondaryText(isDark))
                }
                .listRowBackground(MKGTheme.card(isDark))

                Section(state.strings.performanceSection) {
                    Toggle(state.strings.bootSpeedInternet, isOn: $state.bootSpeedInternet)
                    Toggle(state.strings.gamingMode, isOn: $state.gamingMode)
                }
                .listRowBackground(MKGTheme.card(isDark))

                Section(state.strings.appearanceSection) {
                    Picker(state.strings.languageLabel, selection: $state.language) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang)
                        }
                    }
                    Toggle(state.strings.darkMode, isOn: $state.isDarkMode)
                }
                .listRowBackground(MKGTheme.card(isDark))

                Section("Server JSON") {
                    Button {
                        Task { await state.refreshCatalogue() }
                    } label: {
                        HStack {
                            Label(state.isUpdatingCatalogue ? "Updating Server JSON..." : "Update Server JSON", systemImage: "arrow.triangle.2.circlepath")
                                .foregroundStyle(MKGTheme.primary)
                            Spacer()
                            if state.isUpdatingCatalogue {
                                ProgressView().scaleEffect(0.8)
                            }
                        }
                    }
                    .disabled(state.isUpdatingCatalogue)
                    if let status = state.catalogueStatus {
                        Text(status)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(MKGTheme.secondaryText(isDark))
                    }
                    MKGLabeledContent("Loaded Servers", value: "\(state.servers.count)")
                    MKGLabeledContent("Config Version", value: state.configVersion)
                }
                .listRowBackground(MKGTheme.card(isDark))

                Section(state.strings.moreSection) {
                    Button {
                        state.showPremiumSheet = true
                    } label: {
                        HStack {
                            Label(state.strings.premiumTitle, systemImage: "crown.fill")
                                .foregroundStyle(MKGTheme.gold)
                            Spacer()
                            if state.isPremium {
                                Text("ACTIVE")
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(MKGTheme.green)
                            }
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12))
                                .foregroundStyle(MKGTheme.secondaryText(isDark))
                        }
                    }

                    Button {
                        state.showUsageSheet = true
                    } label: {
                        HStack {
                            Label(state.strings.usageTitle, systemImage: "chart.pie.fill")
                                .foregroundStyle(MKGTheme.orange)
                            Spacer()
                            Text(state.dataText)
                                .font(.system(size: 11))
                                .foregroundStyle(MKGTheme.secondaryText(isDark))
                        }
                    }

                    Button {
                        UIPasteboard.general.string = state.deviceId
                        copiedId = true
                        Task {
                            try? await Task.sleep(nanoseconds: 1_400_000_000)
                            copiedId = false
                        }
                    } label: {
                        HStack {
                            Text(state.strings.deviceId)
                                .foregroundStyle(MKGTheme.primaryText(isDark))
                            Spacer()
                            Text(copiedId ? "Copied" : state.deviceId)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(MKGTheme.secondaryText(isDark))
                        }
                    }

                    Button(role: .destructive) {
                        showResetConfirm = true
                    } label: {
                        Label(state.strings.clearAppData, systemImage: "trash")
                    }
                }
                .listRowBackground(MKGTheme.card(isDark))

                Section(state.strings.aboutSection) {
                    MKGLabeledContent("App", value: "MKG TUNNEL")
                    MKGLabeledContent(state.strings.version, value: "1.1.1 (25)")
                    MKGLabeledContent(state.strings.engine, value: "Xray-core + hev-socks5-tunnel")
                }
                .listRowBackground(MKGTheme.card(isDark))
            }
            .mkgScrollContentBackgroundHidden()
            .background(MKGTheme.bg(isDark))
            .navigationTitle(state.strings.tabSettings)
            .alert("Clear App Data?", isPresented: $showResetConfirm) {
                Button("Cancel", role: .cancel) {}
                Button("Clear", role: .destructive) {
                    state.clearAppData()
                }
            } message: {
                Text("This resets custom servers, usage counters, and speed history.")
            }
        }
        .tint(MKGTheme.orange)
    }
}
