import SwiftUI

/// 1:1 Mirror of the Master Figma Design-to-Code Blueprint (`I1Bb4sBSrH7cQgo5wWQEYd`).
public enum DesignTokens {
    public enum Dark {
        public static let brandPrimary = Color(hex: 0x00C2B8)
        public static let brandPrimaryHover = Color(hex: 0x00D9CE)
        public static let brandAccentGold = Color(hex: 0xF5B82E)
        public static let bgCanvas = Color(hex: 0x0B0E11)
        public static let bgSurface = Color(hex: 0x141920)
        public static let bgSurfaceElevated = Color(hex: 0x1C232D)
        public static let bgGlass = Color(hex: 0x141920).opacity(0.78)
        public static let borderSubtle = Color.white.opacity(0.08)
        public static let borderStrong = Color.white.opacity(0.16)
        public static let textPrimary = Color(hex: 0xF8FAFC)
        public static let textSecondary = Color(hex: 0x94A3B8)
        public static let textMuted = Color(hex: 0x64748B)
        public static let textOnPrimary = Color(hex: 0x071314)
        public static let statusSuccess = Color(hex: 0x22C55E)
        public static let statusDanger = Color(hex: 0xEF4444)
        public static let statusWarning = Color(hex: 0xF59E0B)
    }

    public enum Light {
        public static let brandPrimary = Color(hex: 0x009E96)
        public static let brandPrimaryHover = Color(hex: 0x00857E)
        public static let brandAccentGold = Color(hex: 0xD99B00)
        public static let bgCanvas = Color(hex: 0xF6F8FA)
        public static let bgSurface = Color(hex: 0xFFFFFF)
        public static let bgSurfaceElevated = Color(hex: 0xF0F4F8)
        public static let bgGlass = Color.white.opacity(0.82)
        public static let borderSubtle = Color(hex: 0x0F172A).opacity(0.08)
        public static let borderStrong = Color(hex: 0x0F172A).opacity(0.16)
        public static let textPrimary = Color(hex: 0x0F172A)
        public static let textSecondary = Color(hex: 0x475569)
        public static let textMuted = Color(hex: 0x94A3B8)
        public static let textOnPrimary = Color(hex: 0xFFFFFF)
        public static let statusSuccess = Color(hex: 0x16A34A)
        public static let statusDanger = Color(hex: 0xDC2626)
        public static let statusWarning = Color(hex: 0xD97706)
    }

    public enum Radius {
        public static let sm: CGFloat = 8
        public static let md: CGFloat = 14
        public static let lg: CGFloat = 20
        public static let sheet: CGFloat = 28
        public static let full: CGFloat = 999
    }

    public enum Spacing {
        public static let xs: CGFloat = 4
        public static let sm: CGFloat = 8
        public static let md: CGFloat = 16
        public static let lg: CGFloat = 24
    }
}
