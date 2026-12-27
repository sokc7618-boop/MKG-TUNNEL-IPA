import SwiftUI

struct PremiumView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var keyInput = ""
    @State private var selectedPlanId = "30d"
    private var isDark: Bool { state.isDarkMode }

    private let telegramBotURL = URL(string: "https://t.me/tasokaibot")!

    var body: some View {
        AppNavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    headerCard
                    benefitsGrid

                    ForEach(PremiumCatalog.plans) { plan in
                        Button {
                            selectedPlanId = plan.id
                        } label: {
                            planCard(plan, selected: selectedPlanId == plan.id)
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        openURL(telegramBotURL)
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "paperplane.fill")
                            Text("Buy via Telegram Bot (@tasokaibot)")
                                .font(.system(size: 14, weight: .bold))
                        }
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(MKGTheme.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }

                    redeemCard
                }
                .padding(16)
            }
            .background(MKGTheme.bg(isDark))
            .navigationTitle(state.strings.premiumTitle)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(MKGTheme.primary)
    }

    private var headerCard: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: [MKGTheme.primaryGlow, MKGTheme.navy], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 78, height: 78)
                Image(systemName: "crown.fill")
                    .font(.system(size: 38))
                    .foregroundStyle(.white)
            }
            Text(state.isPremium ? state.strings.activePremium : state.strings.premiumTitle)
                .font(.system(size: 21, weight: .black, design: .rounded))
                .foregroundStyle(MKGTheme.primaryText(isDark))
            if let expiry = state.premiumExpiry, state.isPremium {
                Text("Expires \(expiry.formatted(date: .abbreviated, time: .omitted))")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MKGTheme.connected)
            } else {
                Text("Unlimited speed · No 200 MB cap · All servers")
                    .font(.system(size: 12))
                    .foregroundStyle(MKGTheme.secondaryText(isDark))
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(18)
        .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))
    }

    private var benefitsGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
            benefitTile(icon: "bolt.fill", title: "Fastest Nodes")
            benefitTile(icon: "infinity", title: "Unlimited Data")
            benefitTile(icon: "globe", title: "All Protocols")
            benefitTile(icon: "checkmark.shield.fill", title: "Priority Support")
        }
    }

    private func benefitTile(icon: String, title: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundStyle(MKGTheme.primary)
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(MKGTheme.primaryText(isDark))
            Spacer()
        }
        .padding(12)
        .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))
    }

    private func planCard(_ plan: PremiumPlan, selected: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(plan.title)
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(MKGTheme.primaryText(isDark))
                    if let badge = plan.badge {
                        Text(badge)
                            .font(.system(size: 9, weight: .black))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(MKGTheme.primary, in: Capsule())
                    }
                }
                Text(plan.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(MKGTheme.secondaryText(isDark))
            }
            Spacer()
            Text(plan.price)
                .font(.system(size: 20, weight: .black, design: .rounded))
                .foregroundStyle(MKGTheme.primary)
        }
        .padding(15)
        .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(selected ? MKGTheme.primary : MKGTheme.outline(isDark), lineWidth: selected ? 2 : 1)
        )
    }

    private var redeemCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(state.strings.redeemTitle)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(MKGTheme.primaryText(isDark))

            Text("\(state.strings.deviceId): \(state.deviceId)")
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(MKGTheme.secondaryText(isDark))
                .textSelection(.enabled)

            TextField(state.strings.redeemPlaceholder, text: $keyInput)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.asciiCapable)
                .font(.system(size: 12, design: .monospaced))
                .padding(12)
                .background(MKGTheme.elevated(isDark), in: RoundedRectangle(cornerRadius: 12))

            Button {
                state.redeemKey(keyInput)
            } label: {
                Text(state.strings.redeemButton)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(MKGTheme.navy, in: RoundedRectangle(cornerRadius: 14))
            }

            if let msg = state.redeemMessage {
                Text(msg)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(state.redeemIsError ? MKGTheme.error : MKGTheme.connected)
            }
        }
        .padding(16)
        .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))
    }
}
