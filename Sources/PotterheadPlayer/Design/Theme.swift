import AppKit
import CoreText
import PotterheadCore
import SwiftUI

enum FontLoader {
    private static var registered = false

    static func registerBundledFonts() {
        guard !registered else { return }
        registered = true
        let fontNames = [
            "Vazirmatn-Regular",
            "Vazirmatn-Medium",
            "Vazirmatn-SemiBold",
            "Vazirmatn-Bold",
            "Vazirmatn-ExtraBold",
        ]
        // Inside .app bundle: Contents/Resources/Fonts/*.ttf
        if let resURL = Bundle.main.resourceURL {
            let fontsDir = resURL.appendingPathComponent("Fonts", isDirectory: true)
            for name in fontNames {
                let url = fontsDir.appendingPathComponent("\(name).ttf")
                if FileManager.default.fileExists(atPath: url.path) {
                    CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
                }
            }
        }
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

enum CinemaTheme {
    static let obsidian = Color(hex: 0x0B0C10)
    static let slate = Color(hex: 0x14161E)
    static let surface = Color(hex: 0x1C1F2B)
    static let surfaceElevated = Color(hex: 0x232736)
    static let border = Color(hex: 0x2C3142)
    static let textPrimary = Color(hex: 0xF4F1EA)
    static let textSecondary = Color(hex: 0xB8B2A6)
    static let textMuted = Color(hex: 0x8A857B)
    static let statusReady = Color(hex: 0x4EC98C)
    static let statusError = Color(hex: 0xF07C78)
    static let statusWarn = Color(hex: 0xEBB54E)

    static func accent(for theme: HouseThemeKey) -> Color {
        Color(hex: theme.accentHex)
    }

    static func accentHover(for theme: HouseThemeKey) -> Color {
        Color(hex: theme.accentHoverHex)
    }

    static func houseColor(_ house: HouseKey?) -> Color {
        switch house {
        case .gryffindor: return Color(hex: 0xD95B5B)
        case .slytherin: return Color(hex: 0x4EC98C)
        case .ravenclaw: return Color(hex: 0x6AA4E8)
        case .hufflepuff: return Color(hex: 0xE5C158)
        case nil: return Color(hex: 0xD4A84B)
        }
    }

    static func vazir(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        let name: String
        switch weight {
        case .heavy, .black: name = "Vazirmatn-ExtraBold"
        case .bold: name = "Vazirmatn-Bold"
        case .semibold: name = "Vazirmatn-SemiBold"
        case .medium: name = "Vazirmatn-Medium"
        default: name = "Vazirmatn-Regular"
        }
        if NSFont(name: name, size: size) != nil {
            return .custom(name, size: size)
        }
        return .system(size: size, weight: weight)
    }
}

struct PrimaryGoldButtonStyle: ButtonStyle {
    var accent: Color
    var fullWidth: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(CinemaTheme.vazir(14, weight: .bold))
            .foregroundStyle(CinemaTheme.obsidian)
            .padding(.horizontal, 22)
            .frame(minHeight: 42)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(accent.opacity(configuration.isPressed ? 0.85 : 1.0))
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

struct SecondaryGhostButtonStyle: ButtonStyle {
    var borderColor: Color = CinemaTheme.border
    var fullWidth: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(CinemaTheme.vazir(13, weight: .semibold))
            .foregroundStyle(CinemaTheme.textPrimary)
            .padding(.horizontal, 18)
            .frame(minHeight: 42)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(CinemaTheme.surface.opacity(configuration.isPressed ? 0.95 : 0.72))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(borderColor, lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}
