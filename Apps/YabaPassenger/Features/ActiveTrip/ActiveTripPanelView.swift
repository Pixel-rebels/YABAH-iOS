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
    let onRefreshTrip: () async -> Void
    let onTripCleared: () -> Void
    let onOpenSupport: () -> Void
    let onDismissCompleted: () -> Void

    @State private var showCancelReasonsSheet = false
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
    @State private var searchPulse = false
    @State private var searchStartedAt = Date()
    @State private var searchStartedTripId: String = ""
    @State private var arrivedFallbackAt = Date()
    @State private var arrivedFallbackTripId: String = ""

    var body: some View {
        let isArabic = language.isRTL

        VStack(alignment: .leading, spacing: 12) {
            headerRow(isArabic: isArabic)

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
                searchingSection(isArabic: isArabic)
            case .accepted:
                stageTimeline(activeIndex: 2, isArabic: isArabic)
                standardCaptainCard(isArabic: isArabic)
                communicationRow(isArabic: isArabic)
                if trip.meetingInfo?.pickupSpotLocked != true {
                    Button {
                        showEditPickupSheet = true
                    } label: {
                        Label(
                            isArabic ? "تعديل نقطة الصعود" : "Edit pickup spot",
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
                tripDetailsCard(isArabic: isArabic)
                familyShareStripButton(isArabic: isArabic)
                cancelTripButton(isArabic: isArabic)

            case .arrived:
                stageTimeline(activeIndex: 3, isArabic: isArabic)
                arrivedHeroCaptainCard(isArabic: isArabic)
                arrivedWaitingBanner(isArabic: isArabic)
                communicationRow(isArabic: isArabic)
                familyShareStripButton(isArabic: isArabic)

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showArrivedDetails.toggle()
                    }
                } label: {
                    HStack {
                        Text(isArabic ? "تفاصيل الرحلة والأجرة" : "Trip & fare details")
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
                    tripDetailsCard(isArabic: isArabic)
                }
                cancelTripButton(isArabic: isArabic)

            case .inProgress:
                stageTimeline(activeIndex: 4, isArabic: isArabic)
                standardCaptainCard(isArabic: isArabic)

                if let pendingChange = trip.pendingDestinationChange, pendingChange.status.lowercased() == "pending" {
                    pendingDestinationChangeCard(pendingChange, isArabic: isArabic)
                }

                if let earlyStatus = trip.earlyEndStatus, !earlyStatus.isEmpty {
                    earlyEndBanner(status: earlyStatus, isArabic: isArabic)
                }

                // DEV Belongings reminder card (`TripBelongingsReminderCard`)
                HStack(spacing: 8) {
                    Image(systemName: "bag.fill")
                        .foregroundColor(YabaColors.softGoldDark)
                    Text(isArabic ? "تذكّر أغراضك الشخصية (الموبايل والمحفظة) قبل النزول من السيارة." : "Remember your phone and wallet before leaving the car.")
                        .font(YabaTypography.bodySmallBold)
                        .foregroundColor(YabaColors.lightWarnFg)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 12).fill(YabaColors.softGoldSurface))

                tripDetailsCard(isArabic: isArabic)

                // Destination change («غيّر وجهتي») + More Actions («المزيد»)
                HStack(spacing: 10) {
                    Button {
                        showDestinationChange = true
                    } label: {
                        Label(isArabic ? "غيّر وجهتي" : "Change destination", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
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
                        Label(isArabic ? "المزيد" : "More", systemImage: "ellipsis.circle.fill")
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
                    roundTripTurnaroundBanner(isArabic: isArabic)
                    if sessionStore.config.environment == .dev {
                        Button {
                            showConvertOneWayConfirm = true
                        } label: {
                            Label(
                                isArabic ? "إنهاء الرحلة كذهاب فقط" : "End as one-way trip",
                                systemImage: "arrow.uturn.left.circle"
                            )
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(YabaColors.historicGold)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(YabaColors.sandBeigeLight))
                        }
                        .buttonStyle(.plain)
                    }
                }
                familyShareStripButton(isArabic: isArabic)
                inTripQuickChatCard(isArabic: isArabic)

            case .completed:
                completedSection(isArabic: isArabic)

            case .cancelled, .noDriver:
                Text(trip.stage.localizedTitle(isArabic: isArabic))
                    .font(YabaTypography.titleSmall)
                    .foregroundColor(YabaColors.dangerRed)
                YabaPrimaryButton(isArabic ? "حجز رحلة جديدة" : "Book new ride") {
                    onTripCleared()
                }
            }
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
                        actionNotice = "تم إلغاء الرحلة مع تسجيل مخالفة."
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
        .alert(isArabic ? "تحويل الرحلة إلى ذهاب فقط؟" : "Convert to one-way trip?", isPresented: $showConvertOneWayConfirm) {
            Button(isArabic ? "إلغاء" : "Cancel", role: .cancel) {}
            Button(isArabic ? "تأكيد الإنهاء كذهاب فقط" : "Convert now", role: .destructive) {
                Task {
                    isMutating = true
                    _ = try? await sessionStore.apiClient.convertRoundTripToOneWay(tripId: trip.tripId)
                    isMutating = false
                    await onRefreshTrip()
                }
            }
        } message: {
            Text(isArabic ? "سيتم احتساب أجرة الذهاب ووقت الانتظار الإضافي فقط بدون طريق العودة." : "Only outbound fare and extra waiting time will be charged.")
        }
        .sheet(isPresented: $showCashDisputeSheet) {
            CashDisputeSheet(tripId: trip.tripId) {
                Task { await onRefreshTrip() }
            }
            .environmentObject(sessionStore)
        }
        .confirmationDialog(isArabic ? "خيارات الرحلة" : "Trip options", isPresented: $showMoreActions, titleVisibility: .visible) {
            Button(isArabic ? "طلب إنهاء الرحلة عند الوقفة" : "Request early end at stop") {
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
            Button(isArabic ? "مشاركة الرحلة / زر الأمان" : "Share ride / Safety") {
                showSafetyDialog = true
            }
            if sessionStore.config.environment == .dev {
                Button(isArabic ? "طوارئ SOS (إنهاء فوري)" : "Emergency SOS", role: .destructive) {
                    showEmergencyConfirm = true
                }
            }
            Button(isArabic ? "إلغاء" : "Cancel", role: .cancel) {}
        }
        .alert(isArabic ? "مركز الأمان ومشاركة الرحلة" : "Safety & Ride Sharing", isPresented: $showSafetyDialog) {
            Button(isArabic ? "اتصال بالطوارئ (104)" : "Call Police (104)", role: .destructive) {
                if let url = URL(string: "tel:104") { openURL(url) }
            }
            Button(isArabic ? "مشاركة تفاصيل الرحلة" : "Share trip details") {
                shareTripSummary(isArabic: isArabic)
            }
            Button(isArabic ? "إغلاق" : "Close", role: .cancel) {}
        } message: {
            Text("الرحلة رقم \(String(trip.tripId.prefix(8))) • الكابتن: \(trip.captain?.fullName ?? "كابتن يابه") • لوحة: \(trip.captain?.plateNumber ?? "—")")
        }
        .alert(isArabic ? "تأكيد طوارئ SOS" : "Confirm Emergency SOS", isPresented: $showEmergencyConfirm) {
            Button(isArabic ? "تأكيد الإنهاء الفوري" : "Terminate now", role: .destructive) {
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
            Button(isArabic ? "إلغاء" : "Cancel", role: .cancel) {}
        } message: {
            Text("سيتم إنهاء الرحلة فوراً وإشعار فريق الدعم والـ SOS بموقعك.")
        }
    }

    // MARK: - Header & Timeline

    @ViewBuilder
    private func familyShareStripButton(isArabic: Bool) -> some View {
        Button {
            showFamilyShareSheet = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "figure.2.and.child.holdinghands")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(YabaColors.baghdadGreen)
                VStack(alignment: .leading, spacing: 1) {
                    Text(isArabic ? "مشاركة الرحلة المباشرة مع العائلة" : "Share live ride with family")
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.onSurface)
                    Text(isArabic ? "أرسل رمز متابعة مؤقت لأفراد عائلتك" : "Send a temporary live tracking code")
                        .font(YabaTypography.labelSmall)
                        .foregroundColor(palette.onSurfaceVariant)
                }
                Spacer()
                Image(systemName: isArabic ? "chevron.left" : "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(palette.onSurfaceVariant)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(palette.accentBg))
            .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).stroke(YabaColors.baghdadGreen.opacity(0.25), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func roundTripTurnaroundBanner(isArabic: Bool) -> some View {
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
                        ? (isArabic ? "انتظار إضافي: +\(extraMins) دقيقة (\(extraFee) د.ع)" : "Overtime wait: +\(extraMins) min (\(extraFee) IQD)")
                        : (isArabic ? "رحلة ذهاب وإياب • \(freeMins) دقائق انتظار مجانية" : "Round-trip • \(freeMins) min free waiting")
                )
                .font(YabaTypography.labelLargeBold)
                .foregroundColor(extraMins > 0 ? YabaColors.dangerRed : palette.onSurface)
                Text(isArabic ? "250 د.ع لكل 3 دقائق بعد الانتظار المجاني" : "250 IQD per 3 min after free wait")
                    .font(YabaTypography.labelSmall)
                    .foregroundColor(palette.onSurfaceVariant)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(extraMins > 0 ? YabaColors.dangerSurface : YabaColors.mintSoft))
    }

    @ViewBuilder
    private func headerRow(isArabic: Bool) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(trip.stage.localizedTitle(isArabic: isArabic))
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(palette.onSurface)

                if trip.stage == .requested {
                    Text(isArabic ? "نبحث عن أقرب كابتن لك في المنطقة..." : "Searching for the closest captain near you...")
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(palette.onSurfaceVariant)
                }
            }

            Spacer()

            HStack(spacing: 6) {
                if trip.stage == .accepted, let etaMin = estimatedCaptainEtaMinutes() {
                    Text("\(etaMin) د")
                        .font(YabaTypography.labelLargeExtraBold)
                        .yabaTabularNumerals()
                        .foregroundColor(YabaColors.pureWhite)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 10).fill(YabaColors.successGreen))
                }

                Text(isArabic ? "مباشر" : "Live")
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(palette.accentText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentBg))
            }
        }
    }

    @ViewBuilder
    private func stageTimeline(activeIndex: Int, isArabic: Bool) -> some View {
        let steps = isArabic
            ? ["طلب", "قبول", "وصول", "الرحلة"]
            : ["Request", "Accept", "Arrived", "Trip"]

        HStack(spacing: 4) {
            ForEach(Array(steps.enumerated()), id: \.offset) { idx, label in
                let stepNum = idx + 1
                let done = stepNum <= activeIndex
                VStack(spacing: 4) {
                    Capsule()
                        .fill(done ? YabaColors.turquoise : palette.outline)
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
    private func searchingSection(isArabic: Bool) -> some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let elapsedSeconds = max(0, Int(context.date.timeIntervalSince(searchStartedAt)))
            let waitingHeadline: String = {
                if let count = trip.availableCaptainsCount, count > 0 {
                    return isArabic
                        ? "يتم إرسال طلبك الآن إلى \(count) كباتن متاحين بالقرب منك…"
                        : "Dispatching your ride to \(count) nearby captains…"
                } else if elapsedSeconds < 45 {
                    return isArabic
                        ? "نبحث عن أقرب كابتن متاح لنقطة انطلاقك الآن…"
                        : "Finding the nearest available captain to your pickup…"
                } else {
                    return isArabic
                        ? "البحث مستمر — بعض المناطق مزدحمة الآن"
                        : "Still searching — nearby demand is high"
                }
            }()

            VStack(alignment: .leading, spacing: 12) {
                // Step 5 Header Row (`SearchingCaptainStepCard` vc23): Title + SandBeigeLight Fare Pill
                HStack(spacing: 8) {
                    Text(isArabic ? "جاري البحث عن كابتن قريب" : "Searching for a nearby captain")
                        .font(YabaTypography.titleMediumExtraBold)
                        .foregroundColor(palette.onSurface)
                        .lineLimit(1)

                    Spacer(minLength: 4)

                    Text("\(trip.fareIqd) \(isArabic ? "د.ع" : "IQD")")
                        .font(YabaTypography.labelMediumExtraBold)
                        .yabaTabularNumerals()
                        .foregroundColor(YabaColors.baghdadGreenDeep)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(YabaColors.sandBeigeLight))
                        .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                }

                HStack(spacing: 8) {
                    Text(waitingHeadline)
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(palette.onSurfaceVariant)

                    Spacer(minLength: 4)

                    Text(String(format: "%02d:%02d", elapsedSeconds / 60, elapsedSeconds % 60))
                        .font(YabaTypography.labelSmallBold)
                        .yabaTabularNumerals()
                        .foregroundColor(YabaColors.baghdadGreen)
                }
            }
        }
        .onAppear {
            if searchStartedTripId != trip.tripId {
                searchStartedTripId = trip.tripId
                searchStartedAt = Date()
            }
            searchPulse = true
        }
        .onChange(of: trip.tripId) { newId in
            if searchStartedTripId != newId {
                searchStartedTripId = newId
                searchStartedAt = Date()
            }
        }

        ProgressView()
            .progressViewStyle(.linear)
            .tint(YabaColors.baghdadGreen)
            .frame(height: 6)
            .background(Capsule().fill(YabaColors.mintSoft))
            .clipShape(Capsule())

        // Pixel-aligned Pickup -> Dropoff Summary Strip (`SearchingCaptainStepCard` vc23)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Circle()
                    .fill(YabaColors.mintSoft)
                    .frame(width: 22, height: 22)
                    .overlay(
                        Circle()
                            .fill(YabaColors.pureWhite)
                            .frame(width: 11, height: 11)
                            .overlay(
                                Circle()
                                    .fill(YabaColors.baghdadGreen)
                                    .frame(width: 7, height: 7)
                            )
                    )

                Text(trip.pickup.addressAr.isEmpty ? trip.pickup.addressEn : trip.pickup.addressAr)
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(palette.onSurface)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }

            Divider()
                .background(palette.outline)
                .padding(.leading, 32)

            HStack(spacing: 10) {
                Circle()
                    .fill(YabaColors.sandBeigeLight)
                    .frame(width: 22, height: 22)
                    .overlay(
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(YabaColors.historicGold)
                    )

                Text(trip.dropoff.addressAr.isEmpty ? trip.dropoff.addressEn : trip.dropoff.addressAr)
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(YabaColors.baghdadGreen)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.surfaceVariant))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(palette.outline, lineWidth: 1))

        // Stay inside / background notification notice (`searching_stay_inside_yaba_notice`)
        HStack(spacing: 8) {
            Image(systemName: "bell.badge.fill")
                .foregroundColor(YabaColors.softGoldDark)
            Text(
                isArabic
                    ? "يستمر البحث بالخلفية وسيصلك إشعار فوري بمجرد قبول أقرب كابتن."
                    : "Search continues in the background; you will be notified once a captain accepts."
            )
            .font(YabaTypography.bodySmall)
            .foregroundColor(YabaColors.lightWarnFg)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(YabaColors.softGoldSurface))

        cancelTripButton(isArabic: isArabic)
    }

    // MARK: - Standard Captain Card (`accepted` / `inProgress`)

    @ViewBuilder
    private func standardCaptainCard(isArabic: Bool) -> some View {
        let captain = trip.captain
        let tierLabel = displayVehicleClassName(isArabic: isArabic, captain: captain)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                captainAvatarView(captain: captain, ringColor: YabaColors.turquoise)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(captain?.fullName ?? (isArabic ? "كابتن يابه" : "Yaba Captain"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(palette.onSurface)
                            .lineLimit(1)

                        Text(tierLabel)
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(YabaColors.baghdadGreenDeep)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(YabaColors.sandBeigeLight))
                            .overlay(Capsule().stroke(palette.outline, lineWidth: 0.8))

                        if let captain, captain.rating > 0 {
                            Text(String(format: "★ %.1f", captain.rating))
                                .font(YabaTypography.labelSmallExtraBold)
                                .yabaTabularNumerals()
                                .foregroundColor(YabaColors.softGoldDark)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(YabaColors.softGoldSurface))
                        }
                    }

                    let vehicleLine = [captain?.vehicleMakeModel, captain?.vehicleColorAr]
                        .compactMap { $0 }
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    if !vehicleLine.isEmpty {
                        Text(vehicleLine)
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)
                    }

                    if let captain {
                        Text(
                            captain.isLocationStale
                                ? (isArabic ? "آخر موقع معروف للكابتن" : "Last known captain location")
                                : (isArabic ? "موقع الكابتن محدّث على الخريطة" : "Captain location live on map")
                        )
                        .font(YabaTypography.labelSmall)
                        .foregroundColor(captain.isLocationStale ? YabaColors.warningAmber : YabaColors.successGreen)
                    }
                }

                Spacer()

                IraqiLicensePlateBadge(plateNumber: captain?.plateNumber)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).fill(palette.surfaceVariant))
        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).stroke(palette.outline, lineWidth: 1))
    }

    // MARK: - Deep Baghdad Green Arrival Hero Card (`arrived` in `ActiveTripPanel.kt`)

    @ViewBuilder
    private func arrivedHeroCaptainCard(isArabic: Bool) -> some View {
        let captain = trip.captain
        let tierLabel = displayVehicleClassName(isArabic: isArabic, captain: captain)
        VStack(alignment: .leading, spacing: 10) {
            // Sand Beige arrival banner (`captain_arrived_banner`)
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundColor(YabaColors.baghdadGreenDeep)
                Text(
                    trip.meetingInfo?.meetingBannerAr
                        ?? (isArabic ? "الكابتن وصل لنقطة الصعود وينتظرك بالخارج" : "Captain has arrived at your pickup point")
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
                        Text(captain?.fullName ?? (isArabic ? "كابتن يابه" : "Yaba Captain"))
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
                            Text("اللون: \(color)")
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

                IraqiLicensePlateBadge(plateNumber: captain?.plateNumber)
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                .fill(YabaColors.baghdadGreenDeep)
        )
    }

    @ViewBuilder
    private func arrivedWaitingBanner(isArabic: Bool) -> some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let arrivedDate = trip.arrivedAtIso.flatMap(YabaDateParser.parseISO8601) ?? arrivedFallbackAt
            let elapsed = max(0, Int(context.date.timeIntervalSince(arrivedDate)))
            let freeSeconds = max(1, trip.freeWaitingMinutes) * 60
            let remaining = freeSeconds - elapsed
            let isOvertime = remaining < 0
            let displaySeconds = abs(remaining)
            let mm = displaySeconds / 60
            let ss = displaySeconds % 60
            let formatted = String(format: "%02d:%02d", mm, ss)

            HStack {
                Image(systemName: "timer")
                    .foregroundColor(isOvertime ? YabaColors.dangerRed : YabaColors.baghdadGreenDeep)
                Text(
                    isOvertime
                        ? (isArabic ? "انتهى الانتظار المجاني · وقت إضافي" : "Free wait ended · Overtime")
                        : (isArabic ? "وقت الانتظار المجاني المتبقي" : "Free waiting time remaining")
                )
                .font(YabaTypography.labelMediumBold)
                .foregroundColor(isOvertime ? YabaColors.dangerRed : palette.onSurface)

                Spacer()

                Text(formatted)
                    .font(YabaTypography.titleSmallExtraBold)
                    .yabaTabularNumerals()
                    .foregroundColor(isOvertime ? YabaColors.dangerRed : YabaColors.baghdadGreenDeep)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard, style: .continuous)
                    .fill(isOvertime ? YabaColors.dangerSurface : YabaColors.softGoldSurface)
            )
        }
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

    private func displayVehicleClassName(isArabic: Bool, captain: AssignedCaptainSummary?) -> String {
        if let tier = captain?.tierNameAr?.trimmingCharacters(in: .whitespacesAndNewlines), !tier.isEmpty {
            return tier
        }
        switch trip.vehicleClass.lowercased() {
        case "economy": return isArabic ? "توفير" : "Economy"
        case "taxi": return isArabic ? "تكسي" : "Taxi"
        case "comfort", "plus": return isArabic ? "بلس" : "Plus"
        case "family", "super": return isArabic ? "سوبر" : "Super"
        default: return trip.vehicleClass
        }
    }

    // MARK: - Communication & Quick Chat

    @ViewBuilder
    private func communicationRow(isArabic: Bool) -> some View {
        HStack(spacing: 8) {
            Button {
                showTripChat = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "bubble.left.and.bubble.right.fill")
                    Text(isArabic ? "مراسلة" : "Message")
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
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous).fill(YabaColors.turquoise))
            }
            .buttonStyle(.plain)

            Button {
                Task { await dialCaptain() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "phone.fill")
                        .foregroundColor(YabaColors.turquoiseDeep)
                    Text(isArabic ? "اتصال" : "Call")
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(palette.onSurface)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous).stroke(YabaColors.turquoise, lineWidth: 1.2))
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func inTripQuickChatCard(isArabic: Bool) -> some View {
        let chips = ["أني بالباب", "دقيقتين وأطلع", "وين وصلت كابتن؟"]
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(chips, id: \.self) { chip in
                        Button {
                            Task {
                                _ = try? await sessionStore.apiClient.sendTripMessage(tripId: trip.tripId, body: chip)
                                actionNotice = "تم إرسال: \(chip)"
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
                    Label(isArabic ? "فتح المحادثة الكاملة" : "Open full chat", systemImage: "message.fill")
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.accentText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)

                Button {
                    showSafetyDialog = true
                } label: {
                    Label(isArabic ? "زر الأمان" : "Safety", systemImage: "shield.lefthalf.filled")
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
    private func pendingDestinationChangeCard(_ change: TripDestinationChangeRecord, isArabic: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(isArabic ? "طلب تغيير الوجهة بانتظار موافقة الكابتن" : "Destination change awaiting captain")
                    .font(YabaTypography.labelLargeExtraBold)
                    .foregroundColor(YabaColors.lightWarnFg)
                Spacer()
                Text("\(change.newTotalFareIqd) د.ع")
                    .font(YabaTypography.labelLargeExtraBold)
                    .yabaTabularNumerals()
                    .foregroundColor(YabaColors.baghdadGreenDeep)
            }

            if let addr = change.dropoff?.addressAr, !addr.isEmpty {
                Text("الوجهة المطلوبة: \(addr)")
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurface)
            }

            Button {
                Task {
                    try? await sessionStore.apiClient.cancelDestinationChange(tripId: trip.tripId, changeId: change.id)
                    await onRefreshTrip()
                }
            } label: {
                Text(isArabic ? "إلغاء الطلب" : "Cancel request")
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(YabaColors.dangerRed)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(YabaColors.softGoldSurface))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(YabaColors.softGold, lineWidth: 1))
    }

    @ViewBuilder
    private func earlyEndBanner(status: String, isArabic: Bool) -> some View {
        HStack {
            Text(
                status == "pending_confirm"
                    ? (isArabic ? "طلب إنهاء الرحلة المبكر بانتظار التأكيد" : "Early termination awaiting confirmation")
                    : (isArabic ? "حالة الإنهاء المبكر: \(status)" : "Early termination: \(status)")
            )
            .font(YabaTypography.labelMediumBold)
            Spacer()
            if status == "pending_confirm" {
                Button(isArabic ? "تأكيد" : "Confirm") {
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
    private func tripDetailsCard(isArabic: Bool) -> some View {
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
                Text(isArabic ? "الأجرة المتوقعة:" : "Fare:")
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)
                Spacer()
                Text(trip.fareIqd > 0 ? "\(trip.fareIqd) د.ع" : "—")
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
    private func completedSection(isArabic: Bool) -> some View {
        if trip.dropoffOutcome == "outside_dropoff_pending" {
            VStack(alignment: .leading, spacing: 8) {
                Text(isArabic ? "الكابتن أنهى الرحلة خارج نطاق الوجهة المحددة" : "Trip ended outside dropoff zone")
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(YabaColors.lightWarnFg)
                HStack(spacing: 8) {
                    Button(isArabic ? "تأكيد النزول الصحيح" : "Confirm dropoff") {
                        Task {
                            try? await sessionStore.apiClient.dropoffAction(
                                tripId: trip.tripId,
                                action: "confirm",
                                lat: userCoordinate?.latitude,
                                lng: userCoordinate?.longitude
                            )
                            await onRefreshTrip()
                        }
                    }
                    .font(YabaTypography.labelLargeBold)
                    Button(isArabic ? "الإبلاغ عن مشكلة" : "Report issue") {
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
                    }
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(YabaColors.dangerRed)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(YabaColors.softGoldSurface))
        }

        if let breakdown = trip.fareBreakdown, breakdown.hasDestinationChanges {
            TripFareBreakdownCard(breakdown: breakdown)
        } else {
            tripDetailsCard(isArabic: isArabic)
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
            Text(isArabic ? "شكراً، تم إرسال تقييمك لهذه الرحلة." : "Thanks! Your rating has been submitted.")
                .font(YabaTypography.titleSmallBold)
                .foregroundColor(YabaColors.successGreen)

            YabaPrimaryButton(isArabic ? "حجز رحلة جديدة" : "Book another ride") {
                onDismissCompleted()
            }
        }

        HStack(spacing: 12) {
            if trip.paymentMethod == "cash" && trip.cashCollectionStatus != "disputed" {
                Button {
                    showCashDisputeSheet = true
                } label: {
                    Text(isArabic ? "خلاف مالي في الأجرة" : "Cash fare dispute")
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(YabaColors.dangerRed)
                }
            }
            Spacer()
            Button {
                onOpenSupport()
            } label: {
                Text(isArabic ? "نسيت شي بالسيارة؟ بلّغ" : "Lost item? Report")
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(palette.accentText)
            }
        }
    }

    @ViewBuilder
    private func cancelTripButton(isArabic: Bool) -> some View {
        Button {
            showCancelReasonsSheet = true
        } label: {
            Label(
                trip.stage == .requested ? (isArabic ? "إلغاء البحث" : "Cancel search") : (isArabic ? "إلغاء الرحلة" : "Cancel trip"),
                systemImage: "xmark.circle"
            )
            .font(YabaTypography.titleSmallExtraBold)
            .foregroundColor(YabaColors.dangerRed)
            .frame(maxWidth: .infinity)
            .frame(height: YabaMetrics.Height.compactButton)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                    .fill(YabaColors.dangerSurface.opacity(0.6))
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                    .stroke(YabaColors.dangerRed.opacity(0.65), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isMutating)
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
                actionError = "لا يمكن الاتصال بالكابتن حالياً."
                return
            }
            openURL(url)
        } catch let apiError as ApiError {
            actionError = apiError.localizedMessage(isArabic: language.isRTL)
        } catch {
            actionError = ApiError.networkUnavailable.localizedMessage(isArabic: language.isRTL)
        }
    }

    private func shareTripSummary(isArabic: Bool) {
        let summary = isArabic
            ? "تفاصيل رحلتي في تكسي يابه:\nمن: \(trip.pickup.addressAr)\nإلى: \(trip.dropoff.addressAr)\nالكابتن: \(trip.captain?.fullName ?? "قيد التعيين")\nالسيارة: \(trip.captain?.vehicleMakeModel ?? "") (\(trip.captain?.plateNumber ?? ""))"
            : "My Taxi Yaba ride:\nFrom: \(trip.pickup.addressEn)\nTo: \(trip.dropoff.addressEn)\nCaptain: \(trip.captain?.fullName ?? "Pending")"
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
        let clean = plateNumber?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        VStack(spacing: 2) {
            Text("العراق • بغداد")
                .font(YabaTypography.font(size: 9, weight: .bold))
                .foregroundColor(YabaColors.turquoiseDeep)

            Text(clean.isEmpty ? "—" : clean)
                .font(YabaTypography.labelLargeExtraBold)
                .yabaTabularNumerals()
                .foregroundColor(YabaColors.slateDark)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.badge, style: .continuous)
                .fill(YabaColors.pureWhite)
        )
        .overlay(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.badge, style: .continuous)
                .stroke(YabaColors.slateDark, lineWidth: 1.5)
        )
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

    private let compliments = ["سيارة نظيفة", "التزام بالوقت", "تعامل راقي", "قيادة هادئة"]
    private let tips = [1000, 2000, 3000]

    var body: some View {
        let isArabic = language.isRTL

        VStack(alignment: .leading, spacing: 12) {
            Text(isArabic ? "كيف كانت رحلتك مع الكابتن؟" : "How was your trip with the captain?")
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(palette.onSurface)

            // 5 Interactive Stars
            HStack(spacing: 10) {
                ForEach(1...5, id: \.self) { star in
                    Button {
                        stars = star
                    } label: {
                        Image(systemName: star <= stars ? "star.fill" : "star")
                            .font(.system(size: 30))
                            .foregroundColor(star <= stars ? YabaColors.softGold : palette.outline)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(star) من 5")
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)

            // 4 Compliment Chips
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                ForEach(compliments, id: \.self) { tag in
                    let active = selectedTags.contains(tag)
                    Button {
                        if active { selectedTags.remove(tag) } else { selectedTags.insert(tag) }
                    } label: {
                        Text(tag)
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(active ? YabaColors.pureWhite : palette.onSurface)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: 10).fill(active ? YabaColors.turquoise : palette.surfaceVariant))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? YabaColors.turquoise : palette.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }

            YabaTextField(
                title: isArabic ? "تعليق (اختياري)" : "Comment (optional)",
                placeholder: isArabic ? "اكتب ملاحظتك هنا..." : "Write your note...",
                text: $comment,
                cornerRadius: YabaMetrics.Radius.smallCard
            )

            VStack(alignment: .leading, spacing: 6) {
                Text(isArabic ? "إضافة إكرامية للكابتن (اختياري)" : "Add a tip (optional)")
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(palette.onSurfaceVariant)

                HStack(spacing: 8) {
                    ForEach(tips, id: \.self) { tip in
                        let active = selectedTip == tip
                        Button {
                            selectedTip = active ? nil : tip
                        } label: {
                            Text("+\(tip) د.ع")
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

            if stars == 5 && sessionStore.config.environment == .dev {
                Toggle(isOn: $addFavoriteCaptain) {
                    Label(isArabic ? "إضافة الكابتن إلى المفضلة" : "Add captain to favorites", systemImage: "heart.fill")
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
                isArabic ? "تم • إرسال التقييم" : "Submit rating",
                isLoading: isSubmitting,
                isEnabled: stars > 0
            ) {
                Task { await submit() }
            }

            Button(isArabic ? "لاحقاً" : "Later") {
                onSkipLater()
            }
            .font(YabaTypography.labelLarge)
            .foregroundColor(palette.onSurfaceVariant)
            .frame(maxWidth: .infinity)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).stroke(palette.outline, lineWidth: 1))
    }

    private func submit() async {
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
            errorText = apiError.localizedMessage(isArabic: language.isRTL)
        } catch {
            errorText = ApiError.networkUnavailable.localizedMessage(isArabic: language.isRTL)
        }
    }
}

// MARK: - Trip Fare Breakdown Receipt Card (`TripFareBreakdownReceiptCard`)

struct TripFareBreakdownCard: View {
    @Environment(\.yabaPalette) private var palette
    let breakdown: TripFareBreakdown

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("تفصيل فاتورة الرحلة بعد تغيير الوجهة")
                .font(YabaTypography.titleSmallExtraBold)
                .foregroundColor(palette.onSurface)

            if !breakdown.segments.isEmpty {
                ForEach(breakdown.segments) { seg in
                    HStack {
                        Text(seg.labelAr)
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)
                        Spacer()
                        Text("\(seg.fareIqd) د.ع")
                            .font(YabaTypography.labelLargeBold)
                            .yabaTabularNumerals()
                    }
                }
            } else {
                HStack {
                    Text("أجرة الطريق المقطوع")
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(palette.onSurfaceVariant)
                    Spacer()
                    Text("\(breakdown.traveledFareIqd) د.ع")
                        .font(YabaTypography.labelLargeBold)
                        .yabaTabularNumerals()
                }
                HStack {
                    Text("أجرة المسار الجديد")
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(palette.onSurfaceVariant)
                    Spacer()
                    Text("\(breakdown.newRouteFareIqd) د.ع")
                        .font(YabaTypography.labelLargeBold)
                        .yabaTabularNumerals()
                }
            }

            Divider()

            HStack {
                Text("الإجمالي النهائي")
                    .font(YabaTypography.titleMediumExtraBold)
                Spacer()
                Text("\(breakdown.passengerPaysIqd) د.ع")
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
        let isArabic = language.isRTL
        let isSearching = (trip.stage == .requested)

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text(
                        isSearching
                            ? "أنت الآن في مرحلة البحث عن كابتن — يمكنك إلغاء الطلب مجاناً بدون أي مخالفة."
                            : "فترة السماح للإلغاء بدون مخالفة: \(policy.gracePeriodSeconds) ثانية من قبول الطلب."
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
                                Text(isArabic ? option.labelAr : option.labelEn)
                                    .font(YabaTypography.bodyMediumBold)
                                    .foregroundColor(palette.onSurface)
                                Spacer()
                                if option.exempt {
                                    Text("معفى")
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
                        title: "ملاحظة إضافية",
                        placeholder: "اكتب توضيحاً للسبب (اختياري)...",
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
                                Text("العودة للشاشة الرئيسية وتصفير الحالة")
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
                        "إلغاء الرحلة",
                        isLoading: isSubmitting,
                        backgroundColor: YabaColors.dangerRed
                    ) {
                        let chosen = policy.allowedReasons.first { $0.code == selectedCode }
                        let trimmedNote = String(noteText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(250))
                        if chosen?.requiresNote == true && trimmedNote.count < 3 {
                            errorMessage = "يرجى كتابة السبب (3 أحرف على الأقل)."
                            return
                        }
                        errorMessage = nil
                        showConfirmAlert = true
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("سبب إلغاء الرحلة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
            .alert("تأكيد إلغاء الرحلة", isPresented: $showConfirmAlert) {
                Button("تراجع", role: .cancel) {}
                Button("نعم، إلغاء الرحلة", role: .destructive) {
                    Task { await confirmCancel() }
                }
            } message: {
                Text(
                    isSearching
                        ? "هل أنت متأكد من إلغاء البحث عن كابتن والعودة للشاشة الرئيسية؟"
                        : "هل أنت متأكد من رغبتك بإلغاء هذا المشوار؟ سيتم مسح المسار والعودة للشاشة الرئيسية."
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
                errorMessage = apiError.localizedMessage(isArabic: true)
            }
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: true)
        }
    }
}

// MARK: - Edit Pickup Spot Sheet (`update_pickup_spot` + `list_nearby_venue_gates`)

private struct EditPickupSpotSheet: View {
    @Environment(\.yabaPalette) private var palette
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
                        Text("بوابات قريبة:")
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

                    YabaTextField(title: "اسم البوابة / المدخل", placeholder: "مثال: البوابة الرئيسية", text: $gateLabel)
                    YabaTextField(title: "نقطة دالة للكابتن", placeholder: "مثال: مقابل مدخل المول", text: $landmarkNote)

                    if let errorMessage {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                    }

                    YabaPrimaryButton("حفظ نقطة الصعود", isLoading: isSaving) {
                        Task { await save() }
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("تعديل نقطة الصعود")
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
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func save() async {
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
            errorMessage = apiError.localizedMessage(isArabic: true)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: true)
        }
    }
}

// MARK: - Cash Dispute Sheet (`dispute_cash`)

private struct CashDisputeSheet: View {
    @Environment(\.yabaPalette) private var palette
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
                    title: "تفاصيل الخلاف المالي",
                    placeholder: "اذكر المبلغ المدفوع وسبب الخلاف...",
                    text: $reason
                )

                if let errorMessage {
                    Text(errorMessage)
                        .font(YabaTypography.bodySmallBold)
                        .foregroundColor(YabaColors.dangerRed)
                }

                YabaPrimaryButton(
                    "إرسال البلاغ",
                    isLoading: isSubmitting,
                    isEnabled: reason.trimmingCharacters(in: .whitespacesAndNewlines).count >= 4
                ) {
                    Task {
                        isSubmitting = true
                        defer { isSubmitting = false }
                        do {
                            _ = try await sessionStore.apiClient.reportCashDispute(tripId: tripId, reason: reason)
                            onSubmitted()
                            dismiss()
                        } catch let apiError as ApiError {
                            errorMessage = apiError.localizedMessage(isArabic: true)
                        } catch {
                            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: true)
                        }
                    }
                }
                Spacer()
            }
            .padding(YabaMetrics.Spacing.lg)
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("خلاف مالي في الأجرة")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}
