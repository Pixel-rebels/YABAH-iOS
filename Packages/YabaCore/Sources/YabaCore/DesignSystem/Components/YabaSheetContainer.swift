import SwiftUI

/// Bottom sheet surface matching Android `DraggableThreeStateSheet.kt` and `YabaJourneyScreen.kt`
/// (top rounded corners `24pt`/`28pt`, centered `40x4` drag pill, hairline border, and adaptive Light/Dark surface).
public struct YabaSheetContainer<Content: View>: View {
    @Environment(\.yabaPalette) private var palette

    private let topCornerRadius: CGFloat
    private let showHandle: Bool
    private let horizontalPadding: CGFloat
    private let content: () -> Content

    public init(
        topCornerRadius: CGFloat = YabaMetrics.Radius.journeySheet,
        showHandle: Bool = true,
        horizontalPadding: CGFloat = YabaMetrics.Spacing.sheetHorizontal,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.topCornerRadius = topCornerRadius
        self.showHandle = showHandle
        self.horizontalPadding = horizontalPadding
        self.content = content
    }

    public var body: some View {
        VStack(spacing: 0) {
            if showHandle {
                Capsule()
                    .fill(palette.outline)
                    .frame(
                        width: YabaMetrics.Size.sheetHandleWidth,
                        height: YabaMetrics.Size.sheetHandleHeight
                    )
                    .padding(.top, 10)
                    .padding(.bottom, 10)
            }

            content()
                .padding(.horizontal, horizontalPadding)
                .padding(.bottom, YabaMetrics.Spacing.xl)
        }
        .frame(maxWidth: .infinity)
        .background(
            UnevenRoundedRectangle(
                topLeadingRadius: topCornerRadius,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: topCornerRadius,
                style: .continuous
            )
            .fill(palette.surface)
            .ignoresSafeArea(edges: .bottom)
        )
        .overlay(
            UnevenRoundedRectangle(
                topLeadingRadius: topCornerRadius,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: topCornerRadius,
                style: .continuous
            )
            .stroke(palette.outline.opacity(palette.isDark ? 1.0 : 0.7), lineWidth: 1)
            .ignoresSafeArea(edges: .bottom)
        )
        .shadow(color: Color.black.opacity(palette.isDark ? 0.35 : 0.12), radius: 18, y: -4)
    }
}

/// Pickup (turquoise circle) / Dropoff (dark slate square) marker matching Android `PlaceDot` (`YabahUiKit.kt`).
public struct YabaPlaceDot: View {
    @Environment(\.yabaPalette) private var palette

    private let isPickup: Bool
    private let size: CGFloat

    public init(isPickup: Bool, size: CGFloat = YabaMetrics.Size.placeDot) {
        self.isPickup = isPickup
        self.size = size
    }

    public var body: some View {
        if isPickup {
            Circle()
                .fill(YabaColors.turquoise)
                .frame(width: size, height: size)
                .overlay(Circle().stroke(YabaColors.pureWhite, lineWidth: 2))
        } else {
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.dotSquare, style: .continuous)
                .fill(palette.isDark ? YabaColors.pureWhite : YabaColors.slateDark)
                .frame(width: size, height: size)
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.dotSquare, style: .continuous)
                        .stroke(YabaColors.turquoise, lineWidth: 1.5)
                )
        }
    }
}

/// Floating map pill matching Android `route_distance_time_floating_pill` and `in_trip_eta_floating_pill`.
public struct YabaMapFloatingPill: View {
    @Environment(\.yabaPalette) private var palette

    private let text: String
    private let showLiveDot: Bool

    public init(text: String, showLiveDot: Bool = false) {
        self.text = text
        self.showLiveDot = showLiveDot
    }

    public var body: some View {
        HStack(spacing: YabaMetrics.Spacing.sm) {
            if showLiveDot {
                Circle()
                    .fill(palette.primary)
                    .frame(width: 9, height: 9)
            }
            Text(text)
                .font(YabaTypography.labelLargeExtraBold)
                .foregroundColor(palette.onSurface)
                .yabaTabularNumerals()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: showLiveDot ? 18 : 16, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: showLiveDot ? 18 : 16, style: .continuous)
                .stroke(
                    showLiveDot ? palette.primary.opacity(0.45) : palette.outline,
                    lineWidth: showLiveDot ? 1.5 : 1
                )
        )
        .shadow(color: Color.black.opacity(0.12), radius: 8, y: 3)
    }
}

/// Consistent RTL-aware back button (`arrow.right` for Arabic/Kurdish, `arrow.left` for English)
/// for all sheets and pushed subscreens.
public struct YabaBackButton: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language

    private let title: String?
    private let action: () -> Void

    public init(title: String? = nil, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    public var body: some View {
        let isRTL = language.isRTL
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: isRTL ? "arrow.right" : "arrow.left")
                    .font(.system(size: 14, weight: .bold))
                if let title, !title.isEmpty {
                    Text(title)
                        .font(YabaTypography.labelLargeBold)
                } else {
                    Text(isRTL ? "رجوع" : "Back")
                        .font(YabaTypography.labelLargeBold)
                }
            }
            .foregroundColor(palette.accentText)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(palette.accentBg.opacity(0.85)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isRTL ? "رجوع" : "Back")
    }
}
