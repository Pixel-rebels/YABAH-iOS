import SwiftUI

/// Exact spacing, corner radius, height, and map metrics mirrored 1:1 from `YABAH-DEV`
/// (`YabaDesignSystem.kt`, `YabaThemeTokens.kt`, `AuthFlowScreens.kt`, `YabaJourneyScreen.kt`).
public enum YabaMetrics {
    public enum Spacing {
        public static let xs: CGFloat = 4
        public static let sm: CGFloat = 8
        public static let md: CGFloat = 12
        public static let sheetGutter: CGFloat = 14
        public static let lg: CGFloat = 16
        public static let sheetHorizontal: CGFloat = 18
        public static let xl: CGFloat = 20
        public static let authHorizontal: CGFloat = 22
        public static let xxl: CGFloat = 24
    }

    public enum Radius {
        public static let dotSquare: CGFloat = 3
        public static let microBadge: CGFloat = 6
        public static let plate: CGFloat = 8
        public static let badge: CGFloat = 10
        public static let smallCard: CGFloat = 13
        public static let otpBox: CGFloat = 14
        public static let input: CGFloat = 16
        public static let button: CGFloat = 16
        public static let tile: CGFloat = 16
        public static let setTripButton: CGFloat = 18
        public static let card: CGFloat = 18
        public static let searchCard: CGFloat = 20
        public static let authCard: CGFloat = 24
        public static let illustration: CGFloat = 24
        public static let sheet: CGFloat = 28
        public static let pill: CGFloat = 28
        public static let journeySheet: CGFloat = 28
    }

    public enum Height {
        public static let progressBar: CGFloat = 4
        public static let searchProgressBar: CGFloat = 6
        public static let resendButton: CGFloat = 48
        public static let compactButton: CGFloat = 48
        public static let commButton: CGFloat = 50
        public static let secondaryButton: CGFloat = 52
        public static let textField: CGFloat = 52
        public static let primaryButton: CGFloat = 54
        public static let searchPill: CGFloat = 56
        public static let setTripButton: CGFloat = 58
        public static let featureTileMin: CGFloat = 74
        public static let carIllustration: CGFloat = 142
        public static let sheetCollapsed: CGFloat = 144
        public static let sheetDefault: CGFloat = 360
        public static let sheetTierStep: CGFloat = 460
        public static let sheetExpanded: CGFloat = 560
    }

    public enum Size {
        public static let placeDot: CGFloat = 11
        public static let sheetHandleWidth: CGFloat = 42
        public static let sheetHandleHeight: CGFloat = 4
        public static let floatingBackButton: CGFloat = 44
        public static let floatingMenuButton: CGFloat = 44
        public static let avatarRing: CGFloat = 52
        public static let shieldBadge: CGFloat = 58
        public static let otpBox: CGFloat = 54
        public static let drawerWidth: CGFloat = 308
        public static let drawerWidthExtended: CGFloat = 308
    }

    public enum Map {
        public static let primaryCasingWidth: CGFloat = 18
        public static let secondaryCasingWidth: CGFloat = 14
        public static let primaryTrafficWidth: CGFloat = 11
        public static let alternativeRouteWidth: CGFloat = 11
        public static let secondaryRouteWidth: CGFloat = 9
    }
}
