import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Official YABA | يابة Brand Palette (`V2 Zero-Beige` — Emerald & Crisp Off-White / Deep Charcoal)
/// with full Dual-Theme (Light & Dark) semantic adaptation.
public enum YabaColors {
    // MARK: - Official V2 Zero-Beige Palette
    public static let baghdadGreen = Color(hex: 0x0E5F47)
    public static let baghdadGreenBright = Color(hex: 0x16A37A)
    public static let baghdadGreenLight = Color(hex: 0x16A37A)
    public static let baghdadGreenDeep = Color(hex: 0x072B23)
    public static let historicGold = Color(hex: 0xC99A2E)
    public static let vipGoldBright = Color(hex: 0xF5D061)
    public static let vipGoldDeep = Color(hex: 0xC99A2E)
    public static let antiqueBrown = Color(hex: 0x4A3728)
    public static let sandBeige = Color(hex: 0x16A37A)
    public static let sandBeigeLight = Color(hex: 0xF6F8F7)
    public static let sandBeigeSoft = Color(hex: 0xEDF1EF)
    public static let warmIvoryBg = Color(hex: 0xF6F8F7)
    public static let iraqiCharcoal = Color(hex: 0x0B1F17)
    public static let warmIvory = Color(hex: 0xF6F8F7)
    public static let ivoryElevated = Color(hex: 0xEDF1EF)
    public static let mintSoft = Color(hex: 0xE6F4EE)

    // MARK: - Dark Theme Surfaces (`#0A100D` / `#111915` / `#18231E`)
    public static let midnightNavy = Color(hex: 0x111915)
    public static let deepNavySurface = Color(hex: 0x111915)
    public static let darkCanvasDeep = Color(hex: 0x0A100D)
    public static let navyCard = Color(hex: 0x18231E)
    public static let navyElevated = Color(hex: 0x18231E)
    public static let pureWhite = Color(hex: 0xFFFFFF)

    // MARK: - Accent & Typography Neutrals
    public static let softGold = Color(hex: 0xC99A2E)
    public static let softGoldDark = Color(hex: 0x8C642E)
    public static let softGoldSurface = Color(hex: 0xFFFBEB)
    public static let mutedSlate = Color(hex: 0x4A5D55)
    public static let mutedGrey = Color(hex: 0x6B7B74)
    public static let borderLight = Color(hex: 0xDCE5E0)
    public static let borderDark = Color(hex: 0x26352E)

    // MARK: - Semantic Status Tokens
    public static let dangerRed = Color(hex: 0xDC2626)
    public static let dangerRedDark = Color(hex: 0xF87171)
    public static let dangerSurface = Color.yabaAdaptive(lightHex: 0xFDECEC, darkHex: 0x2E1417)
    public static let successGreen = Color(hex: 0x158458)
    public static let successBright = Color(hex: 0x15803D)
    public static let successSurface = Color.yabaAdaptive(lightHex: 0xE6F4ED, darkHex: 0x113528)
    public static let warningAmber = Color(hex: 0xC87A24)
    public static let warningSurface = Color.yabaAdaptive(lightHex: 0xFFFBEB, darkHex: 0x33240C)

    // MARK: - Splash & Overlay Tokens
    public static let splashDeepBg = Color(hex: 0x07231C)
    public static let splashTopScrim = Color(hex: 0x051C16)
    public static let maintGreenTop = Color(hex: 0x1B6C59)
    public static let maintGreenDeep = Color(hex: 0x072B23)
    public static let maintGold = Color(hex: 0xB88A4B)
    public static let maintSand = Color(hex: 0xF5D061)
    public static let maintCream = Color(hex: 0xF6F8F7)
    public static let smartUpdateEmerald = Color(hex: 0x0D3329)
    public static let smartUpdateDeepBg = Color(hex: 0x061E18)
    public static let smartUpdateForest = Color(hex: 0x1B4332)
    public static let smartUpdateTextLight = Color(hex: 0x13221D)
    public static let smartUpdateMutedLight = Color(hex: 0x52615C)
    public static let smartUpdateDarkText = Color(hex: 0xF6F2E8)

    // MARK: - Sheet Warning & Accent Overrides
    public static let darkSheetAccentBg = Color(hex: 0x14382B)
    public static let darkWarnBg = Color(hex: 0x261E10)
    public static let darkWarnBorder = Color(hex: 0xF5D061)
    public static let darkWarnFg = Color(hex: 0xFDE68A)
    public static let lightWarnBg = Color(hex: 0xFFFBEB)
    public static let lightWarnFg = Color(hex: 0x8C642E)

    // MARK: - Map, Route & Marker Colors
    public static let mapLightBg = Color(hex: 0xF6F8F7)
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
    public static let dropoffStemDark = Color(hex: 0xF5D061)
    public static let userLocationBlue = Color(hex: 0x1D74F5)

    // MARK: - Backward-Compatible Semantic Aliases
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

/// Adaptive light/dark semantic colors matching `YabahPassengerLightScheme` & `YabahPassengerDarkScheme`
/// plus Glassmorphism specular border and elevation tokens.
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
    public let surfaceElevated: Color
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
    public let glassTopHighlight: Color
    public let glassBottomHighlight: Color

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
        surfaceElevated: YabaColors.pureWhite,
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
        errorSurface: Color(hex: 0xFDECEC),
        success: YabaColors.successGreen,
        warning: YabaColors.warningAmber,
        warnBg: YabaColors.lightWarnBg,
        warnBorder: YabaColors.historicGold,
        warnFg: YabaColors.lightWarnFg,
        glassTopHighlight: Color.white.opacity(0.90),
        glassBottomHighlight: YabaColors.borderLight.opacity(0.55)
    )

    public static let dark = YabaSemanticPalette(
        isDark: true,
        primary: YabaColors.baghdadGreenBright,
        onPrimary: YabaColors.pureWhite,
        primaryContainer: YabaColors.darkSheetAccentBg,
        onPrimaryContainer: Color(hex: 0xF4F7F5),
        secondary: YabaColors.vipGoldBright,
        tertiary: YabaColors.vipGoldBright,
        background: YabaColors.darkCanvasDeep,
        surface: YabaColors.deepNavySurface,
        surfaceElevated: YabaColors.navyCard,
        surfaceVariant: YabaColors.navyCard,
        subtleBg: YabaColors.navyCard,
        accentBg: YabaColors.darkSheetAccentBg,
        accentBorder: YabaColors.baghdadGreenBright,
        accentText: YabaColors.baghdadGreenBright,
        onSurface: Color(hex: 0xF4F7F5),
        onSurfaceVariant: Color(hex: 0x9AA8A1),
        outline: Color.white.opacity(0.10),
        border: Color.white.opacity(0.10),
        error: YabaColors.dangerRedDark,
        errorSurface: Color(hex: 0x2E1417),
        success: Color(hex: 0x34D399),
        warning: Color(hex: 0xFBBF24),
        warnBg: YabaColors.darkWarnBg,
        warnBorder: YabaColors.darkWarnBorder,
        warnFg: YabaColors.darkWarnFg,
        glassTopHighlight: Color.white.opacity(0.22),
        glassBottomHighlight: Color.white.opacity(0.05)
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

    /// Dynamic trait-aware color resolving seamlessly between Light and Dark `ColorScheme`s.
    static func yabaAdaptive(
        lightHex: UInt32,
        lightAlpha: Double = 1.0,
        darkHex: UInt32,
        darkAlpha: Double = 1.0
    ) -> Color {
        #if canImport(UIKit)
        return Color(
            uiColor: UIColor { traits in
                let hex = (traits.userInterfaceStyle == .dark) ? darkHex : lightHex
                let alpha = (traits.userInterfaceStyle == .dark) ? darkAlpha : lightAlpha
                return UIColor(
                    red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                    green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                    blue: CGFloat(hex & 0xFF) / 255.0,
                    alpha: CGFloat(alpha)
                )
            }
        )
        #else
        return Color(hex: lightHex, alpha: lightAlpha)
        #endif
    }
}
