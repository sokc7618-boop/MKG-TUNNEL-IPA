import SwiftUI

/// Subtle dotted world map backdrop inspired by Android HomeComponents.kt WorldMapBackdrop.
struct WorldMapBackdrop: View {
    let isDark: Bool

    // Approximate simplified continent clusters normalized in (0..1, 0..1)
    private static let regions: [(x: CGFloat, y: CGFloat, rx: CGFloat, ry: CGFloat)] = [
        (0.18, 0.30, 0.12, 0.14), // North America
        (0.27, 0.62, 0.06, 0.16), // South America
        (0.50, 0.28, 0.08, 0.09), // Europe
        (0.52, 0.56, 0.09, 0.17), // Africa
        (0.71, 0.33, 0.16, 0.14), // Asia
        (0.78, 0.68, 0.07, 0.08), // Australia
    ]

    var body: some View {
        Canvas { ctx, size in
            let cols = 34
            let rows = 16
            let dotColor = (isDark ? Color.white : MKGTheme.navy).opacity(isDark ? 0.07 : 0.08)

            for r in 0..<rows {
                for c in 0..<cols {
                    let nx = (CGFloat(c) + 0.5) / CGFloat(cols)
                    let ny = (CGFloat(r) + 0.5) / CGFloat(rows)
                    let inside = Self.regions.contains { reg in
                        let ex = (nx - reg.x) / reg.rx
                        let ey = (ny - reg.y) / reg.ry
                        return (ex * ex + ey * ey) <= 1.0
                    }
                    if inside {
                        let px = nx * size.width
                        let py = ny * size.height
                        let rect = CGRect(x: px - 2, y: py - 2, width: 4, height: 4)
                        ctx.fill(Path(ellipseIn: rect), with: .color(dotColor))
                    }
                }
            }
        }
        .allowsHitTesting(false)
    }
}
