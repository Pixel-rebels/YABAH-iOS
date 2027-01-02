import SwiftUI

/// V2 "Zero-Beige" colours of the waiting screen and the cancellation sheet (Android `V2Palette`).
public struct YabaV2Palette: Sendable {
    public let isDark: Bool
    public let sheet: Color
    public let chip: Color
    public let border: Color
    public let textPrimary: Color
    public let textSecondary: Color
    public let selectedFill: Color
    public let gold: Color
    public let dangerFill: Color
    public let dangerText: Color

    public static let emerald = Color(hex: 0x0E5F47)
    public static let emeraldBright = Color(hex: 0x16A37A)
    public static let danger = Color(hex: 0xDC2626)

    public init(isDark: Bool) {
        self.isDark = isDark
        sheet = Color(hex: isDark ? 0x111915 : 0xFFFFFF)
        chip = Color(hex: isDark ? 0x18231E : 0xEDF1EF)
        border = isDark ? Color.white.opacity(0.10) : Color(hex: 0xDCE5E0)
        textPrimary = Color(hex: isDark ? 0xF4F7F5 : 0x0B1F17)
        textSecondary = Color(hex: isDark ? 0x9AA8A1 : 0x4A5D55)
        selectedFill = Color(hex: isDark ? 0x133329 : 0xD9F2E8)
        gold = Color(hex: isDark ? 0xF5D061 : 0xC99A2E)
        dangerFill = isDark ? Color(hex: 0x3B1518) : Self.danger.opacity(0.06)
        dangerText = isDark ? Color(hex: 0xFCA5A5) : Self.danger
    }
}
