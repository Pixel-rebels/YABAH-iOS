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
                    .fill(palette.isDark ? YabaColors.pureWhite.opacity(0.28) : YabaColors.sandBeige)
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

/// Pickup (Baghdad Green ringed circle) / Dropoff (Historic Gold square/pin) marker matching Android `PlaceDot` (`YabaDesignSystem.kt`).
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
                .fill(YabaColors.baghdadGreen)
                .frame(width: size, height: size)
                .overlay(Circle().stroke(YabaColors.pureWhite, lineWidth: 2))
                .background(
                    Circle()
                        .fill(YabaColors.mintSoft)
                        .frame(width: size + 8, height: size + 8)
                )
        } else {
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.dotSquare, style: .continuous)
                .fill(YabaColors.historicGold)
                .frame(width: size, height: size)
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.dotSquare, style: .continuous)
                        .stroke(palette.isDark ? YabaColors.sandBeigeLight : YabaColors.iraqiCharcoal, lineWidth: 1.2)
                )
        }
    }
}

/// Vehicle silhouette badge matching Android `YabaVehicleSilhouette` (`YabaDesignSystem.kt:611-676`).
public struct YabaVehicleSilhouetteView: View {
    @Environment(\.yabaPalette) private var palette

    private let vehicleClass: String
    private let selected: Bool

    public init(vehicleClass: String, selected: Bool) {
        self.vehicleClass = vehicleClass
        self.selected = selected
    }

    public var body: some View {
        let code = vehicleClass.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isDark = palette.isDark
        let isTaxi = (code == "taxi")
        let isComfort = (code == "comfort" || code == "plus")
        let isFamily = (code == "family" || code == "super")

        let iconName: String = {
            if isTaxi { return "car.fill" }
            if isFamily { return "car.2.fill" }
            if isComfort { return "car.side.fill" }
            return "car.fill"
        }()

        let badgeBg: Color = {
            if selected && !isDark { return YabaColors.pureWhite.opacity(0.16) }
            if selected && isDark { return YabaColors.baghdadGreen.opacity(0.24) }
            if isDark { return YabaColors.navyCard }
            if isTaxi { return YabaColors.sandBeigeLight }
            return YabaColors.mintSoft
        }()

        let badgeBorder: Color = {
            if selected && !isDark { return YabaColors.sandBeige.opacity(0.35) }
            if selected && isDark { return YabaColors.sandBeige.opacity(0.45) }
            if isDark { return YabaColors.borderDark }
            if isTaxi || isComfort { return YabaColors.historicGold.opacity(0.48) }
            return YabaColors.borderLight
        }()

        let iconTint: Color = {
            if selected && !isDark { return isTaxi ? YabaColors.sandBeigeLight : YabaColors.pureWhite }
            if selected && isDark { return YabaColors.sandBeigeLight }
            if isDark { return YabaColors.sandBeige }
            if isTaxi { return YabaColors.historicGold }
            return YabaColors.baghdadGreen
        }()

        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard, style: .continuous)
                .fill(badgeBg)
                .frame(width: 44, height: 44)
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard, style: .continuous)
                        .stroke(badgeBorder, lineWidth: 1)
                )
                .overlay(
                    Image(systemName: iconName)
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(iconTint)
                )

            if isComfort {
                Image(systemName: "star.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(selected ? YabaColors.sandBeige : YabaColors.historicGold)
                    .padding(4)
            }
        }
        .frame(width: 44, height: 44)
    }
}

/// Authentic 2-tier Iraqi Baghdad license plate graphic matching Android `IraqiBaghdadPlateGraphic` (`YabaJourneyTripCards.kt:557-597`).
public struct YabaIraqiPlateGraphic: View {
    @Environment(\.yabaLanguage) private var language
    private let plateNumber: String?

    public init(plateNumber: String?) {
        self.plateNumber = plateNumber
    }

    public var body: some View {
        let clean = plateNumber?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        VStack(spacing: 0) {
            Text(language == .english ? "IRAQ • BGW" : "العراق / بغداد")
                .font(YabaTypography.font(size: 10, weight: .bold))
                .foregroundColor(YabaColors.pureWhite)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .frame(maxWidth: .infinity)
                .background(YabaColors.baghdadGreen)

            Text(clean.isEmpty ? "—" : clean)
                .font(YabaTypography.labelLargeExtraBold)
                .yabaTabularNumerals()
                .foregroundColor(YabaColors.iraqiCharcoal)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .background(YabaColors.pureWhite)
        }
        .fixedSize(horizontal: true, vertical: true)
        .clipShape(RoundedRectangle(cornerRadius: YabaMetrics.Radius.badge, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.badge, style: .continuous)
                .stroke(YabaColors.iraqiCharcoal, lineWidth: 1.5)
        )
        .shadow(color: Color.black.opacity(0.08), radius: 2, y: 1)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Architectural Sand Beige mini route bezier preview matching Android `MiniRouteMapPreview` (`YabaJourneyTripCards.kt:1279-1345`).
public struct YabaMiniRouteMapPreview: View {
    @Environment(\.yabaPalette) private var palette

    public init() {}

    public var body: some View {
        Canvas { context, size in
            var bgArc1 = Path()
            bgArc1.move(to: CGPoint(x: 0, y: size.height * 0.34))
            bgArc1.addCurve(
                to: CGPoint(x: size.width, y: size.height * 0.62),
                control1: CGPoint(x: size.width * 0.32, y: size.height * 0.16),
                control2: CGPoint(x: size.width * 0.68, y: size.height * 0.86)
            )
            var bgArc2 = Path()
            bgArc2.move(to: CGPoint(x: size.width * 0.08, y: size.height))
            bgArc2.addCurve(
                to: CGPoint(x: size.width * 0.92, y: 0),
                control1: CGPoint(x: size.width * 0.36, y: size.height * 0.56),
                control2: CGPoint(x: size.width * 0.64, y: size.height * 0.44)
            )
            let contourColor = palette.outline.opacity(0.75)
            context.stroke(bgArc1, with: .color(contourColor), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            context.stroke(bgArc2, with: .color(contourColor), style: StrokeStyle(lineWidth: 1, lineCap: .round))

            let startPt = CGPoint(x: size.width * 0.14, y: size.height * 0.66)
            let endPt = CGPoint(x: size.width * 0.86, y: size.height * 0.36)
            var routePath = Path()
            routePath.move(to: startPt)
            routePath.addCurve(
                to: endPt,
                control1: CGPoint(x: size.width * 0.38, y: size.height * 0.14),
                control2: CGPoint(x: size.width * 0.62, y: size.height * 0.86)
            )
            context.stroke(routePath, with: .color(YabaColors.baghdadGreen.opacity(0.16)), style: StrokeStyle(lineWidth: 10, lineCap: .round))
            context.stroke(routePath, with: .color(YabaColors.baghdadGreen), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))

            context.fill(Path(ellipseIn: CGRect(x: startPt.x - 10, y: startPt.y - 10, width: 20, height: 20)), with: .color(YabaColors.baghdadGreen.opacity(0.22)))
            context.fill(Path(ellipseIn: CGRect(x: startPt.x - 6.5, y: startPt.y - 6.5, width: 13, height: 13)), with: .color(YabaColors.pureWhite))
            context.fill(Path(ellipseIn: CGRect(x: startPt.x - 4.5, y: startPt.y - 4.5, width: 9, height: 9)), with: .color(YabaColors.baghdadGreen))

            context.fill(Path(ellipseIn: CGRect(x: endPt.x - 10, y: endPt.y - 10, width: 20, height: 20)), with: .color(YabaColors.historicGold.opacity(0.24)))
            context.fill(Path(ellipseIn: CGRect(x: endPt.x - 6.5, y: endPt.y - 6.5, width: 13, height: 13)), with: .color(YabaColors.pureWhite))
            context.fill(Path(ellipseIn: CGRect(x: endPt.x - 4.5, y: endPt.y - 4.5, width: 9, height: 9)), with: .color(YabaColors.historicGold))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 72)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                .fill(YabaColors.sandBeigeSoft)
        )
        .overlay(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                .stroke(palette.outline, lineWidth: 1)
        )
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
