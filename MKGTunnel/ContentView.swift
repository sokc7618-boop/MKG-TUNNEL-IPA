import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var state: AppState
    @State private var showSplash = true
    @State private var selectedTab = 0
    @State private var slideForward = true
    @State private var showDrawer = false
    @State private var showAboutSheet = false

    private var isDark: Bool { state.isDarkMode }

    private var tabSelection: Binding<Int> {
        Binding(
            get: { selectedTab },
            set: { selectTab($0) }
        )
    }

    private var pageTransition: AnyTransition {
        .asymmetric(
            insertion: .move(edge: slideForward ? .trailing : .leading)
                .combined(with: .opacity),
            removal: .move(edge: slideForward ? .leading : .trailing)
                .combined(with: .opacity)
        )
    }

    private func selectTab(_ tab: Int) {
        guard tab != selectedTab, (0...4).contains(tab) else { return }
        slideForward = tab > selectedTab
        withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
            selectedTab = tab
        }
    }

    @ViewBuilder
    private var tabContent: some View {
        switch selectedTab {
        case 0:
            HomeView(selectedTab: tabSelection, onOpenMenu: {
                withAnimation(.easeOut(duration: 0.22)) { showDrawer = true }
            })
        case 1:
            ServersView()
        case 2:
            SpeedView()
        case 3:
            LogView()
        default:
            SettingsView()
        }
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            MKGTheme.bg(isDark)
                .ignoresSafeArea()

            ZStack {
                tabContent
                    .id(selectedTab)
                    .transition(pageTransition)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                LiquidGlassTabBar(selectedTab: tabSelection, isDark: isDark)
                    .environmentObject(state)
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                    .padding(.bottom, 6)
            }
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
                        selectTab(tab)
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
            if state.websiteImportNotice != nil, state.websiteImportSuccess {
                selectTab(1)
            }
        }
        .onChange(of: state.websiteImportNotice) { notice in
            if notice != nil, state.websiteImportSuccess {
                selectTab(1)
            }
        }
        .overlay(alignment: .top) {
            if let notice = state.websiteImportNotice {
                HStack(spacing: 8) {
                    Image(systemName: state.websiteImportSuccess ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    Text(notice)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    (state.websiteImportSuccess ? MKGTheme.connected : MKGTheme.error).opacity(0.94),
                    in: Capsule()
                )
                .shadow(color: Color.black.opacity(0.24), radius: 12, x: 0, y: 6)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .task(id: notice) {
                    try? await Task.sleep(nanoseconds: 3_500_000_000)
                    if state.websiteImportNotice == notice {
                        withAnimation(.easeOut(duration: 0.25)) {
                            state.websiteImportNotice = nil
                        }
                    }
                }
            }
        }
        .animation(.easeOut(duration: 0.24), value: state.websiteImportNotice)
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
                Text("MKG TUNNEL · v1.1.6 (30)")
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
                Text("v1.1.6")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.bottom, 26)
            }
        }
    }
}

private struct GlassTabSpec: Identifiable {
    let id: Int
    let icon: String
    let selectedIcon: String
    let title: String
}

/// Floating Liquid Glass tab bar with a sliding glass selection pill.
private struct LiquidGlassTabBar: View {
    @EnvironmentObject private var state: AppState
    @Binding var selectedTab: Int
    let isDark: Bool
    @Namespace private var glassNamespace

    private var tabs: [GlassTabSpec] {
        [
            GlassTabSpec(id: 0, icon: "house", selectedIcon: "house.fill", title: state.strings.tabHome),
            GlassTabSpec(id: 1, icon: "server.rack", selectedIcon: "server.rack", title: state.strings.tabServers),
            GlassTabSpec(id: 2, icon: "speedometer", selectedIcon: "speedometer", title: state.strings.tabSpeed),
            GlassTabSpec(id: 3, icon: "terminal", selectedIcon: "terminal.fill", title: state.strings.tabLogs),
            GlassTabSpec(id: 4, icon: "gearshape", selectedIcon: "gearshape.fill", title: state.strings.tabSettings),
        ]
    }

    private var glassFill: LinearGradient {
        LinearGradient(
            colors: isDark
                ? [Color.white.opacity(0.16), Color.white.opacity(0.035)]
                : [Color.white.opacity(0.62), Color.white.opacity(0.22)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var glassStroke: LinearGradient {
        LinearGradient(
            colors: isDark
                ? [Color.white.opacity(0.52), Color.white.opacity(0.08), Color.white.opacity(0.22)]
                : [Color.white.opacity(0.98), Color.white.opacity(0.34), Color.white.opacity(0.62)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var pillFill: LinearGradient {
        LinearGradient(
            colors: isDark
                ? [MKGTheme.primary.opacity(0.42), Color.white.opacity(0.11)]
                : [MKGTheme.primary.opacity(0.18), Color.white.opacity(0.72)],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(tabs) { tab in
                tabButton(tab)
            }
        }
        .frame(height: 48)
        .padding(.horizontal, 5)
        .padding(.vertical, 5)
        .fixedSize(horizontal: false, vertical: true)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(glassFill)
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(glassStroke, lineWidth: 1)
            }
            .overlay(alignment: .top) {
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(isDark ? 0.55 : 0.95), Color.white.opacity(0)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(height: 1)
                    .padding(.horizontal, 28)
                    .padding(.top, 1)
            }
            .compositingGroup()
            .shadow(color: Color.black.opacity(isDark ? 0.38 : 0.16), radius: 18, x: 0, y: 8)
        }
    }

    private func tabButton(_ tab: GlassTabSpec) -> some View {
        let selected = selectedTab == tab.id
        return Button {
            selectedTab = tab.id
        } label: {
            ZStack {
                if selected {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(pillFill)
                        .overlay {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [Color.white.opacity(isDark ? 0.50 : 0.95), Color.white.opacity(0.08)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 0.9
                                )
                        }
                        .shadow(color: MKGTheme.primary.opacity(isDark ? 0.30 : 0.16), radius: 9, x: 0, y: 4)
                        .matchedGeometryEffect(id: "liquidGlassSelectedTab", in: glassNamespace)
                        .padding(.vertical, 3)
                        .padding(.horizontal, 2)
                }

                VStack(spacing: 3) {
                    Image(systemName: selected ? tab.selectedIcon : tab.icon)
                        .font(.system(size: 16, weight: selected ? .bold : .medium))
                        .scaleEffect(selected ? 1.12 : 1.0)
                        .animation(.spring(response: 0.30, dampingFraction: 0.62), value: selected)
                    Text(tab.title)
                        .font(.system(size: 9.5, weight: selected ? .bold : .medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.66)
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(selected ? MKGTheme.primary : MKGTheme.secondaryText(isDark))
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
