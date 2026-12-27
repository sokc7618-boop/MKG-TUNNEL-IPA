import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var state: AppState
    @State private var showSplash = true
    @State private var selectedTab = 0
    @State private var showDrawer = false
    @State private var showAboutSheet = false

    private var isDark: Bool { state.isDarkMode }

    var body: some View {
        ZStack(alignment: .trailing) {
            TabView(selection: $selectedTab) {
                HomeView(selectedTab: $selectedTab, onOpenMenu: {
                    withAnimation(.easeOut(duration: 0.22)) { showDrawer = true }
                })
                .tabItem { Label(state.strings.tabHome, systemImage: "house.fill") }
                .tag(0)

                ServersView()
                    .tabItem { Label(state.strings.tabServers, systemImage: "server.rack") }
                    .tag(1)

                SpeedView()
                    .tabItem { Label(state.strings.tabSpeed, systemImage: "speedometer") }
                    .tag(2)

                LogView()
                    .tabItem { Label(state.strings.tabLogs, systemImage: "terminal.fill") }
                    .tag(3)

                SettingsView()
                    .tabItem { Label(state.strings.tabSettings, systemImage: "gearshape.fill") }
                    .tag(4)
            }
            .tint(MKGTheme.primary)
            .sheet(isPresented: $state.showUsageSheet) {
                UsageView().environmentObject(state)
            }
            .sheet(isPresented: $state.showPremiumSheet) {
                PremiumView().environmentObject(state)
            }
            .sheet(isPresented: $showAboutSheet) {
                AboutView().environmentObject(state)
            }

            // Mekong slide-out navigation drawer
            if showDrawer {
                Color.black.opacity(0.42)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.easeOut(duration: 0.2)) { showDrawer = false }
                    }
                    .zIndex(1)

                MekongDrawerView(
                    onSelectTab: { tab in
                        selectedTab = tab
                        withAnimation(.easeOut(duration: 0.2)) { showDrawer = false }
                    },
                    onOpenUsage: {
                        withAnimation(.easeOut(duration: 0.2)) { showDrawer = false }
                        state.showUsageSheet = true
                    },
                    onOpenPremium: {
                        withAnimation(.easeOut(duration: 0.2)) { showDrawer = false }
                        state.showPremiumSheet = true
                    },
                    onOpenAbout: {
                        withAnimation(.easeOut(duration: 0.2)) { showDrawer = false }
                        showAboutSheet = true
                    },
                    onClose: {
                        withAnimation(.easeOut(duration: 0.2)) { showDrawer = false }
                    }
                )
                .transition(.move(edge: .trailing))
                .zIndex(2)
            }

            if showSplash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(3)
            }
        }
        .task {
            try? await Task.sleep(nanoseconds: 1_050_000_000)
            withAnimation(.easeOut(duration: 0.30)) {
                showSplash = false
            }
        }
    }
}

private struct MekongDrawerView: View {
    @EnvironmentObject private var state: AppState
    let onSelectTab: (Int) -> Void
    let onOpenUsage: () -> Void
    let onOpenPremium: () -> Void
    let onOpenAbout: () -> Void
    let onClose: () -> Void

    private var isDark: Bool { state.isDarkMode }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Navy Mekong header
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    MKGLogo(size: 46)
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(8)
                    }
                }
                Text("Mekong Technology")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                Text("MKG TUNNEL · v1.0.22 (23)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .padding(.horizontal, 20)
            .padding(.top, 54)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(MKGTheme.navy)

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    drawerItem(icon: "house.fill", title: state.strings.tabHome) { onSelectTab(0) }
                    drawerItem(icon: "server.rack", title: state.strings.tabServers) { onSelectTab(1) }
                    drawerItem(icon: "speedometer", title: state.strings.tabSpeed) { onSelectTab(2) }
                    drawerItem(icon: "chart.pie.fill", title: state.strings.usageTitle, action: onOpenUsage)
                    drawerItem(icon: "crown.fill", title: state.strings.premiumTitle, tint: MKGTheme.gold, action: onOpenPremium)
                    drawerItem(icon: "terminal.fill", title: state.strings.tabLogs) { onSelectTab(3) }
                    Divider().padding(.vertical, 6)
                    drawerItem(icon: "gearshape.fill", title: state.strings.tabSettings) { onSelectTab(4) }
                    drawerItem(icon: "info.circle.fill", title: "About", action: onOpenAbout)
                }
                .padding(.vertical, 12)
            }

            Spacer()
        }
        .frame(width: 270)
        .background(MKGTheme.card(isDark))
        .ignoresSafeArea()
        .shadow(color: .black.opacity(0.25), radius: 18, x: -4)
    }

    private func drawerItem(icon: String, title: String, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint ?? MKGTheme.primary)
                    .frame(width: 24)
                Text(title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(MKGTheme.primaryText(isDark))
                Spacer()
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 13)
        }
        .buttonStyle(.plain)
    }
}

private struct SplashView: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    MKGTheme.navy,
                    Color(hex: "0E4D7C"),
                    MKGTheme.navy,
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                MKGLogo(size: 102)
                HStack(spacing: 7) {
                    Text("MKG")
                        .foregroundStyle(.white)
                    Text("TUNNEL")
                        .foregroundStyle(Color(hex: "7BA5F7"))
                }
                .font(.system(size: 32, weight: .black, design: .rounded))
                .padding(.top, 20)

                Text("Mekong Technology")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.80))
                    .padding(.top, 6)

                Text("SECURE • FAST • PRIVATE")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(2.0)
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.top, 10)
            }

            VStack {
                Spacer()
                Text("v1.0.22")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.bottom, 26)
            }
        }
    }
}
