import SwiftUI

public enum YabaAppLanguage: String, CaseIterable, Sendable {
    case arabic = "ar"
    case english = "en"

    public var isRTL: Bool {
        self == .arabic
    }

    public var layoutDirection: LayoutDirection {
        isRTL ? .rightToLeft : .leftToRight
    }

    public var locale: Locale {
        Locale(identifier: rawValue)
    }
}

private struct YabaPaletteEnvironmentKey: EnvironmentKey {
    static let defaultValue: YabaSemanticPalette = .light
}

private struct YabaLanguageEnvironmentKey: EnvironmentKey {
    static let defaultValue: YabaAppLanguage = .arabic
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
}

/// Root wrapper enforcing YABA's RTL/LTR layout direction (`Theme.kt`), Light/Dark color palette,
/// and bundled Tajawal font registration.
public struct YabaTheme<Content: View>: View {
    @Environment(\.colorScheme) private var systemColorScheme
    private let language: YabaAppLanguage
    private let overrideColorScheme: ColorScheme?
    private let content: () -> Content

    public init(
        language: YabaAppLanguage = .arabic,
        colorScheme: ColorScheme? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.language = language
        self.overrideColorScheme = colorScheme
        self.content = content
        YabaTypography.registerBundledFontsIfNeeded()
    }

    public var body: some View {
        let effectiveScheme = overrideColorScheme ?? systemColorScheme
        let palette = YabaSemanticPalette.resolve(for: effectiveScheme)

        content()
            .environment(\.layoutDirection, language.layoutDirection)
            .environment(\.locale, language.locale)
            .environment(\.yabaLanguage, language)
            .environment(\.yabaPalette, palette)
            .preferredColorScheme(overrideColorScheme)
            .tint(palette.primary)
            .foregroundColor(palette.onSurface)
    }
}
