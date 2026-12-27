import SwiftUI

struct UsageView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    private var isDark: Bool { state.isDarkMode }

    var body: some View {
        AppNavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 12) {
                        Image(systemName: "chart.pie.fill")
                            .font(.system(size: 40))
                            .foregroundStyle(state.isPremium ? MKGTheme.green : MKGTheme.orange)
                        Text(state.dataText)
                            .font(.system(size: 28, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(MKGTheme.primaryText(isDark))
                        ProgressView(value: state.isPremium ? 1.0 : state.dataProgress)
                            .tint(state.isPremium ? MKGTheme.green : MKGTheme.orange)
                        Text(state.isPremium ? state.strings.unlimitedActive : state.strings.allowanceResetNote)
                            .font(.system(size: 12))
                            .foregroundStyle(MKGTheme.secondaryText(isDark))
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity)
                    .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                    HStack(spacing: 12) {
                        statTile(title: state.strings.sessionUsage, value: String(format: "%.2f MB", state.sessionUsedMB), color: MKGTheme.orange)
                        statTile(title: state.strings.totalUsage, value: String(format: "%.2f MB", state.totalUsedMB), color: MKGTheme.gold)
                    }

                    Button(role: .destructive) {
                        state.resetUsageStats()
                    } label: {
                        Label(state.strings.resetUsage, systemImage: "arrow.counterclockwise")
                            .font(.system(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                .padding(18)
            }
            .background(MKGTheme.bg(isDark))
            .navigationTitle(state.strings.usageTitle)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(MKGTheme.orange)
    }

    private func statTile(title: String, value: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(MKGTheme.secondaryText(isDark))
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}
