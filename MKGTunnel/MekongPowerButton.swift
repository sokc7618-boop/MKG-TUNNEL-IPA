import SwiftUI

/// SwiftUI port of Android MekongPowerButton.kt:
/// blue resting dial with breathing ring, amber sweeping arc while connecting,
/// green ripple rings when connected, press scale, glyph and label.
struct MekongPowerButton: View {
    let status: ConnectionStatus
    let isDark: Bool
    let action: () -> Void

    @State private var breathe = false
    @State private var spin = false
    @State private var ripple = false

    private var coreColor: Color {
        switch status {
        case .disconnected: return isDark ? MKGTheme.primaryDark : MKGTheme.primary
        case .connecting, .reconnecting, .disconnecting: return MKGTheme.busy
        case .connected: return MKGTheme.connected
        }
    }

    private var glowColor: Color {
        switch status {
        case .disconnected: return MKGTheme.primaryGlow
        case .connecting, .reconnecting, .disconnecting: return MKGTheme.busyGlow
        case .connected: return MKGTheme.connectedGlow
        }
    }

    private var labelText: String {
        switch status {
        case .disconnected: return "CONNECT"
        case .connecting, .reconnecting: return "CONNECTING"
        case .connected: return "CONNECTED"
        case .disconnecting: return "STOPPING"
        }
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                // Connected ripples
                if status == .connected {
                    Circle()
                        .stroke(glowColor.opacity(ripple ? 0.0 : 0.45), lineWidth: 3)
                        .frame(width: ripple ? 228 : 168, height: ripple ? 228 : 168)
                        .animation(.easeOut(duration: 1.8).repeatForever(autoreverses: false), value: ripple)
                }

                // Resting breathing aura
                Circle()
                    .fill(glowColor.opacity(breathe ? 0.22 : 0.10))
                    .frame(width: breathe ? 212 : 192, height: breathe ? 212 : 192)
                    .animation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true), value: breathe)

                // Outer track ring
                Circle()
                    .stroke(isDark ? Color.white.opacity(0.14) : MKGTheme.navy.opacity(0.12), lineWidth: 8)
                    .frame(width: 174, height: 174)

                // Busy sweeping arc
                if status == .connecting || status == .reconnecting || status == .disconnecting {
                    Circle()
                        .trim(from: 0.0, to: 0.30)
                        .stroke(
                            AngularGradient(colors: [glowColor.opacity(0.1), coreColor], center: .center),
                            style: StrokeStyle(lineWidth: 8, lineCap: .round)
                        )
                        .frame(width: 174, height: 174)
                        .rotationEffect(.degrees(spin ? 360 : 0))
                        .animation(.linear(duration: 1.1).repeatForever(autoreverses: false), value: spin)
                } else if status == .connected {
                    Circle()
                        .stroke(coreColor, lineWidth: 8)
                        .frame(width: 174, height: 174)
                }

                // Main dial surface
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [glowColor, coreColor],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 148, height: 148)
                    .overlay(
                        Circle()
                            .stroke(Color.white.opacity(0.24), lineWidth: 1.5)
                    )
                    .shadow(color: coreColor.opacity(status == .connected ? 0.50 : 0.35), radius: 18, y: 8)

                // Power glyph & label
                VStack(spacing: 6) {
                    Image(systemName: "power")
                        .font(.system(size: 46, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(labelText)
                        .font(.system(size: 10, weight: .bold))
                        .tracking(1.4)
                        .foregroundStyle(.white.opacity(0.95))
                }
            }
            .frame(width: 230, height: 230)
        }
        .buttonStyle(MekongScaleButtonStyle())
        .onAppear {
            breathe = true
            spin = (status == .connecting || status == .reconnecting || status == .disconnecting)
            ripple = (status == .connected)
        }
        .onChange(of: status) { _, newStatus in
            spin = (newStatus == .connecting || newStatus == .reconnecting || newStatus == .disconnecting)
            ripple = (newStatus == .connected)
        }
    }
}

private struct MekongScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
