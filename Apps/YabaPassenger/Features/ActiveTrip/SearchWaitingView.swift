import SwiftUI
import YabaCore

/// Waiting for a captain (Android `SearchingCaptainStepCard`). It follows real server events only.
struct SearchWaitingView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language

    let trip: ActiveTripSummary
    let startedAt: Date
    let vehicleLabel: String

    var body: some View {
        let v2 = YabaV2Palette(isDark: palette.isDark)

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                SearchPulseDot()
                    .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    SearchStatusText(tripId: trip.tripId, color: v2.textPrimary)
                    if let captains = trip.availableCaptainsCount, captains > 0 {
                        Text(
                            language.tr(
                                "تم إرسال طلبك إلى \(captains) كباتن بالقرب منك",
                                "Dispatched to \(captains) nearby captains",
                                "داواکارییەکەت نێردرا بۆ \(captains) کاپتنی نزیک"
                            )
                        )
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(v2.textSecondary)
                        .lineLimit(1)
                    }
                }
            }

            HStack(spacing: 8) {
                TimelineView(.periodic(from: startedAt, by: 1.0)) { context in
                    let seconds = max(0, Int(context.date.timeIntervalSince(startedAt)))
                    Text(String(format: "%02d:%02d", seconds / 60, seconds % 60))
                        .font(YabaTypography.labelLargeBold)
                        .yabaTabularNumerals()
                        .foregroundColor(v2.isDark ? Color(hex: 0x6EE7B7) : YabaV2Palette.emerald)
                        .environment(\.layoutDirection, .leftToRight)
                        .waitingPill(v2)
                }
                Text(vehicleLabel)
                    .font(YabaTypography.labelLarge)
                    .foregroundColor(v2.textPrimary)
                    .lineLimit(1)
                    .waitingPill(v2)
                Spacer(minLength: 4)
                Text(language.currency(trip.fareIqd))
                    .font(YabaTypography.titleMediumExtraBold)
                    .yabaTabularNumerals()
                    .foregroundColor(v2.textPrimary)
                    .fixedSize()
            }

            VStack(alignment: .leading, spacing: 8) {
                routeRow(trip.pickup, color: v2.textPrimary) {
                    Circle()
                        .stroke(YabaV2Palette.emeraldBright, lineWidth: 3)
                        .frame(width: 9, height: 9)
                }
                Rectangle()
                    .fill(v2.border)
                    .frame(height: 1)
                    .padding(.leading, 30)
                routeRow(trip.dropoff, color: v2.textPrimary) {
                    Image(systemName: "mappin.circle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(v2.gold)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(v2.chip))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(v2.border, lineWidth: 1))
        }
    }

    private func routeRow<Marker: View>(
        _ point: LatLngPoint,
        color: Color,
        @ViewBuilder marker: () -> Marker
    ) -> some View {
        let first = language.isEnglish ? point.addressEn : point.addressAr
        let second = language.isEnglish ? point.addressAr : point.addressEn
        return HStack(spacing: 10) {
            marker()
                .frame(width: 20, height: 20)
            Text(first.isEmpty ? second : first)
                .font(YabaTypography.labelLarge)
                .foregroundColor(color)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

private extension View {
    func waitingPill(_ v2: YabaV2Palette) -> some View {
        padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(v2.chip))
            .overlay(Capsule().stroke(v2.border, lineWidth: 1))
    }
}

/// Status line that moves on every 4.5 seconds with a soft crossfade.
private struct SearchStatusText: View {
    @Environment(\.yabaLanguage) private var language

    let tripId: String
    let color: Color

    @State private var index = 0

    var body: some View {
        Text(message)
            .font(YabaTypography.titleMediumExtraBold)
            .foregroundColor(color)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .id(index)
            .transition(.opacity)
            .frame(maxWidth: .infinity, alignment: .leading)
            .task(id: tripId) {
                index = 0
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 4_500_000_000)
                    guard !Task.isCancelled else { return }
                    withAnimation(.easeInOut(duration: 0.45)) { index = (index + 1) % 3 }
                }
            }
    }

    private var message: String {
        switch index {
        case 0:
            return language.tr("جاري البحث عن أقرب كابتن...", "Finding the nearest captain...", "گەڕان بۆ نزیکترین کاپتن...")
        case 1:
            return language.tr("نوسّع نطاق البحث في منطقتك...", "Expanding search radius...", "بازنەی گەڕان فراوان دەکەین...")
        default:
            return language.tr(
                "لحظات ويكون الكابتن بالطريق إلك...",
                "Almost there, matching your ride...",
                "ساتێک و کاپتن لە ڕێگایە..."
            )
        }
    }
}

/// The glowing dot in front of the status line.
private struct SearchPulseDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            let wave = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6
            let p = reduceMotion ? 0.4 : wave
            let eased = 1 - (1 - p) * (1 - p)
            ZStack {
                Circle()
                    .fill(YabaV2Palette.emeraldBright.opacity(0.45 * (1 - p)))
                    .scaleEffect(0.35 + 0.65 * eased)
                Circle()
                    .fill(YabaV2Palette.emeraldBright)
                    .scaleEffect(0.38)
            }
        }
        .accessibilityHidden(true)
    }
}

/// An emerald to gold light that runs along the top edge of the sheet while a captain is being looked for.
struct SearchSweepLine: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let cycle: TimeInterval = 1.7

    var body: some View {
        let gold = YabaV2Palette(isDark: palette.isDark).gold
        let green = YabaV2Palette.emeraldBright
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: reduceMotion)) { context in
            let t = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: cycle) / cycle
            let eased = t * t * (3 - 2 * t)
            Canvas { canvas, size in
                canvas.fill(Path(CGRect(origin: .zero, size: size)), with: .color(green.opacity(0.15)))
                let width = size.width * 0.46
                let x = reduceMotion ? (size.width - width) / 2 : -width + (size.width + width) * eased
                let light = CGRect(x: x, y: 0, width: width, height: size.height)
                let gradient = Gradient(stops: [
                    .init(color: green.opacity(0), location: 0),
                    .init(color: green, location: 0.35),
                    .init(color: gold, location: 0.8),
                    .init(color: gold.opacity(0), location: 1)
                ])
                canvas.fill(
                    Path(light),
                    with: .linearGradient(
                        gradient,
                        startPoint: CGPoint(x: light.minX, y: 0),
                        endPoint: CGPoint(x: light.maxX, y: 0)
                    )
                )
            }
        }
        .frame(height: 3)
        .accessibilityHidden(true)
    }
}
