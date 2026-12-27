import SwiftUI
import UIKit

struct AboutView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var copiedId = false
    @State private var showDiagnostics = false
    private var isDark: Bool { state.isDarkMode }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    VStack(spacing: 10) {
                        MKGLogo(size: 72)
                        Text("MKG TUNNEL")
                            .font(.system(size: 24, weight: .black, design: .rounded))
                            .foregroundStyle(MKGTheme.primaryText(isDark))
                        Text("Mekong Technology")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(MKGTheme.primary)
                        Text("v1.0.22 (Build 23)")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(MKGTheme.secondaryText(isDark))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(22)
                    .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))

                    VStack(alignment: .leading, spacing: 10) {
                        infoRow("Platform", value: "iOS 17.0+ (SwiftUI)")
                        Divider()
                        infoRow("UI Theme", value: "Mekong Blue UI")
                        Divider()
                        infoRow("Config Version", value: state.configVersion)
                        Divider()
                        Button {
                            UIPasteboard.general.string = state.deviceId
                            copiedId = true
                            Task {
                                try? await Task.sleep(nanoseconds: 1_500_000_000)
                                copiedId = false
                            }
                        } label: {
                            infoRow("Device ID", value: copiedId ? "Copied!" : state.deviceId)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(16)
                    .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))

                    VStack(alignment: .leading, spacing: 10) {
                        Text(state.strings.protocolMatrix)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundStyle(MKGTheme.primaryText(isDark))

                        ForEach(TunnelProtocol.allCases) { proto in
                            HStack {
                                Text(proto.rawValue)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(MKGTheme.primaryText(isDark))
                                Spacer()
                                Text(proto.iosCoreStatus)
                                    .font(.system(size: 10))
                                    .foregroundStyle(MKGTheme.secondaryText(isDark))
                            }
                        }
                    }
                    .padding(16)
                    .background(MKGTheme.card(isDark), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(MKGTheme.outline(isDark), lineWidth: 1))

                    Button {
                        showDiagnostics = true
                    } label: {
                        Label("Open Network Diagnostics", systemImage: "stethoscope")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(MKGTheme.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                .padding(16)
            }
            .background(MKGTheme.bg(isDark))
            .navigationTitle("About")
            .sheet(isPresented: $showDiagnostics) {
                DiagnosticsView().environmentObject(state)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(MKGTheme.primary)
    }

    private func infoRow(_ title: String, value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(MKGTheme.secondaryText(isDark))
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(MKGTheme.primaryText(isDark))
        }
    }
}
