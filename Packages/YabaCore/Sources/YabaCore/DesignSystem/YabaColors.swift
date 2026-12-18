import SwiftUI

/// Official YABA | يابه Brand Palette (`vc23` — `#03 Baghdad Green on Sand Beige` + Warm Ivory)
/// Mirrored 1:1 from `Yaba-Dev-v1.3.19-dev-vc23` (`Color.kt`, `YabaThemeTokens.kt`, `Theme.kt`,
/// `AppMaintenanceOverlay.kt`, `SmartUpdateOverlay.kt`, `YabahMapStyle.kt`, `YabaMapMarkers.kt`).
public enum YabaColors {
    // MARK: - Official #03 Baghdad Green on Sand Beige Palette
    public static let baghdadGreen = Color(hex: 0x0F4D3F)
    public static let baghdadGreenBright = Color(hex: 0x166552)
    public static let baghdadGreenLight = Color(hex: 0x1B6C59)
    public static let baghdadGreenDeep = Color(hex: 0x072B23)
    public static let historicGold = Color(hex: 0xB88A4B)
    public static let antiqueBrown = Color(hex: 0x4A3728)
    public static let sandBeige = Color(hex: 0xE7D7B1)
    public static let sandBeigeLight = Color(hex: 0xF4EAD1)
    public static let sandBeigeSoft = Color(hex: 0xF3ECE0)
    public static let warmIvoryBg = Color(hex: 0xFAF8F4)
    public static let iraqiCharcoal = Color(hex: 0x13221D)
    public static let warmIvory = Color(hex: 0xF6F2E8)
    public static let ivoryElevated = Color(hex: 0xEFE7D4)
    public static let mintSoft = Color(hex: 0xE7F1EC)

    // MARK: - Dark Theme Surfaces (`Theme.kt`)
    public static let midnightNavy = Color(hex: 0x0D3B30)
    public static let deepNavySurface = Color(hex: 0x0A241E)
    public static let navyCard = Color(hex: 0x11352C)
    public static let pureWhite = Color(hex: 0xFFFFFF)

    // MARK: - Accent & Typography Neutrals
    public static let softGold = Color(hex: 0xB88A4B)
    public static let softGoldDark = Color(hex: 0x8C642E)
    public static let softGoldSurface = Color(hex: 0xF4EAD1)
    public static let mutedSlate = Color(hex: 0x52615C)
    public static let mutedGrey = Color(hex: 0x6B7B74)
    public static let borderLight = Color(hex: 0xE5DAC2)
    public static let borderDark = Color(hex: 0x1E5245)

    // MARK: - Semantic Status Tokens
    public static let dangerRed = Color(hex: 0xDC2626)
    public static let dangerSurface = Color(hex: 0xFDECEC)
    public static let successGreen = Color(hex: 0x158458)
    public static let successBright = Color(hex: 0x15803D)
    public static let successSurface = Color(hex: 0xE6F4ED)
    public static let warningAmber = Color(hex: 0xC87A24)
    public static let warningSurface = Color(hex: 0xFFFBEB)

    // MARK: - Splash & Overlay Tokens (`AppMaintenanceOverlay.kt`, `SmartUpdateOverlay.kt`, `themes.xml`)
    public static let splashDeepBg = Color(hex: 0x07231C)
    public static let splashTopScrim = Color(hex: 0x051C16)
    public static let maintGreenTop = Color(hex: 0x1B6C59)
    public static let maintGreenDeep = Color(hex: 0x072B23)
    public static let maintGold = Color(hex: 0xB88A4B)
    public static let maintSand = Color(hex: 0xE7D7B1)
    public static let maintCream = Color(hex: 0xFAF8F4)
    public static let smartUpdateEmerald = Color(hex: 0x0D3329)
    public static let smartUpdateDeepBg = Color(hex: 0x061E18)
    public static let smartUpdateForest = Color(hex: 0x1B4332)
    public static let smartUpdateTextLight = Color(hex: 0x13221D)
    public static let smartUpdateMutedLight = Color(hex: 0x52615C)
    public static let smartUpdateDarkText = Color(hex: 0xF6F2E8)

    // MARK: - Sheet Warning & Accent Overrides
    public static let darkSheetAccentBg = Color(hex: 0x144236)
    public static let darkWarnBg = Color(hex: 0x3B2809)
    public static let darkWarnBorder = Color(hex: 0xE7B85B)
    public static let darkWarnFg = Color(hex: 0xFDE68A)
    public static let lightWarnBg = Color(hex: 0xFFFBEB)
    public static let lightWarnFg = Color(hex: 0x8C642E)

    // MARK: - Map, Route & Marker Colors (`YabahMapStyle.kt` & `YabaMapMarkers.kt`)
    public static let mapLightBg = Color(hex: 0xF4F1EA)
    public static let mapDarkBg = Color(hex: 0x141E1C)
    public static let routeCasingDark = Color(hex: 0x0A1412)
    public static let trafficNormalLight = Color(hex: 0x16A34A)
    public static let trafficNormalDark = Color(hex: 0x22C55E)
    public static let trafficSlowLight = Color(hex: 0xF59E0B)
    public static let trafficSlowDark = Color(hex: 0xFBBF24)
    public static let trafficJamLight = Color(hex: 0xDC2626)
    public static let trafficJamDark = Color(hex: 0xEF4444)
    public static let alternativeRouteLight = Color(hex: 0x94A3B8, alpha: 0.73)
    public static let alternativeRouteDark = Color(hex: 0x64748B, alpha: 0.67)
    public static let pickupPinLight = Color(hex: 0x0F4D3F)
    public static let pickupPinDark = Color(hex: 0x16A34A)
    public static let pickupPinInnerDot = Color(hex: 0xF5EBD4)
    public static let pinHaloIvory = Color(hex: 0xFFFDF8)
    public static let dropoffPinGold = Color(hex: 0xB88A4B)
    public static let dropoffPinInner = Color(hex: 0x141918)
    public static let dropoffStemDark = Color(hex: 0xE7D7B1)
    public static let userLocationBlue = Color(hex: 0x1D74F5)

    // MARK: - Backward-Compatible Semantic Aliases (zero breaks in Captain & existing call sites)
    public static let turquoise = baghdadGreen
    public static let turquoiseBright = baghdadGreenBright
    public static let turquoiseDeep = baghdadGreenDeep
    public static let turquoiseDarker = baghdadGreenDeep
    public static let turquoiseLight = sandBeige
    public static let turquoiseSoft = mintSoft
    public static let brandDarkSlate = historicGold
    public static let darkCharcoal = iraqiCharcoal
    public static let deepCharcoal = iraqiCharcoal
    public static let slateDark = iraqiCharcoal
    public static let slateSubtle = sandBeigeSoft
    public static let surfaceOffWhite = warmIvoryBg
    public static let tigrisRiver = Color(hex: 0xB7DDF0)
    public static let parkTint = Color(hex: 0xD5E8DC)
}

/// Adaptive light/dark semantic colors matching `YabahPassengerLightScheme` & `YabahPassengerDarkScheme` (`Theme.kt` vc23).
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
    public let border: Color
    public let error: Color
    public let errorSurface: Color
    public let success: Color
    public let warning: Color
    public let warnBg: Color
    public let warnBorder: Color
    public let warnFg: Color

    public static let light = YabaSemanticPalette(
        isDark: false,
        primary: YabaColors.baghdadGreen,
        onPrimary: YabaColors.pureWhite,
        primaryContainer: YabaColors.mintSoft,
        onPrimaryContainer: YabaColors.iraqiCharcoal,
        secondary: YabaColors.sandBeige,
        tertiary: YabaColors.historicGold,
        background: YabaColors.warmIvoryBg,
        surface: YabaColors.pureWhite,
        surfaceVariant: YabaColors.sandBeigeSoft,
        subtleBg: YabaColors.warmIvoryBg,
        accentBg: YabaColors.mintSoft,
        accentBorder: YabaColors.baghdadGreen,
        accentText: YabaColors.baghdadGreen,
        onSurface: YabaColors.iraqiCharcoal,
        onSurfaceVariant: YabaColors.mutedSlate,
        outline: YabaColors.borderLight,
        border: YabaColors.borderLight,
        error: YabaColors.dangerRed,
        errorSurface: YabaColors.dangerSurface,
        success: YabaColors.successGreen,
        warning: YabaColors.warningAmber,
        warnBg: YabaColors.lightWarnBg,
        warnBorder: YabaColors.historicGold,
        warnFg: YabaColors.lightWarnFg
    )

    public static let dark = YabaSemanticPalette(
        isDark: true,
        primary: YabaColors.sandBeige,
        onPrimary: YabaColors.baghdadGreenDeep,
        primaryContainer: YabaColors.baghdadGreen,
        onPrimaryContainer: YabaColors.pureWhite,
        secondary: YabaColors.historicGold,
        tertiary: YabaColors.sandBeigeLight,
        background: YabaColors.deepNavySurface,
        surface: YabaColors.deepNavySurface,
        surfaceVariant: YabaColors.navyCard,
        subtleBg: YabaColors.navyCard,
        accentBg: YabaColors.darkSheetAccentBg,
        accentBorder: YabaColors.sandBeige,
        accentText: YabaColors.sandBeige,
        onSurface: YabaColors.pureWhite,
        onSurfaceVariant: YabaColors.sandBeige.opacity(0.85),
        outline: YabaColors.borderDark,
        border: YabaColors.borderDark,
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
