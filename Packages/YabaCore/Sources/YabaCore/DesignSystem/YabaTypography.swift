import CoreText
import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Registers bundled `ibm_plex_sans_arabic_*.ttf` fonts from `Bundle.module` and exposes the exact
/// YABA typography scale mirrored from `Yaba-Dev-v1.3.19-dev-vc23` (`Type.kt`).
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

        fileprivate var postScriptName: String {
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
    }

    /// Backwards-compatible alias mirroring Android `val TajawalFamily = IbmPlexSansArabicFamily`.
    public typealias TajawalWeight = IBMPlexWeight

    private final class FontCache: @unchecked Sendable {
        let lock = NSLock()
        var hasSeededUIAppFonts = false
        var hasScheduledBackgroundRegistration = false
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

    /// Fast lock-guarded check against fonts already loaded by UIKit from `Info.plist` (`UIAppFonts`),
    /// deferring any missing `.ttf` CoreText disk registration to a background task so cold launch never stalls.
    public static func registerBundledFontsIfNeeded() {
        var missingVariants: [IBMPlexWeight] = []

        fontCache.lock.lock()
        if !fontCache.hasSeededUIAppFonts {
            fontCache.hasSeededUIAppFonts = true
            #if canImport(UIKit)
            for variant in IBMPlexWeight.allCases {
                if UIFont(name: variant.postScriptName, size: 12) != nil {
                    fontCache.availableFontNames.insert(variant.postScriptName)
                } else {
                    missingVariants.append(variant)
                }
            }
            #else
            missingVariants = Array(IBMPlexWeight.allCases)
            #endif
        }
        let shouldSchedule = !missingVariants.isEmpty && !fontCache.hasScheduledBackgroundRegistration
        if shouldSchedule {
            fontCache.hasScheduledBackgroundRegistration = true
        }
        fontCache.lock.unlock()

        if shouldSchedule {
            scheduleBackgroundFontRegistration(variants: missingVariants)
        }
    }

    /// Pre-warms bundled fonts strictly on a background queue so `App.init()` returns immediately.
    public static func prewarmFontsInBackground() {
        Task.detached(priority: .userInitiated) {
            registerBundledFontsIfNeeded()
        }
    }

    private static func scheduleBackgroundFontRegistration(variants: [IBMPlexWeight]) {
        Task.detached(priority: .userInitiated) {
            var discovered: [String] = []
            for variant in variants {
                guard let url = safeFontURL(fileName: variant.fileName) else {
                    continue
                }
                var errorRef: Unmanaged<CFError>?
                let registered = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &errorRef)
                if registered {
                    discovered.append(variant.postScriptName)
                } else if let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
                          let first = descriptors.first,
                          let name = CTFontDescriptorCopyAttribute(first, kCTFontNameAttribute) as? String {
                    discovered.append(name)
                }
            }

            for extraFont in ["tajawal_regular", "tajawal_medium", "tajawal_bold", "tajawal_extrabold"] {
                if let url = safeFontURL(fileName: extraFont) {
                    var errorRef: Unmanaged<CFError>?
                    _ = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &errorRef)
                }
            }

            if !discovered.isEmpty {
                fontCache.lock.lock()
                for name in discovered {
                    fontCache.availableFontNames.insert(name)
                }
                fontCache.lock.unlock()
            }
        }
    }

    public static func font(size: CGFloat, weight: IBMPlexWeight = .regular) -> Font {
        registerBundledFontsIfNeeded()
        fontCache.lock.lock()
        let psName = weight.postScriptName
        let hasFont = fontCache.availableFontNames.contains(psName)
        fontCache.lock.unlock()
        if hasFont {
            return .custom(psName, size: size)
        }
        return .system(size: size, weight: weight.swiftUIWeight, design: .default)
    }

    // MARK: - Material 3 Equivalent Scale (exact sizes & weights from Android `Type.kt` vc23)
    /// 32pt Bold (lineHeight 40pt)
    public static let displayLarge = font(size: 32, weight: .bold)
    /// 26pt Bold (lineHeight 34pt)
    public static let headlineLarge = font(size: 26, weight: .bold)
    /// 22pt Bold (lineHeight 30pt)
    public static let headlineMedium = font(size: 22, weight: .bold)
    /// 22pt Bold
    public static let headlineMediumExtraBold = font(size: 22, weight: .bold)
    /// 20pt Bold (lineHeight 28pt)
    public static let headlineSmall = font(size: 20, weight: .bold)
    /// 20pt Bold
    public static let headlineSmallExtraBold = font(size: 20, weight: .bold)
    /// 19pt Bold + tnum (lineHeight 26pt)
    public static let titleLarge = font(size: 19, weight: .bold)
    /// 19pt Bold
    public static let titleLargeExtraBold = font(size: 19, weight: .bold)
    /// 16pt SemiBold + tnum (lineHeight 23pt)
    public static let titleMedium = font(size: 16, weight: .semiBold)
    /// 16pt Bold
    public static let titleMediumExtraBold = font(size: 16, weight: .bold)
    /// 14pt Medium + tnum (lineHeight 20pt)
    public static let titleSmall = font(size: 14, weight: .medium)
    /// 14pt SemiBold
    public static let titleSmallBold = font(size: 14, weight: .semiBold)
    /// 14pt Bold
    public static let titleSmallExtraBold = font(size: 14, weight: .bold)
    /// 15pt Regular (lineHeight 22pt)
    public static let bodyLarge = font(size: 15, weight: .regular)
    /// 15pt Medium
    public static let bodyLargeMedium = font(size: 15, weight: .medium)
    /// 15pt Bold
    public static let bodyLargeBold = font(size: 15, weight: .bold)
    /// 13pt Regular (lineHeight 19pt)
    public static let bodyMedium = font(size: 13, weight: .regular)
    /// 13pt SemiBold
    public static let bodyMediumBold = font(size: 13, weight: .semiBold)
    /// 12pt Regular (lineHeight 17pt)
    public static let bodySmall = font(size: 12, weight: .regular)
    /// 12pt SemiBold
    public static let bodySmallBold = font(size: 12, weight: .semiBold)
    /// 14pt SemiBold + tnum (lineHeight 20pt)
    public static let labelLarge = font(size: 14, weight: .semiBold)
    /// 14pt Bold
    public static let labelLargeBold = font(size: 14, weight: .bold)
    /// 14pt Bold
    public static let labelLargeExtraBold = font(size: 14, weight: .bold)
    /// 12pt Medium + tnum (lineHeight 16pt)
    public static let labelMedium = font(size: 12, weight: .medium)
    /// 12pt SemiBold
    public static let labelMediumBold = font(size: 12, weight: .semiBold)
    /// 12pt Bold
    public static let labelMediumExtraBold = font(size: 12, weight: .bold)
    /// 11pt Medium + tnum (lineHeight 15pt)
    public static let labelSmall = font(size: 11, weight: .medium)
    /// 11pt SemiBold
    public static let labelSmallBold = font(size: 11, weight: .semiBold)
    /// 11pt Bold
    public static let labelSmallExtraBold = font(size: 11, weight: .bold)
}

public extension View {
    /// Applies tabular numerals (`tnum`) matching `fontFeatureSettings = "tnum"` in Android `Type.kt`.
    func yabaTabularNumerals() -> some View {
        self.monospacedDigit()
    }
}
