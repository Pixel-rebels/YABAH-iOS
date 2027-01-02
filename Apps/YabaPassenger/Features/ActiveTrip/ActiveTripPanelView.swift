import Combine
import CoreLocation
import SwiftUI
import UIKit
import YabaCore

/// 1:1 SwiftUI parity with `ActiveTripPanel.kt`, `TripRatingSheet.kt`, and `PassengerEnforcementUi.kt`.
struct ActiveTripPanelView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let trip: ActiveTripSummary
    let unreadChatCount: Int
    let enforcement: EnforcementStatusSnapshot
    let savedPlaces: [SavedPlaceItem]
    let recentDestinations: [RecentDestinationItem]
    let userCoordinate: CLLocationCoordinate2D?
    var passengerVipLevel: Int = 1
    let isSearchTimedOut: Bool
    let isRetryingSearch: Bool
    let onRefreshTrip: () async -> Void
    let onTripCleared: () -> Void
    let onOpenSupport: () -> Void
    let onDismissCompleted: () -> Void
    let onSearchTimedOut: (String) -> Void
    let onRetrySearch: (ActiveTripSummary) async -> Void
    let onCancelTimedOutSearch: (ActiveTripSummary) async -> Void

    @State private var showCancelReasonsSheet = false
    @State private var showCancelSearchConfirm = false
    @State private var isCancellingSearch = false
    @State private var showTripChat = false
    @State private var showDestinationChange = false
    @State private var showMoreActions = false
    @State private var showSafetyDialog = false
    @State private var showEmergencyConfirm = false
    @State private var showCashDisputeSheet = false
    @State private var showArrivedDetails = false
    @State private var showEditPickupSheet = false
    @State private var showFamilyShareSheet = false
    @State private var showConvertOneWayConfirm = false
    @State private var captainAvatarImage: UIImage?
    @State private var actionError: String?
    @State private var actionNotice: String?
    @State private var isMutating = false
    @State private var trustedCaptainAdded = false
    @State private var isAddingTrustedCaptain = false
    @State private var searchPulse = false
    @State private var searchStartedAt = Date()
    @State private var searchStartedTripId: String = ""
    @State private var arrivedFallbackAt = Date()
    @State private var arrivedFallbackTripId: String = ""

    var body: some View {
        let isRTL = language.isRTL

        VStack(alignment: .leading, spacing: 12) {
            if trip.stage != .requested && trip.stage != .noDriver && trip.stage != .cancelled {
                headerRow()
            }

            if let actionError {
                Text(actionError)
                    .font(YabaTypography.bodySmallBold)
                    .foregroundColor(YabaColors.dangerRed)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(YabaColors.dangerSurface))
            }
            if let actionNotice {
                Text(actionNotice)
                    .font(YabaTypography.bodySmallBold)
                    .foregroundColor(palette.accentText)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(palette.accentBg))
            }

            switch trip.stage {
            case .requested:
                if isSearchTimedOut {
                    noCaptainFoundSection(isFromTimeout: true)
                } else {
                    stageTimeline(activeIndex: 1)
                    searchingSection()
                }
            case .accepted:
                stageTimeline(activeIndex: 2)
                standardCaptainCard()
                communicationRow()
                if trip.meetingInfo?.pickupSpotLocked != true {
                    Button {
                        showEditPickupSheet = true
                    } label: {
                        Label(
                            language.tr("تعديل نقطة الصعود", "Edit pickup spot"),
                            systemImage: "mappin.and.ellipse"
                        )
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.accentText)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                                .fill(palette.accentBg)
                        )
                    }
                    .buttonStyle(.plain)
                }
                tripDetailsCard()
                familyShareStripButton(isRTL: isRTL)
                cancelTripButton()

            case .arrived:
                stageTimeline(activeIndex: 3)
                arrivedHeroCaptainCard()
                arrivedWaitingBanner()
                communicationRow()
                familyShareStripButton(isRTL: isRTL)

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showArrivedDetails.toggle()
                    }
                } label: {
                    HStack {
                        Text(language.tr("تفاصيل الرحلة والأجرة", "Trip & fare details"))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(palette.onSurface)
                        Spacer()
                        Image(systemName: showArrivedDetails ? "chevron.up" : "chevron.down")
                            .foregroundColor(palette.onSurfaceVariant)
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                            .fill(palette.surfaceVariant)
                    )
                }
                .buttonStyle(.plain)

                if showArrivedDetails {
                    tripDetailsCard()
                }
                cancelTripButton()
                    .padding(.bottom, 16)

            case .inProgress:
                stageTimeline(activeIndex: 4)
                standardCaptainCard()

                if let pendingChange = trip.pendingDestinationChange, pendingChange.status.lowercased() == "pending" {
                    pendingDestinationChangeCard(pendingChange)
                }

                if let earlyStatus = trip.earlyEndStatus, !earlyStatus.isEmpty {
                    earlyEndBanner(status: earlyStatus)
                }

                // DEV Belongings reminder card (`TripBelongingsReminderCard`)
                HStack(spacing: 8) {
                    Image(systemName: "bag.fill")
                        .foregroundColor(YabaColors.softGoldDark)
                    Text(
                        language.tr(
                            "تذكّر أغراضك الشخصية (الموبايل والمحفظة) قبل النزول من السيارة.",
                            "Remember your phone and wallet before leaving the car."
                        )
                    )
                        .font(YabaTypography.bodySmallBold)
                        .foregroundColor(YabaColors.lightWarnFg)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(YabaColors.softGoldSurface))

                tripDetailsCard()

                // Destination change («غيّر وجهتي») + More Actions («المزيد»)
                HStack(spacing: 10) {
                    Button {
                        showDestinationChange = true
                    } label: {
                        Label(language.tr("غيّر وجهتي", "Change destination"), systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(YabaColors.pureWhite)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous).fill(YabaColors.turquoise))
                    }
                    .buttonStyle(.plain)

                    Button {
                        showMoreActions = true
                    } label: {
                        Label(language.tr("المزيد", "More"), systemImage: "ellipsis.circle.fill")
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(palette.onSurface)
                            .padding(.horizontal, 16)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous).fill(palette.surfaceVariant))
                            .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous).stroke(palette.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }

                // Step7 Quick Chat + Safety + Family Share + Round-Trip Controls
                if trip.tripMode == "round_trip" {
                    roundTripTurnaroundBanner()
                    Button {
                        showConvertOneWayConfirm = true
                    } label: {
                        Label(
                            language.tr("إنهاء الرحلة كذهاب فقط", "End as one-way trip"),
                            systemImage: "arrow.uturn.left.circle"
                        )
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.warnFg)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(palette.warnBg))
                        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).stroke(palette.warnBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                familyShareStripButton(isRTL: isRTL)
                inTripQuickChatCard()

            case .completed:
                completedSection()

            case .noDriver:
                noCaptainFoundSection(isFromTimeout: false)

            case .cancelled:
                VStack(alignment: .leading, spacing: 12) {
                    Text(trip.stage.localizedTitle(for: language))
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(YabaColors.dangerRed)
                    YabaPrimaryButton(language.tr("حجز رحلة جديدة", "Book new ride")) {
                        onTripCleared()
                    }
                }
            }
        }
        .task(id: "\(trip.tripId):\(trip.stage.rawValue):\(isSearchTimedOut)") {
            guard trip.stage == .requested, !isSearchTimedOut else { return }
            if searchStartedTripId != trip.tripId {
                searchStartedTripId = trip.tripId
                let createdRaw = trip.createdAtIso.isEmpty ? trip.createdAtFormatted : trip.createdAtIso
                if let parsedCreated = YabaDateParser.parseISO8601(createdRaw),
                   abs(Date().timeIntervalSince(parsedCreated)) < 120 {
                    searchStartedAt = parsedCreated
                } else {
                    searchStartedAt = Date()
                }
            }
            let remaining = max(1.0, 120.0 - Date().timeIntervalSince(searchStartedAt))
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000))
            guard !Task.isCancelled, trip.stage == .requested else { return }
            onSearchTimedOut(trip.tripId)
        }
        .task(id: trip.captain?.photoPath) {
            await loadCaptainAvatarIfAvailable()
        }
        .sheet(isPresented: $showTripChat) {
            TripChatView(trip: trip)
                .environmentObject(sessionStore)
        }
        .sheet(isPresented: $showDestinationChange) {
            DestinationChangeSheetView(
                trip: trip,
                savedPlaces: savedPlaces,
                recentDestinations: recentDestinations,
                onChangeRequested: onRefreshTrip
            )
            .environmentObject(sessionStore)
        }
        .sheet(isPresented: $showCancelReasonsSheet) {
            ControlledCancelSheet(
                trip: trip,
                policy: enforcement.policy,
                onCancelled: { result in
                    showCancelReasonsSheet = false
                    if result.penaltyApplied {
                        actionNotice = language.tr("تم إلغاء الرحلة مع تسجيل مخالفة.", "Trip cancelled with penalty recorded.")
                    }
                    onTripCleared()
                },
                onForceResetLocally: {
                    showCancelReasonsSheet = false
                    onTripCleared()
                }
            )
            .environmentObject(sessionStore)
        }
        .sheet(isPresented: $showEditPickupSheet) {
            EditPickupSpotSheet(
                trip: trip,
                userCoordinate: userCoordinate,
                onUpdated: onRefreshTrip
            )
            .environmentObject(sessionStore)
        }
        .sheet(isPresented: $showFamilyShareSheet) {
            FamilyTripShareOwnerDialog(tripId: trip.tripId)
                .environmentObject(sessionStore)
        }
        .alert(language.tr("تحويل الرحلة إلى ذهاب فقط؟", "Convert to one-way trip?"), isPresented: $showConvertOneWayConfirm) {
            Button(language.tr("إلغاء", "Cancel"), role: .cancel) {}
            Button(language.tr("تأكيد الإنهاء كذهاب فقط", "Convert now"), role: .destructive) {
                Task {
                    isMutating = true
                    _ = try? await sessionStore.apiClient.convertRoundTripToOneWay(tripId: trip.tripId)
                    isMutating = false
                    await onRefreshTrip()
                }
            }
        } message: {
            Text(
                language.tr(
                    "سيتم احتساب أجرة الذهاب ووقت الانتظار الإضافي فقط بدون طريق العودة.",
                    "Only outbound fare and extra waiting time will be charged."
                )
            )
        }
        .sheet(isPresented: $showCashDisputeSheet) {
            CashDisputeSheet(tripId: trip.tripId) {
                Task { await onRefreshTrip() }
            }
            .environmentObject(sessionStore)
        }
        .confirmationDialog(language.tr("خيارات الرحلة", "Trip options"), isPresented: $showMoreActions, titleVisibility: .visible) {
            Button(language.tr("طلب إنهاء الرحلة عند الوقفة", "Request early end at stop")) {
                Task {
                    try? await sessionStore.apiClient.requestPassengerEarlyTermination(
                        tripId: trip.tripId,
                        reason: "طلب الراكب إنهاء الرحلة",
                        lat: userCoordinate?.latitude,
                        lng: userCoordinate?.longitude
                    )
                    await onRefreshTrip()
                }
            }
            Button(language.tr("مشاركة الرحلة / زر الأمان", "Share ride / Safety")) {
                showSafetyDialog = true
            }
            Button(language.tr("طوارئ SOS (إنهاء فوري)", "Emergency SOS"), role: .destructive) {
                showEmergencyConfirm = true
            }
            Button(language.tr("إلغاء", "Cancel"), role: .cancel) {}
        }
        .alert(language.tr("مركز الأمان ومشاركة الرحلة", "Safety & Ride Sharing"), isPresented: $showSafetyDialog) {
            Button(language.tr("اتصال بالطوارئ (911)", "Call Emergency (911)"), role: .destructive) {
                if let url = URL(string: "tel:911") { openURL(url) }
            }
            Button(language.tr("مشاركة تفاصيل الرحلة", "Share trip details")) {
                shareTripSummary()
            }
            Button(language.tr("إغلاق", "Close"), role: .cancel) {}
        } message: {
            let capLabel = trip.captain?.fullName ?? language.tr("كابتن يابة", "Yaba Captain")
            let plateLabel = trip.captain?.plateNumber ?? "—"
            Text(
                language.tr(
                    "الرحلة رقم \(String(trip.tripId.prefix(8))) • الكابتن: \(capLabel) • لوحة: \(plateLabel)",
                    "Trip #\(String(trip.tripId.prefix(8))) • Captain: \(capLabel) • Plate: \(plateLabel)",
                    "گەشتی ژمارە \(String(trip.tripId.prefix(8))) • کاپتن: \(capLabel) • ژمارەی ئۆتۆمبێل: \(plateLabel)"
                )
            )
        }
        .alert(
            language.tr("تأكيد إلغاء الطلب", "Confirm cancel request"),
            isPresented: $showCancelSearchConfirm
        ) {
            Button(language.tr("تراجع", "Back"), role: .cancel) {}
            Button(language.tr("نعم، إلغاء الطلب", "Yes, cancel request"), role: .destructive) {
                Task { await cancelSearchingTripNow() }
            }
        } message: {
            Text(
                language.tr(
                    "هل أنت متأكد من إلغاء البحث عن كابتن والعودة للشاشة الرئيسية؟",
                    "Are you sure you want to cancel searching for a captain and return home?"
                )
            )
        }
        .alert(language.tr("تأكيد طوارئ SOS", "Confirm Emergency SOS"), isPresented: $showEmergencyConfirm) {
            Button(language.tr("تأكيد الإنهاء الفوري", "Terminate now"), role: .destructive) {
                Task {
                    try? await sessionStore.apiClient.emergencyTerminatePassengerTrip(
                        tripId: trip.tripId,
                        reasonCode: "safety_emergency",
                        lat: userCoordinate?.latitude,
                        lng: userCoordinate?.longitude
                    )
                    await onRefreshTrip()
                }
            }
            Button(language.tr("إلغاء", "Cancel"), role: .cancel) {}
        } message: {
            Text(
                language.tr(
                    "سيتم إنهاء الرحلة فوراً وإشعار فريق الدعم والـ SOS بموقعك.",
                    "The trip will terminate immediately and support/SOS will be notified with your location."
                )
            )
        }
    }

    // MARK: - Header & Timeline

    @ViewBuilder
    private func familyShareStripButton(isRTL: Bool) -> some View {
        Button {
            showFamilyShareSheet = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(palette.accentText)
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.tr("مشاركة الرحلة مع العائلة", "Share Trip with Family", "هاوبەشکردنی گەشت لەگەڵ خێزان"))
                        .font(YabaTypography.labelLargeExtraBold)
                        .foregroundColor(palette.onSurface)
                    Text(language.tr("أضف رقم عائلتك لمتابعة الرحلة داخل يابة بدون روابط خارجية", "Invite family by phone to track live inside YABA", "ژمارەی خێزانەکەت زیاد بکە بۆ بەدواداچوونی ڕاستەوخۆ"))
                        .font(YabaTypography.labelSmall)
                        .foregroundColor(palette.onSurfaceVariant)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(palette.accentText)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                    .fill(palette.accentBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                    .stroke(YabaColors.historicGold.opacity(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func roundTripTurnaroundBanner() -> some View {
        let freeMins = trip.freeWaitingMinutes
        let extraMins = trip.extraWaitingMinutes
        let extraFee = trip.waitingFeeIqd
        HStack(spacing: 10) {
            Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(extraMins > 0 ? YabaColors.dangerRed : YabaColors.baghdadGreen)
            VStack(alignment: .leading, spacing: 2) {
                Text(
                    extraMins > 0
                        ? language.tr(
                            "انتظار إضافي: +\(extraMins) دقيقة (\(extraFee) د.ع)",
                            "Overtime wait: +\(extraMins) min (\(extraFee) IQD)",
                            "چاوەڕوانی زیادە: +\(extraMins) خولەک (\(extraFee) د.ع)"
                        )
                        : language.tr(
                            "رحلة ذهاب وإياب • \(freeMins) دقائق انتظار مجانية",
                            "Round-trip • \(freeMins) min free waiting",
                            "گەشتی چوون و گەڕانەوە • \(freeMins) خولەک چاوەڕوانی خۆڕایی"
                        )
                )
                .font(YabaTypography.labelLargeBold)
                .foregroundColor(extraMins > 0 ? YabaColors.dangerRed : palette.onSurface)
                Text(language.tr("250 د.ع لكل 3 دقائق بعد الانتظار المجاني", "250 IQD per 3 min after free wait"))
                    .font(YabaTypography.labelSmall)
                    .foregroundColor(palette.onSurfaceVariant)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(extraMins > 0 ? YabaColors.dangerSurface : YabaColors.mintSoft))
    }

    @ViewBuilder
    private func headerRow() -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(trip.stage.localizedTitle(for: language))
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(palette.onSurface)

                if trip.stage == .requested {
                    Text(language.tr("نبحث عن أقرب كابتن لك في المنطقة...", "Searching for the closest captain near you..."))
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(palette.onSurfaceVariant)
                }
            }

            Spacer()

            HStack(spacing: 6) {
                if trip.stage == .accepted, let etaMin = estimatedCaptainEtaMinutes() {
                    Text(language.minutesShort(etaMin))
                        .font(YabaTypography.labelLargeExtraBold)
                        .yabaTabularNumerals()
                        .foregroundColor(YabaColors.pureWhite)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 10).fill(YabaColors.successGreen))
                }

                Text(language.tr("مباشر", "Live"))
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(palette.accentText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentBg))

                Button {
                    Task { await onRefreshTrip() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(palette.accentText)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(palette.subtleBg))
                        .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.tr("تحديث", "Refresh"))
            }
        }
    }

    @ViewBuilder
    private func stageTimeline(activeIndex: Int) -> some View {
        let steps = [
            language.tr("طلب", "Request"),
            language.tr("قبول", "Accept"),
            language.tr("وصول", "Arrived"),
            language.tr("الرحلة", "Trip")
        ]

        HStack(spacing: 4) {
            ForEach(Array(steps.enumerated()), id: \.offset) { idx, label in
                let stepNum = idx + 1
                let done = stepNum <= activeIndex
                VStack(spacing: 4) {
                    Capsule()
                        .fill(done ? palette.accentText : palette.outline)
                        .frame(height: 4)
                    Text(label)
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(done ? palette.accentText : palette.onSurfaceVariant)
                }
            }
        }
    }

    // MARK: - Searching Captain (`requested`)

    @ViewBuilder
    private func searchingSection() -> some View {
        SearchingTimerCardView(
            tripId: trip.tripId,
            searchStartedAt: searchStartedAt,
            onAppearReset: {
                if searchStartedTripId != trip.tripId {
                    searchStartedTripId = trip.tripId
                    searchStartedAt = Date()
                }
                searchPulse = true
            }
        )
        .onChange(of: trip.tripId) { newId in
            if searchStartedTripId != newId {
                searchStartedTripId = newId
                searchStartedAt = Date()
            }
        }

        // Trip summary card: Pickup -> Dropoff + clean RTL label/value rows (no trailing colons)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Circle()
                    .fill(YabaColors.baghdadGreen)
                    .frame(width: 10, height: 10)

                Text(trip.pickup.addressAr.isEmpty ? trip.pickup.addressEn : trip.pickup.addressAr)
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(palette.onSurface)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }

            HStack(spacing: 10) {
                Circle()
                    .fill(YabaColors.historicGold)
                    .frame(width: 10, height: 10)

                Text(trip.dropoff.addressAr.isEmpty ? trip.dropoff.addressEn : trip.dropoff.addressAr)
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(palette.onSurface)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }

            Divider()
                .background(palette.outline.opacity(0.6))

            HStack {
                Text(language.tr("الفئة المختارة", "Selected class", "جۆری هەڵبژێردراو"))
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
                Spacer()
                Text(displayVehicleClassName(captain: nil))
                    .font(YabaTypography.labelLargeExtraBold)
                    .foregroundColor(palette.onSurface)
            }

            HStack {
                Text(language.tr("الأجرة التقديرية", "Estimated fare", "کرێی خەمڵێنراو"))
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
                Spacer()
                Text(language.currency(trip.fareIqd))
                    .font(YabaTypography.labelLargeExtraBold)
                    .yabaTabularNumerals()
                    .foregroundColor(palette.accentText)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.surfaceVariant))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(palette.outline, lineWidth: 1))

        // Quiet background notification hint (no yellow box)
        HStack(spacing: 6) {
            Image(systemName: "bell")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(palette.onSurfaceVariant)
            Text(
                language.tr(
                    "سيصلك إشعار فوري بمجرد قبول أقرب كابتن",
                    "You will be notified immediately once a captain accepts",
                    "دەستبەجێ ئاگادار دەکرێیتەوە کاتێک کاپتن داواکارییەکە قبوڵ دەکات"
                )
            )
            .font(YabaTypography.bodySmall)
            .foregroundColor(palette.onSurfaceVariant)
            .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        cancelTripButton()
    }

    @ViewBuilder
    private func noCaptainFoundSection(isFromTimeout: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Circle()
                    .fill(YabaColors.softGoldSurface)
                    .frame(width: 44, height: 44)
                    .overlay(
                        Image(systemName: "car.circle.fill")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundColor(YabaColors.softGoldDark)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(language.tr("لم نتمكن من العثور على كابتن حالياً", "We couldn't find a captain right now"))
                        .font(YabaTypography.titleMediumExtraBold)
                        .foregroundColor(palette.onSurface)
                    Text(
                        language.tr(
                            "جميع الكباتن القريبين مشغولون الآن، يمكنك إعادة المحاولة أو الرجوع لتعديل التفاصيل.",
                            "All nearby captains are busy right now. You can retry or go back to adjust your ride."
                        )
                    )
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            tripDetailsCard()

            HStack(spacing: 10) {
                Button {
                    Task {
                        if isFromTimeout {
                            await onCancelTimedOutSearch(trip)
                        } else {
                            onTripCleared()
                        }
                    }
                } label: {
                    Text(language.tr("الرجوع", "Back"))
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(palette.onSurface)
                        .frame(maxWidth: .infinity)
                        .frame(height: YabaMetrics.Height.primaryButton)
                        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).fill(palette.surfaceVariant))
                        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).stroke(palette.outline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(isRetryingSearch || isCancellingSearch)

                YabaPrimaryButton(
                    language.tr("إعادة المحاولة", "Retry"),
                    isLoading: isRetryingSearch,
                    isEnabled: !isRetryingSearch && !isCancellingSearch
                ) {
                    Task { await onRetrySearch(trip) }
                }
            }
        }
    }

    // MARK: - Standard Captain Card (`accepted` / `inProgress`)

    @ViewBuilder
    private func standardCaptainCard() -> some View {
        let captain = trip.captain
        let tierLabel = displayVehicleClassName(captain: captain)
        VStack(alignment: .leading, spacing: 10) {
            if let meeting = trip.meetingInfo, (meeting.familyRide || meeting.bookingForOther) {
                let riderName = meeting.riderDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                HStack(spacing: 6) {
                    Image(systemName: "figure.2.and.child.holdinghands")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(YabaColors.baghdadGreen)
                    Text(
                        !riderName.isEmpty
                            ? language.tr("رحلة لأهلي • \(riderName)", "Family ride • \(riderName)")
                            : language.tr("رحلة لأهلي", "Family ride")
                    )
                    .font(YabaTypography.labelMediumExtraBold)
                    .foregroundColor(YabaColors.baghdadGreenDeep)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(YabaColors.mintSoft))
                .overlay(Capsule().stroke(YabaColors.baghdadGreen.opacity(0.28), lineWidth: 1))
            }

            HStack(spacing: 12) {
                captainAvatarView(captain: captain, ringColor: YabaColors.baghdadGreen)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(captain?.fullName ?? language.tr("كابتن يابة", "Yaba Captain"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(palette.onSurface)
                            .lineLimit(1)

                        Text(tierLabel)
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(palette.accentText)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(palette.accentBg))
                            .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                    }

                    let vehicleLine = [captain?.vehicleMakeModel, captain?.vehicleColorAr]
                        .compactMap { $0 }
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    if !vehicleLine.isEmpty {
                        Text(vehicleLine)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(palette.onSurfaceVariant)
                    }

                    if trip.fareIqd > 0 {
                        Text("\(language.tr("الكروة:", "Fare:")) \(language.currency(trip.fareIqd))")
                            .font(YabaTypography.labelMediumExtraBold)
                            .yabaTabularNumerals()
                            .foregroundColor(palette.accentText)
                    }

                    if let captain {
                        Text(
                            captain.isLocationStale
                                ? language.tr("آخر موقع معروف للكابتن", "Last known captain location")
                                : language.tr("موقع الكابتن محدّث على الخريطة", "Captain location live on map")
                        )
                        .font(YabaTypography.labelSmall)
                        .foregroundColor(captain.isLocationStale ? YabaColors.warningAmber : YabaColors.successGreen)

                        if let rawBadges = captain.badges, !rawBadges.isEmpty {
                            let resolved = rawBadges.prefix(3).compactMap { YabaBadgeDefinition.definition(idOrTitle: $0, role: .captain) }
                            if !resolved.isEmpty {
                                HStack(spacing: 4) {
                                    ForEach(resolved) { badge in
                                        YabaBadgePillView(badge: badge, compact: true, shimmer: true)
                                    }
                                }
                                .padding(.top, 2)
                            }
                        }
                    }
                }

                Spacer(minLength: 4)

                YabaIraqiPlateGraphic(plateNumber: captain?.plateNumber)
            }
        }
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.setTripButton, style: .continuous)
                .fill(palette.subtleBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.setTripButton, style: .continuous)
                .stroke(palette.outline, lineWidth: 1)
        )
    }

    // MARK: - Deep Baghdad Green Arrival Hero Card (`arrived` in `ActiveTripPanel.kt`)

    @ViewBuilder
    private func arrivedHeroCaptainCard() -> some View {
        let captain = trip.captain
        let tierLabel = displayVehicleClassName(captain: captain)
        VStack(alignment: .leading, spacing: 10) {
            // Sand Beige arrival banner (`captain_arrived_banner`)
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundColor(YabaColors.baghdadGreenDeep)
                Text(
                    trip.meetingInfo?.meetingBannerAr
                        ?? language.tr("الكابتن وصل لنقطة الصعود وينتظرك بالخارج", "Captain has arrived at your pickup point")
                )
                .font(YabaTypography.labelLargeExtraBold)
                .foregroundColor(YabaColors.baghdadGreenDeep)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(YabaColors.maintSand))

            HStack(spacing: 12) {
                captainAvatarView(captain: captain, ringColor: YabaColors.maintSand)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(captain?.fullName ?? language.tr("كابتن يابة", "Yaba Captain"))
                            .font(YabaTypography.titleMediumExtraBold)
                            .foregroundColor(YabaColors.pureWhite)
                            .lineLimit(1)

                        Text(tierLabel)
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(YabaColors.baghdadGreenDeep)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(YabaColors.maintSand))
                    }

                    let spotter = [captain?.vehicleMakeModel, captain?.vehicleColorAr]
                        .compactMap { $0 }
                        .filter { !$0.isEmpty }
                        .joined(separator: " ")
                    if !spotter.isEmpty {
                        Text(spotter)
                            .font(YabaTypography.bodyMediumBold)
                            .foregroundColor(YabaColors.maintSand)
                    }

                    HStack(spacing: 6) {
                        if let color = captain?.vehicleColorAr, !color.isEmpty {
                            Text(
                                language.tr(
                                    "اللون: \(color)",
                                    "Color: \(color)",
                                    "ڕەنگ: \(color)"
                                )
                            )
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(YabaColors.baghdadGreenDeep)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(YabaColors.maintSand))
                        }

                        if let captain, captain.rating > 0 {
                            Text(String(format: "★ %.1f", captain.rating))
                                .font(YabaTypography.labelSmallExtraBold)
                                .yabaTabularNumerals()
                                .foregroundColor(YabaColors.baghdadGreenDeep)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(YabaColors.pureWhite))
                        }
                    }
                }

                Spacer()

                YabaIraqiPlateGraphic(plateNumber: captain?.plateNumber)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                .fill(YabaColors.baghdadGreenDeep)
        )
    }

    @ViewBuilder
    private func arrivedWaitingBanner() -> some View {
        ArrivedFreeWaitBannerView(
            arrivedDate: trip.arrivedAtIso.flatMap(YabaDateParser.parseISO8601) ?? arrivedFallbackAt,
            freeWaitingMinutes: trip.freeWaitingMinutes
        )
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            if arrivedFallbackTripId != trip.tripId {
                arrivedFallbackTripId = trip.tripId
                arrivedFallbackAt = Date()
            }
        }
        .onChange(of: trip.tripId) { newId in
            if arrivedFallbackTripId != newId {
                arrivedFallbackTripId = newId
                arrivedFallbackAt = Date()
            }
        }
    }

    @ViewBuilder
    private func captainAvatarView(captain: AssignedCaptainSummary?, ringColor: Color) -> some View {
        ZStack(alignment: .bottom) {
            Group {
                if let img = captainAvatarImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        LinearGradient(
                            colors: [YabaColors.mintSoft, YabaColors.turquoiseSoft],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        Image(systemName: "person.fill")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundColor(YabaColors.baghdadGreenDeep)
                    }
                }
            }
            .frame(width: YabaMetrics.Size.avatarRing, height: YabaMetrics.Size.avatarRing)
            .clipShape(Circle())
            .overlay(Circle().stroke(ringColor, lineWidth: 2.5))

            if let captain, captain.rating > 0 {
                Text(String(format: "★ %.1f", captain.rating))
                    .font(YabaTypography.labelSmallExtraBold)
                    .yabaTabularNumerals()
                    .foregroundColor(YabaColors.slateDark)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(YabaColors.pureWhite))
                    .overlay(Capsule().stroke(YabaColors.softGold, lineWidth: 1))
                    .offset(y: 6)
            }
        }
        .frame(width: 56, height: 58)
    }

    private func displayVehicleClassName(captain: AssignedCaptainSummary?) -> String {
        let code = (captain?.tierCode?.isEmpty == false ? captain?.tierCode : nil) ?? trip.vehicleClass
        switch code.lowercased() {
        case "economy", "eco": return language.tr("أوفر", "Saver")
        case "taxi": return language.tr("تكسي", "Taxi")
        case "comfort", "plus": return language.tr("مريح", "Comfort")
        case "family", "super": return language.tr("عائلي", "Family")
        case "tuktuk": return language.tr("تكتوك", "TukTuk")
        default:
            if let tier = captain?.tierNameAr?.trimmingCharacters(in: .whitespacesAndNewlines), !tier.isEmpty {
                return language.tr(tier, tier)
            }
            return trip.vehicleClass
        }
    }

    // MARK: - Communication & Quick Chat

    @ViewBuilder
    private func communicationRow() -> some View {
        HStack(spacing: 8) {
            Button {
                showTripChat = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                    Text(language.tr("مراسلة", "Message"))
                        .font(YabaTypography.titleSmallExtraBold)
                    if unreadChatCount > 0 {
                        Text("\(unreadChatCount)")
                            .font(YabaTypography.labelSmallExtraBold)
                            .foregroundColor(YabaColors.pureWhite)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(YabaColors.dangerRed))
                    }
                }
                .foregroundColor(YabaColors.pureWhite)
                .frame(maxWidth: .infinity)
                .frame(height: YabaMetrics.Height.commButton)
                .background(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                        .fill(YabaColors.baghdadGreen)
                )
            }
            .buttonStyle(.plain)

            Button {
                Task { await dialCaptain() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "phone.fill")
                        .foregroundColor(palette.accentText)
                    Text(language.tr("اتصال", "Call"))
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(palette.onSurface)
                }
                .frame(maxWidth: .infinity)
                .frame(height: YabaMetrics.Height.commButton)
                .background(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                        .fill(palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                        .stroke(palette.accentText.opacity(0.55), lineWidth: 1.2)
                )
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func inTripQuickChatCard() -> some View {
        let chips = [
            language.tr("أني بالباب", "I'm at the door"),
            language.tr("دقيقتين وأطلع", "Coming in 2 minutes"),
            language.tr("وين وصلت كابتن؟", "Where have you reached, captain?")
        ]
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(chips, id: \.self) { chip in
                        Button {
                            Task {
                                _ = try? await sessionStore.apiClient.sendTripMessage(tripId: trip.tripId, body: chip)
                                actionNotice = language.tr(
                                    "تم إرسال: \(chip)",
                                    "Sent: \(chip)",
                                    "نێردرا: \(chip)"
                                )
                            }
                        } label: {
                            Text(chip)
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(palette.accentText)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(palette.accentBg))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    showTripChat = true
                } label: {
                    Label(language.tr("فتح المحادثة الكاملة", "Open full chat"), systemImage: "message.fill")
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.accentText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)

                Button {
                    showSafetyDialog = true
                } label: {
                    Label(language.tr("زر الأمان", "Safety"), systemImage: "shield.lefthalf.filled")
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(YabaColors.dangerRed)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(YabaColors.dangerSurface))
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Pending Destination Change & Early End Banners

    @ViewBuilder
    private func pendingDestinationChangeCard(_ change: TripDestinationChangeRecord) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(language.tr("طلب تغيير الوجهة بانتظار موافقة الكابتن", "Destination change awaiting captain"))
                    .font(YabaTypography.labelLargeExtraBold)
                    .foregroundColor(YabaColors.lightWarnFg)
                Spacer()
                Text(language.currency(change.newTotalFareIqd))
                    .font(YabaTypography.labelLargeExtraBold)
                    .yabaTabularNumerals()
                    .foregroundColor(YabaColors.baghdadGreenDeep)
            }

            if let addr = change.dropoff?.addressAr, !addr.isEmpty {
                Text("\(language.tr("الوجهة المطلوبة:", "Requested destination:", "مەبەستی داواکراو:")) \(addr)")
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurface)
            }

            Button {
                Task {
                    try? await sessionStore.apiClient.cancelDestinationChange(tripId: trip.tripId, changeId: change.id)
                    await onRefreshTrip()
                }
            } label: {
                Text(language.tr("إلغاء الطلب", "Cancel request"))
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(YabaColors.dangerRed)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(YabaColors.softGoldSurface))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(YabaColors.softGold, lineWidth: 1))
    }

    @ViewBuilder
    private func earlyEndBanner(status: String) -> some View {
        HStack {
            Text(
                status == "pending_confirm"
                    ? language.tr("طلب إنهاء الرحلة المبكر بانتظار التأكيد", "Early termination awaiting confirmation")
                    : language.tr(
                        "حالة الإنهاء المبكر: \(status)",
                        "Early termination: \(status)",
                        "دۆخی کۆتایی پێشوەختە: \(status)"
                    )
            )
            .font(YabaTypography.labelMediumBold)
            Spacer()
            if status == "pending_confirm" {
                Button(language.tr("تأكيد", "Confirm")) {
                    Task {
                        try? await sessionStore.apiClient.confirmPassengerEarlyTermination(tripId: trip.tripId, confirm: true)
                        await onRefreshTrip()
                    }
                }
                .font(YabaTypography.labelLargeExtraBold)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(YabaColors.softGoldSurface))
    }

    // MARK: - Trip Details & Completed Rating / Breakdown (`TripRatingSheet.kt`)

    @ViewBuilder
    private func tripDetailsCard() -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                YabaPlaceDot(isPickup: true)
                Text(trip.pickup.addressAr)
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurface)
                    .lineLimit(1)
            }

            HStack(spacing: 8) {
                YabaPlaceDot(isPickup: false)
                Text(trip.dropoff.addressAr)
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurface)
                    .lineLimit(1)
            }

            Divider()

            HStack {
                Text(language.tr("الأجرة المتوقعة:", "Fare:"))
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)
                Spacer()
                Text(trip.fareIqd > 0 ? language.currency(trip.fareIqd) : "—")
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(palette.accentText)
                    .yabaTabularNumerals()
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).fill(palette.surfaceVariant))
        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).stroke(palette.outline, lineWidth: 1))
    }

    @ViewBuilder
    private func completedSection() -> some View {
        if trip.dropoffOutcome == "outside_dropoff_pending" {
            VStack(alignment: .leading, spacing: 8) {
                Text(language.tr("هل نزلت بالمكان المطلوب؟", "Did you get dropped off at your destination?"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(palette.onSurface)
                HStack(spacing: 8) {
                    Button {
                        Task {
                            try? await sessionStore.apiClient.dropoffAction(
                                tripId: trip.tripId,
                                action: "confirm",
                                lat: userCoordinate?.latitude,
                                lng: userCoordinate?.longitude
                            )
                            await onRefreshTrip()
                        }
                    } label: {
                        Text(language.tr("تأكيد النزول", "Confirm"))
                            .font(YabaTypography.labelLargeExtraBold)
                            .foregroundColor(YabaColors.pureWhite)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 10).fill(YabaColors.baghdadGreen))
                    }
                    .buttonStyle(.plain)

                    Button {
                        Task {
                            try? await sessionStore.apiClient.dropoffAction(
                                tripId: trip.tripId,
                                action: "report",
                                lat: userCoordinate?.latitude,
                                lng: userCoordinate?.longitude,
                                reason: "نهاية خارج النقطة المتفق عليها"
                            )
                            await onRefreshTrip()
                        }
                    } label: {
                        Text(language.tr("مراجعة", "Report"))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(palette.onSurface)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 10).stroke(palette.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14).fill(palette.warnBg))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(palette.warnBorder, lineWidth: 1))
        }

        // V2 Emerald Success Hero Header (`TripRatingSheet.kt`)
        VStack(spacing: 8) {
            Circle()
                .fill(YabaColors.pureWhite.opacity(0.20))
                .frame(width: 50, height: 50)
                .overlay(
                    Image(systemName: "checkmark")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(YabaColors.pureWhite)
                )

            Text(language.tr("وصلت بالسلامة مع يابة!", "Arrived safely with YABA!", "بە سەلامەتی گەیشتیت لەگەڵ یابە!"))
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(YabaColors.pureWhite)
                .multilineTextAlignment(.center)

            Text(trip.fareIqd > 0 ? language.currency(trip.fareIqd) : "—")
                .font(YabaTypography.headlineMediumExtraBold)
                .yabaTabularNumerals()
                .foregroundColor(YabaColors.pureWhite)

            Text(
                trip.paymentMethod.lowercased() == "wallet"
                    ? language.tr("محفظة يابة", "YABA Wallet", "جزدان یابە")
                    : language.tr("الدفع نقداً", "Cash payment", "پارەدان بە کاش")
            )
            .font(YabaTypography.labelSmallExtraBold)
            .foregroundColor(YabaColors.pureWhite)
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .background(Capsule().fill(YabaColors.pureWhite.opacity(0.16)))
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.authCard, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [YabaColors.baghdadGreen, YabaColors.baghdadGreenDeep],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )

        YabaMiniRouteMapPreview(pickup: trip.pickup, dropoff: trip.dropoff)

        if let breakdown = trip.fareBreakdown, breakdown.hasDestinationChanges {
            TripFareBreakdownCard(breakdown: breakdown)
        } else {
            tripDetailsCard()
        }

        if passengerVipLevel >= 4, let captainId = trip.captain?.captainId {
            Button {
                guard !trustedCaptainAdded, !isAddingTrustedCaptain else { return }
                isAddingTrustedCaptain = true
                Task {
                    defer { isAddingTrustedCaptain = false }
                    do {
                        try await sessionStore.apiClient.addTrustedCaptain(captainId: captainId)
                        trustedCaptainAdded = true
                        actionNotice = language.tr("تمت إضافة الكابتن لقائمة الموثوقين بأولوية 10 ثوانٍ ✓", "Added captain to Trusted Captains (10s dispatch priority) ✓")
                    } catch let apiError as ApiError {
                        actionError = apiError.localizedMessage(for: language)
                    } catch {
                        actionError = ApiError.networkUnavailable.localizedMessage(for: language)
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    if isAddingTrustedCaptain {
                        ProgressView().tint(YabaColors.baghdadGreenDeep)
                    } else {
                        Image(systemName: trustedCaptainAdded ? "checkmark.seal.fill" : "person.crop.circle.badge.checkmark")
                    }
                    Text(trustedCaptainAdded
                         ? language.tr("تمت الإضافة للموثوقين ✓", "Added to Trusted ✓")
                         : language.tr("إضافة للموثوقين", "Add to Trusted Captains"))
                }
                .font(YabaTypography.titleSmallExtraBold)
                .foregroundColor(trustedCaptainAdded ? YabaColors.pureWhite : palette.accentText)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(trustedCaptainAdded ? YabaColors.baghdadGreen : palette.accentBg))
                .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).stroke(palette.outline, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(trustedCaptainAdded || isAddingTrustedCaptain)
        }

        if !trip.ratingSubmitted {
            TripRatingCardView(
                trip: trip,
                onSubmitted: {
                    await onRefreshTrip()
                    onDismissCompleted()
                },
                onSkipLater: onDismissCompleted
            )
        } else {
            Text(language.tr("شكراً لتقييمك! نتمنى لك رحلة سعيدة دائماً.", "Thank you for your rating!"))
                .font(YabaTypography.bodyMediumBold)
                .foregroundColor(palette.accentText)
                .frame(maxWidth: .infinity, alignment: .center)

            YabaPrimaryButton(language.tr("رحلة جديدة", "Book another ride")) {
                onDismissCompleted()
            }
        }

        HStack(spacing: 12) {
            if trip.paymentMethod == "cash" && trip.cashCollectionStatus != "disputed" {
                Button {
                    showCashDisputeSheet = true
                } label: {
                    Text(language.tr("خلاف مالي في الأجرة", "Cash fare dispute"))
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(YabaColors.dangerRed)
                }
            }
            Spacer()
            Button {
                onOpenSupport()
            } label: {
                Text(language.tr("نسيت شي بالسيارة؟ بلّغ", "Lost item? Report"))
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(palette.accentText)
            }
        }
    }

    @ViewBuilder
    private func cancelTripButton() -> some View {
        let isSearching = (trip.stage == .requested)
        Button {
            if isSearching {
                showCancelSearchConfirm = true
            } else {
                showCancelReasonsSheet = true
            }
        } label: {
            HStack(spacing: 8) {
                if isCancellingSearch {
                    ProgressView().tint(YabaColors.dangerRed)
                } else {
                    Image(systemName: "xmark.circle")
                }
                Text(
                    isSearching
                        ? (isCancellingSearch ? language.tr("جاري الإلغاء...", "Cancelling...") : language.tr("إلغاء الطلب", "Cancel request"))
                        : language.tr("إلغاء الرحلة", "Cancel trip")
                )
            }
            .font(YabaTypography.titleSmallExtraBold)
            .foregroundColor(YabaColors.dangerRed)
            .frame(maxWidth: .infinity)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                    .fill(YabaColors.dangerRed.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                    .stroke(YabaColors.dangerRed.opacity(0.45), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isMutating || isCancellingSearch)
    }

    private func cancelSearchingTripNow() async {
        guard !isCancellingSearch else { return }
        actionError = nil
        isCancellingSearch = true
        defer { isCancellingSearch = false }
        do {
            _ = try await sessionStore.apiClient.cancelPassengerTripControlled(
                tripId: trip.tripId,
                reasonCode: "changed_mind",
                reasonNote: nil,
                reasonText: "إلغاء الطلب",
                onlyIfSearching: true
            )
            onTripCleared()
        } catch let apiError as ApiError {
            let code = (apiError.errorCode ?? "").uppercased()
            let status = apiError.statusCode ?? 0
            let isAlreadyFinished = status == 404
                || status == 409
                || code.contains("CANCEL")
                || code.contains("NOT_ACTIVE")
                || code.contains("NOT_FOUND")
                || code.contains("COMPLETED")
                || code.contains("EXPIRED")
                || code.contains("INVALID_TRANSITION")
            if isAlreadyFinished {
                onTripCleared()
            } else if let refreshed = try? await sessionStore.apiClient.fetchTripDetails(tripId: trip.tripId),
                      refreshed.stage.isTerminal {
                onTripCleared()
            } else {
                actionError = apiError.localizedMessage(for: language)
            }
        } catch {
            actionError = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    // MARK: - Helpers

    private func estimatedCaptainEtaMinutes() -> Int? {
        guard let cLat = trip.captain?.lastLocationLat,
              let cLng = trip.captain?.lastLocationLng else {
            return nil
        }
        let dist = GeoMath.distanceMeters(
            lat1: cLat, lng1: cLng,
            lat2: trip.pickup.lat, lng2: trip.pickup.lng
        )
        return max(1, Int(ceil(dist / 450.0)))
    }

    private func loadCaptainAvatarIfAvailable() async {
        guard let path = trip.captain?.photoPath, !path.isEmpty else {
            captainAvatarImage = nil
            return
        }
        if let data = await sessionStore.apiClient.downloadAuthenticatedStorageData(bucket: "captain-documents", objectPath: path),
           let uiImage = UIImage(data: data) {
            captainAvatarImage = uiImage
        }
    }

    private func dialCaptain() async {
        actionError = nil
        do {
            let contact = try await sessionStore.apiClient.fetchActiveTripContact(tripId: trip.tripId)
            guard contact.callAllowed,
                  let phone = contact.phoneNumber?.filter({ $0.isNumber || $0 == "+" }),
                  !phone.isEmpty,
                  let url = URL(string: "tel:\(phone)") else {
                actionError = language.tr("لا يمكن الاتصال بالكابتن حالياً.", "Cannot call captain right now.")
                return
            }
            openURL(url)
        } catch let apiError as ApiError {
            actionError = apiError.localizedMessage(for: language)
        } catch {
            actionError = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private func shareTripSummary() {
        let capName = trip.captain?.fullName ?? language.tr("قيد التعيين", "Pending")
        let carDesc = [trip.captain?.vehicleMakeModel, trip.captain?.plateNumber]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let summary = language.tr(
            "تفاصيل رحلتي في تكسي يابة:\nمن: \(trip.pickup.addressAr)\nإلى: \(trip.dropoff.addressAr)\nالكابتن: \(capName)\nالسيارة: \(carDesc)",
            "My Taxi Yaba ride:\nFrom: \(trip.pickup.addressAr)\nTo: \(trip.dropoff.addressAr)\nCaptain: \(capName)\nVehicle: \(carDesc)",
            "وردەکاری گەشتەکەم لە تەکسی یابە:\nلە: \(trip.pickup.addressAr)\nبۆ: \(trip.dropoff.addressAr)\nکاپتن: \(capName)\nئۆتۆمبێل: \(carDesc)"
        )
        let av = UIActivityViewController(activityItems: [summary], applicationActivities: nil)
        if let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let root = scene.windows.first?.rootViewController {
            root.present(av, animated: true)
        }
    }
}

// MARK: - Iraqi License Plate Badge (`IraqiLicensePlateBadge`)

struct IraqiLicensePlateBadge: View {
    let plateNumber: String?

    var body: some View {
        YabaIraqiPlateGraphic(plateNumber: plateNumber)
    }
}

// MARK: - Trip Rating Sheet Card (`TripRatingSheet.kt`)

struct TripRatingCardView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let trip: ActiveTripSummary
    let onSubmitted: () async -> Void
    let onSkipLater: () -> Void

    @State private var stars: Int = 5
    @State private var selectedTags: Set<String> = []
    @State private var comment: String = ""
    @State private var selectedTip: Int? = nil
    @State private var addFavoriteCaptain: Bool = false
    @State private var isSubmitting = false
    @State private var errorText: String?

    private let complimentPairs: [(key: String, ar: String, en: String, ckb: String)] = [
        ("سيارة نظيفة", "سيارة نظيفة", "Clean car", "ئۆتۆمبێلی پاک"),
        ("التزام بالوقت", "التزام بالوقت", "On time", "پابەندبوون بە کات"),
        ("تعامل راقي", "تعامل راقي", "Polite captain", "مامەڵەی جوان"),
        ("قيادة هادئة", "قيادة هادئة", "Smooth driving", "لێخوڕینی هێمن")
    ]
    private let tips = [1000, 2000, 3000]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(language.tr("كيف كانت رحلتك مع الكابتن؟", "How was your trip with the captain?"))
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(palette.onSurface)

            // 5 Interactive Stars (`HistoricGold` 36pt matching `RatingSummaryStepCard`)
            HStack(spacing: 10) {
                ForEach(1...5, id: \.self) { star in
                    Button {
                        stars = star
                    } label: {
                        Image(systemName: star <= stars ? "star.fill" : "star")
                            .font(.system(size: 34))
                            .foregroundColor(star <= stars ? YabaColors.historicGold : palette.outline)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(language.tr("\(star) من 5", "\(star) of 5", "\(star) لە ٥"))
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)

            // 4 Compliment Chips (`MintSoft` + `BaghdadGreen` stroke when active, `WarmIvory` when inactive)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 115), spacing: 8)], spacing: 8) {
                ForEach(complimentPairs, id: \.key) { item in
                    let active = selectedTags.contains(item.key)
                    Button {
                        if active { selectedTags.remove(item.key) } else { selectedTags.insert(item.key) }
                    } label: {
                        Text(language.tr(item.ar, item.en, item.ckb))
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(active ? YabaColors.baghdadGreen : palette.onSurface)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .frame(maxWidth: .infinity)
                            .background(Capsule().fill(active ? YabaColors.mintSoft : palette.subtleBg))
                            .overlay(Capsule().stroke(active ? YabaColors.baghdadGreen : palette.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }

            YabaTextField(
                title: language.tr("تعليق (اختياري)", "Comment (optional)"),
                placeholder: language.tr("اكتب ملاحظتك هنا...", "Write your note..."),
                text: $comment,
                cornerRadius: YabaMetrics.Radius.smallCard
            )

            VStack(alignment: .leading, spacing: 6) {
                Text(language.tr("إضافة إكرامية للكابتن (اختياري)", "Add a tip (optional)"))
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(palette.onSurfaceVariant)

                HStack(spacing: 8) {
                    ForEach(tips, id: \.self) { tip in
                        let active = selectedTip == tip
                        Button {
                            selectedTip = active ? nil : tip
                        } label: {
                            Text("+\(language.currency(tip))")
                                .font(YabaTypography.labelMediumBold)
                                .yabaTabularNumerals()
                                .foregroundColor(active ? YabaColors.pureWhite : palette.accentText)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 10).fill(active ? YabaColors.turquoise : palette.accentBg))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if stars == 5 {
                Toggle(isOn: $addFavoriteCaptain) {
                    Label(language.tr("إضافة الكابتن إلى المفضلة", "Add captain to favorites"), systemImage: "heart.fill")
                        .font(YabaTypography.bodySmallBold)
                        .foregroundColor(YabaColors.baghdadGreen)
                }
                .tint(YabaColors.baghdadGreen)
            }

            if let errorText {
                Text(errorText)
                    .font(YabaTypography.bodySmallBold)
                    .foregroundColor(YabaColors.dangerRed)
            }

            YabaPrimaryButton(
                language.tr("إرسال التقييم", "Submit rating"),
                isLoading: isSubmitting,
                isEnabled: stars > 0
            ) {
                Task { await submit() }
            }

            Button {
                onSkipLater()
            } label: {
                Text(language.tr("تخطي والعودة للخريطة", "Skip & return to map"))
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(palette.onSurfaceVariant)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            .disabled(isSubmitting)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).stroke(palette.outline, lineWidth: 1))
    }

    private func submit() async {
        guard !isSubmitting else { return }
        errorText = nil
        isSubmitting = true
        defer { isSubmitting = false }
        let trimmed = String(comment.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        do {
            try await sessionStore.apiClient.rateCompletedTrip(
                tripId: trip.tripId,
                stars: stars,
                comment: trimmed.isEmpty ? nil : trimmed,
                tags: Array(selectedTags),
                tipIqd: selectedTip,
                addFavorite: stars == 5 ? addFavoriteCaptain : nil
            )
            await onSubmitted()
        } catch let apiError as ApiError {
            errorText = apiError.localizedMessage(for: language)
        } catch {
            errorText = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }
}

// MARK: - Trip Fare Breakdown Receipt Card (`TripFareBreakdownReceiptCard`)

struct TripFareBreakdownCard: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    let breakdown: TripFareBreakdown

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(language.tr("تفصيل فاتورة الرحلة بعد تغيير الوجهة", "Trip fare breakdown after destination change"))
                .font(YabaTypography.titleSmallExtraBold)
                .foregroundColor(palette.onSurface)

            if !breakdown.segments.isEmpty {
                ForEach(breakdown.segments) { seg in
                    HStack {
                        Text(seg.labelAr)
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)
                        Spacer()
                        Text(language.currency(seg.fareIqd))
                            .font(YabaTypography.labelLargeBold)
                            .yabaTabularNumerals()
                    }
                }
            } else {
                HStack {
                    Text(language.tr("أجرة الطريق المقطوع", "Traveled segment fare"))
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(palette.onSurfaceVariant)
                    Spacer()
                    Text(language.currency(breakdown.traveledFareIqd))
                        .font(YabaTypography.labelLargeBold)
                        .yabaTabularNumerals()
                }
                HStack {
                    Text(language.tr("أجرة المسار الجديد", "New route segment fare"))
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(palette.onSurfaceVariant)
                    Spacer()
                    Text(language.currency(breakdown.newRouteFareIqd))
                        .font(YabaTypography.labelLargeBold)
                        .yabaTabularNumerals()
                }
            }

            Divider()

            HStack {
                Text(language.tr("الإجمالي النهائي", "Final total"))
                    .font(YabaTypography.titleMediumExtraBold)
                Spacer()
                Text(language.currency(breakdown.passengerPaysIqd))
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(palette.accentText)
                    .yabaTabularNumerals()
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).fill(palette.surfaceVariant))
        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).stroke(palette.outline, lineWidth: 1))
    }
}

// MARK: - Controlled Cancel Reasons Sheet (`ActiveTripPanel` & `PassengerEnforcementCatalog`)

private struct ControlledCancelSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let trip: ActiveTripSummary
    let policy: EnforcementPolicyConfig
    let onCancelled: (ControlledCancelResult) -> Void
    let onForceResetLocally: () -> Void

    @State private var selectedCode: String = "changed_mind"
    @State private var noteText: String = ""
    @State private var isSubmitting = false
    @State private var showConfirmAlert = false
    @State private var errorMessage: String?

    var body: some View {
        let isSearching = (trip.stage == .requested)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(
                        isSearching
                            ? language.tr(
                                "أنت الآن في مرحلة البحث عن كابتن — يمكنك إلغاء الطلب مجاناً بدون أي مخالفة.",
                                "You are currently searching for a captain — you can cancel for free with no penalty."
                            )
                            : language.tr(
                                "فترة السماح للإلغاء بدون مخالفة: \(policy.gracePeriodSeconds) ثانية من قبول الطلب.",
                                "Penalty-free grace period: \(policy.gracePeriodSeconds) seconds after acceptance.",
                                "ماوەی ڕێگەپێدراو بۆ هەڵوەشاندنەوە بێ سزا: \(policy.gracePeriodSeconds) چرکە دوای قەبووڵکردن."
                            )
                    )
                    .font(YabaTypography.bodySmallBold)
                    .foregroundColor(isSearching ? YabaColors.baghdadGreenDeep : YabaColors.lightWarnFg)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10).fill(isSearching ? YabaColors.mintSoft : YabaColors.softGoldSurface))

                    ForEach(policy.allowedReasons) { option in
                        let selected = selectedCode == option.code
                        Button {
                            selectedCode = option.code
                            errorMessage = nil
                        } label: {
                            HStack {
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(selected ? YabaColors.turquoise : palette.onSurfaceVariant)
                                Text(option.localizedLabel(for: language))
                                    .font(YabaTypography.bodyMediumBold)
                                    .foregroundColor(palette.onSurface)
                                Spacer()
                                if option.exempt {
                                    Text(language.tr("معفى", "Exempt"))
                                        .font(YabaTypography.labelSmallBold)
                                        .foregroundColor(YabaColors.successGreen)
                                }
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(selected ? palette.accentBg : palette.surface))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(selected ? YabaColors.turquoise : palette.outline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }

                    YabaTextField(
                        title: language.tr("ملاحظة إضافية", "Additional note"),
                        placeholder: language.tr("اكتب توضيحاً للسبب (اختياري)...", "Write an explanation (optional)..."),
                        text: $noteText
                    )

                    if let errorMessage {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(errorMessage)
                                .font(YabaTypography.bodySmallBold)
                                .foregroundColor(YabaColors.dangerRed)

                            Button {
                                onForceResetLocally()
                            } label: {
                                Text(language.tr("العودة للشاشة الرئيسية وتصفير الحالة", "Return home & reset trip"))
                                    .font(YabaTypography.labelLargeBold)
                                    .foregroundColor(YabaColors.baghdadGreen)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 42)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(YabaColors.mintSoft))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    YabaPrimaryButton(
                        language.tr("إلغاء الرحلة", "Cancel trip"),
                        isLoading: isSubmitting,
                        backgroundColor: YabaColors.dangerRed
                    ) {
                        let chosen = policy.allowedReasons.first { $0.code == selectedCode }
                        let trimmedNote = String(noteText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(250))
                        if chosen?.requiresNote == true && trimmedNote.count < 3 {
                            errorMessage = language.tr("يرجى كتابة السبب (3 أحرف على الأقل).", "Please write a reason (at least 3 characters).")
                            return
                        }
                        errorMessage = nil
                        showConfirmAlert = true
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("سبب إلغاء الرحلة", "Trip cancellation reason"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
            .alert(language.tr("تأكيد إلغاء الرحلة", "Confirm trip cancellation"), isPresented: $showConfirmAlert) {
                Button(language.tr("تراجع", "Back"), role: .cancel) {}
                Button(language.tr("نعم، إلغاء الرحلة", "Yes, cancel ride"), role: .destructive) {
                    Task { await confirmCancel() }
                }
            } message: {
                Text(
                    isSearching
                        ? language.tr(
                            "هل أنت متأكد من إلغاء البحث عن كابتن والعودة للشاشة الرئيسية؟",
                            "Cancel searching for a captain and return to home?"
                        )
                        : language.tr(
                            "هل أنت متأكد من رغبتك بإلغاء هذا المشوار؟ سيتم مسح المسار والعودة للشاشة الرئيسية.",
                            "Are you sure you want to cancel this trip? The route will be cleared."
                        )
                )
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func confirmCancel() async {
        guard !isSubmitting else { return }
        let chosen = policy.allowedReasons.first { $0.code == selectedCode }
        let trimmedNote = String(noteText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(250))
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }

        do {
            let result = try await sessionStore.apiClient.cancelPassengerTripControlled(
                tripId: trip.tripId,
                reasonCode: selectedCode,
                reasonNote: trimmedNote.isEmpty ? nil : trimmedNote,
                reasonText: chosen?.labelAr ?? selectedCode,
                onlyIfSearching: trip.stage == .requested
            )
            onCancelled(result)
        } catch let apiError as ApiError {
            let code = (apiError.errorCode ?? "").uppercased()
            let status = apiError.statusCode ?? 0
            let isAlreadyFinished = status == 404
                || status == 409
                || code.contains("CANCEL")
                || code.contains("NOT_ACTIVE")
                || code.contains("NOT_FOUND")
                || code.contains("COMPLETED")
                || code.contains("EXPIRED")
                || code.contains("INVALID_TRANSITION")
            if isAlreadyFinished {
                onForceResetLocally()
            } else if let refreshed = try? await sessionStore.apiClient.fetchTripDetails(tripId: trip.tripId),
                      refreshed.stage.isTerminal {
                onForceResetLocally()
            } else {
                errorMessage = apiError.localizedMessage(for: language)
            }
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }
}

// MARK: - Edit Pickup Spot Sheet (`update_pickup_spot` + `list_nearby_venue_gates`)

private struct EditPickupSpotSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let trip: ActiveTripSummary
    let userCoordinate: CLLocationCoordinate2D?
    let onUpdated: () async -> Void

    @State private var gates: [VenueGateItem] = []
    @State private var gateLabel: String = ""
    @State private var landmarkNote: String = ""
    @State private var selectedGateId: String?
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !gates.isEmpty {
                        Text(language.tr("بوابات قريبة:", "Nearby gates:"))
                            .font(YabaTypography.titleSmallExtraBold)

                        ForEach(gates) { gate in
                            Button {
                                selectedGateId = gate.id
                                gateLabel = gate.gateLabelAr
                            } label: {
                                HStack {
                                    Text("\(gate.venueNameAr) · \(gate.gateLabelAr)")
                                        .font(YabaTypography.bodyMediumBold)
                                    Spacer()
                                    if selectedGateId == gate.id {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(YabaColors.turquoise)
                                    }
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(palette.surface))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    YabaTextField(
                        title: language.tr("اسم البوابة / المدخل", "Gate / Entrance name"),
                        placeholder: language.tr("مثال: البوابة الرئيسية", "e.g. Main Gate"),
                        text: $gateLabel
                    )
                    YabaTextField(
                        title: language.tr("نقطة دالة للكابتن", "Landmark for captain"),
                        placeholder: language.tr("مثال: مقابل مدخل المول", "e.g. Opposite mall entrance"),
                        text: $landmarkNote
                    )

                    if let errorMessage {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                    }

                    YabaPrimaryButton(language.tr("حفظ نقطة الصعود", "Save pickup spot"), isLoading: isSaving) {
                        Task { await save() }
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("تعديل نقطة الصعود", "Edit pickup spot"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
            .task {
                let lat = userCoordinate?.latitude ?? trip.pickup.lat
                let lng = userCoordinate?.longitude ?? trip.pickup.lng
                gates = (try? await sessionStore.apiClient.fetchNearbyVenueGates(lat: lat, lng: lng)) ?? []
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func save() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        let targetPoint = userCoordinate.map {
            LatLngPoint(lat: $0.latitude, lng: $0.longitude, addressAr: trip.pickup.addressAr, addressEn: trip.pickup.addressEn)
        } ?? trip.pickup
        do {
            try await sessionStore.apiClient.updatePickupSpot(
                tripId: trip.tripId,
                point: targetPoint,
                gateLabel: gateLabel.isEmpty ? nil : gateLabel,
                landmarkNote: landmarkNote.isEmpty ? nil : landmarkNote,
                venueGateId: selectedGateId
            )
            await onUpdated()
            dismiss()
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }
}

// MARK: - Cash Dispute Sheet (`dispute_cash`)

private struct CashDisputeSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let tripId: String
    let onSubmitted: () -> Void

    @State private var reason = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                YabaTextField(
                    title: language.tr("تفاصيل الخلاف المالي", "Cash dispute details"),
                    placeholder: language.tr("اذكر المبلغ المدفوع وسبب الخلاف...", "Specify amount paid and reason..."),
                    text: $reason
                )

                if let errorMessage {
                    Text(errorMessage)
                        .font(YabaTypography.bodySmallBold)
                        .foregroundColor(YabaColors.dangerRed)
                }

                YabaPrimaryButton(
                    language.tr("إرسال البلاغ", "Submit report"),
                    isLoading: isSubmitting,
                    isEnabled: reason.trimmingCharacters(in: .whitespacesAndNewlines).count >= 4
                ) {
                    Task {
                        guard !isSubmitting else { return }
                        isSubmitting = true
                        defer { isSubmitting = false }
                        do {
                            _ = try await sessionStore.apiClient.reportCashDispute(tripId: tripId, reason: reason)
                            onSubmitted()
                            dismiss()
                        } catch let apiError as ApiError {
                            errorMessage = apiError.localizedMessage(for: language)
                        } catch {
                            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
                        }
                    }
                }
                Spacer()
            }
            .padding(YabaMetrics.Spacing.lg)
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("خلاف مالي في الأجرة", "Cash fare dispute"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}

private struct SearchingGradualProgressLine: View {
    let startedAt: Date
    private let cycleDurationSeconds: TimeInterval = 1.8

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let elapsed = max(0.0, context.date.timeIntervalSince(startedAt))
            let t = elapsed.truncatingRemainder(dividingBy: cycleDurationSeconds) / cycleDurationSeconds
            // Smooth ease-in-out slide across the bar
            let eased = 0.5 - 0.5 * cos(t * .pi * 2.0)

            GeometryReader { geo in
                let totalWidth = max(0, geo.size.width)
                let segmentWidth = max(44, totalWidth * 0.34)
                let travel = max(0, totalWidth - segmentWidth)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(YabaColors.turquoise.opacity(0.14))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    HStack(spacing: 0) {
                        Color.clear
                            .frame(width: travel * eased, height: 4)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [
                                        YabaColors.turquoise.opacity(0.65),
                                        YabaColors.turquoise,
                                        YabaColors.turquoise.opacity(0.65)
                                    ],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: segmentWidth, height: 4)
                        Spacer(minLength: 0)
                    }
                }
                .clipped()
            }
            .frame(maxWidth: .infinity)
            .frame(height: 4)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 4)
    }
}

private struct SearchingTimerCardView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language

    let tripId: String
    let searchStartedAt: Date
    let onAppearReset: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let elapsedSeconds = max(0, Int(context.date.timeIntervalSince(searchStartedAt)))
            let timerString = String(format: "%02d:%02d", elapsedSeconds / 60, elapsedSeconds % 60)

            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Text(
                        language.tr(
                            "جاري البحث عن كابتن قريب...",
                            "Searching for a nearby captain...",
                            "گەڕان بەدوای کاپتنی نزیکدا..."
                        )
                    )
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(palette.onSurface)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Text(timerString)
                        .font(YabaTypography.labelMediumExtraBold)
                        .yabaTabularNumerals()
                        .foregroundColor(palette.accentText)
                        .fixedSize()
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(palette.accentBg))
                        .overlay(Capsule().stroke(palette.accentBorder.opacity(0.35), lineWidth: 1))
                        .environment(\.layoutDirection, .leftToRight)
                }

                SearchingGradualProgressLine(startedAt: searchStartedAt)
            }
        }
        .onAppear(perform: onAppearReset)
    }
}

private struct ArrivedFreeWaitBannerView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language

    let arrivedDate: Date
    let freeWaitingMinutes: Int

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let elapsed = max(0, Int(context.date.timeIntervalSince(arrivedDate)))
            let freeSeconds = max(1, freeWaitingMinutes) * 60
            let remaining = freeSeconds - elapsed
            let isOvertime = remaining < 0
            let displaySeconds = abs(remaining)
            let mm = displaySeconds / 60
            let ss = displaySeconds % 60
            let formatted = String(format: "%02d:%02d", mm, ss)

            HStack(spacing: 8) {
                Image(systemName: "timer")
                    .foregroundColor(isOvertime ? YabaColors.dangerRed : YabaColors.baghdadGreenDeep)
                Text(
                    isOvertime
                        ? language.tr("انتهى الانتظار المجاني · وقت إضافي", "Free wait ended · Overtime")
                        : language.tr("وقت الانتظار المجاني المتبقي", "Free waiting time remaining")
                )
                .font(YabaTypography.labelMediumBold)
                .foregroundColor(isOvertime ? YabaColors.dangerRed : palette.onSurface)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

                Text(formatted)
                    .font(YabaTypography.titleSmallExtraBold)
                    .yabaTabularNumerals()
                    .foregroundColor(isOvertime ? YabaColors.dangerRed : YabaColors.baghdadGreenDeep)
                    .fixedSize()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard, style: .continuous)
                    .fill(isOvertime ? YabaColors.dangerSurface : YabaColors.softGoldSurface)
            )
        }
    }
}
