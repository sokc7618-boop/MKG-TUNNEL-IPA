import SwiftUI

struct MKGLogo: View {
    var size: CGFloat = 44

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .fill(Color(red: 0.03, green: 0.03, blue: 0.035))
            RoundedRectangle(cornerRadius: size * 0.30, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [MKGTheme.orange.opacity(0.85), MKGTheme.red.opacity(0.35)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: max(1, size * 0.022)
                )
            MKGPeaks()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 1.0, green: 0.82, blue: 0.10),
                            MKGTheme.orange,
                            MKGTheme.deepOrange,
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .padding(size * 0.19)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("MKG TUNNEL")
    }
}

private struct MKGPeaks: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        var path = Path()

        path.move(to: CGPoint(x: w * 0.259, y: h * 0.685))
        path.addLine(to: CGPoint(x: w * 0.352, y: h * 0.315))
        path.addLine(to: CGPoint(x: w * 0.444, y: h * 0.463))
        path.addLine(to: CGPoint(x: w * 0.352, y: h * 0.685))
        path.closeSubpath()

        path.move(to: CGPoint(x: w * 0.389, y: h * 0.685))
        path.addLine(to: CGPoint(x: w * 0.556, y: h * 0.315))
        path.addLine(to: CGPoint(x: w * 0.741, y: h * 0.685))
        path.addLine(to: CGPoint(x: w * 0.657, y: h * 0.685))
        path.addLine(to: CGPoint(x: w * 0.574, y: h * 0.546))
        path.addLine(to: CGPoint(x: w * 0.481, y: h * 0.685))
        path.closeSubpath()

        return path
    }
}
