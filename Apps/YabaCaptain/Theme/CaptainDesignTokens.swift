import SwiftUI
import YabaCore

// MARK: - Official YABA Captain 2.0 Adaptive Dual-Theme Palette (Unified V2 Zero-Beige)
// Light Mode: V2 Crisp Off-White (#F6F8F7 / #FFFFFF) & Yaba Deep Emerald (#0E5F47)
// Dark Mode: V2 Deep Emerald-Charcoal (#0A100D / #111915 / #18231E) & Emerald (#16A37A)

public enum CaptainColors {
    public static let bgDeep = Color.yabaAdaptive(lightHex: 0xF6F8F7, darkHex: 0x0A100D)
    public static let surface = Color.yabaAdaptive(lightHex: 0xFFFFFF, darkHex: 0x111915)
    public static let surfaceElevated = Color.yabaAdaptive(lightHex: 0xEDF1EF, darkHex: 0x18231E)
    public static let card = Color.yabaAdaptive(lightHex: 0xFFFFFF, darkHex: 0x18231E)
    public static let cardBorder = Color.yabaAdaptive(lightHex: 0xDCE5E0, darkHex: 0xFFFFFF, darkAlpha: 0.10)

    /// Primary Captain Accent: Yaba Emerald (#0E5F47 Light, #16A37A Dark)
    public static let cream = Color.yabaAdaptive(lightHex: 0x0E5F47, darkHex: 0x16A37A)
    public static let creamSoft = Color.yabaAdaptive(lightHex: 0xE6F4EE, darkHex: 0x14382B)
    /// Contrast-safe ink placed on top of `CaptainColors.cream` fills
    public static let creamDarkInk = Color.yabaAdaptive(lightHex: 0xFFFFFF, darkHex: 0xFFFFFF)
    /// Official Captain wordmark tint matching unified emerald palette
    public static let brandWordmarkTint = Color.yabaAdaptive(lightHex: 0x0E5F47, darkHex: 0x16A37A)
    public static let glassTopHighlight = Color.yabaAdaptive(lightHex: 0xFFFFFF, lightAlpha: 0.90, darkHex: 0xFFFFFF, darkAlpha: 0.10)

    public static let greenOnline = Color(hex: 0x0E5F47)
    public static let greenBright = Color.yabaAdaptive(lightHex: 0x0E5F47, darkHex: 0x16A37A)
    public static let greenSwitch = Color.yabaAdaptive(lightHex: 0x0E5F47, darkHex: 0x16A37A)
    public static let greenTintBg = Color.yabaAdaptive(lightHex: 0xE6F4EE, darkHex: 0x14382B)
    public static let greenBorder = Color.yabaAdaptive(lightHex: 0x0E5F47, lightAlpha: 0.25, darkHex: 0x16A37A, darkAlpha: 0.45)

    public static let amberGold = Color.yabaAdaptive(lightHex: 0xC99A2E, darkHex: 0xF5D061)
    public static let amberBg = Color.yabaAdaptive(lightHex: 0xFFFBEB, darkHex: 0x261E10)

    public static let redDanger = Color.yabaAdaptive(lightHex: 0xDC2626, darkHex: 0xDC2626)
    public static let redSoftInk = Color.yabaAdaptive(lightHex: 0xB91C1C, darkHex: 0xFCA5A5)
    public static let redBg = Color.yabaAdaptive(lightHex: 0xFEF2F2, darkHex: 0x2B1416)

    public static let textPrimary = Color.yabaAdaptive(lightHex: 0x0B1F17, darkHex: 0xF4F7F5)
    public static let textSecondary = Color.yabaAdaptive(lightHex: 0x4A5D55, darkHex: 0x9AA8A1)
    public static let textMuted = Color.yabaAdaptive(lightHex: 0x6B7B74, darkHex: 0x7A8A82)
}

// MARK: - Reusable Glassmorphic Cockpit Chrome & Primitives

struct CaptainTopSubBar: View {
    @Environment(\.yabaLanguage) private var language
    @Environment(\.colorScheme) private var colorScheme

    let title: String
    var subtitle: String? = nil
    var onBack: (() -> Void)? = nil
    var onRefresh: (() -> Void)? = nil
    var onOpenMenu: (() -> Void)? = nil
    var hasUnreadBadge: Bool = false

    var body: some View {
        let isDark = (colorScheme == .dark)
        HStack(spacing: 10) {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: language.isRTL ? "arrow.right" : "arrow.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(CaptainColors.cream)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(CaptainColors.surfaceElevated))
                        .overlay(Circle().stroke(CaptainColors.cardBorder, lineWidth: 1))
                        .shadow(color: Color.black.opacity(isDark ? 0.22 : 0.05), radius: 5, y: 2)
                }
                .accessibilityLabel(language.tr("رجوع", "Back", "گەڕانەوە"))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(YabaTypography.titleLarge)
                    .foregroundColor(CaptainColors.textPrimary)
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(YabaTypography.labelSmall)
                        .foregroundColor(CaptainColors.textMuted)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if let onRefresh {
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(CaptainColors.cream)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(CaptainColors.surfaceElevated))
                        .overlay(Circle().stroke(CaptainColors.cardBorder, lineWidth: 1))
                        .shadow(color: Color.black.opacity(isDark ? 0.22 : 0.05), radius: 5, y: 2)
                }
                .accessibilityLabel(language.tr("تحديث", "Refresh", "نوێکردنەوە"))
            }

            if let onOpenMenu {
                Button(action: onOpenMenu) {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "line.3.horizontal")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(CaptainColors.textPrimary)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(CaptainColors.surfaceElevated))
                            .overlay(Circle().stroke(CaptainColors.cardBorder, lineWidth: 1))
                            .shadow(color: Color.black.opacity(isDark ? 0.22 : 0.05), radius: 5, y: 2)
                        if hasUnreadBadge {
                            Circle()
                                .fill(CaptainColors.redDanger)
                                .frame(width: 9, height: 9)
                                .offset(x: 1, y: -1)
                        }
                    }
                }
                .accessibilityLabel(language.tr("القائمة", "Menu", "لیست"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                CaptainColors.bgDeep.opacity(isDark ? 0.90 : 0.92)
            }
        )
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(CaptainColors.cardBorder.opacity(0.65))
                .frame(height: 0.8)
        }
    }
}

struct CaptainDarkCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    var background: Color = CaptainColors.surface
    var borderColor: Color = CaptainColors.cardBorder
    var cornerRadius: CGFloat = 20
    var padding: CGFloat = 16
    @ViewBuilder let content: () -> Content

    var body: some View {
        let isDark = (colorScheme == .dark)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 12) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(background))
        .overlay(
            shape.stroke(
                LinearGradient(
                    colors: [CaptainColors.glassTopHighlight, borderColor],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
        )
        .shadow(color: Color.black.opacity(isDark ? 0.18 : 0.04), radius: 5, x: 0, y: 2)
        .shadow(color: Color.black.opacity(isDark ? 0.34 : 0.07), radius: 20, x: 0, y: 8)
    }
}

struct CaptainFilterChip: View {
    @Environment(\.colorScheme) private var colorScheme
    let label: String
    var icon: String? = nil
    let selected: Bool
    var selectedFill: Color = CaptainColors.cream
    var selectedBorder: Color = CaptainColors.cream
    var selectedText: Color = CaptainColors.creamDarkInk
    let action: () -> Void

    var body: some View {
        let isDark = (colorScheme == .dark)
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .bold))
                }
                Text(label)
                    .font(YabaTypography.labelLarge)
                    .lineLimit(1)
            }
            .foregroundColor(selected ? selectedText : CaptainColors.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                ZStack {
                    if !selected {
                        Capsule().fill(.ultraThinMaterial)
                    }
                    Capsule()
                        .fill(selected ? selectedFill : CaptainColors.surface.opacity(isDark ? 0.88 : 0.92))
                }
            )
            .overlay(
                Capsule()
                    .stroke(selected ? selectedBorder : CaptainColors.cardBorder, lineWidth: 1.1)
            )
            .shadow(color: Color.black.opacity(isDark ? 0.24 : 0.05), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
    }
}

struct CaptainSkeletonBar: View {
    var height: CGFloat = 18
    var width: CGFloat? = nil
    var cornerRadius: CGFloat = 8
    @State private var shimmer = false

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(CaptainColors.card.opacity(shimmer ? 0.95 : 0.45))
            .frame(maxWidth: width == nil ? .infinity : width, minHeight: height, maxHeight: height)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.95).repeatForever(autoreverses: true)) {
                    shimmer = true
                }
            }
    }
}

struct CaptainAccountingRow: View {
    let label: String
    let value: String
    var valueColor: Color = CaptainColors.textPrimary
    var isBold: Bool = false

    var body: some View {
        HStack {
            Text(label)
                .font(isBold ? YabaTypography.titleSmallBold : YabaTypography.bodyMedium)
                .foregroundColor(isBold ? CaptainColors.textPrimary : CaptainColors.textMuted)
            Spacer()
            Text(value)
                .font(isBold ? YabaTypography.titleSmallBold : YabaTypography.bodyMediumBold)
                .foregroundColor(valueColor)
                .yabaTabularNumerals()
        }
    }
}

struct CaptainBannerToast: View {
    @Environment(\.colorScheme) private var colorScheme
    let message: String
    var isError: Bool = false
    let onDismiss: () -> Void

    var body: some View {
        let isDark = (colorScheme == .dark)
        HStack(spacing: 10) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundColor(isError ? CaptainColors.redSoftInk : CaptainColors.greenBright)
            Text(message)
                .font(YabaTypography.bodySmallBold)
                .foregroundColor(CaptainColors.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(CaptainColors.textMuted)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous).fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill((isError ? CaptainColors.redBg : CaptainColors.greenTintBg).opacity(0.94))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isError ? CaptainColors.redDanger.opacity(0.6) : CaptainColors.greenBorder, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(isDark ? 0.35 : 0.09), radius: 14, y: 6)
    }
}
