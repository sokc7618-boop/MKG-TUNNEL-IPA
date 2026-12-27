import SwiftUI

enum MKGTheme {
    // Mekong Technology Blue palette matched from Android MekongUi.kt / MekongPowerButton.kt
    static let navy = Color(hex: "0B3D63")
    static let primary = Color(hex: "1F55D6")
    static let primaryGlow = Color(hex: "4E86F5")
    static let primaryDark = Color(hex: "3B6FE8")

    static let busy = Color(hex: "D98A00")
    static let busyGlow = Color(hex: "F3B23C")
    static let connected = Color(hex: "0E9E52")
    static let connectedGlow = Color(hex: "35D183")
    static let error = Color(hex: "C2402F")
    static let errorGlow = Color(hex: "E8705C")

    // Accent aliases used across screens
    static let orange = primary
    static let brandRose = Color(hex: "1744B2")
    static let deepOrange = navy
    static let brandOrange = primaryGlow
    static let red = error
    static let coral = errorGlow
    static let gold = Color(hex: "C69A4B")
    static let lotus = Color(hex: "C85D77")
    static let leaf = Color(hex: "6D8A58")
    static let green = connected
    static let amber = busy

    // Light surfaces (default in Android Mekong UI)
    static let lightBackground = Color(hex: "F4F6FA")
    static let lightSurface = Color(hex: "FFFFFF")
    static let lightRaised = Color(hex: "EDF1F7")
    static let lightOutline = Color(hex: "DFE5EF")
    static let lightText = Color(hex: "142133")
    static let lightMuted = Color(hex: "64748B")

    // Dark surfaces
    static let darkBackground = Color(hex: "0F141E")
    static let darkSurface = Color(hex: "1A2130")
    static let darkRaised = Color(hex: "232C3F")
    static let darkOutline = Color(hex: "2E3A52")
    static let darkText = Color(hex: "F1F5F9")
    static let darkMuted = Color(hex: "94A3B8")

    // Compatibility aliases
    static let background = lightBackground
    static let surface = lightSurface
    static let raised = lightRaised
    static let text = lightText
    static let muted = lightMuted

    static func bg(_ isDark: Bool) -> Color { isDark ? darkBackground : lightBackground }
    static func card(_ isDark: Bool) -> Color { isDark ? darkSurface : lightSurface }
    static func elevated(_ isDark: Bool) -> Color { isDark ? darkRaised : lightRaised }
    static func outline(_ isDark: Bool) -> Color { isDark ? darkOutline : lightOutline }
    static func primaryText(_ isDark: Bool) -> Color { isDark ? darkText : lightText }
    static func secondaryText(_ isDark: Bool) -> Color { isDark ? darkMuted : lightMuted }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r, g, b: UInt64
        switch cleaned.count {
        case 6:
            (r, g, b) = (int >> 16, int >> 8 & 0xFF, int & 0xFF)
        default:
            (r, g, b) = (31, 85, 214)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: 1
        )
    }
}
