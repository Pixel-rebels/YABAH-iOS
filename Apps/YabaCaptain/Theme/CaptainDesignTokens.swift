import SwiftUI
import YabaCore

// MARK: - Official YABA Captain 2.0 Adaptive Dual-Theme Palette (Unified with YabaCore)
// Light Mode: Baghdad Emerald (`#0F4D3F`) & Historic Gold on Warm Ivory (`#FAF8F4` / `#FFFFFF`)
// Dark Mode: Warm Sand Cream (`#E7D7B1`) on Obsidian Emerald (`#071915` / `#0A241E`)

public enum CaptainColors {
    public static let bgDeep = Color.yabaAdaptive(lightHex: 0xFAF8F4, darkHex: 0x071915)
    public static let surface = Color.yabaAdaptive(lightHex: 0xFFFFFF, darkHex: 0x0A241E)
    public static let surfaceElevated = Color.yabaAdaptive(lightHex: 0xF3ECE0, darkHex: 0x11352C)
    public static let card = Color.yabaAdaptive(lightHex: 0xF6F2E8, darkHex: 0x164237)
    public static let cardBorder = Color.yabaAdaptive(lightHex: 0xE5DAC2, darkHex: 0x1E5245)

    /// Primary Captain Accent: Baghdad Emerald (`#0F4D3F`) in Light Mode, Warm Sand Cream (`#E7D7B1`) in Dark Mode
    public static let cream = Color.yabaAdaptive(lightHex: 0x0F4D3F, darkHex: 0xE7D7B1)
    public static let creamSoft = Color.yabaAdaptive(lightHex: 0xE7F1EC, darkHex: 0x144236)
    /// Contrast-safe ink placed on top of `CaptainColors.cream` fills
    public static let creamDarkInk = Color.yabaAdaptive(lightHex: 0xFFFFFF, darkHex: 0x072B23)
    /// Official Captain wordmark tint matching unified emerald & cream palette
    public static let brandWordmarkTint = Color.yabaAdaptive(lightHex: 0x0F4D3F, darkHex: 0xE7D7B1)
    public static let glassTopHighlight = Color.yabaAdaptive(lightHex: 0xFFFFFF, lightAlpha: 0.90, darkHex: 0xFFFFFF, darkAlpha: 0.18)

    public static let greenOnline = Color(hex: 0x0F4D3F)
    public static let greenBright = Color.yabaAdaptive(lightHex: 0x158458, darkHex: 0x34D399)
    public static let greenSwitch = Color.yabaAdaptive(lightHex: 0x158458, darkHex: 0x34D399)
    public static let greenTintBg = Color.yabaAdaptive(lightHex: 0xE7F1EC, darkHex: 0x11352C)
    public static let greenBorder = Color.yabaAdaptive(lightHex: 0x0F4D3F, lightAlpha: 0.30, darkHex: 0x34D399, darkAlpha: 0.45)

    public static let amberGold = Color.yabaAdaptive(lightHex: 0xB88A4B, darkHex: 0xF5D061)
    public static let amberBg = Color.yabaAdaptive(lightHex: 0xF4EAD1, darkHex: 0x3B2809)

    public static let redDanger = Color.yabaAdaptive(lightHex: 0xDC2626, darkHex: 0xF87171)
    public static let redSoftInk = Color.yabaAdaptive(lightHex: 0xB91C1C, darkHex: 0xFCA5A5)
    public static let redBg = Color.yabaAdaptive(lightHex: 0xFDECEC, darkHex: 0x2E1417)

    public static let textPrimary = Color.yabaAdaptive(lightHex: 0x13221D, darkHex: 0xFFFFFF)
    public static let textSecondary = Color.yabaAdaptive(lightHex: 0x52615C, darkHex: 0xE7D7B1)
    public static let textMuted = Color.yabaAdaptive(lightHex: 0x6B7B74, darkHex: 0xB8C7C0)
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
