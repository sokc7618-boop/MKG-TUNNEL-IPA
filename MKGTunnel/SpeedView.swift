import SwiftUI

struct SpeedView: View {
    @EnvironmentObject private var state: AppState
    private var isDark: Bool { state.isDarkMode }

    private var peakMbps: Double {
        let historyPeak = state.speedHistory.map(\.downloadMbps).max() ?? 0
        return max(historyPeak, state.speedTestDownloadMbps)
    }

    var body: some View {
        AppNavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    gaugeCard
                    metricsRow
                    if state.speedHistory.count >= 2 {
                        sparklineCard
                    }
                    startButton
                    if !state.speedHistory.isEmpty {
                        historySection
                    }
                }
                .padding(16)
            }
            .background(MKGTheme.bg(isDark))
            .navigationTitle(state.strings.speedTitle)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        state.showPremiumSheet = true
                    } label: {
                        Label("Pro", systemImage: "crown.fill")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundStyle(MKGTheme.gold)
                    }
                }
            }
        }
        .tint(MKGTheme.primary)
    }

    private var gaugeCard: some View {
        VStack(spacing: 10) {
            HStack {
                Text(state.isSpeedTesting ? "TESTING" : (state.speedTestDownloadMbps > 0 ? "COMPLETE" : "READY"))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(state.isSpeedTesting ? MKGTheme.primary : MKGTheme.connected)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background((state.isSpeedTesting ? MKGTheme.primary : MKGTheme.connected).opacity(0.12), in: Capsule())

                Spacer()

                Text(state.connected ? "Via VPN" : "Direct")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(state.connected ? MKGTheme.connected : MKGTheme.secondaryText(isDark))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background((state.connected ? MKGTheme.connected : MKGTheme.secondaryText(isDark)).opacity(0.12), in: Capsule())
            }

            HStack {
                Text(state.isSpeedTesting ? "CURRENT SPEED" : "PEAK SPEED")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(1.4)
                    .foregroundStyle(MKGTheme.secondaryText(isDark))
                Spacer()
                Text(String(format: "%.1f Mbps peak", peakMbps))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(MKGTheme.primary)
            }

            ZStack {
                Circle()
                    .trim(from: 0.15, to: 0.85)
                    .stroke(MKGTheme.elevated(isDark), style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(90))
                    .frame(width: 204, height: 204)

                Circle()
                    .trim(from: 0.15, to: 0.15 + min(0.7, (state.speedTestDownloadMbps / 200.0) * 0.7))
                    .stroke(
                        LinearGradient(colors: [MKGTheme.primaryGlow, MKGTheme.primary], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 16, lineCap: .round)
                    )
                    .rotationEffect(.degrees(90))
                    .frame(width: 204, height: 204)
                    .animation(.easeOut(duration: 0.45), value: state.speedTestDownloadMbps)

                VStack(spacing: 3) {
                    Text(String(format: "%.1f", state.speedTestDownloadMbps))
                        .font(.system(size: 44, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(MKGTheme.primaryText(isDark))
                    Text("Mbps")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(MKGTheme.primary)
                }
            }

            Text(state.selectedServer?.name ?? "No server")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(MKGTheme.secondaryText(isDark))
        }
        .padding(16)
        .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))
    }

    private var metricsRow: some View {
        HStack(spacing: 10) {
            metricBox(title: state.strings.ping, value: state.speedTestPingMs > 0 ? "\(state.speedTestPingMs) ms" : "--", color: MKGTheme.gold)
            metricBox(title: state.strings.downloadLabel, value: String(format: "%.1f", state.speedTestDownloadMbps), color: MKGTheme.connected)
            metricBox(title: state.strings.uploadLabel, value: String(format: "%.1f", state.speedTestUploadMbps), color: MKGTheme.primary)
        }
    }

    private func metricBox(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 5) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(MKGTheme.secondaryText(isDark))
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 13)
        .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))
    }

    private var sparklineCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Speed Trend (Download Mbps)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(MKGTheme.secondaryText(isDark))

            GeometryReader { geo in
                let values = Array(state.speedHistory.prefix(10).reversed().map(\.downloadMbps))
                let maxVal = max(1, values.max() ?? 1)
                Path { path in
                    for (i, val) in values.enumerated() {
                        let x = geo.size.width * CGFloat(i) / CGFloat(max(1, values.count - 1))
                        let y = geo.size.height * (1 - CGFloat(val / maxVal))
                        if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                        else { path.addLine(to: CGPoint(x: x, y: y)) }
                    }
                }
                .stroke(
                    LinearGradient(colors: [MKGTheme.primary, MKGTheme.connected], startPoint: .leading, endPoint: .trailing),
                    style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round)
                )
            }
            .frame(height: 54)
        }
        .padding(14)
        .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))
    }

    private var startButton: some View {
        Button {
            state.runSpeedTest()
        } label: {
            HStack(spacing: 10) {
                if state.isSpeedTesting {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "play.fill")
                }
                Text(state.isSpeedTesting ? state.strings.testing : state.strings.startTest)
                    .font(.system(size: 16, weight: .bold))
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                LinearGradient(colors: [MKGTheme.primary, MKGTheme.navy], startPoint: .leading, endPoint: .trailing),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
        }
        .disabled(state.isSpeedTesting)
    }

    private var historySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(state.strings.recentTests)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(MKGTheme.primaryText(isDark))

            ForEach(state.speedHistory) { item in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.serverName)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(MKGTheme.primaryText(isDark))
                        Text(item.date.formatted(date: .abbreviated, time: .shortened))
                            .font(.system(size: 10))
                            .foregroundStyle(MKGTheme.secondaryText(isDark))
                    }
                    Spacer()
                    Text("\(item.pingMs) ms")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(MKGTheme.gold)
                    Text(String(format: "↓ %.1f", item.downloadMbps))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(MKGTheme.connected)
                    Text(String(format: "↑ %.1f", item.uploadMbps))
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(MKGTheme.primary)
                }
                .padding(12)
                .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
    }
}
