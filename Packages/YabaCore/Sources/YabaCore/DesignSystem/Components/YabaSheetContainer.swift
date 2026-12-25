import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Frosted Glass Bottom Sheet surface matching Figma `UberBottomSheet`:
/// top rounded corners `28pt`, centered `42x4` drag pill, `.regularMaterial` frosted depth,
/// `1pt` top specular light-catch hairline, and multi-layered realistic grounding shadow.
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
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: topCornerRadius,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: topCornerRadius,
            style: .continuous
        )

        VStack(spacing: 0) {
            if showHandle {
                Capsule()
                    .fill(palette.isDark ? YabaColors.pureWhite.opacity(0.30) : YabaColors.sandBeige)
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
            ZStack {
                shape.fill(.regularMaterial)
                shape.fill(
                    LinearGradient(
                        colors: palette.isDark
                            ? [palette.surfaceElevated.opacity(0.90), palette.surface.opacity(0.94)]
                            : [palette.surface.opacity(0.93), palette.surface.opacity(0.97)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            .ignoresSafeArea(edges: .bottom)
        )
        .overlay(
            shape
                .stroke(
                    LinearGradient(
                        colors: [palette.glassTopHighlight, palette.outline.opacity(palette.isDark ? 0.55 : 0.65)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
                .ignoresSafeArea(edges: .bottom)
        )
        .shadow(color: Color.black.opacity(palette.isDark ? 0.25 : 0.05), radius: 6, y: -2)
        .shadow(color: Color.black.opacity(palette.isDark ? 0.48 : 0.11), radius: 26, y: -8)
    }
}

/// Pickup (Baghdad Green ringed circle) / Dropoff (Historic Gold square/pin) marker.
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
                .fill(palette.isDark ? YabaColors.trafficNormalDark : YabaColors.baghdadGreen)
                .frame(width: size, height: size)
                .overlay(Circle().stroke(YabaColors.pureWhite, lineWidth: 2))
                .background(
                    Circle()
                        .fill((palette.isDark ? YabaColors.trafficNormalDark : YabaColors.baghdadGreen).opacity(0.22))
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

/// 3D Studio Vehicle Showcase Badge with graceful vector fallback for ride tier selection cards.
public struct YabaVehicleSilhouetteView: View {
    @Environment(\.yabaPalette) private var palette

    private let vehicleClass: String
    private let selected: Bool
    #if canImport(UIKit)
    private let previewImage: UIImage?
    #endif

    #if canImport(UIKit)
    public init(vehicleClass: String, selected: Bool, previewImage: UIImage? = nil) {
        self.vehicleClass = vehicleClass
        self.selected = selected
        self.previewImage = previewImage
    }
    #else
    public init(vehicleClass: String, selected: Bool) {
        self.vehicleClass = vehicleClass
        self.selected = selected
    }
    #endif

    public var body: some View {
        let code = vehicleClass.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isDark = palette.isDark
        let isTaxi = (code == "taxi")
        let isComfort = (code == "comfort" || code == "plus")
        let isFamily = (code == "family" || code == "super" || code == "vip")

        let badgeBg: Color = {
            if selected && !isDark { return YabaColors.pureWhite.opacity(0.18) }
            if selected && isDark { return YabaColors.pureWhite.opacity(0.14) }
            if isDark { return YabaColors.navyElevated }
            if isTaxi { return YabaColors.sandBeigeLight.opacity(0.75) }
            return YabaColors.mintSoft.opacity(0.85)
        }()

        let badgeBorder: Color = {
            if selected { return YabaColors.sandBeige.opacity(0.45) }
            if isDark { return YabaColors.borderDark }
            if isTaxi || isComfort { return YabaColors.historicGold.opacity(0.42) }
            return YabaColors.borderLight
        }()

        #if canImport(UIKit)
        if let previewImage {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard, style: .continuous)
                    .fill(badgeBg)
                    .frame(width: 78, height: 52)
                    .overlay(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard, style: .continuous)
                            .stroke(badgeBorder, lineWidth: 1)
                    )

                VStack(spacing: 0) {
                    Spacer(minLength: 2)
                    Image(uiImage: previewImage)
                        .resizable()
                        .interpolation(.high)
                        .antialiased(true)
                        .scaledToFit()
                        .frame(width: 72, height: 42)
                        .shadow(color: Color.black.opacity(isDark ? 0.45 : 0.22), radius: 5, x: 0, y: 3)
                    Spacer(minLength: 2)
                }
                .frame(width: 78, height: 52)

                if isComfort {
                    Image(systemName: "sparkles")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundColor(selected ? YabaColors.vipGoldBright : YabaColors.historicGold)
                        .padding(5)
                }
            }
            .frame(width: 78, height: 52)
        } else {
            fallbackBadge(isDark: isDark, isTaxi: isTaxi, isComfort: isComfort, isFamily: isFamily, badgeBg: badgeBg, badgeBorder: badgeBorder)
        }
        #else
        fallbackBadge(isDark: isDark, isTaxi: isTaxi, isComfort: isComfort, isFamily: isFamily, badgeBg: badgeBg, badgeBorder: badgeBorder)
        #endif
    }

    @ViewBuilder
    private func fallbackBadge(
        isDark: Bool,
        isTaxi: Bool,
        isComfort: Bool,
        isFamily: Bool,
        badgeBg: Color,
        badgeBorder: Color
    ) -> some View {
        let iconName: String = {
            if isFamily { return "suv.side.fill" }
            if isComfort || isTaxi { return "car.side.fill" }
            return "car.side.fill"
        }()

        let iconTint: Color = {
            if selected { return isTaxi ? YabaColors.sandBeigeLight : YabaColors.pureWhite }
            if isDark { return YabaColors.sandBeige }
            if isTaxi { return YabaColors.historicGold }
            return YabaColors.baghdadGreen
        }()

        ZStack(alignment: .topTrailing) {
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard, style: .continuous)
                .fill(badgeBg)
                .frame(width: 58, height: 48)
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard, style: .continuous)
                        .stroke(badgeBorder, lineWidth: 1)
                )
                .overlay(
                    Image(systemName: iconName)
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(iconTint)
                        .shadow(color: Color.black.opacity(0.16), radius: 3, y: 2)
                )

            if isComfort {
                Image(systemName: "star.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(selected ? YabaColors.sandBeige : YabaColors.historicGold)
                    .padding(4)
            }
        }
        .frame(width: 58, height: 48)
    }
}

/// Authentic 2-tier Iraqi Baghdad license plate graphic.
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
        .shadow(color: Color.black.opacity(0.12), radius: 4, y: 2)
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Adaptive mini route bezier preview supporting both Light and Dark modes.
public struct YabaMiniRouteMapPreview: View {
    @Environment(\.yabaPalette) private var palette
    private let pickup: LatLngPoint?
    private let dropoff: LatLngPoint?

    public init(pickup: LatLngPoint? = nil, dropoff: LatLngPoint? = nil) {
        self.pickup = pickup
        self.dropoff = dropoff
    }

    public var body: some View {
        let routeColor = palette.isDark ? YabaColors.trafficNormalDark : YabaColors.baghdadGreen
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
            let contourColor = palette.outline.opacity(0.65)
            context.stroke(bgArc1, with: .color(contourColor), style: StrokeStyle(lineWidth: 1, lineCap: .round))
            context.stroke(bgArc2, with: .color(contourColor), style: StrokeStyle(lineWidth: 1, lineCap: .round))

            let (startPt, endPt): (CGPoint, CGPoint) = {
                guard let p = pickup, let d = dropoff,
                      p.lat.isFinite, p.lng.isFinite, d.lat.isFinite, d.lng.isFinite,
                      abs(p.lat - d.lat) > 0.0001 || abs(p.lng - d.lng) > 0.0001 else {
                    return (
                        CGPoint(x: size.width * 0.14, y: size.height * 0.66),
                        CGPoint(x: size.width * 0.86, y: size.height * 0.36)
                    )
                }
                let minLat = min(p.lat, d.lat)
                let maxLat = max(p.lat, d.lat)
                let minLng = min(p.lng, d.lng)
                let maxLng = max(p.lng, d.lng)
                let spanLat = max(0.002, maxLat - minLat)
                let spanLng = max(0.002, maxLng - minLng)
                let padX = size.width * 0.14
                let padY = size.height * 0.24
                let usableW = max(20, size.width - padX * 2)
                let usableH = max(16, size.height - padY * 2)
                let px = padX + CGFloat((p.lng - minLng) / spanLng) * usableW
                let py = padY + CGFloat(1.0 - (p.lat - minLat) / spanLat) * usableH
                let dx = padX + CGFloat((d.lng - minLng) / spanLng) * usableW
                let dy = padY + CGFloat(1.0 - (d.lat - minLat) / spanLat) * usableH
                return (CGPoint(x: px, y: py), CGPoint(x: dx, y: dy))
            }()
            let midX = (startPt.x + endPt.x) * 0.5
            let arcLift = min(14.0, abs(endPt.x - startPt.x) * 0.15)
            var routePath = Path()
            routePath.move(to: startPt)
            routePath.addQuadCurve(
                to: endPt,
                control: CGPoint(x: midX, y: max(10, min(startPt.y, endPt.y) - arcLift))
            )
            context.stroke(routePath, with: .color(routeColor.opacity(0.24)), style: StrokeStyle(lineWidth: 11, lineCap: .round))
            context.stroke(routePath, with: .color(routeColor), style: StrokeStyle(lineWidth: 3.5, lineCap: .round))

            context.fill(Path(ellipseIn: CGRect(x: startPt.x - 10, y: startPt.y - 10, width: 20, height: 20)), with: .color(routeColor.opacity(0.25)))
            context.fill(Path(ellipseIn: CGRect(x: startPt.x - 6.5, y: startPt.y - 6.5, width: 13, height: 13)), with: .color(YabaColors.pureWhite))
            context.fill(Path(ellipseIn: CGRect(x: startPt.x - 4.5, y: startPt.y - 4.5, width: 9, height: 9)), with: .color(routeColor))

            context.fill(Path(ellipseIn: CGRect(x: endPt.x - 10, y: endPt.y - 10, width: 20, height: 20)), with: .color(YabaColors.historicGold.opacity(0.28)))
            context.fill(Path(ellipseIn: CGRect(x: endPt.x - 6.5, y: endPt.y - 6.5, width: 13, height: 13)), with: .color(YabaColors.pureWhite))
            context.fill(Path(ellipseIn: CGRect(x: endPt.x - 4.5, y: endPt.y - 4.5, width: 9, height: 9)), with: .color(YabaColors.historicGold))
        }
        .frame(maxWidth: .infinity)
        .frame(height: 72)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                .fill(palette.surfaceVariant)
        )
        .overlay(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                .stroke(palette.outline, lineWidth: 1)
        )
    }
}

/// Frosted Glass floating map pill with specular border and dual-layer realistic elevation.
public struct YabaMapFloatingPill: View {
    @Environment(\.yabaPalette) private var palette

    private let text: String
    private let showLiveDot: Bool

    public init(text: String, showLiveDot: Bool = false) {
        self.text = text
        self.showLiveDot = showLiveDot
    }

    public var body: some View {
        let radius: CGFloat = showLiveDot ? 20 : 16
        HStack(spacing: YabaMetrics.Spacing.sm) {
            if showLiveDot {
                Circle()
                    .fill(palette.isDark ? YabaColors.trafficNormalDark : palette.primary)
                    .frame(width: 9, height: 9)
                    .shadow(color: (palette.isDark ? YabaColors.trafficNormalDark : palette.primary).opacity(0.55), radius: 4)
            }
            Text(text)
                .font(YabaTypography.labelLargeExtraBold)
                .foregroundColor(palette.onSurface)
                .yabaTabularNumerals()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .yabaGlassCard(cornerRadius: radius, tintOpacity: palette.isDark ? 0.82 : 0.88)
    }
}

/// Consistent RTL-aware frosted glass back button (`arrow.right` for Arabic/Kurdish, `arrow.left` for English).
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
                    Text(language.tr("رجوع", "Back", "گەڕانەوە"))
                        .font(YabaTypography.labelLargeBold)
                }
            }
            .foregroundColor(palette.accentText)
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(Capsule().fill(palette.accentBg.opacity(0.90)))
            .overlay(Capsule().stroke(palette.outline.opacity(0.65), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(language.tr("رجوع", "Back", "گەڕانەوە"))
    }
}
