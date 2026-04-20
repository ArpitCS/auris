import SwiftUI

enum AurisColors {
    static let background = Color(hex: "#F5F3EE")
    static let backgroundSecondary = Color(hex: "#F5F5F4")
    static let surface = Color(hex: "#FFFFFF")
    static let accent = Color(hex: "#7F1D1D")
    static let accentLight = Color(hex: "#6D2417")
    static let textPrimary = Color(hex: "#1B1C19")
    static let textSecondary = Color(hex: "#78716C")
    static let textTertiary = Color(hex: "#545F6C")
    static let border = Color(red: 219.0 / 255.0, green: 193.0 / 255.0, blue: 188.0 / 255.0, opacity: 0.3)
    static let borderStrong = Color(hex: "#E7E5E4")
    static let destructive = Color.red
}

enum AurisFonts {
    static let displayTitle = Font.custom("Newsreader-Regular", size: 36)
    static let headingSerif = Font.custom("Newsreader-Regular", size: 18)
    static let headingSerifItalic = Font.custom("Newsreader-Italic", size: 18)
    static let brandTitle = Font.custom("LiberationSerif-Italic", size: 20)
    static let body = Font.custom("Manrope-Regular", size: 16)
    static let bodyBold = Font.custom("Manrope-Bold", size: 16)
    static let caption = Font.custom("Manrope-Regular", size: 14)
    static let small = Font.custom("Manrope-Regular", size: 12)

    // Tracking values are defined separately because SwiftUI Font does not embed kerning.
    static let displayTitleTracking: CGFloat = -0.9
    static let headingSerifTracking: CGFloat = -0.45
    static let headingSerifItalicTracking: CGFloat = -0.45
}

enum AurisSpacing {
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
    static let xxl: CGFloat = 48
}

enum AurisRadius {
    static let subtle: CGFloat = 2
    static let card: CGFloat = 4
    static let pill: CGFloat = 50
    static let button: CGFloat = 8
}

struct AurisShadowStyle {
    let color: Color
    let radius: CGFloat
    let x: CGFloat
    let y: CGFloat
}

enum AurisShadows {
    static let cardShadow = AurisShadowStyle(
        color: Color(hex: "1B1C19").opacity(0.08),
        radius: 32,
        x: 0,
        y: 12
    )

    static let floatingShadow = AurisShadowStyle(
        color: Color.black.opacity(0.12),
        radius: 40,
        x: 0,
        y: 8
    )
}

extension View {
    func aurisShadow(_ style: AurisShadowStyle) -> some View {
        shadow(color: style.color, radius: style.radius, x: style.x, y: style.y)
    }
}

extension Color {
    init(hex: String) {
        let cleaned = hex
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")

        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)

        switch cleaned.count {
        case 3:
            let r = Double((value >> 8) & 0xF) / 15.0
            let g = Double((value >> 4) & 0xF) / 15.0
            let b = Double(value & 0xF) / 15.0
            self.init(red: r, green: g, blue: b)
        case 6:
            let r = Double((value >> 16) & 0xFF) / 255.0
            let g = Double((value >> 8) & 0xFF) / 255.0
            let b = Double(value & 0xFF) / 255.0
            self.init(red: r, green: g, blue: b)
        case 8:
            let r = Double((value >> 24) & 0xFF) / 255.0
            let g = Double((value >> 16) & 0xFF) / 255.0
            let b = Double((value >> 8) & 0xFF) / 255.0
            let a = Double(value & 0xFF) / 255.0
            self.init(red: r, green: g, blue: b, opacity: a)
        default:
            self.init(.clear)
        }
    }
}
