import CoreText
import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Registers bundled `ibm_plex_sans_arabic_*.ttf` fonts and exposes the unified
/// YABA `IBM Plex Sans Arabic` typography scale across `YabaPassenger` and `YabaCaptain`.
/// All scale accessors are computed (`static var`) so fonts never freeze onto a system fallback
/// before CoreText registration completes.
public enum YabaTypography {
    public enum IBMPlexWeight: String, CaseIterable, Sendable {
        case light = "IBMPlexSansArabic-Light"
        case regular = "IBMPlexSansArabic-Regular"
        case medium = "IBMPlexSansArabic-Medium"
        case semiBold = "IBMPlexSansArabic-SemiBold"
        case bold = "IBMPlexSansArabic-Bold"
        case extraBold = "IBMPlexSansArabic-ExtraBold-Alias"

        fileprivate var fileName: String {
            switch self {
            case .light: return "ibm_plex_sans_arabic_light"
            case .regular: return "ibm_plex_sans_arabic_regular"
            case .medium: return "ibm_plex_sans_arabic_medium"
            case .semiBold: return "ibm_plex_sans_arabic_semibold"
            case .bold, .extraBold: return "ibm_plex_sans_arabic_bold"
            }
        }

        public var postScriptName: String {
            switch self {
            case .light: return "IBMPlexSansArabic-Light"
            case .regular: return "IBMPlexSansArabic-Regular"
            case .medium: return "IBMPlexSansArabic-Medium"
            case .semiBold: return "IBMPlexSansArabic-SemiBold"
            case .bold, .extraBold: return "IBMPlexSansArabic-Bold"
            }
        }

        fileprivate var swiftUIWeight: Font.Weight {
            switch self {
            case .light: return .light
            case .regular: return .regular
            case .medium: return .medium
            case .semiBold: return .semibold
            case .bold, .extraBold: return .bold
            }
        }

        #if canImport(UIKit)
        fileprivate var uiFontWeight: UIFont.Weight {
            switch self {
            case .light: return .light
            case .regular: return .regular
            case .medium: return .medium
            case .semiBold: return .semibold
            case .bold, .extraBold: return .bold
            }
        }
        #endif
    }

    /// Backwards-compatible alias mirroring Android `val TajawalFamily = IbmPlexSansArabicFamily`.
    public typealias TajawalWeight = IBMPlexWeight

    private final class FontCache: @unchecked Sendable {
        let lock = NSLock()
        var hasRegisteredIBMPlex = false
        var hasScheduledLegacyFonts = false
        var availableFontNames: Set<String> = []
    }

    private static let fontCache = FontCache()

    /// Resolves font URLs from `Bundle.main` or `YabaCore_YabaCore.bundle` without invoking
    /// SwiftPM `Bundle.module`'s `fatalError` if bundle packaging layout differs in an IPA.
    private static func safeFontURL(fileName: String) -> URL? {
        if let url = Bundle.main.url(forResource: fileName, withExtension: "ttf", subdirectory: "Fonts")
            ?? Bundle.main.url(forResource: fileName, withExtension: "ttf") {
            return url
        }

        let candidateParents: [URL?] = [
            Bundle.main.resourceURL,
            Bundle.main.bundleURL,
            Bundle(for: FontCache.self).resourceURL,
            Bundle(for: FontCache.self).bundleURL
        ]
        for parent in candidateParents {
            guard let bundleURL = parent?.appendingPathComponent("YabaCore_YabaCore.bundle"),
                  let resourceBundle = Bundle(url: bundleURL) else {
                continue
            }
            if let url = resourceBundle.url(forResource: fileName, withExtension: "ttf", subdirectory: "Fonts")
                ?? resourceBundle.url(forResource: fileName, withExtension: "ttf") {
                return url
            }
        }
        return nil
    }

    /// Synchronously guarantees all 5 `IBM Plex Sans Arabic` weights are registered with CoreText
    /// on first typography access so no view ever caches or flashes a system fallback font.
    public static func registerBundledFontsIfNeeded() {
        var shouldScheduleLegacy = false

        fontCache.lock.lock()
        if !fontCache.hasRegisteredIBMPlex {
            fontCache.hasRegisteredIBMPlex = true
            let uniqueWeights: [IBMPlexWeight] = [.light, .regular, .medium, .semiBold, .bold]
            for variant in uniqueWeights {
                let psName = variant.postScriptName
                #if canImport(UIKit)
                if UIFont(name: psName, size: 12) != nil {
                    fontCache.availableFontNames.insert(psName)
                    continue
                }
                #endif
                if let url = safeFontURL(fileName: variant.fileName) {
                    var errorRef: Unmanaged<CFError>?
                    let ok = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &errorRef)
                    if ok {
                        fontCache.availableFontNames.insert(psName)
                    } else {
                        #if canImport(UIKit)
                        if UIFont(name: psName, size: 12) != nil {
                            fontCache.availableFontNames.insert(psName)
                        }
                        #endif
                    }
                }
            }
        }
        if !fontCache.hasScheduledLegacyFonts {
            fontCache.hasScheduledLegacyFonts = true
            shouldScheduleLegacy = true
        }
        fontCache.lock.unlock()

        if shouldScheduleLegacy {
            Task.detached(priority: .utility) {
                for extraFont in ["tajawal_regular", "tajawal_medium", "tajawal_bold", "tajawal_extrabold"] {
                    if let url = safeFontURL(fileName: extraFont) {
                        var errorRef: Unmanaged<CFError>?
                        _ = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &errorRef)
                    }
                }
            }
        }
    }

    /// Pre-warms bundled fonts on a background queue during early app initialization.
    public static func prewarmFontsInBackground() {
        Task.detached(priority: .userInitiated) {
            registerBundledFontsIfNeeded()
        }
    }

    public static func font(size: CGFloat, weight: IBMPlexWeight = .regular) -> Font {
        registerBundledFontsIfNeeded()
        let psName = weight.postScriptName
        fontCache.lock.lock()
        var hasFont = fontCache.availableFontNames.contains(psName)
        #if canImport(UIKit)
        if !hasFont, UIFont(name: psName, size: size) != nil {
            fontCache.availableFontNames.insert(psName)
            hasFont = true
        }
        #endif
        fontCache.lock.unlock()

        if hasFont {
            return .custom(psName, size: size)
        }
        return .system(size: size, weight: weight.swiftUIWeight, design: .default)
    }

    #if canImport(UIKit)
    public static func uiFont(size: CGFloat, weight: IBMPlexWeight = .regular) -> UIFont {
        registerBundledFontsIfNeeded()
        let psName = weight.postScriptName
        if let custom = UIFont(name: psName, size: size) {
            return custom
        }
        return UIFont.systemFont(ofSize: size, weight: weight.uiFontWeight)
    }
    #endif

    // MARK: - Unified IBM Plex Sans Arabic Scale (Computed properties prevent stale static caching)
    /// 32pt Bold (lineHeight 40pt)
    public static var displayLarge: Font { font(size: 32, weight: .bold) }
    /// 26pt Bold (lineHeight 34pt)
    public static var headlineLarge: Font { font(size: 26, weight: .bold) }
    /// 22pt Bold (lineHeight 30pt)
    public static var headlineMedium: Font { font(size: 22, weight: .bold) }
    /// 22pt Bold
    public static var headlineMediumExtraBold: Font { font(size: 22, weight: .bold) }
    /// 20pt Bold (lineHeight 28pt)
    public static var headlineSmall: Font { font(size: 20, weight: .bold) }
    /// 20pt Bold
    public static var headlineSmallExtraBold: Font { font(size: 20, weight: .bold) }
    /// 19pt Bold + tnum (lineHeight 26pt)
    public static var titleLarge: Font { font(size: 19, weight: .bold) }
    /// 19pt Bold
    public static var titleLargeExtraBold: Font { font(size: 19, weight: .bold) }
    /// 16pt SemiBold + tnum (lineHeight 23pt)
    public static var titleMedium: Font { font(size: 16, weight: .semiBold) }
    /// 16pt Bold
    public static var titleMediumExtraBold: Font { font(size: 16, weight: .bold) }
    /// 14pt Medium + tnum (lineHeight 20pt)
    public static var titleSmall: Font { font(size: 14, weight: .medium) }
    /// 14pt SemiBold
    public static var titleSmallBold: Font { font(size: 14, weight: .semiBold) }
    /// 14pt Bold
    public static var titleSmallExtraBold: Font { font(size: 14, weight: .bold) }
    /// 15pt Regular (lineHeight 22pt)
    public static var bodyLarge: Font { font(size: 15, weight: .regular) }
    /// 15pt Medium
    public static var bodyLargeMedium: Font { font(size: 15, weight: .medium) }
    /// 15pt Bold
    public static var bodyLargeBold: Font { font(size: 15, weight: .bold) }
    /// 13pt Regular (lineHeight 19pt)
    public static var bodyMedium: Font { font(size: 13, weight: .regular) }
    /// 13pt SemiBold
    public static var bodyMediumBold: Font { font(size: 13, weight: .semiBold) }
    /// 12pt Regular (lineHeight 17pt)
    public static var bodySmall: Font { font(size: 12, weight: .regular) }
    /// 12pt SemiBold
    public static var bodySmallBold: Font { font(size: 12, weight: .semiBold) }
    /// 14pt SemiBold + tnum (lineHeight 20pt)
    public static var labelLarge: Font { font(size: 14, weight: .semiBold) }
    /// 14pt Bold
    public static var labelLargeBold: Font { font(size: 14, weight: .bold) }
    /// 14pt Bold
    public static var labelLargeExtraBold: Font { font(size: 14, weight: .bold) }
    /// 12pt Medium + tnum (lineHeight 16pt)
    public static var labelMedium: Font { font(size: 12, weight: .medium) }
    /// 12pt SemiBold
    public static var labelMediumBold: Font { font(size: 12, weight: .semiBold) }
    /// 12pt Bold
    public static var labelMediumExtraBold: Font { font(size: 12, weight: .bold) }
    /// 11pt Medium + tnum (lineHeight 15pt)
    public static var labelSmall: Font { font(size: 11, weight: .medium) }
    /// 11pt SemiBold
    public static var labelSmallBold: Font { font(size: 11, weight: .semiBold) }
    /// 11pt Bold
    public static var labelSmallExtraBold: Font { font(size: 11, weight: .bold) }
}

public extension View {
    /// Applies tabular numerals (`tnum`) matching `fontFeatureSettings = "tnum"` in Android `Type.kt`.
    func yabaTabularNumerals() -> some View {
        self.monospacedDigit()
    }
}
