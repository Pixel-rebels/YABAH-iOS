import CoreLocation
import SwiftUI
import UIKit
import YabaCore

// MARK: - 1. Family Trip Share Owner Dialog (`FamilyTripShareOwnerDialog` vc23)

struct FamilyTripShareOwnerDialog: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let tripId: String

    @State private var status: FamilyShareOwnerStatusResult?
    @State private var isLoading = true
    @State private var isMutating = false
    @State private var phoneInput = ""
    @State private var labelInput = ""
    @State private var latestInviteCode: String?
    @State private var copiedBanner = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(
                        language.tr(
                            "شارك موقع رحلتك المباشر مع أحد أفراد عائلتك أو معارفك عبر رمز دعوة مؤقت.",
                            "Share your live ride location with family using a temporary invite code."
                        )
                    )
                        .font(YabaTypography.bodyMedium)
                        .foregroundColor(palette.onSurfaceVariant)

                    if let code = latestInviteCode, !code.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(language.tr("رمز المتابعة (مرة واحدة)", "One-time invite code"))
                                .font(YabaTypography.labelLargeBold)
                                .foregroundColor(palette.onSurface)

                            HStack {
                                Text(code)
                                    .font(YabaTypography.headlineLarge)
                                    .yabaTabularNumerals()
                                    .foregroundColor(palette.accentText)
                                    .environment(\.layoutDirection, .leftToRight)
                                Spacer()
                                Button {
                                    UIPasteboard.general.string = code
                                    copiedBanner = true
                                } label: {
                                    Label(
                                        copiedBanner ? language.tr("تم النسخ", "Copied") : language.tr("نسخ الرمز", "Copy"),
                                        systemImage: "doc.on.doc"
                                    )
                                        .font(YabaTypography.labelLargeBold)
                                        .foregroundColor(YabaColors.pureWhite)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(Capsule().fill(YabaColors.baghdadGreen))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.card).fill(palette.warnBg))
                        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.card).stroke(palette.warnBorder, lineWidth: 1))
                    }

                    // Invite Recipient Card
                    VStack(alignment: .leading, spacing: 10) {
                        Text(language.tr("إضافة مستلم للمتابعة", "Add family follower"))
                            .font(YabaTypography.titleSmallExtraBold)

                        YabaTextField(
                            title: language.tr("رقم الموبايل", "Phone number"),
                            placeholder: "07701234567",
                            text: $phoneInput,
                            keyboardType: .phonePad,
                            prefixBadge: "+964"
                        )

                        YabaTextField(
                            title: language.tr("الصلة أو الاسم (اختياري)", "Name / Relation (optional)"),
                            placeholder: language.tr("مثلاً: الوالد، أخي...", "e.g. Mom, Brother"),
                            text: $labelInput
                        )

                        YabaPrimaryButton(
                            language.tr("إرسال وإنشاء رمز المتابعة", "Create Invite Code"),
                            isLoading: isMutating,
                            isEnabled: GeoMath.normalizeIraqiPhone(phoneInput) != nil
                        ) {
                            Task { await inviteRecipient() }
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.card).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.card).stroke(palette.outline, lineWidth: 1))

                    if let errorMessage {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                    }

                    // Existing Recipients List
                    if isLoading {
                        ProgressView().frame(maxWidth: .infinity).padding()
                    } else if let status, !status.recipients.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(language.tr("المتابعون الحاليون", "Shared followers"))
                                    .font(YabaTypography.titleSmallExtraBold)
                                Spacer()
                                Text("\(status.activeFollowersCount)")
                                    .font(YabaTypography.labelLargeExtraBold)
                                    .yabaTabularNumerals()
                                    .foregroundColor(palette.accentText)
                            }

                            ForEach(status.recipients) { rec in
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(rec.recipientLabel ?? rec.recipientPhoneDisplay ?? language.tr("متابع", "Follower"))
                                            .font(YabaTypography.titleSmallBold)
                                        if let p = rec.recipientPhoneDisplay {
                                            Text(p)
                                                .font(YabaTypography.bodySmall)
                                                .foregroundColor(palette.onSurfaceVariant)
                                                .environment(\.layoutDirection, .leftToRight)
                                        }
                                        Text(
                                            rec.status == "joined"
                                                ? language.tr("يتابع الآن ✓", "Joined ✓")
                                                : (rec.status == "revoked"
                                                    ? language.tr("تم الإيقاف", "Revoked")
                                                    : language.tr("بانتظار الدخول", "Pending"))
                                        )
                                            .font(YabaTypography.labelSmallBold)
                                            .foregroundColor(rec.status == "joined" ? YabaColors.successGreen : (rec.status == "revoked" ? YabaColors.dangerRed : YabaColors.historicGold))
                                    }
                                    Spacer()

                                    if rec.status != "revoked" {
                                        Button {
                                            Task { await regenerate(recipientId: rec.id) }
                                        } label: {
                                            Image(systemName: "arrow.clockwise")
                                                .foregroundColor(YabaColors.baghdadGreen)
                                                .padding(8)
                                                .background(Circle().fill(palette.accentBg))
                                        }
                                        .buttonStyle(.plain)

                                        Button {
                                            Task { await revoke(recipientId: rec.id) }
                                        } label: {
                                            Image(systemName: "xmark")
                                                .foregroundColor(YabaColors.dangerRed)
                                                .padding(8)
                                                .background(Circle().fill(YabaColors.dangerSurface))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 12).fill(palette.surfaceVariant))
                            }

                            Button {
                                Task { await stopAll() }
                            } label: {
                                Text(language.tr("إيقاف المشاركة للجميع", "Stop all sharing"))
                                    .font(YabaTypography.labelLargeExtraBold)
                                    .foregroundColor(YabaColors.dangerRed)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(RoundedRectangle(cornerRadius: 12).stroke(YabaColors.dangerRed.opacity(0.6), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.card).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.card).stroke(palette.outline, lineWidth: 1))
                    }

                    // Emergency Shortcut (`tel:911`)
                    Button {
                        if let url = URL(string: "tel://911") { openURL(url) }
                    } label: {
                        HStack {
                            Image(systemName: "exclamationmark.shield.fill")
                            Text(language.tr("اتصال سريع بالطوارئ (911)", "Emergency Call (911)"))
                        }
                        .font(YabaTypography.labelLargeExtraBold)
                        .foregroundColor(YabaColors.dangerRed)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(RoundedRectangle(cornerRadius: 14).fill(YabaColors.dangerSurface))
                    }
                    .buttonStyle(.plain)
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("مشاركة الرحلة مع العائلة", "Family Trip Share"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaV2BackButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    YabaV2CloseButton { dismiss() }
                }
            }
            .task { await loadStatus() }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func loadStatus() async {
        isLoading = true
        defer { isLoading = false }
        status = try? await sessionStore.apiClient.fetchFamilyShareStatus(tripId: tripId)
    }

    private func inviteRecipient() async {
        guard let normalized = GeoMath.normalizeIraqiPhone(phoneInput) else { return }
        errorMessage = nil
        isMutating = true
        defer { isMutating = false }
        let label = labelInput.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let res = try await sessionStore.apiClient.inviteFamilyRecipient(
                tripId: tripId,
                recipientPhone: normalized,
                label: label.isEmpty ? nil : String(label.prefix(32))
            )
            latestInviteCode = res.inviteCode
            copiedBanner = false
            phoneInput = ""
            labelInput = ""
            await loadStatus()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func regenerate(recipientId: String) async {
        isMutating = true
        defer { isMutating = false }
        if let code = try? await sessionStore.apiClient.regenerateFamilyInviteCode(tripId: tripId, recipientId: recipientId),
           !code.isEmpty {
            latestInviteCode = code
            copiedBanner = false
        }
    }

    private func revoke(recipientId: String) async {
        isMutating = true
        defer { isMutating = false }
        try? await sessionStore.apiClient.revokeFamilyRecipient(tripId: tripId, recipientId: recipientId)
        await loadStatus()
    }

    private func stopAll() async {
        isMutating = true
        defer { isMutating = false }
        try? await sessionStore.apiClient.stopAllFamilyShare(tripId: tripId)
        latestInviteCode = nil
        await loadStatus()
    }
}

// MARK: - 2. Family Tracking Join Dialog (`FamilyTrackingJoinDialog` vc23)

struct FamilyTrackingJoinDialog: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let onOpenSession: (String) -> Void

    @State private var ownerPhone = ""
    @State private var inviteCode = ""
    @State private var followedTrips: [FollowedTripSummary] = []
    @State private var isLoading = true
    @State private var isJoining = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(language.tr("انضمام لمتابعة رحلة برمز الدعوة", "Join a family ride with invite code"))
                            .font(YabaTypography.titleSmallExtraBold)

                        YabaTextField(
                            title: language.tr("رقم هاتف الراكب", "Rider phone number"),
                            placeholder: "07701234567",
                            text: $ownerPhone,
                            keyboardType: .phonePad,
                            prefixBadge: "+964"
                        )

                        YabaTextField(
                            title: language.tr("رمز الدعوة", "Invite code"),
                            placeholder: "123456",
                            text: Binding(
                                get: { inviteCode },
                                set: { inviteCode = String($0.uppercased().prefix(10)) }
                            )
                        )

                        if let errorMessage {
                            Text(errorMessage)
                                .font(YabaTypography.bodySmallBold)
                                .foregroundColor(YabaColors.dangerRed)
                        }

                        YabaPrimaryButton(
                            language.tr("متابعة الرحلة الآن", "Track Ride Now"),
                            isLoading: isJoining,
                            isEnabled: GeoMath.normalizeIraqiPhone(ownerPhone) != nil && inviteCode.trimmingCharacters(in: .whitespaces).count >= 4
                        ) {
                            Task { await joinTrip() }
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.card).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.card).stroke(palette.outline, lineWidth: 1))

                    Text(language.tr("الرحلات التي تتابعها حالياً", "Followed Trips"))
                        .font(YabaTypography.titleSmallExtraBold)

                    if isLoading {
                        ProgressView().frame(maxWidth: .infinity).padding()
                    } else if followedTrips.isEmpty {
                        Text(language.tr("لا توجد رحلات متابعة حالياً.", "No followed family trips right now."))
                            .font(YabaTypography.bodyMedium)
                            .foregroundColor(palette.onSurfaceVariant)
                    } else {
                        ForEach(followedTrips) { item in
                            Button {
                                dismiss()
                                onOpenSession(item.sessionId)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(item.ownerFirstName)
                                            .font(YabaTypography.titleSmallExtraBold)
                                            .foregroundColor(palette.onSurface)
                                        Spacer()
                                        Text(item.stage.localizedLabel(language: language))
                                            .font(YabaTypography.labelSmallBold)
                                            .foregroundColor(YabaColors.baghdadGreen)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Capsule().fill(palette.accentBg))
                                    }
                                    Text("\(item.pickupArea ?? "") ← \(item.dropoffArea ?? "")")
                                        .font(YabaTypography.bodySmall)
                                        .foregroundColor(palette.onSurfaceVariant)
                                    if let cap = item.captainName {
                                        Text(
                                            language.tr(
                                                "الكابتن: \(cap) \(item.plateNumber ?? "")",
                                                "Captain: \(cap) \(item.plateNumber ?? "")",
                                                "کاپتن: \(cap) \(item.plateNumber ?? "")"
                                            )
                                        )
                                            .font(YabaTypography.labelSmall)
                                            .foregroundColor(palette.onSurfaceVariant)
                                    }
                                }
                                .padding(14)
                                .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.card).fill(palette.surface))
                                .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.card).stroke(palette.outline, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("متابعة رحلة عائلية", "Follow Family Trip"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaV2BackButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    YabaV2CloseButton { dismiss() }
                }
            }
            .task {
                isLoading = true
                followedTrips = (try? await sessionStore.apiClient.fetchFollowedFamilyTrips()) ?? []
                isLoading = false
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func joinTrip() async {
        guard let normalized = GeoMath.normalizeIraqiPhone(ownerPhone) else { return }
        errorMessage = nil
        isJoining = true
        defer { isJoining = false }
        do {
            let snap = try await sessionStore.apiClient.joinFamilyTripShare(
                ownerPhone: normalized,
                inviteCode: inviteCode.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            dismiss()
            onOpenSession(snap.sessionId)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - 3. Fullscreen Family Live Tracking Screen (`FamilyTrackingScreen` vc23)

struct FamilyTrackingScreenView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let sessionId: String

    @State private var snapshot: FamilyTrackedTripSnapshot?
    @State private var endedInfo: FamilyTrackingEndedInfo?
    @State private var followCaptain = true
    @State private var cameraTarget: CLLocationCoordinate2D = GeoMath.baghdadCenter.coordinate
    @State private var cameraCommandId = 1
    @State private var liveCoordinate: CLLocationCoordinate2D?
    @State private var liveBearing: Double?
    @State private var liveEtaMinutes: Int?
    @State private var liveStage: FamilyTrackingStage?
    @State private var isConnected = false
    @State private var realtimeClient: FamilyTrackingRealtimeClient?

    var body: some View {
        let isRTL = language.isRTL
        let currentStage = liveStage ?? snapshot?.stage ?? .requested

        ZStack(alignment: .bottom) {
            MapboxMapView(
                cameraTarget: cameraTarget,
                cameraZoom: 14.6,
                cameraCommandId: cameraCommandId,
                pickupCoordinate: snapshot?.pickup?.coordinate,
                dropoffCoordinate: snapshot?.dropoff?.coordinate,
                assignedCaptainCoordinate: effectiveCoord,
                assignedCaptainBearing: liveBearing,
                assignedCaptainVehicleClass: snapshot?.vehicleClass,
                assignedCaptainColorAr: snapshot?.vehicleColor,
                showNearbyCars: false
            )
            .ignoresSafeArea()

            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: isRTL ? "arrow.right" : "arrow.left")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(palette.onSurface)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(palette.surface.opacity(0.95)))
                            .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                            .shadow(radius: 6)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(language.tr("رجوع", "Back"))

                    Spacer()

                    HStack(spacing: 6) {
                        Circle()
                            .fill(isConnected ? YabaColors.successGreen : YabaColors.warningAmber)
                            .frame(width: 8, height: 8)
                        Text(isConnected ? language.tr("بث مباشر", "Live") : language.tr("متصل", "Connecting"))
                            .font(YabaTypography.labelSmallBold)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(palette.surface.opacity(0.95)))
                    .shadow(radius: 6)
                }
                .padding(.horizontal, 16)
                .padding(.top, 10)
                Spacer()
            }

            if let endedInfo {
                YabaSheetContainer(topCornerRadius: YabaMetrics.Radius.journeySheet, showHandle: false) {
                    VStack(spacing: 12) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 36))
                            .foregroundColor(YabaColors.baghdadGreen)
                        Text(language.tr(endedInfo.messageAr, endedInfo.messageEn, endedInfo.messageKu))
                            .font(YabaTypography.titleMediumExtraBold)
                            .multilineTextAlignment(.center)
                        YabaPrimaryButton(language.tr("إغلاق", "Close")) { dismiss() }
                    }
                    .padding(.vertical, 16)
                }
            } else if let snapshot {
                YabaSheetContainer(topCornerRadius: YabaMetrics.Radius.journeySheet, showHandle: true) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(currentStage.localizedLabel(language: language))
                                .font(YabaTypography.titleMediumExtraBold)
                                .foregroundColor(YabaColors.baghdadGreen)
                            Spacer()
                            if let eta = liveEtaMinutes ?? snapshot.etaMinutes {
                                Text(language.minutesShort(eta))
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .yabaTabularNumerals()
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(palette.accentBg))
                            }
                        }

                        if let captainName = snapshot.captainName {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(captainName)
                                        .font(YabaTypography.titleSmallExtraBold)
                                    if let model = snapshot.vehicleMakeModel {
                                        Text("\(model) • \(snapshot.vehicleColor ?? "")")
                                            .font(YabaTypography.bodySmall)
                                            .foregroundColor(palette.onSurfaceVariant)
                                    }
                                }
                                Spacer()
                                if let plate = snapshot.plateNumber, !plate.isEmpty {
                                    IraqiLicensePlateBadge(plateNumber: plate)
                                }
                            }
                        }

                        Toggle(language.tr("تتبع الكاميرا تلقائياً", "Follow captain camera"), isOn: $followCaptain)
                            .font(YabaTypography.bodyMedium)
                            .tint(YabaColors.baghdadGreen)
                    }
                    .padding(.bottom, 18)
                }
            }
        }
        .task { await startTracking() }
        .onDisappear {
            Task { await realtimeClient?.stop() }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private var effectiveCoord: CLLocationCoordinate2D? {
        if let liveCoordinate { return liveCoordinate }
        guard let loc = snapshot?.location else { return nil }
        return CLLocationCoordinate2D(latitude: loc.lat, longitude: loc.lng)
    }

    private func startTracking() async {
        if let result = try? await sessionStore.apiClient.fetchFamilySnapshot(sessionId: sessionId) {
            switch result {
            case .ended(let info):
                endedInfo = info
                return
            case .active(let snap):
                snapshot = snap
                liveStage = snap.stage
                liveEtaMinutes = snap.etaMinutes
                if let loc = snap.location {
                    let coord = CLLocationCoordinate2D(latitude: loc.lat, longitude: loc.lng)
                    liveCoordinate = coord
                    liveBearing = loc.bearing
                    cameraTarget = coord
                    cameraCommandId += 1
                } else if let p = snap.pickup {
                    cameraTarget = p.coordinate
                    cameraCommandId += 1
                }
            }
        }

        let client = FamilyTrackingRealtimeClient(
            config: sessionStore.config,
            authInterceptor: sessionStore.apiClient.authInterceptor
        )
        realtimeClient = client
        let stream = await client.watchSession(sessionId: sessionId)
        for await event in stream {
            switch event {
            case .subscribed:
                isConnected = true
            case .locationUpdated(let lat, let lng, let bearing, _, let eta, _, let stg):
                let coord = CLLocationCoordinate2D(latitude: lat, longitude: lng)
                liveCoordinate = coord
                if let bearing { liveBearing = bearing }
                if let eta { liveEtaMinutes = eta }
                if let stg { liveStage = stg }
                if followCaptain {
                    cameraTarget = coord
                    cameraCommandId += 1
                }
            case .statusUpdated(let stg, let ended):
                liveStage = stg
                if ended || stg.isTerminal {
                    endedInfo = FamilyTrackingEndedInfo(sessionId: sessionId)
                }
            case .shareEnded(let reason):
                endedInfo = FamilyTrackingEndedInfo(sessionId: sessionId, reason: reason)
            case .disconnected(let terminal, _):
                isConnected = false
                if terminal {
                    endedInfo = FamilyTrackingEndedInfo(sessionId: sessionId)
                }
            case .recipientJoined:
                break
            }
        }
    }
}
