import SwiftUI
import YabaCore

// MARK: - Official YABA Captain 2.0 Dark Cockpit Palette (#06 Cream Beige on Iraqi Charcoal)

public enum CaptainColors {
    public static let bgDeep = Color(hex: 0x111111)
    public static let surface = Color(hex: 0x1A1A1A)
    public static let surfaceElevated = Color(hex: 0x222220)
    public static let card = Color(hex: 0x262624)
    public static let cardBorder = Color(hex: 0x353430)

    public static let cream = Color(hex: 0xF2E6D0)
    public static let creamSoft = Color(hex: 0xF8F1E1)
    public static let creamDarkInk = Color(hex: 0x121212)

    public static let greenOnline = Color(hex: 0x158458)
    public static let greenBright = Color(hex: 0x4ADE80)
    public static let greenSwitch = Color(hex: 0x34D399)
    public static let greenTintBg = Color(hex: 0x132E22)
    public static let greenBorder = Color(hex: 0x22C55E, alpha: 0.45)

    public static let amberGold = Color(hex: 0xFBBF24)
    public static let amberBg = Color(hex: 0x2B2110)

    public static let redDanger = Color(hex: 0xEF4444)
    public static let redSoftInk = Color(hex: 0xFCA5A5)
    public static let redBg = Color(hex: 0x2A1416)

    public static let textPrimary = Color(hex: 0xFFFFFF)
    public static let textSecondary = Color(hex: 0xEAE4D9)
    public static let textMuted = Color(hex: 0xB8B1A6)
}

// MARK: - Reusable Dark Cockpit Chrome & Primitives

struct CaptainTopSubBar: View {
    @Environment(\.yabaLanguage) private var language

    let title: String
    var subtitle: String? = nil
    var onBack: (() -> Void)? = nil
    var onRefresh: (() -> Void)? = nil
    var onOpenMenu: (() -> Void)? = nil
    var hasUnreadBadge: Bool = false

    var body: some View {
        HStack(spacing: 10) {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: language.isRTL ? "arrow.right" : "arrow.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(CaptainColors.cream)
                        .frame(width: 40, height: 40)
                        .background(Circle().fill(CaptainColors.surfaceElevated))
                        .overlay(Circle().stroke(CaptainColors.cardBorder, lineWidth: 1))
                }
                .accessibilityLabel(language.tr("رجوع", "Back"))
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
                }
                .accessibilityLabel(language.tr("تحديث", "Refresh"))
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
                        if hasUnreadBadge {
                            Circle()
                                .fill(CaptainColors.redDanger)
                                .frame(width: 9, height: 9)
                                .offset(x: 1, y: -1)
                        }
                    }
                }
                .accessibilityLabel(language.tr("القائمة", "Menu"))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(CaptainColors.bgDeep)
    }
}

struct CaptainDarkCard<Content: View>: View {
    var background: Color = CaptainColors.surface
    var borderColor: Color = CaptainColors.cardBorder
    var cornerRadius: CGFloat = 18
    var padding: CGFloat = 16
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content()
        }
        .padding(padding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(background)
        )
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(borderColor, lineWidth: 1)
        )
    }
}

struct CaptainFilterChip: View {
    let label: String
    var icon: String? = nil
    let selected: Bool
    var selectedFill: Color = CaptainColors.cream
    var selectedBorder: Color = CaptainColors.cream
    var selectedText: Color = CaptainColors.creamDarkInk
    let action: () -> Void

    var body: some View {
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
                Capsule()
                    .fill(selected ? selectedFill : CaptainColors.surface)
            )
            .overlay(
                Capsule()
                    .stroke(selected ? selectedBorder : CaptainColors.cardBorder, lineWidth: 1.2)
            )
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
    let message: String
    var isError: Bool = false
    let onDismiss: () -> Void

    var body: some View {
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
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isError ? CaptainColors.redBg : CaptainColors.greenTintBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isError ? CaptainColors.redDanger.opacity(0.6) : CaptainColors.greenBorder, lineWidth: 1)
        )
    }
}
