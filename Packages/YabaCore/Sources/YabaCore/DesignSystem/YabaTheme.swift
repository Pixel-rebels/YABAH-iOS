import Combine
import SwiftUI

public enum YabaAppLanguage: String, CaseIterable, Codable, Sendable {
    case arabic = "ar"
    case kurdish = "ckb"
    case english = "en"

    public var isRTL: Bool {
        self == .arabic || self == .kurdish
    }

    public var isArabic: Bool {
        self == .arabic || self == .kurdish
    }

    public var displayName: String {
        switch self {
        case .arabic: return "العربية"
        case .kurdish: return "کوردی"
        case .english: return "English"
        }
    }

    public var layoutDirection: LayoutDirection {
        isRTL ? .rightToLeft : .leftToRight
    }

    public var locale: Locale {
        Locale(identifier: rawValue)
    }
}

/// Centralized Light / Dark / System theme mode persisted across launches via `yaba_app_theme`.
public enum YabaThemeMode: String, CaseIterable, Codable, Sendable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    public static let storageKey = "yaba_app_theme"

    public var resolvedColorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    public var iconName: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max.fill"
        case .dark: return "moon.stars.fill"
        }
    }

    public func title(for language: YabaAppLanguage) -> String {
        switch self {
        case .system:
            return language.tr("تلقائي", "System", "خۆکارانە")
        case .light:
            return language.tr("نهاري", "Light", "ڕۆژ")
        case .dark:
            return language.tr("ليلي", "Dark", "شەو")
        }
    }

    public var nextQuickMode: YabaThemeMode {
        switch self {
        case .light: return .dark
        case .dark: return .system
        case .system: return .light
        }
    }
}

/// Shared `@MainActor` ThemeManager observing and persisting `yaba_app_theme`.
@MainActor
public final class YabaThemeManager: ObservableObject {
    public static let shared = YabaThemeManager()

    @Published public var mode: YabaThemeMode {
        didSet {
            UserDefaults.standard.set(mode.rawValue, forKey: YabaThemeMode.storageKey)
        }
    }

    public init(defaultMode: YabaThemeMode = .system) {
        if let raw = UserDefaults.standard.string(forKey: YabaThemeMode.storageKey),
           let stored = YabaThemeMode(rawValue: raw) {
            self.mode = stored
        } else {
            self.mode = defaultMode
        }
    }

    public func cycleMode() {
        YabaHaptics.impact(.light)
        mode = mode.nextQuickMode
    }
}

private struct YabaPaletteEnvironmentKey: EnvironmentKey {
    static let defaultValue: YabaSemanticPalette = .light
}

private struct YabaLanguageEnvironmentKey: EnvironmentKey {
    static let defaultValue: YabaAppLanguage = .arabic
}

private struct YabaThemeModeEnvironmentKey: EnvironmentKey {
    static let defaultValue: YabaThemeMode = .system
}

public extension EnvironmentValues {
    var yabaPalette: YabaSemanticPalette {
        get { self[YabaPaletteEnvironmentKey.self] }
        set { self[YabaPaletteEnvironmentKey.self] = newValue }
    }

    var yabaLanguage: YabaAppLanguage {
        get { self[YabaLanguageEnvironmentKey.self] }
        set { self[YabaLanguageEnvironmentKey.self] = newValue }
    }

    var yabaThemeMode: YabaThemeMode {
        get { self[YabaThemeModeEnvironmentKey.self] }
        set { self[YabaThemeModeEnvironmentKey.self] = newValue }
    }
}

/// Root wrapper enforcing YABA's RTL/LTR layout direction, live Light/Dark/System color scheme,
/// semantic color palette, and `IBM Plex Sans Arabic` font registration.
public struct YabaTheme<Content: View>: View {
    @Environment(\.colorScheme) private var systemColorScheme
    @ObservedObject private var themeManager = YabaThemeManager.shared

    private let language: YabaAppLanguage
    private let explicitMode: YabaThemeMode?
    private let explicitColorScheme: ColorScheme?
    private let useExplicitScheme: Bool
    private let content: () -> Content

    public init(
        language: YabaAppLanguage = .arabic,
        themeMode: YabaThemeMode? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.language = language
        self.explicitMode = themeMode
        self.explicitColorScheme = nil
        self.useExplicitScheme = false
        self.content = content
        YabaTypography.registerBundledFontsIfNeeded()
    }

    public init(
        language: YabaAppLanguage = .arabic,
        colorScheme: ColorScheme?,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.language = language
        self.explicitMode = nil
        self.explicitColorScheme = colorScheme
        self.useExplicitScheme = true
        self.content = content
        YabaTypography.registerBundledFontsIfNeeded()
    }

    public var body: some View {
        let activeMode = explicitMode ?? themeManager.mode
        let preferredScheme: ColorScheme? = useExplicitScheme ? explicitColorScheme : activeMode.resolvedColorScheme
        let effectiveScheme = preferredScheme ?? systemColorScheme
        let palette = YabaSemanticPalette.resolve(for: effectiveScheme)

        content()
            .environment(\.layoutDirection, language.layoutDirection)
            .environment(\.locale, language.locale)
            .environment(\.yabaLanguage, language)
            .environment(\.yabaThemeMode, activeMode)
            .environment(\.yabaPalette, palette)
            .preferredColorScheme(preferredScheme)
            .tint(palette.primary)
            .foregroundColor(palette.onSurface)
    }
}

/// Clean 3-segment theme selector (`تلقائي / نهاري / ليلي`) for Settings screens in Passenger & Captain.
public struct YabaThemeModePicker: View {
    @Environment(\.yabaLanguage) private var language
    @Environment(\.yabaPalette) private var palette
    @ObservedObject private var themeManager = YabaThemeManager.shared

    private let activeFill: Color?
    private let activeText: Color?
    private let inactiveFill: Color?
    private let inactiveText: Color?
    private let borderColor: Color?

    public init(
        activeFill: Color? = nil,
        activeText: Color? = nil,
        inactiveFill: Color? = nil,
        inactiveText: Color? = nil,
        borderColor: Color? = nil
    ) {
        self.activeFill = activeFill
        self.activeText = activeText
        self.inactiveFill = inactiveFill
        self.inactiveText = inactiveText
        self.borderColor = borderColor
    }

    public var body: some View {
        let resolvedActiveFill = activeFill ?? palette.primary
        let resolvedActiveText = activeText ?? palette.onPrimary
        let resolvedInactiveFill = inactiveFill ?? palette.surfaceVariant
        let resolvedInactiveText = inactiveText ?? palette.onSurface
        let resolvedBorder = borderColor ?? palette.outline

        HStack(spacing: 8) {
            ForEach(YabaThemeMode.allCases, id: \.self) { item in
                let selected = themeManager.mode == item
                Button {
                    YabaHaptics.impact(.light)
                    withAnimation(DesignSystem.Motion.quickSpring) {
                        themeManager.mode = item
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: item.iconName)
                            .font(.system(size: 13, weight: .bold))
                        Text(item.title(for: language))
                            .font(YabaTypography.labelLargeBold)
                            .lineLimit(1)
                    }
                    .foregroundColor(selected ? resolvedActiveText : resolvedInactiveText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 42)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(selected ? resolvedActiveFill : resolvedInactiveFill)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(selected ? resolvedActiveFill : resolvedBorder, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Compact floating frosted-glass theme toggle pill matching Figma `ThemeTogglePill` (`ليلي / نهاري / تلقائي`).
public struct YabaThemeQuickPill: View {
    @Environment(\.yabaLanguage) private var language
    @Environment(\.yabaPalette) private var palette
    @ObservedObject private var themeManager = YabaThemeManager.shared

    private let foreground: Color?
    private let background: Color?
    private let border: Color?

    public init(
        foreground: Color? = nil,
        background: Color? = nil,
        border: Color? = nil
    ) {
        self.foreground = foreground
        self.background = background
        self.border = border
    }

    public var body: some View {
        let fg = foreground ?? palette.onSurface
        let bg = background ?? palette.surface.opacity(palette.isDark ? 0.84 : 0.90)
        let stroke = border ?? palette.outline

        Button {
            withAnimation(DesignSystem.Motion.quickSpring) {
                themeManager.cycleMode()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: themeManager.mode.iconName)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(palette.isDark ? YabaColors.vipGoldBright : YabaColors.historicGold)
                Text(themeManager.mode.title(for: language))
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(fg)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(
                Capsule()
                    .fill(.ultraThinMaterial)
                    .overlay(Capsule().fill(bg))
            )
            .overlay(
                Capsule()
                    .stroke(stroke, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(palette.isDark ? 0.30 : 0.06), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(language.tr("تبديل المظهر", "Switch theme"))
    }
}
