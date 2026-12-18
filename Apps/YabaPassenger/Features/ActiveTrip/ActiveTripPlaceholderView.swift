import SwiftUI
import YabaCore

/// 1:1 SwiftUI parity with `SearchingCaptainStepCard`, `CaptainArrivalStepCard`, `InTripChatStepCard`
/// (`YabaJourneyTripCards.kt`) and `ActiveTripPanel.kt`.
struct ActiveTripPlaceholderView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let trip: ActiveTripSummary?
    @State private var latestStatusText: String?
    @State private var isCancelling = false
    @State private var quickMessages: [String] = []

    private var stage: TripLifecycleStage {
        trip?.stage ?? .requested
    }

    var body: some View {
        let isArabic = language.isRTL

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Header Status + Live Badge
                    HStack {
                        Text(stage.localizedTitle(isArabic: isArabic))
                            .font(YabaTypography.titleMedium)
                            .fontWeight(.heavy)
                            .foregroundColor(palette.onSurface)

                        Spacer()

                        Text(isArabic ? "مباشر" : "Live")
                            .font(YabaTypography.labelSmall)
                            .fontWeight(.bold)
                            .foregroundColor(palette.accentText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(palette.accentBg))
                    }

                    if stage == .requested {
                        searchingCard(isArabic: isArabic)
                    } else {
                        captainAndRouteCard(isArabic: isArabic)
                    }

                    if stage == .inProgress {
                        inTripQuickChips(isArabic: isArabic)
                    }

                    if let latestStatusText {
                        Text(latestStatusText)
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)
                    }

                    if stage == .requested || stage == .accepted || stage == .arrived {
                        Button {
                            Task { await cancelTrip() }
                        } label: {
                            Text(isArabic ? "إلغاء الطلب" : "Cancel trip")
                                .font(YabaTypography.titleSmall)
                                .fontWeight(.bold)
                                .foregroundColor(YabaColors.dangerRed)
                                .frame(maxWidth: .infinity)
                                .frame(height: YabaMetrics.Height.compactButton)
                                .background(
                                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                                        .stroke(YabaColors.dangerRed.opacity(0.6), lineWidth: 1)
                                )
                        }
                        .disabled(isCancelling)
                    }

                    YabaPrimaryButton(isArabic ? "إغلاق" : "Close") {
                        dismiss()
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(isArabic ? "الرحلة الحالية" : "Active Trip")
            .navigationBarTitleDisplayMode(.inline)
        }
        .task {
            guard let trip else { return }
            let stream = await sessionStore.realtimeClient.watchTrip(
                tripId: trip.tripId,
                captainId: trip.captain?.captainId
            )
            for await event in stream {
                switch event {
                case .subscribed:
                    latestStatusText = isArabic ? "القناة اللحظية نشطة" : "Realtime channel active"
                case .captainMoved(let lat, let lng, _):
                    latestStatusText = String(format: "%.5f, %.5f", lat, lng)
                case .postgresChange(let table, let type, _):
                    latestStatusText = "\(table): \(type)"
                case .disconnected:
                    latestStatusText = isArabic ? "إعادة الاتصال..." : "Reconnecting..."
                }
            }
        }
    }

    // MARK: - Searching Card (`SearchingCaptainStepCard`)

    @ViewBuilder
    private func searchingCard(isArabic: Bool) -> some View {
        VStack(alignment: .leading, spacing: YabaMetrics.Spacing.md) {
            Text(
                isArabic
                    ? "نبحث عن أقرب كابتن لك... يصل خلال 3 دقائق"
                    : "Finding nearest captain... arrives in 3 min"
            )
            .font(YabaTypography.bodySmall)
            .foregroundColor(palette.onSurfaceVariant)

            ProgressView()
                .progressViewStyle(.linear)
                .tint(YabaColors.turquoise)
                .scaleEffect(x: 1, y: 1.5, anchor: .center)
        }
        .padding(YabaMetrics.Spacing.lg)
        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))
    }

    // MARK: - Captain & Iraqi Plate Card (`CaptainArrivalStepCard`)

    @ViewBuilder
    private func captainAndRouteCard(isArabic: Bool) -> some View {
        VStack(alignment: .leading, spacing: YabaMetrics.Spacing.md) {
            if let captain = trip?.captain {
                HStack(spacing: 10) {
                    ZStack(alignment: .bottom) {
                        Circle()
                            .fill(palette.accentBg)
                            .frame(width: YabaMetrics.Size.avatarRing, height: YabaMetrics.Size.avatarRing)
                            .overlay(
                                Circle().stroke(YabaColors.turquoise, lineWidth: 2.5)
                            )
                            .overlay(
                                Image(systemName: "person.fill")
                                    .font(.system(size: 22))
                                    .foregroundColor(palette.accentText)
                            )

                        Text(String(format: "★ %.1f", captain.rating > 0 ? captain.rating : 4.9))
                            .font(YabaTypography.labelSmall)
                            .fontWeight(.heavy)
                            .foregroundColor(YabaColors.slateDark)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(YabaColors.pureWhite))
                            .overlay(Capsule().stroke(YabaColors.softGold, lineWidth: 1))
                            .offset(y: 6)
                            .yabaTabularNumerals()
                    }
                    .frame(width: 56, height: 56)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(captain.fullName)
                            .font(YabaTypography.titleSmall)
                            .fontWeight(.heavy)
                            .foregroundColor(palette.onSurface)
                        Text(captain.vehicleMakeModel)
                            .font(YabaTypography.labelSmall)
                            .foregroundColor(palette.onSurfaceVariant)
                    }

                    Spacer()

                    // Iraqi Plate Graphic (`العراق / بغداد`)
                    VStack(spacing: 0) {
                        Text(isArabic ? "العراق / بغداد" : "IRAQ • BGW")
                            .font(YabaTypography.labelSmall)
                            .fontWeight(.heavy)
                            .foregroundColor(YabaColors.pureWhite)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(YabaColors.turquoiseDeep)

                        Text(captain.plateNumber.isEmpty ? "48291 أ" : captain.plateNumber)
                            .font(YabaTypography.labelLarge)
                            .fontWeight(.heavy)
                            .foregroundColor(.black)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(YabaColors.pureWhite)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: YabaMetrics.Radius.plate, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.plate, style: .continuous)
                            .stroke(Color.black, lineWidth: 1.5)
                    )
                }
                .padding(YabaMetrics.Spacing.md)
                .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surfaceVariant))
                .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))
            }

            if let trip {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        YabaPlaceDot(isPickup: true)
                        Text(trip.pickup.addressAr.isEmpty ? "نقطة الانطلاق" : trip.pickup.addressAr)
                            .font(YabaTypography.bodyLarge)
                            .foregroundColor(palette.onSurface)
                    }

                    HStack(spacing: 10) {
                        YabaPlaceDot(isPickup: false)
                        Text(trip.dropoff.addressAr.isEmpty ? "الوجهة" : trip.dropoff.addressAr)
                            .font(YabaTypography.bodyLarge)
                            .foregroundColor(palette.onSurface)
                    }

                    Divider()

                    HStack {
                        Text(isArabic ? "الأجرة التقديرية" : "Estimated Fare")
                            .font(YabaTypography.bodyMedium)
                            .foregroundColor(palette.onSurfaceVariant)
                        Spacer()
                        Text("\(trip.fareIqd) د.ع")
                            .font(YabaTypography.titleMedium)
                            .fontWeight(.heavy)
                            .foregroundColor(palette.primary)
                            .yabaTabularNumerals()
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
                .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))
            }
        }
    }

    // MARK: - In-Trip Quick Chips (`InTripChatStepCard`)

    @ViewBuilder
    private func inTripQuickChips(isArabic: Bool) -> some View {
        let chips = isArabic
            ? ["أني بالباب", "دقيقتين وأطلع", "وين وصلت كابتن؟"]
            : ["At the door", "2 mins out", "Where are you?"]

        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: YabaMetrics.Spacing.sm) {
                    ForEach(chips, id: \.self) { chip in
                        Button {
                            quickMessages.append(chip)
                            if let tripId = trip?.tripId {
                                Task {
                                    _ = try? await sessionStore.apiClient.sendTripMessage(tripId: tripId, body: chip)
                                }
                            }
                        } label: {
                            Text(chip)
                                .font(YabaTypography.labelMedium)
                                .fontWeight(.bold)
                                .foregroundColor(palette.accentText)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(palette.accentBg))
                        }
                    }
                }
            }

            ForEach(quickMessages.suffix(2), id: \.self) { msg in
                Text(msg)
                    .font(YabaTypography.bodySmall)
                    .fontWeight(.bold)
                    .foregroundColor(YabaColors.pureWhite)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard).fill(YabaColors.turquoise))
            }
        }
    }

    private func cancelTrip() async {
        guard let tripId = trip?.tripId else {
            dismiss()
            return
        }
        isCancelling = true
        defer { isCancelling = false }
        try? await sessionStore.apiClient.transitionTrip(
            TransitionTripRequest(tripId: tripId, tripAction: "cancel", reason: "passenger_cancelled")
        )
        dismiss()
    }
}
