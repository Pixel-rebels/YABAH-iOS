import SwiftUI

/// Locked Taxi Yaba Sky-Turquoise / Cyan-Teal Palette (mirrors Android `Color.kt`, `YabaThemeTokens.kt`,
/// `PlanningSheet.kt`, `YabaGoogleMapStyles.kt`, and `YabaGoogleMarkers.kt`).
public enum YabaColors {
    // MARK: - Brand Turquoise Palette
    public static let turquoise = Color(hex: 0x1AB3D9)
    public static let turquoiseBright = Color(hex: 0x29C5F6)
    public static let turquoiseDeep = Color(hex: 0x0096C7)
    public static let turquoiseDarker = Color(hex: 0x0077B6)
    public static let turquoiseLight = Color(hex: 0x5CE1FF)
    public static let turquoiseSoft = Color(hex: 0xE6F7FC)

    // MARK: - Neutrals & Map Surface
    public static let darkCharcoal = Color(hex: 0x2D3142)
    public static let surfaceOffWhite = Color(hex: 0xF4F6F9)
    public static let parkTint = Color(hex: 0xEBF5F0)
    public static let tigrisRiver = Color(hex: 0xDCEEF8)
    public static let slateDark = Color(hex: 0x1E293B)
    public static let slateSubtle = Color(hex: 0xF8FAFC)
    public static let sandBeige = Color(hex: 0xBAE6FD)
    public static let antiqueBrown = Color(hex: 0x64748B)

    // MARK: - Dark Theme Surfaces
    public static let deepNavySurface = Color(hex: 0x0F172A)
    public static let navyCard = Color(hex: 0x1E293B)
    public static let pureWhite = Color(hex: 0xFFFFFF)

    // MARK: - Accent & Typography Neutrals
    public static let softGold = Color(hex: 0xFBBF24)
    public static let softGoldDark = Color(hex: 0xD97706)
    public static let softGoldSurface = Color(hex: 0xFEF3C7)
    public static let mutedSlate = Color(hex: 0x94A3B8)
    public static let borderLight = Color(hex: 0xE2E8F0)
    public static let borderDark = Color(hex: 0x334155)

    // MARK: - Semantic Status Tokens
    public static let dangerRed = Color(hex: 0xEF4444)
    public static let dangerSurface = Color(hex: 0xFEE2E2)
    public static let successGreen = Color(hex: 0x10B981)
    public static let successSurface = Color(hex: 0xD1FAE5)
    public static let warningAmber = Color(hex: 0xF59E0B)

    // MARK: - Sheet Warning & Accent Overrides (`PlanningSheet.kt`)
    public static let darkSheetAccentBg = Color(hex: 0x144236)
    public static let darkWarnBg = Color(hex: 0x3B2809)
    public static let darkWarnBorder = Color(hex: 0xE7B85B)
    public static let darkWarnFg = Color(hex: 0xFDE68A)
    public static let lightWarnBg = Color(hex: 0xFFFBEB)
    public static let lightWarnFg = Color(hex: 0x92400E)

    // MARK: - Map, Route & Marker Colors (`YabaGoogleMapStyles.kt` & `YabaGoogleMarkers.kt`)
    public static let mapDarkBg = Color(hex: 0x111A18)
    public static let routeCasingDark = Color(hex: 0x0A1412)
    public static let trafficNormalLight = Color(hex: 0x16A34A)
    public static let trafficNormalDark = Color(hex: 0x22C55E)
    public static let trafficJamLight = Color(hex: 0xDC2626)
    public static let pickupPinLight = Color(hex: 0x0F4D3F)
    public static let pickupPinInnerDot = Color(hex: 0xF5EBD4)
    public static let pinHaloIvory = Color(hex: 0xFFFDF8)
    public static let dropoffPinGold = Color(hex: 0xB88A4B)
    public static let dropoffPinInner = Color(hex: 0x141918)
    public static let dropoffStemDark = Color(hex: 0xE7D7B1)
    public static let userLocationBlue = Color(hex: 0x1D74F5)
}

/// Adaptive light/dark semantic colors matching `YabahPassengerLightScheme`, `YabahPassengerDarkScheme`,
/// and `PassengerSheetPalette` from `Theme.kt` & `PlanningSheet.kt`.
public struct YabaSemanticPalette: Sendable, Equatable {
    public let isDark: Bool
    public let primary: Color
    public let onPrimary: Color
    public let primaryContainer: Color
    public let onPrimaryContainer: Color
    public let secondary: Color
    public let tertiary: Color
    public let background: Color
    public let surface: Color
    public let surfaceVariant: Color
    public let subtleBg: Color
    public let accentBg: Color
    public let accentBorder: Color
    public let accentText: Color
    public let onSurface: Color
    public let onSurfaceVariant: Color
    public let outline: Color
    public let error: Color
    public let errorSurface: Color
    public let success: Color
    public let warning: Color
    public let warnBg: Color
    public let warnBorder: Color
    public let warnFg: Color

    public static let light = YabaSemanticPalette(
        isDark: false,
        primary: YabaColors.turquoise,
        onPrimary: YabaColors.pureWhite,
        primaryContainer: YabaColors.turquoiseSoft,
        onPrimaryContainer: YabaColors.slateDark,
        secondary: YabaColors.turquoiseDeep,
        tertiary: YabaColors.softGold,
        background: YabaColors.surfaceOffWhite,
        surface: YabaColors.pureWhite,
        surfaceVariant: YabaColors.slateSubtle,
        subtleBg: YabaColors.surfaceOffWhite,
        accentBg: YabaColors.turquoiseSoft,
        accentBorder: YabaColors.turquoise,
        accentText: YabaColors.turquoiseDeep,
        onSurface: YabaColors.slateDark,
        onSurfaceVariant: YabaColors.mutedSlate,
        outline: YabaColors.borderLight,
        error: YabaColors.dangerRed,
        errorSurface: YabaColors.dangerSurface,
        success: YabaColors.successGreen,
        warning: YabaColors.warningAmber,
        warnBg: YabaColors.lightWarnBg,
        warnBorder: YabaColors.warningAmber,
        warnFg: YabaColors.lightWarnFg
    )

    public static let dark = YabaSemanticPalette(
        isDark: true,
        primary: YabaColors.turquoise,
        onPrimary: YabaColors.slateDark,
        primaryContainer: YabaColors.turquoiseDeep,
        onPrimaryContainer: YabaColors.pureWhite,
        secondary: YabaColors.turquoiseLight,
        tertiary: YabaColors.softGold,
        background: YabaColors.deepNavySurface,
        surface: YabaColors.deepNavySurface,
        surfaceVariant: YabaColors.navyCard,
        subtleBg: YabaColors.navyCard,
        accentBg: YabaColors.darkSheetAccentBg,
        accentBorder: YabaColors.sandBeige,
        accentText: YabaColors.turquoiseLight,
        onSurface: YabaColors.pureWhite,
        onSurfaceVariant: YabaColors.slateSubtle.opacity(0.78),
        outline: YabaColors.borderDark,
        error: YabaColors.dangerRed,
        errorSurface: YabaColors.dangerSurface,
        success: YabaColors.successGreen,
        warning: YabaColors.warningAmber,
        warnBg: YabaColors.darkWarnBg,
        warnBorder: YabaColors.darkWarnBorder,
        warnFg: YabaColors.darkWarnFg
    )

    public static func resolve(for colorScheme: ColorScheme) -> YabaSemanticPalette {
        colorScheme == .dark ? .dark : .light
    }
}

public extension Color {
    init(hex: UInt32, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}
