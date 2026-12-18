import CoreText
import Foundation
import SwiftUI

/// Registers bundled `tajawal_*.ttf` fonts from `Bundle.module` and exposes the exact YABA typography scale
/// mirrored from Android `Type.kt`.
public enum YabaTypography {
    public enum TajawalWeight: String, CaseIterable {
        case regular = "Tajawal-Regular"
        case medium = "Tajawal-Medium"
        case bold = "Tajawal-Bold"
        case extraBold = "Tajawal-ExtraBold"

        fileprivate var fileName: String {
            switch self {
            case .regular: return "tajawal_regular"
            case .medium: return "tajawal_medium"
            case .bold: return "tajawal_bold"
            case .extraBold: return "tajawal_extrabold"
            }
        }

        fileprivate var swiftUIWeight: Font.Weight {
            switch self {
            case .regular: return .regular
            case .medium: return .medium
            case .bold: return .bold
            case .extraBold: return .heavy
            }
        }
    }

    private final class FontCache: @unchecked Sendable {
        let lock = NSLock()
        var hasRegisteredFonts = false
        var availableFontNames: Set<String> = []
    }

    private static let fontCache = FontCache()

    /// Call once at app launch (`YabaPassengerApp` / `YabaCaptainApp`). Safe to call repeatedly.
    public static func registerBundledFontsIfNeeded() {
        fontCache.lock.lock()
        defer { fontCache.lock.unlock() }
        guard !fontCache.hasRegisteredFonts else { return }
        fontCache.hasRegisteredFonts = true

        for variant in TajawalWeight.allCases {
            guard let url = Bundle.module.url(forResource: variant.fileName, withExtension: "ttf", subdirectory: "Fonts")
                ?? Bundle.module.url(forResource: variant.fileName, withExtension: "ttf") else {
                continue
            }
            var errorRef: Unmanaged<CFError>?
            let registered = CTFontManagerRegisterFontsForURL(url as CFURL, .process, &errorRef)
            if registered {
                fontCache.availableFontNames.insert(variant.rawValue)
            } else if let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
                      let first = descriptors.first,
                      let name = CTFontDescriptorCopyAttribute(first, kCTFontNameAttribute) as? String {
                fontCache.availableFontNames.insert(name)
            }
        }
    }

    public static func font(size: CGFloat, weight: TajawalWeight = .regular) -> Font {
        registerBundledFontsIfNeeded()
        fontCache.lock.lock()
        let hasFont = fontCache.availableFontNames.contains(weight.rawValue)
        fontCache.lock.unlock()
        if hasFont {
            return .custom(weight.rawValue, size: size)
        }
        return .system(size: size, weight: weight.swiftUIWeight, design: .default)
    }

    // MARK: - Material 3 Equivalent Scale (exact sizes from Android `Type.kt`)
    /// 32pt ExtraBold (lineHeight 40pt)
    public static let displayLarge = font(size: 32, weight: .extraBold)
    /// 26pt ExtraBold (lineHeight 34pt)
    public static let headlineLarge = font(size: 26, weight: .extraBold)
    /// 22pt Bold (lineHeight 30pt)
    public static let headlineMedium = font(size: 22, weight: .bold)
    /// 20pt Bold (lineHeight 28pt)
    public static let headlineSmall = font(size: 20, weight: .bold)
    /// 19pt Bold + tnum (lineHeight 26pt)
    public static let titleLarge = font(size: 19, weight: .bold)
    /// 16pt Bold + tnum (lineHeight 23pt)
    public static let titleMedium = font(size: 16, weight: .bold)
    /// 14pt Bold + tnum (lineHeight 20pt)
    public static let titleSmall = font(size: 14, weight: .bold)
    /// 15pt Regular (lineHeight 22pt)
    public static let bodyLarge = font(size: 15, weight: .regular)
    /// 13pt Regular (lineHeight 19pt)
    public static let bodyMedium = font(size: 13, weight: .regular)
    /// 12pt Regular (lineHeight 17pt)
    public static let bodySmall = font(size: 12, weight: .regular)
    /// 14pt Bold + tnum (lineHeight 20pt)
    public static let labelLarge = font(size: 14, weight: .bold)
    /// 12pt Medium + tnum (lineHeight 16pt)
    public static let labelMedium = font(size: 12, weight: .medium)
    /// 11pt Medium + tnum (lineHeight 15pt)
    public static let labelSmall = font(size: 11, weight: .medium)
}

public extension View {
    /// Applies tabular numerals (`tnum`) matching `fontFeatureSettings = "tnum"` in Android `Type.kt`.
    func yabaTabularNumerals() -> some View {
        self.monospacedDigit()
    }
}
