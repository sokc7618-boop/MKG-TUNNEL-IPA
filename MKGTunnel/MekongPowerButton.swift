import SwiftUI

/// Compact Canvas port of Android MekongPowerButton v1.0.23:
/// resting breath, amber sweeping arc while connecting, green ripples when
/// connected, press scale, broken-ring glyph and START / STOP label.
struct MekongPowerButton: View {
    let status: ConnectionStatus
    let isDark: Bool
    var size: CGFloat = 156
    let action: () -> Void

    @State private var phaseStart = Date()

    private var isBusy: Bool {
        status == .connecting || status == .reconnecting || status == .disconnecting
    }

    private var isConnected: Bool { status == .connected }

    private var baseColor: Color {
        if isBusy { return isDark ? Color(hex: "E09A1F") : Color(hex: "D98A00") }
        if isConnected { return isDark ? Color(hex: "19B863") : Color(hex: "0E9E52") }
        return isDark ? Color(hex: "3B6FE8") : Color(hex: "1F55D6")
    }

    private var glowColor: Color {
        if isBusy { return isDark ? Color(hex: "F7C264") : Color(hex: "F3B23C") }
        if isConnected { return isDark ? Color(hex: "4FE09A") : Color(hex: "35D183") }
        return isDark ? Color(hex: "7BA5F7") : Color(hex: "4E86F5")
    }

    private var trackColor: Color {
        isDark ? Color.white.opacity(0.15) : Color(hex: "223A5C").opacity(0.12)
    }

    private var surfaceColor: Color {
        isDark ? Color(hex: "1A2130") : Color.white
    }

    private var label: String {
        (isConnected || isBusy) ? "STOP" : "START"
    }

    var body: some View {
        Button(action: action) {
            TimelineView(.animation) { timeline in
                Canvas { context, canvasSize in
                    draw(
                        context: context,
                        size: canvasSize,
                        elapsed: max(0, timeline.date.timeIntervalSince(phaseStart))
                    )
                }
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(MekongScaleButtonStyle())
        .onAppear {
            phaseStart = Date()
        }
        .onChange(of: status) { _, _ in
            phaseStart = Date()
        }
    }

    private func draw(context: GraphicsContext, size canvasSize: CGSize, elapsed: TimeInterval) {
        let side = min(canvasSize.width, canvasSize.height)
        let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
        let discRadius = side / 2 * 0.68
        let trackRadius = discRadius + side * 0.0556

        let rimStroke = discRadius * 0.062
        let innerRimStroke = max(1, discRadius * 0.022)
        let trackStroke = discRadius * 0.045
        let sweepStroke = discRadius * 0.062
        let rippleStroke = max(1, discRadius * 0.030)
        let glyphStroke = discRadius * 0.085

        // Resting breath: 0 -> 1 over 2.2s, 1 -> 0 over 2.2s (decelerate eased).
        let resting = !isConnected && !isBusy
        var breath = 0.0
        if resting {
            let t = elapsed.truncatingRemainder(dividingBy: 4.4)
            if t <= 2.2 {
                let p = t / 2.2
                breath = 1 - (1 - p) * (1 - p)
            } else {
                let p = (t - 2.2) / 2.2
                breath = (1 - p) * (1 - p)
            }
        }

        // Connected ripples: two rings, phase-offset by half a cycle.
        if isConnected {
            let phase = elapsed.truncatingRemainder(dividingBy: 2.6) / 2.6
            let outer = min(center.x, center.y) - rippleStroke
            let inner = discRadius * 1.04
            if outer > inner {
                for index in 0..<2 {
                    let t = (phase + Double(index) * 0.5).truncatingRemainder(dividingBy: 1.0)
                    let radius = inner + (outer - inner) * CGFloat(t)
                    let fade = (1 - CGFloat(t)) * (1 - CGFloat(t))
                    let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
                    context.stroke(
                        Path(ellipseIn: rect),
                        with: .color(baseColor.opacity(0.55 * fade)),
                        lineWidth: rippleStroke
                    )
                }
            }
        }

        // Track ring + busy sweep (80 degrees wide, travelling clockwise).
        let trackRect = CGRect(x: center.x - trackRadius, y: center.y - trackRadius, width: trackRadius * 2, height: trackRadius * 2)
        context.stroke(Path(ellipseIn: trackRect), with: .color(trackColor), lineWidth: trackStroke)

        if isBusy {
            let sweep = (elapsed.truncatingRemainder(dividingBy: 1.15) / 1.15) * 360
            let arc = arcPath(
                center: center,
                radius: trackRadius,
                startDegrees: sweep - 90,
                sweepDegrees: 80
            )
            context.stroke(
                arc,
                with: .color(baseColor),
                style: StrokeStyle(lineWidth: sweepStroke, lineCap: .round)
            )
        }

        // Disc, glow, rims, glyph and label move together under breath.
        let discScale = 1 + 0.018 * CGFloat(breath)
        let discR = discRadius * discScale
        let bloomRadius = discR * 1.55
        let bloomRect = CGRect(x: center.x - bloomRadius, y: center.y - bloomRadius, width: bloomRadius * 2, height: bloomRadius * 2)
        let glowStops = Gradient(stops: [
            .init(color: glowColor.opacity(0.36), location: 0.60),
            .init(color: glowColor.opacity(0.14), location: 0.82),
            .init(color: glowColor.opacity(0.0), location: 1.0),
        ])
        context.fill(
            Path(ellipseIn: bloomRect),
            with: .radialGradient(glowStops, center: center, startRadius: 0, endRadius: bloomRadius)
        )

        let discRect = CGRect(x: center.x - discR, y: center.y - discR, width: discR * 2, height: discR * 2)
        context.fill(
            Path(ellipseIn: discRect),
            with: .linearGradient(
                Gradient(colors: [glowColor, baseColor]),
                startPoint: CGPoint(x: center.x, y: center.y - discR),
                endPoint: CGPoint(x: center.x, y: center.y + discR)
            )
        )

        let outerRimRadius = discR + rimStroke / 2
        let rimRect = CGRect(x: center.x - outerRimRadius, y: center.y - outerRimRadius, width: outerRimRadius * 2, height: outerRimRadius * 2)
        context.stroke(Path(ellipseIn: rimRect), with: .color(surfaceColor), lineWidth: rimStroke)

        let innerRadius = discR * 0.88
        let innerRect = CGRect(x: center.x - innerRadius, y: center.y - innerRadius, width: innerRadius * 2, height: innerRadius * 2)
        context.stroke(Path(ellipseIn: innerRect), with: .color(Color.white.opacity(0.20)), lineWidth: innerRimStroke)

        // Power glyph: broken ring around a stem.
        let gy = center.y - discR * 0.16
        let radius = discR * 0.27
        let glyphCenter = CGPoint(x: center.x, y: gy)
        let glyphArc = arcPath(center: glyphCenter, radius: radius, startDegrees: 305, sweepDegrees: 290)
        context.stroke(
            glyphArc,
            with: .color(.white),
            style: StrokeStyle(lineWidth: glyphStroke, lineCap: .round)
        )
        var stem = Path()
        stem.move(to: CGPoint(x: center.x, y: gy - radius * 1.55))
        stem.addLine(to: CGPoint(x: center.x, y: gy - radius * 0.10))
        context.stroke(stem, with: .color(.white), style: StrokeStyle(lineWidth: glyphStroke, lineCap: .round))

        // START / STOP label at the disc's lower half.
        let fontSize = max(8, discR * 0.225)
        context.draw(
            Text(label)
                .font(.system(size: fontSize, weight: .bold))
                .tracking(1.0)
                .foregroundStyle(.white),
            at: CGPoint(x: center.x, y: center.y + discR * 0.56),
            anchor: .center
        )
    }

    private func arcPath(
        center: CGPoint,
        radius: CGFloat,
        startDegrees: Double,
        sweepDegrees: Double
    ) -> Path {
        let steps = 40
        let start = startDegrees * .pi / 180.0
        let sweep = sweepDegrees * .pi / 180.0
        var path = Path()
        for index in 0...steps {
            let angle = start + sweep * Double(index) / Double(steps)
            let point = CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            )
            if index == 0 { path.move(to: point) }
            else { path.addLine(to: point) }
        }
        return path
    }
}

private struct MekongScaleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1.0)
            .animation(.spring(response: 0.22, dampingFraction: 0.72), value: configuration.isPressed)
    }
}
