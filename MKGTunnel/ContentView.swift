import SwiftUI

struct ContentView: View {
    @StateObject private var state = AppState()
    @State private var showSplash = true

    var body: some View {
        ZStack {
            TabView {
                HomeView()
                    .tabItem { Label("Home", systemImage: "house.fill") }
                ServersView()
                    .tabItem { Label("Servers", systemImage: "server.rack") }
                SettingsView()
                    .tabItem { Label("Settings", systemImage: "gearshape.fill") }
            }
            .tint(MKGTheme.orange)

            if showSplash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(2)
            }
        }
        .environmentObject(state)
        .task {
            try? await Task.sleep(nanoseconds: 1_250_000_000)
            withAnimation(.easeOut(duration: 0.35)) {
                showSplash = false
            }
        }
    }
}

private struct SplashView: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.03, blue: 0.035),
                    Color(red: 0.08, green: 0.06, blue: 0.04),
                    Color(red: 0.03, green: 0.03, blue: 0.035),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 0) {
                MKGLogo(size: 104)
                HStack(spacing: 8) {
                    Text("MKG")
                        .foregroundStyle(.white)
                    Text("TUNNEL")
                        .foregroundStyle(MKGTheme.orange)
                }
                .font(.system(size: 34, weight: .black, design: .rounded))
                .padding(.top, 22)

                Text("SECURE • FAST • PRIVATE")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(2.2)
                    .foregroundStyle(.white.opacity(0.55))
                    .padding(.top, 8)

                Capsule()
                    .fill(MKGTheme.gold.opacity(0.75))
                    .frame(width: 70, height: 1)
                    .padding(.top, 22)

                Text("សុវត្ថិភាព • លឿន • ឯកជន")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.top, 20)
            }

            VStack {
                Spacer()
                Text("v1.0.0")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.25))
                    .padding(.bottom, 24)
            }
        }
    }
}
