import SwiftUI

/// Android v1.0.23 MkgLogo: dark blue plate with the white two-peak monogram.
struct MKGLogo: View {
    var size: CGFloat = 44

    var body: some View {
        Canvas { context, canvasSize in
            let side = min(canvasSize.width, canvasSize.height)
            let inset = side * 0.03
            let tileSize = side - inset * 2
            let tile = CGRect(x: inset, y: inset, width: tileSize, height: tileSize)
            context.fill(
                Path(roundedRect: tile, cornerRadius: tileSize * 0.31),
                with: .color(Color(hex: "0B3D63"))
            )

            let left = monogramPath(points: [
                (383, 262), (480, 412), (398, 690), (272, 690),
            ], side: side)
            let right = monogramPath(points: [
                (540, 262), (808, 690), (697, 690), (600, 548), (557, 690), (437, 690),
            ], side: side)
            context.fill(left, with: .color(.white))
            context.fill(right, with: .color(.white))
        }
        .frame(width: size, height: size)
        .accessibilityLabel("MKG TUNNEL")
    }

    private func monogramPath(points: [(CGFloat, CGFloat)], side: CGFloat) -> Path {
        var path = Path()
        for (index, point) in points.enumerated() {
            let x = (540 + (point.0 - 540) * 0.92) * side / 1080
            let y = (476 + (point.1 - 476) * 0.92 + 64) * side / 1080
            if index == 0 { path.move(to: CGPoint(x: x, y: y)) }
            else { path.addLine(to: CGPoint(x: x, y: y)) }
        }
        path.closeSubpath()
        return path
    }
}
