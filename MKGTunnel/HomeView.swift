import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        ZStack {
            MKGTheme.background.ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    header
                    hero
                    serverCard
                    dataCard
                    Spacer(minLength: 20)
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 26)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 11) {
            MKGLogo(size: 40)
            HStack(spacing: 6) {
                Text("MKG")
                    .foregroundStyle(MKGTheme.text)
                Text("TUNNEL")
                    .foregroundStyle(MKGTheme.orange)
            }
            .font(.system(size: 22, weight: .black, design: .rounded))
            Spacer()
            Image(systemName: "crown.fill")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(MKGTheme.gold)
                .padding(11)
                .background(MKGTheme.raised, in: Circle())
        }
    }

    private var hero: some View {
        VStack(spacing: 0) {
            Text(state.connected ? "CONNECTED TIME" : "NOT CONNECTED")
                .font(.system(size: 10, weight: .semibold))
                .tracking(1.9)
                .foregroundStyle(MKGTheme.muted)

            Text(state.elapsedText)
                .font(.system(size: 44, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(MKGTheme.text)
                .padding(.top, 4)

            Button {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.72)) {
                    state.toggleConnection()
                }
            } label: {
                ZStack {
                    Circle()
                        .fill(MKGTheme.orange.opacity(0.14))
                        .frame(width: 214, height: 214)
                        .blur(radius: 4)
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [MKGTheme.orange, MKGTheme.deepOrange],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 156, height: 156)
                        .shadow(
                            color: MKGTheme.orange.opacity(state.connected ? 0.65 : 0.35),
                            radius: state.connected ? 28 : 18,
                            y: 6
                        )
                    Image(systemName: "power")
                        .font(.system(size: 54, weight: .medium))
                        .foregroundStyle(.white)
                }
            }
            .buttonStyle(.plain)
            .padding(.vertical, 14)

            HStack(spacing: 7) {
                Circle()
                    .fill(state.connected ? MKGTheme.green : MKGTheme.muted)
                    .frame(width: 7, height: 7)
                Text(state.connected ? "Connected" : "Ready when you are")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(MKGTheme.muted)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var serverCard: some View {
        HStack(spacing: 13) {
            Text(state.selectedServer.flag)
                .font(.system(size: 22))
                .frame(width: 44, height: 44)
                .background(MKGTheme.raised, in: RoundedRectangle(cornerRadius: 13, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text("Server")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(MKGTheme.orange)
                Text(state.selectedServer.name)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(MKGTheme.text)
                Text("\(state.selectedServer.country) · \(state.selectedServer.protocolName)")
                    .font(.system(size: 11))
                    .foregroundStyle(MKGTheme.muted)
            }

            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(MKGTheme.muted)
        }
        .padding(15)
        .background(MKGTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.05), lineWidth: 1)
        )
    }

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack {
                Label("Data usage", systemImage: "chart.bar.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MKGTheme.text)
                Spacer()
                Text(state.dataText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MKGTheme.muted)
            }
            ProgressView(value: state.dataProgress)
                .tint(MKGTheme.orange)
            Text("Free allowance resets every 2 hours.")
                .font(.system(size: 10))
                .foregroundStyle(MKGTheme.muted)
        }
        .padding(16)
        .background(MKGTheme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.05), lineWidth: 1)
        )
    }
}
