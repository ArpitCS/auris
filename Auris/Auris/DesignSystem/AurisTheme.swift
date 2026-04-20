import SwiftUI
#if os(macOS)
import AppKit
#endif

enum AurisColors {
    static let background = dynamic(light: "#F5F3EE", dark: "#171513")
    static let backgroundSecondary = dynamic(light: "#F5F5F4", dark: "#201D1A")
    static let surface = dynamic(light: "#FFFFFF", dark: "#26211E")
    static let surfaceElevated = dynamic(light: "#FFFFFF", dark: "#2F2925")

    static let accent = dynamic(light: "#7F1D1D", dark: "#C25757")
    static let accentLight = dynamic(light: "#6D2417", dark: "#D07A63")

    static let textPrimary = dynamic(light: "#1B1C19", dark: "#F3EEE8")
    static let textSecondary = dynamic(light: "#78716C", dark: "#B4AAA0")
    static let textTertiary = dynamic(light: "#545F6C", dark: "#99A7B5")

    static let border = dynamicRGBA(
        light: (219.0 / 255.0, 193.0 / 255.0, 188.0 / 255.0, 0.30),
        dark: (104.0 / 255.0, 90.0 / 255.0, 79.0 / 255.0, 0.45)
    )
    static let borderStrong = dynamic(light: "#E7E5E4", dark: "#4A423B")

    static let sidebarActiveBackground = dynamicRGBA(
        light: (231.0 / 255.0, 229.0 / 255.0, 228.0 / 255.0, 0.30),
        dark: (127.0 / 255.0, 29.0 / 255.0, 29.0 / 255.0, 0.22)
    )

    static let cardShadowColor = dynamicRGBA(
        light: (27.0 / 255.0, 28.0 / 255.0, 25.0 / 255.0, 0.08),
        dark: (0, 0, 0, 0.45)
    )

    static let floatingShadowColor = dynamicRGBA(
        light: (0, 0, 0, 0.12),
        dark: (0, 0, 0, 0.55)
    )

    static let destructive = Color.red

    private static func dynamic(light: String, dark: String) -> Color {
        dynamicRGBA(light: rgba(from: light), dark: rgba(from: dark))
    }

    private static func dynamicRGBA(
        light: (Double, Double, Double, Double),
        dark: (Double, Double, Double, Double)
    ) -> Color {
        #if os(macOS)
        return Color(
            NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                let value = isDark ? dark : light
                return NSColor(
                    srgbRed: value.0,
                    green: value.1,
                    blue: value.2,
                    alpha: value.3
                )
            }
        )
        #else
        return Color(red: light.0, green: light.1, blue: light.2, opacity: light.3)
        #endif
    }

    private static func rgba(from hex: String) -> (Double, Double, Double, Double) {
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
            return (r, g, b, 1.0)
        case 6:
            let r = Double((value >> 16) & 0xFF) / 255.0
            let g = Double((value >> 8) & 0xFF) / 255.0
            let b = Double(value & 0xFF) / 255.0
            return (r, g, b, 1.0)
        case 8:
            let r = Double((value >> 24) & 0xFF) / 255.0
            let g = Double((value >> 16) & 0xFF) / 255.0
            let b = Double((value >> 8) & 0xFF) / 255.0
            let a = Double(value & 0xFF) / 255.0
            return (r, g, b, a)
        default:
            return (0, 0, 0, 0)
        }
    }
}

enum AurisFonts {
    static let displayTitle = resolve(
        candidates: ["Newsreader-Regular", "Newsreader Roman", "Newsreader"],
        size: 36,
        fallback: .system(size: 36, weight: .regular, design: .serif)
    )

    static let headingSerif = resolve(
        candidates: ["Newsreader-Regular", "Newsreader Roman", "Newsreader"],
        size: 18,
        fallback: .system(size: 18, weight: .regular, design: .serif)
    )

    static let headingSerifItalic = resolve(
        candidates: ["Newsreader-Italic", "Newsreader Italic", "Newsreader"],
        size: 18,
        fallback: .system(size: 18, weight: .regular, design: .serif).italic()
    )

    static let brandTitle = resolve(
        candidates: ["LiberationSerif-Italic", "Liberation Serif Italic", "Times New Roman Italic"],
        size: 20,
        fallback: .system(size: 20, weight: .regular, design: .serif).italic()
    )
    
    static let sidebarBrandTitle = resolve(
        candidates: ["LiberationSerif-Italic", "Liberation Serif Italic", "Times New Roman Italic"],
        size: 40,
        fallback: .system(size: 40, weight: .regular, design: .serif).italic()
    )

    static let body = resolve(
        candidates: ["Manrope-Regular", "Manrope"],
        size: 16,
        fallback: .system(size: 16, weight: .regular)
    )

    static let bodyBold = resolve(
        candidates: ["Manrope-Bold", "Manrope"],
        size: 16,
        fallback: .system(size: 16, weight: .bold)
    )

    static let caption = resolve(
        candidates: ["Manrope-Regular", "Manrope"],
        size: 14,
        fallback: .system(size: 14, weight: .regular)
    )

    static let small = resolve(
        candidates: ["Manrope-Regular", "Manrope"],
        size: 12,
        fallback: .system(size: 12, weight: .regular)
    )

    // Tracking values are defined separately because SwiftUI Font does not embed kerning.
    static let displayTitleTracking: CGFloat = -0.9
    static let headingSerifTracking: CGFloat = -0.45
    static let headingSerifItalicTracking: CGFloat = -0.45

    static func serif(size: CGFloat, italic: Bool = false) -> Font {
        if italic {
            return resolve(
                candidates: ["Newsreader-Italic", "Newsreader Italic", "Newsreader"],
                size: size,
                fallback: .system(size: size, weight: .regular, design: .serif).italic()
            )
        }

        return resolve(
            candidates: ["Newsreader-Regular", "Newsreader Roman", "Newsreader"],
            size: size,
            fallback: .system(size: size, weight: .regular, design: .serif)
        )
    }

    private static func resolve(candidates: [String], size: CGFloat, fallback: Font) -> Font {
        #if os(macOS)
        for name in candidates where NSFont(name: name, size: size) != nil {
            return Font.custom(name, size: size)
        }
        return fallback
        #else
        if let first = candidates.first {
            return Font.custom(first, size: size)
        }
        return fallback
        #endif
    }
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
        color: AurisColors.cardShadowColor,
        radius: 32,
        x: 0,
        y: 12
    )

    static let floatingShadow = AurisShadowStyle(
        color: AurisColors.floatingShadowColor,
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
