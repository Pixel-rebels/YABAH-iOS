import Combine
import CoreLocation
import SwiftUI
import UIKit
import YabaCore

struct CaptainHomeView: View {
    @Environment(\.yabaLanguage) private var language
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var store: CaptainStore
    @ObservedObject private var navManager = CaptainNavigationManager.shared

    @State private var draftSelectedClasses: Set<String> = []
    @State private var draftSelectAllClasses: Bool = true
    @State private var showTripChatSheet: Bool = false
    @State private var showCancelTripSheet: Bool = false
    @State private var showEmergencyTermSheet: Bool = false
    @State private var emergencyReasonCode: String = "safety_issue"
    @State private var emergencyNotes: String = ""
    @State private var cancelReasonCode: String = "emergency_vehicle"
    @State private var cancelNote: String = ""
    @State private var focusedRadarIndex: Int = 0
    @State private var settlementStars: Int = 5
    @State private var settlementDisputeReason: String = ""
    @State private var showDisputeBox: Bool = false
    @State private var showHomeAreaPicker: Bool = false

    var body: some View {
        ZStack(alignment: .bottom) {
            // 1. Live Interactive 2D/3D Day/Night Map (Never triggers white-screen re-renders)
            CaptainInteractiveMapView(
                captainCoordinate: store.captainCoordinate,
                captainHeading: store.captainHeading,
                mapPublicToken: store.mapPublicToken,
                isDarkMap: store.isDarkMap || colorScheme == .dark,
                is3DEnabled: store.is3DMapEnabled,
                isOnline: store.isOnline,
                radarRequests: store.isOnline ? store.radarSnapshot.requests : [],
                selectedRequestId: store.selectedRadarRequestId,
                hotspots: store.isOnline ? (store.hotspotsSnapshot?.zones ?? []) : [],
                activeTrip: store.activeTrip,
                recenterNonce: store.mapRecenterNonce,
                zoomDeltaNonce: store.mapZoomDeltaNonce,
                zoomStep: store.mapZoomStep,
                onSelectRadarRequest: { tripId in
                    store.selectedRadarRequestId = tripId
                    store.bottomSheetDetent = .half
                }
            )
            .ignoresSafeArea()
            .onTapGesture {
                if store.showMapAppearanceCard {
                    withAnimation(.easeOut(duration: 0.18)) {
                        store.showMapAppearanceCard = false
                    }
                }
            }

            // 2. Clean 1-Row Top Bar + Optional Broadcast Banner + 2 Side Map Controls
            VStack(spacing: 8) {
                topStatusBar
                infoBannerRow

                HStack(alignment: .top) {
                    Spacer()
                    VStack(alignment: .trailing, spacing: 10) {
                        HStack(alignment: .top, spacing: 10) {
                            if store.showMapAppearanceCard {
                                mapAppearancePopoverCard
                                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topTrailing)))
                            }
                            sideMapButtonsColumn
                        }
                    }
                }

                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.top, 6)

            // 3. Bottom Cockpit: Floating "انطلق" Button + Mid-Trip Dest Change Overlay + 3-State Bottom Sheet
            VStack(spacing: 12) {
                if let pendingChange = store.activeTrip?.pendingDestinationChange,
                   pendingChange.status.lowercased() == "pending" {
                    captainDestinationChangeOverlay(pendingChange)
                        .padding(.horizontal, 12)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if !store.isOnline && store.activeTrip == nil {
                    floatingGoOnlineButton
                        .transition(.scale.combined(with: .opacity))
                }

                bottomCockpitSheet
            }
        }
        .sheet(isPresented: $store.showRadarClassesSheet, onDismiss: {
            store.showMapAppearanceCard = false
        }) {
            radarClassesBottomSheet
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $store.showVipHubSheet) {
            VipHubView(
                apiClient: store.apiClient,
                role: .captain,
                holderName: store.profileStatus?.fullName ?? store.currentSession?.fullName ?? "",
                bootstrap: store.phase4Bootstrap
            )
        }
        .sheet(isPresented: $showTripChatSheet) {
            CaptainTripChatSheet()
                .environmentObject(store)
        }
        .sheet(isPresented: $showCancelTripSheet) {
            cancelTripReasonSheet
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showEmergencyTermSheet) {
            emergencyTerminationSheet
                .presentationDetents([.medium])
        }
        .sheet(item: $store.pendingSettlementTrip) { completed in
            settlementSheet(completed)
                .presentationDetents([.medium, .large])
                .interactiveDismissDisabled(store.isSubmittingSettlement)
        }
        .sheet(isPresented: $showHomeAreaPicker) {
            CaptainDestinationModeSheet()
                .environmentObject(store)
        }
        .sheet(item: $navManager.pendingTarget) { navTarget in
            CaptainNavigationChooserSheet(target: navTarget)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .alert(
            language.tr("تطبيق دربونة غير مثبت", "Darbuna app not installed", "ئەپی دەربوونە دانەمەزراوە"),
            isPresented: Binding(
                get: { navManager.darbunaUnavailableTarget != nil },
                set: { if !$0 { navManager.darbunaUnavailableTarget = nil } }
            )
        ) {
            if let fallbackTarget = navManager.darbunaUnavailableTarget {
                Button(language.tr("فتح في خرائط أبل", "Open in Apple Maps", "کردنەوە لە Apple Maps")) {
                    navManager.darbunaUnavailableTarget = nil
                    navManager.launch(app: .appleMaps, target: fallbackTarget)
                }
                Button(language.tr("اختيار تطبيق آخر", "Choose Another App", "ئەپێکی تر هەڵبژێرە")) {
                    navManager.darbunaUnavailableTarget = nil
                    navManager.pendingTarget = fallbackTarget
                }
                Button(language.tr("عرض في App Store", "View on App Store", "بینین لە App Store")) {
                    navManager.darbunaUnavailableTarget = nil
                    navManager.openDarbunaStorePage()
                }
            }
            Button(language.tr("إغلاق", "Close", "داخستن"), role: .cancel) {
                navManager.darbunaUnavailableTarget = nil
            }
        } message: {
            Text(
                language.tr(
                    "يبدو أن تطبيق دربونة غير مثبت على جهازك حالياً. يمكنك اختيار تطبيق ملاحة آخر أو التوجيه عبر خرائط أبل.",
                    "Darbuna doesn't appear to be installed on this device. You can pick another navigation app or open Apple Maps.",
                    "وا دیارە ئەپی دەربوونە لەسەر ئامێرەکەت دانەمەزراوە. دەتوانیت ئەپێکی تر هەڵبژێریت یان بە Apple Maps بڕۆیت."
                )
            )
        }
    }

    // MARK: - Top Header Bar (Screens 01, 02, 29, 30)

    private var topStatusBar: some View {
        let balanceIqd = store.financialSummary?.wallet.balanceIqd ?? store.profileStatus?.walletBalanceIqd ?? 0
        return HStack(spacing: 10) {
            // Menu Button (Right side in RTL)
            Button {
                CaptainSoundManager.shared.playInteractiveTap()
                withAnimation(DesignSystem.Motion.sheetSpring) {
                    store.isDrawerOpen = true
                }
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(CaptainColors.textPrimary)
                        .frame(width: 46, height: 46)
                        .background(
                            ZStack {
                                Circle().fill(.ultraThinMaterial)
                                Circle().fill(CaptainColors.surface.opacity(colorScheme == .dark ? 0.88 : 0.92))
                            }
                        )
                        .overlay(
                            Circle().stroke(
                                LinearGradient(colors: [CaptainColors.glassTopHighlight, CaptainColors.cardBorder], startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 1.1
                            )
                        )
                        .shadow(color: .black.opacity(colorScheme == .dark ? 0.34 : 0.08), radius: 12, y: 4)

                    if store.unreadNotificationCount > 0 {
                        Circle()
                            .fill(CaptainColors.redDanger)
                            .frame(width: 10, height: 10)
                            .offset(x: 1, y: -1)
                    }
                }
            }

            // Center Status Pill (Offline -> Updating -> Online Green)
            Button {
                Task { await store.toggleOnline(!store.isOnline) }
            } label: {
                HStack(spacing: 8) {
                    if store.isTogglingOnline {
                        ProgressView()
                            .tint(store.isOnline ? Color.white : CaptainColors.textPrimary)
                            .scaleEffect(0.78)
                    } else {
                        Circle()
                            .fill(store.isOnline ? Color.white : CaptainColors.textMuted)
                            .frame(width: 8, height: 8)
                    }
                    Text(
                        store.isTogglingOnline
                            ? language.tr("جاري التحديث...", "Updating...")
                            : (store.isOnline
                                ? language.tr("متصل", "Online")
                                : language.tr("غير متصل", "Offline"))
                    )
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(store.isOnline ? Color.white : CaptainColors.textPrimary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(
                    ZStack {
                        if !store.isOnline {
                            Capsule().fill(.ultraThinMaterial)
                        }
                        Capsule()
                            .fill(store.isOnline ? CaptainColors.greenOnline : CaptainColors.surface.opacity(colorScheme == .dark ? 0.88 : 0.92))
                    }
                )
                .overlay(
                    Capsule()
                        .stroke(
                            store.isOnline
                                ? Color.white.opacity(0.32)
                                : CaptainColors.cardBorder,
                            lineWidth: 1.1
                        )
                )
                .shadow(
                    color: store.isOnline
                        ? CaptainColors.greenOnline.opacity(0.32)
                        : .black.opacity(colorScheme == .dark ? 0.34 : 0.08),
                    radius: 12,
                    y: 4
                )
            }
            .disabled(store.isTogglingOnline)

            // Balance Capsule (Left side in RTL)
            if store.uiFeatures.walletEnabled {
                Button {
                    store.activeDestination = .wallet
                } label: {
                    Text(BaghdadPeriodClock.formatIqd(balanceIqd, language: language))
                        .font(YabaTypography.titleSmallBold)
                        .foregroundColor(CaptainColors.textPrimary)
                        .yabaTabularNumerals()
                        .padding(.horizontal, 14)
                        .frame(height: 46)
                        .background(
                            ZStack {
                                Capsule().fill(.ultraThinMaterial)
                                Capsule().fill(CaptainColors.surface.opacity(colorScheme == .dark ? 0.88 : 0.92))
                            }
                        )
                        .overlay(
                            Capsule().stroke(
                                LinearGradient(colors: [CaptainColors.glassTopHighlight, CaptainColors.cardBorder], startPoint: .topLeading, endPoint: .bottomTrailing),
                                lineWidth: 1.1
                            )
                        )
                        .shadow(color: .black.opacity(colorScheme == .dark ? 0.34 : 0.08), radius: 12, y: 4)
                }
            }
        }
    }

    // MARK: - Horizontal Filters Row (Screens 01-03, 29-32)

    private var quickFiltersRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                CaptainFilterChip(
                    label: language.tr("الكل", "All"),
                    selected: store.selectedQuickFilter == "all"
                ) {
                    selectQuickFilter("all")
                }

                CaptainFilterChip(
                    label: language.tr("أوفر", "Economy"),
                    selected: store.selectedQuickFilter == "economy"
                ) {
                    selectQuickFilter("economy")
                }

                CaptainFilterChip(
                    label: language.tr("تكسي", "Taxi"),
                    selected: store.selectedQuickFilter == "taxi"
                ) {
                    selectQuickFilter("taxi")
                }

                CaptainFilterChip(
                    label: language.tr(
                        store.vipStatus.currentLevel >= 4
                            ? (store.returnToHomeEnabled ? "اتجاهي: \(store.returnHomeDestinationZone)" : "اتجاهي للبيت • \(store.serverDestinationMode.remainingUses)/\(store.serverDestinationMode.dailyLimit)")
                            : "اتجاهي للبيت (VIP 4+)",
                        store.vipStatus.currentLevel >= 4
                            ? (store.returnToHomeEnabled ? "Home: \(store.returnHomeDestinationZone)" : "Toward Home • \(store.serverDestinationMode.remainingUses)/\(store.serverDestinationMode.dailyLimit)")
                            : "Toward Home (VIP 4+)"
                    ),
                    icon: "house.fill",
                    selected: store.returnToHomeEnabled
                ) {
                    CaptainSoundManager.shared.playInteractiveTap()
                    if store.vipStatus.currentLevel < 4 {
                        store.showToast(
                            language.tr(
                                "ميزة «اتجاهي للبيت» 2x/يومياً تفتح عند VIP 4 (مستواك VIP \(store.vipStatus.currentLevel)).",
                                "Heading Home 2x/day unlocks at VIP 4 (currently VIP \(store.vipStatus.currentLevel))."
                            )
                        )
                    } else {
                        showHomeAreaPicker = true
                    }
                }
            }
        }
    }

    private func selectQuickFilter(_ code: String) {
        CaptainSoundManager.shared.playInteractiveTap()
        store.selectedQuickFilter = code
        if store.isOnline {
            Task { await store.refreshRadar() }
        }
    }

    // MARK: - Year 2027 Countdown or Traffic Clear Banner (Screens 01 & 02)

    @ViewBuilder
    private var infoBannerRow: some View {
        VStack(spacing: 6) {
            if !store.broadcastBannerDismissed {
                YabaBroadcastBannerView(
                    banner: store.broadcastBanner,
                    onAction: { route in
                        store.handleBroadcastRoute(route)
                    },
                    onDismiss: { store.dismissBroadcastBanner() }
                )
            }

            if let uid = store.currentSession?.userId {
                NewYearCampaignBannerView(
                    apiClient: store.apiClient,
                    refreshKey: uid
                )
            }
        }
    }

    // MARK: - Side Map Controls (Max 2 buttons: Layers/3D + My Location)

    private var sideMapButtonsColumn: some View {
        VStack(spacing: 10) {
            // Single Layers + 3D Settings Button
            Button {
                CaptainSoundManager.shared.playInteractiveTap()
                withAnimation(.spring(response: 0.25, dampingFraction: 0.8)) {
                    store.showMapAppearanceCard.toggle()
                }
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: store.is3DMapEnabled ? "view.3d" : "square.2.layers.3d.top.filled")
                        .font(.system(size: 16, weight: .bold))
                    Text(store.is3DMapEnabled ? "3D" : language.tr("الخريطة", "Map"))
                        .font(YabaTypography.labelSmallBold)
                }
                .foregroundColor((store.showMapAppearanceCard || store.is3DMapEnabled) ? CaptainColors.creamDarkInk : CaptainColors.textPrimary)
                .frame(width: 48, height: 48)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill((store.showMapAppearanceCard || store.is3DMapEnabled) ? CaptainColors.cream : CaptainColors.surface.opacity(0.95))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke((store.showMapAppearanceCard || store.is3DMapEnabled) ? CaptainColors.cream : CaptainColors.cardBorder, lineWidth: 1.2)
                )
                .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
            }

            // My Location Button
            Button {
                CaptainSoundManager.shared.playInteractiveTap()
                store.recenterMap()
            } label: {
                Image(systemName: "scope")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(CaptainColors.textPrimary)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(CaptainColors.surface.opacity(0.95)))
                    .overlay(Circle().stroke(CaptainColors.cardBorder, lineWidth: 1.2))
                    .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
            }
        }
    }

    // Popover Card matching Screens 04, 05, 06
    private var mapAppearancePopoverCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(language.tr("شكل الخريطة", "Map style"))
                .font(YabaTypography.labelLargeBold)
                .foregroundColor(CaptainColors.textMuted)
                .padding(.horizontal, 4)

            // Night / Day Mode
            Button {
                CaptainSoundManager.shared.playInteractiveTap()
                store.isDarkMap.toggle()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: store.isDarkMap ? "sun.max.fill" : "moon.fill")
                        .foregroundColor(store.isDarkMap ? CaptainColors.amberGold : CaptainColors.cream)
                    Text(
                        store.isDarkMap
                            ? language.tr("الوضع النهاري", "Day map")
                            : language.tr("الوضع الليلي", "Night map")
                    )
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(CaptainColors.textPrimary)
                    Spacer()
                    Text(store.isDarkMap ? language.tr("ليلي", "Dark") : language.tr("نهاري", "Light"))
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(store.isDarkMap ? CaptainColors.greenBright : CaptainColors.cream)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(store.isDarkMap ? CaptainColors.greenTintBg : CaptainColors.card)
                        )
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.surfaceElevated))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(store.isDarkMap ? CaptainColors.greenBorder : CaptainColors.cardBorder, lineWidth: 1)
                )
            }

            // 2D / 3D Mode
            Button {
                CaptainSoundManager.shared.playInteractiveTap()
                store.is3DMapEnabled.toggle()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "view.3d")
                        .foregroundColor(store.is3DMapEnabled ? CaptainColors.greenBright : CaptainColors.cream)
                    Text(
                        store.is3DMapEnabled
                            ? language.tr("التبديل إلى 2D", "Switch to 2D")
                            : language.tr("تفعيل عرض 3D", "Enable 3D view")
                    )
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(CaptainColors.textPrimary)
                    Spacer()
                    Text(store.is3DMapEnabled ? "3D" : "2D")
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(store.is3DMapEnabled ? CaptainColors.greenBright : CaptainColors.cream)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            Capsule().fill(store.is3DMapEnabled ? CaptainColors.greenTintBg : CaptainColors.card)
                        )
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.surfaceElevated))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(store.is3DMapEnabled ? CaptainColors.greenBorder : CaptainColors.cardBorder, lineWidth: 1)
                )
            }

            // Ride Classes
            Button {
                CaptainSoundManager.shared.playInteractiveTap()
                prepareClassesSheetDraft()
                store.showMapAppearanceCard = false
                store.showRadarClassesSheet = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundColor(CaptainColors.cream)
                    Text(language.tr("فئات الطلبات", "Ride classes"))
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(CaptainColors.textPrimary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.surfaceElevated))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cardBorder, lineWidth: 1))
            }

            // Zoom + / -
            HStack(spacing: 8) {
                Button {
                    CaptainSoundManager.shared.playInteractiveTap()
                    store.zoomMap(delta: 1)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                        Text(language.tr("تكبير", "Zoom in"))
                    }
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(CaptainColors.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.surfaceElevated))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cardBorder, lineWidth: 1))
                }

                Button {
                    CaptainSoundManager.shared.playInteractiveTap()
                    store.zoomMap(delta: -1)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "minus")
                        Text(language.tr("تصغير", "Zoom out"))
                    }
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(CaptainColors.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.surfaceElevated))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cardBorder, lineWidth: 1))
                }
            }
        }
        .padding(12)
        .frame(width: 244)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(CaptainColors.bgDeep.opacity(0.97))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(CaptainColors.cardBorder, lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.38), radius: 14, y: 6)
    }

    // MARK: - Floating Go Online Double Ring Button (Screens 01-03, 29)

    private var floatingGoOnlineButton: some View {
        Button {
            Task { await store.toggleOnline(true) }
        } label: {
            ZStack {
                Circle()
                    .fill(CaptainColors.textMuted.opacity(0.28))
                    .frame(width: 96, height: 96)
                Circle()
                    .stroke(CaptainColors.textMuted.opacity(0.65), lineWidth: 1.5)
                    .frame(width: 96, height: 96)
                Circle()
                    .fill(CaptainColors.bgDeep)
                    .frame(width: 80, height: 80)
                Circle()
                    .stroke(CaptainColors.cream.opacity(0.85), lineWidth: 1.5)
                    .frame(width: 80, height: 80)

                if store.isTogglingOnline {
                    ProgressView()
                        .tint(CaptainColors.cream)
                } else {
                    Text(language.tr("انطلق", "Go"))
                        .font(YabaTypography.headlineSmall)
                        .foregroundColor(CaptainColors.cream)
                }
            }
        }
        .disabled(store.isTogglingOnline)
        .shadow(color: .black.opacity(0.4), radius: 12, y: 4)
    }

    // MARK: - Collapsible Bottom Cockpit Sheet (Screens 01-03, 29-32)

    private var bottomCockpitSheet: some View {
        let captainName = store.profileStatus?.fullName ?? store.currentSession?.fullName ?? language.tr("كابتن يابة", "YABA Captain")
        let todayTrips = store.financialSummary?.today.completedTrips ?? 0
        let todayNet = store.financialSummary?.today.netAfterRecordedFeesIqd ?? store.financialSummary?.today.grossTripRevenueIqd ?? 0
        let acceptPct = store.profileStatus?.acceptanceRatePct ?? 100

        return CaptainDraggableSheetContainer(
            onToggleDetent: { expand in
                withAnimation(DesignSystem.Motion.sheetSpring) {
                    store.bottomSheetDetent = expand ? .half : .collapsed
                }
            }
        ) {
            VStack(alignment: .leading, spacing: 12) {
                // Drag Handle + Sheet Header
                VStack(spacing: 8) {
                    Capsule()
                        .fill(CaptainColors.textMuted.opacity(0.45))
                        .frame(width: 40, height: 4)
                        .padding(.top, 8)
                        .onTapGesture {
                            withAnimation(DesignSystem.Motion.sheetSpring) {
                                store.bottomSheetDetent = store.bottomSheetDetent == .collapsed ? .half : .collapsed
                            }
                        }

                    HStack {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(store.isOnline ? CaptainColors.greenBright : CaptainColors.cream)
                                .frame(width: 9, height: 9)
                            Text(captainName)
                                .font(YabaTypography.titleLargeExtraBold)
                                .foregroundColor(CaptainColors.textPrimary)
                        }

                        Spacer()

                        Button {
                            withAnimation(DesignSystem.Motion.sheetSpring) {
                                store.bottomSheetDetent = store.bottomSheetDetent == .collapsed ? .half : .collapsed
                            }
                        } label: {
                            Image(systemName: store.bottomSheetDetent == .collapsed ? "chevron.up" : "chevron.down")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(CaptainColors.textPrimary)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(CaptainColors.surfaceElevated))
                                .overlay(Circle().stroke(CaptainColors.cardBorder, lineWidth: 1))
                        }
                    }

                    // Embedded area status row (moved cleanly out of the middle of the map)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(CaptainColors.greenBright)
                            .frame(width: 6, height: 6)
                        Text(
                            language.tr(
                                "منطقتك سالكة الآن • آخر تحديث \(store.lastAreaUpdatedTime)",
                                "Your area is clear • Updated \(store.lastAreaUpdatedTime)"
                            )
                        )
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(CaptainColors.textMuted)
                        .yabaTabularNumerals()
                        Spacer()
                    }
                }

                if store.bottomSheetDetent == .half {
                    if store.activeTrip == nil {
                        quickFiltersRow
                    }

                    // 3 KPI Tiles Row
                    HStack(spacing: 10) {
                        sheetKpiCard(
                            value: "\(todayTrips)",
                            label: language.tr("رحلات اليوم", "Today trips"),
                            valueColor: CaptainColors.textPrimary
                        )
                        sheetKpiCard(
                            value: BaghdadPeriodClock.formatIqd(todayNet, language: language),
                            label: language.tr("صافي اليوم", "Today net"),
                            valueColor: CaptainColors.textPrimary
                        )
                        sheetKpiCard(
                            value: "\(acceptPct)%",
                            label: language.tr("نسبة القبول", "Acceptance"),
                            valueColor: store.isOnline ? CaptainColors.greenBright : CaptainColors.textPrimary
                        )
                    }

                    if let activeTrip = store.activeTrip {
                        activeTripPanel(activeTrip)
                    } else if !store.isOnline {
                        // Offline Action Card
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(language.tr("أنت غير متصل", "You are offline"))
                                    .font(YabaTypography.titleMediumExtraBold)
                                    .foregroundColor(CaptainColors.textPrimary)
                                Text(language.tr("انطلق لبدء استقبال الطلبات القريبة", "Go online to receive nearby requests"))
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(CaptainColors.textMuted)
                                    .lineLimit(2)
                            }
                            Spacer()
                            Button {
                                Task { await store.toggleOnline(true) }
                            } label: {
                                Text(language.tr("انطلق الآن", "Go online"))
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .foregroundColor(CaptainColors.creamDarkInk)
                                    .padding(.horizontal, 18)
                                    .frame(height: 44)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(store.isTogglingOnline ? CaptainColors.card : CaptainColors.cream)
                                    )
                            }
                            .disabled(store.isTogglingOnline)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 16).fill(CaptainColors.surfaceElevated))
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(CaptainColors.cardBorder, lineWidth: 1))
                    } else {
                        ScrollView(showsIndicators: false) {
                            VStack(spacing: 12) {
                                if !store.radarSnapshot.requests.isEmpty {
                                    incomingRadarRequestsSection
                                } else {
                                    HStack(spacing: 10) {
                                        Image(systemName: "dot.radiowaves.left.and.right")
                                            .foregroundColor(CaptainColors.textMuted)
                                        Text(language.tr("بانتظار طلبات قريبة...", "Waiting for nearby requests..."))
                                            .font(YabaTypography.titleSmallBold)
                                            .foregroundColor(CaptainColors.textPrimary)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                }

                                demandHotspotsCard
                            }
                        }
                        .frame(maxHeight: 280)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: 2)
            }
            .frame(maxWidth: .infinity)
            .background(
                CaptainTopRoundedShape(radius: 26)
                    .fill(CaptainColors.surface)
                    .ignoresSafeArea(edges: .bottom)
            )
            .overlay(
                CaptainTopRoundedShape(radius: 26)
                    .stroke(
                        LinearGradient(
                            colors: [CaptainColors.glassTopHighlight, CaptainColors.cardBorder],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                    .ignoresSafeArea(edges: .bottom)
            )
            .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.24 : 0.08), radius: 8, y: -3)
        }
    }

    private func sheetKpiCard(value: String, label: String, valueColor: Color) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(valueColor)
                .yabaTabularNumerals()
                .lineLimit(1)
            Text(label)
                .font(YabaTypography.labelSmall)
                .foregroundColor(CaptainColors.textMuted)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CaptainColors.surface))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1))
    }

    // MARK: - Demand Hotspots Card (Screen 31)

    private var demandHotspotsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(CaptainColors.greenBright)
                            .frame(width: 8, height: 8)
                        Text(language.tr("مناطق الطلب المباشر (أعلى 3)", "Live Demand Hotspots (Top 3)"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.textPrimary)
                    }
                    Text(language.tr("الطلب الحالي المباشر", "Live current demand"))
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(CaptainColors.greenBright)
                }
                Spacer()
                Button {
                    CaptainSoundManager.shared.playInteractiveTap()
                    Task { await store.loadDemandHotspots() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(CaptainColors.textPrimary)
                        .frame(width: 34, height: 34)
                }
            }

            // Mode switcher: الأكثر طلباً | الأنسب إليّ
            HStack(spacing: 8) {
                ForEach(HotspotMode.allCases, id: \.self) { mode in
                    let selected = store.hotspotsMode == mode
                    Button {
                        CaptainSoundManager.shared.playInteractiveTap()
                        store.hotspotsMode = mode
                        Task { await store.loadDemandHotspots() }
                    } label: {
                        Text(mode.title(for: language))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(selected ? CaptainColors.textPrimary : CaptainColors.textMuted)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(selected ? CaptainColors.surfaceElevated : CaptainColors.bgDeep)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(selected ? CaptainColors.cream : CaptainColors.cardBorder, lineWidth: 1.2)
                            )
                    }
                }
            }

            // Service Filter Chips: الكل | تكسي | توصيل
            HStack(spacing: 8) {
                ForEach(HotspotServiceFilter.allCases, id: \.self) { filter in
                    let selected = store.hotspotsServiceFilter == filter
                    Button {
                        CaptainSoundManager.shared.playInteractiveTap()
                        store.hotspotsServiceFilter = filter
                        Task { await store.loadDemandHotspots() }
                    } label: {
                        Text(filter.title(for: language))
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(selected ? CaptainColors.textPrimary : CaptainColors.textMuted)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(
                                Capsule().fill(selected ? CaptainColors.surfaceElevated : CaptainColors.bgDeep)
                            )
                            .overlay(
                                Capsule().stroke(selected ? CaptainColors.cream : CaptainColors.cardBorder, lineWidth: 1)
                            )
                    }
                }
                Spacer()
            }

            if store.isLoadingHotspots {
                HStack {
                    Spacer()
                    ProgressView().tint(CaptainColors.cream)
                    Spacer()
                }
                .padding(.vertical, 12)
            } else if let err = store.hotspotsError, !err.isEmpty {
                HStack {
                    Text(language.tr("تعذر تحميل مناطق الطلب حالياً.", "Unable to load hotspots right now."))
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(CaptainColors.redSoftInk)
                    Spacer()
                    Button(language.tr("إعادة المحاولة", "Retry")) {
                        Task { await store.loadDemandHotspots() }
                    }
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(CaptainColors.cream)
                }
            } else if let snapshot = store.hotspotsSnapshot, !snapshot.zones.isEmpty {
                ForEach(snapshot.zones) { zone in
                    HStack(spacing: 10) {
                        Text("\(zone.rank)")
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(CaptainColors.creamDarkInk)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(CaptainColors.amberGold))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(zone.zoneNameAr)
                                .font(YabaTypography.titleSmallBold)
                                .foregroundColor(CaptainColors.textPrimary)
                                .lineLimit(1)
                            Text(
                                language.tr(
                                    "\(zone.waitingRequestsCount) طلب بانتظار كابتن",
                                    "\(zone.waitingRequestsCount) live requests"
                                )
                            )
                            .font(YabaTypography.labelSmall)
                            .foregroundColor(CaptainColors.greenBright)
                        }
                        Spacer()
                        Button {
                            openExternalNavigation(lat: zone.lat, lng: zone.lng, label: zone.zoneNameAr)
                        } label: {
                            Text(language.tr("افتح الطريق", "Navigate"))
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(CaptainColors.creamDarkInk)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(CaptainColors.cream))
                        }
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.bgDeep))
                }
            } else {
                Text(language.tr("لا توجد مناطق مزدحمة كافية حالياً في محافظتك.", "No hotspot zones right now in your area."))
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(CaptainColors.textMuted)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(CaptainColors.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1))
    }

    // MARK: - Live Radar Requests & Active Trip Panels

    private var incomingRadarRequestsSection: some View {
        let requests = store.radarSnapshot.requests
        let safeIndex = min(focusedRadarIndex, max(0, requests.count - 1))
        return VStack(spacing: 10) {
            if let rest = store.activeRestriction, rest.isActive {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(CaptainColors.redDanger)
                    Text(
                        language.tr(
                            "حسابك مقيد مؤقتاً (\(BaghdadPeriodClock.formatCountdownMMSS(max(0, rest.remainingSeconds)))) — راجع المخالفات",
                            "Temporary restriction active (\(BaghdadPeriodClock.formatCountdownMMSS(max(0, rest.remainingSeconds))))"
                        )
                    )
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(CaptainColors.redSoftInk)
                    Spacer()
                    Button(language.tr("التفاصيل", "Details")) {
                        store.activeDestination = .violations
                    }
                    .font(YabaTypography.labelSmallExtraBold)
                    .foregroundColor(CaptainColors.cream)
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.redBg))
            }

            if store.isOnline, let hotspots = store.hotspotsSnapshot, !hotspots.zones.isEmpty {
                let totalWaiting = hotspots.zones.prefix(15).reduce(0) { $0 + $1.waitingRequestsCount }
                HStack(spacing: 8) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(CaptainColors.amberGold)
                    Text(
                        language.tr(
                            "ذروة الطلب: \(totalWaiting) طلب في \(min(15, hotspots.zones.count)) مناطق نشطة",
                            "Peak Demand: \(totalWaiting) requests across \(min(15, hotspots.zones.count)) hot zones"
                        )
                    )
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(CaptainColors.textPrimary)
                    .yabaTabularNumerals()
                    Spacer()
                    if store.uiFeatures.vipCenterEnabled {
                        Button {
                            store.showVipHubSheet = true
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "crown.fill")
                                Text("VIP \(store.vipStatus.currentLevel)")
                            }
                            .font(YabaTypography.labelSmallExtraBold)
                            .foregroundColor(Color(hex: 0x111111))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color(hex: 0xF5D061)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.surfaceElevated))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CaptainColors.amberGold.opacity(0.35), lineWidth: 1))
            }

            if !requests.isEmpty {
                let req = requests[safeIndex]
                let tripModeLabel: String = {
                    switch req.tripMode {
                    case .roundTrip: return language.tr("ذهاب وإياب", "Round trip", "چوون و گەڕانەوە")
                    case .twoStops: return language.tr("وجهتين", "Two stops", "دوو وێستگە")
                    case .oneWay: return language.tr("ذهاب فقط", "One way", "تەنها چوون")
                    }
                }()
                let paymentLabel = req.paymentMethod == "wallet"
                    ? language.tr("محفظة يابا", "Wallet", "جزدان")
                    : language.tr("نقداً", "Cash", "کاش")

                CaptainDarkCard(background: CaptainColors.surfaceElevated, cornerRadius: 16, padding: 14) {
                    // Header row: Vehicle Class + Trip Mode + Rating/Badges + Multi-offer pager
                    HStack(spacing: 6) {
                        Text(req.classNameAr)
                            .font(YabaTypography.labelMediumExtraBold)
                            .foregroundColor(CaptainColors.creamDarkInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(CaptainColors.cream))

                        Text(tripModeLabel)
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(CaptainColors.greenBright)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(CaptainColors.greenTintBg))
                            .overlay(Capsule().stroke(CaptainColors.greenBorder, lineWidth: 1))

                        if req.familyRide {
                            Text(language.tr("عائلة · \(req.passengerCount)", "Family · \(req.passengerCount)"))
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(CaptainColors.amberGold)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(CaptainColors.amberBg))
                        }

                        if let rating = req.passengerRating, rating > 0 {
                            Text(String(format: "★ %.1f", rating))
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(CaptainColors.amberGold)
                                .yabaTabularNumerals()
                        }

                        Spacer()

                        if requests.count > 1 {
                            HStack(spacing: 6) {
                                Button {
                                    focusedRadarIndex = (safeIndex - 1 + requests.count) % requests.count
                                } label: {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(CaptainColors.cream)
                                }
                                Text("\(safeIndex + 1)/\(requests.count)")
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(CaptainColors.textMuted)
                                    .yabaTabularNumerals()
                                Button {
                                    focusedRadarIndex = (safeIndex + 1) % requests.count
                                } label: {
                                    Image(systemName: "chevron.left")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(CaptainColors.cream)
                                }
                            }
                        }
                    }

                    // Prominent Expected Fare + Payment Method Bar
                    HStack(alignment: .center, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(language.tr("الأجرة المتوقعة", "Estimated Fare", "کرێی چاوەڕوانکراو"))
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(CaptainColors.textMuted)
                            Text(req.fareIqd.map { BaghdadPeriodClock.formatIqd($0, language: language) } ?? language.tr("حسب التسعيرة", "Metered fare"))
                                .font(YabaTypography.titleLargeExtraBold)
                                .foregroundColor(CaptainColors.greenBright)
                                .yabaTabularNumerals()
                        }
                        Spacer()
                        Label(
                            paymentLabel,
                            systemImage: req.paymentMethod == "wallet" ? "wallet.pass.fill" : "banknote.fill"
                        )
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(CaptainColors.textPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(CaptainColors.card))
                        .overlay(Capsule().stroke(CaptainColors.cardBorder, lineWidth: 1))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.bgDeep))

                    CaptainRadarOfferCountdownView(
                        tripId: req.tripId,
                        serverExpiresAtIso: req.expiresAtIso,
                        paymentMethod: req.paymentMethod
                    )

                    // Pickup & Trip Distance / Time Pills
                    let pickupEtaMins = max(1, Int((Double(req.distanceToPickupM) / 450.0).rounded()))
                    let toPickupText = req.distanceToPickupM > 0
                        ? (req.distanceToPickupM >= 1000
                            ? language.tr(String(format: "يبعد %.1f كم (%d د)", Double(req.distanceToPickupM) / 1000.0, pickupEtaMins), String(format: "%.1f km (%dm) away", Double(req.distanceToPickupM) / 1000.0, pickupEtaMins))
                            : language.tr("يبعد \(req.distanceToPickupM) م (\(pickupEtaMins) د)", "\(req.distanceToPickupM)m (\(pickupEtaMins)m) away"))
                        : nil
                    let distanceKmText = req.routeDistanceM.flatMap { m -> String? in
                        guard m > 0 else { return nil }
                        return m >= 1000 ? language.tr(String(format: "%.1f كم", Double(m) / 1000.0), String(format: "%.1f km", Double(m) / 1000.0)) : language.tr("\(m) م", "\(m) m")
                    }
                    let etaText = req.estimatedDurationS.map { s in
                        language.tr("\(max(1, Int((Double(s) / 60.0).rounded()))) د", "\(max(1, Int((Double(s) / 60.0).rounded())))m")
                    }

                    HStack(spacing: 10) {
                        if let toPickupText {
                            Label(toPickupText, systemImage: "location.circle.fill")
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(CaptainColors.greenBright)
                        }
                        if let distanceKmText {
                            Label(distanceKmText, systemImage: "road.lanes")
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(CaptainColors.textPrimary)
                        }
                        if let etaText {
                            Label(etaText, systemImage: "clock")
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(CaptainColors.textPrimary)
                        }
                    }
                    .yabaTabularNumerals()

                    // Precise Pickup, Optional Stop, and Precise Dropoff
                    let pickupText: String = {
                        let cleanedArea = (req.pickupArea ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        let specificArea = (cleanedArea == "بغداد" || cleanedArea.lowercased() == "baghdad") ? "" : cleanedArea
                        let gateParts = [req.pickupGateLabel, req.pickupLandmarkNote]
                            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                        let gate = gateParts.joined(separator: " · ")
                        if !specificArea.isEmpty && !gate.isEmpty && !specificArea.contains(gate) {
                            return "\(specificArea) — \(gate)"
                        }
                        if !specificArea.isEmpty { return specificArea }
                        if !gate.isEmpty { return gate }
                        if !cleanedArea.isEmpty { return cleanedArea }
                        return language.tr("نقطة الانطلاق المحددة", "Pinned pickup spot")
                    }()

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Circle().fill(CaptainColors.greenBright).frame(width: 8, height: 8)
                            Text(language.tr("الانطلاق:", "Pickup:"))
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(CaptainColors.textMuted)
                            Text(pickupText)
                                .font(YabaTypography.titleSmallBold)
                                .foregroundColor(CaptainColors.textPrimary)
                                .lineLimit(2)
                        }

                        let normalizedDropoff = (req.dropoffArea ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        let normalizedPickup = (req.pickupArea ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        let cleanStops = req.stopAreas
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { stop in
                                !stop.isEmpty &&
                                stop.lowercased() != normalizedDropoff &&
                                stop.lowercased() != normalizedPickup
                            }
                        if !cleanStops.isEmpty {
                            HStack(spacing: 6) {
                                Circle().fill(CaptainColors.amberGold).frame(width: 8, height: 8)
                                Text(language.tr("توقف:", "Stop:"))
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(CaptainColors.amberGold)
                                Text(cleanStops.joined(separator: " ← "))
                                    .font(YabaTypography.bodySmallBold)
                                    .foregroundColor(CaptainColors.textPrimary)
                                    .lineLimit(1)
                            }
                        }

                        if let drop = req.dropoffArea?.trimmingCharacters(in: .whitespacesAndNewlines), !drop.isEmpty {
                            HStack(spacing: 6) {
                                Circle().fill(CaptainColors.cream).frame(width: 8, height: 8)
                                Text(language.tr("الوجهة:", "Dropoff:"))
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(CaptainColors.textMuted)
                                Text(drop)
                                    .font(YabaTypography.bodySmallBold)
                                    .foregroundColor(CaptainColors.textSecondary)
                                    .lineLimit(2)
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        Button {
                            store.dismissRadarRequest(req.tripId)
                        } label: {
                            Text(language.tr("تجاهل", "Ignore"))
                                .font(YabaTypography.titleSmallBold)
                                .foregroundColor(CaptainColors.redSoftInk)
                                .frame(width: 84, height: 46)
                                .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.redBg))
                        }

                        Button {
                            Task { await store.acceptRadarTrip(req.tripId) }
                        } label: {
                            HStack(spacing: 8) {
                                if store.isAcceptingTripId == req.tripId {
                                    ProgressView().tint(CaptainColors.creamDarkInk)
                                    Text(language.tr("جارٍ القبول...", "Accepting..."))
                                        .font(YabaTypography.titleSmallExtraBold)
                                } else {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.system(size: 16, weight: .bold))
                                    Text(language.tr("قبول الطلب", "Accept Request"))
                                        .font(YabaTypography.titleSmallExtraBold)
                                }
                            }
                            .foregroundColor(CaptainColors.creamDarkInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.cream))
                        }
                        .disabled(store.isAcceptingTripId != nil)
                    }
                }
            }
        }
    }

    private func activeTripPanel(_ trip: ActiveTripSummary) -> some View {
        let pickupLabel = language == .english && !trip.pickup.addressEn.isEmpty
            ? trip.pickup.addressEn
            : trip.pickup.addressAr
        let dropoffLabel = language == .english && !trip.dropoff.addressEn.isEmpty
            ? trip.dropoff.addressEn
            : trip.dropoff.addressAr

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(trip.stage.localizedTitle(for: language))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(CaptainColors.greenBright)
                Spacer()
                Text(BaghdadPeriodClock.formatIqd(trip.fareIqd, language: language))
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(CaptainColors.cream)
                    .yabaTabularNumerals()
            }

            if trip.stage == .arrived {
                CaptainArrivalWaitBannerView(arrivedDate: store.arrivalDate(for: trip))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(language.tr("من: \(pickupLabel)", "From: \(pickupLabel)"))
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(CaptainColors.textPrimary)
                    .lineLimit(1)
                Text(language.tr("إلى: \(dropoffLabel)", "To: \(dropoffLabel)"))
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(CaptainColors.textMuted)
                    .lineLimit(1)
            }

            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        let target = trip.stage == .inProgress ? trip.dropoff : trip.pickup
                        if target.lat != 0 || target.lng != 0 {
                            let label = target.addressAr.isEmpty ? target.addressEn : target.addressAr
                            openExternalNavigation(lat: target.lat, lng: target.lng, label: label)
                        }
                    } label: {
                        Label(language.tr("الملاحة", "Navigate"), systemImage: "location.fill")
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(CaptainColors.textPrimary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.card))
                    }

                    Button {
                        let target = trip.stage == .inProgress ? trip.dropoff : trip.pickup
                        if target.lat != 0 || target.lng != 0 {
                            let label = target.addressAr.isEmpty ? target.addressEn : target.addressAr
                            navManager.openChooser(lat: target.lat, lng: target.lng, label: label)
                        }
                    } label: {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundColor(CaptainColors.cream)
                            .frame(width: 40, height: 40)
                            .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.card))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(CaptainColors.cardBorder, lineWidth: 1))
                    }
                    .accessibilityLabel(language.tr("تغيير تطبيق الملاحة", "Change navigation app"))

                    if let rawPhone = trip.captain?.phoneMasked ?? store.currentSession?.phoneE164,
                       !rawPhone.isEmpty,
                       !rawPhone.contains("*") {
                        let digits = rawPhone.filter { $0.isNumber || $0 == "+" }
                        if let telUrl = URL(string: "tel://\(digits)") {
                            Button {
                                UIApplication.shared.open(telUrl)
                            } label: {
                                Image(systemName: "phone.fill")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(CaptainColors.greenBright)
                                    .frame(width: 40, height: 40)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.card))
                            }
                        }
                        if let smsUrl = URL(string: "sms:\(digits)") {
                            Button {
                                UIApplication.shared.open(smsUrl)
                            } label: {
                                Image(systemName: "ellipsis.message.fill")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(CaptainColors.cream)
                                    .frame(width: 40, height: 40)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.card))
                            }
                        }
                    }
                }

                HStack(spacing: 8) {
                    Button {
                        Task { await store.loadTripChatMessages() }
                        showTripChatSheet = true
                    } label: {
                        Label(language.tr("المحادثة", "Chat"), systemImage: "message.fill")
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(CaptainColors.textPrimary)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.card))
                    }

                    if trip.stage == .inProgress {
                        Button {
                            showEmergencyTermSheet = true
                        } label: {
                            Label(language.tr("طوارئ", "SOS"), systemImage: "exclamationmark.shield.fill")
                                .font(YabaTypography.labelLargeBold)
                                .foregroundColor(CaptainColors.redSoftInk)
                                .lineLimit(1)
                                .frame(minWidth: 104)
                                .padding(.horizontal, 12)
                                .frame(height: 40)
                                .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.redBg))
                        }
                    } else {
                        Button {
                            showCancelTripSheet = true
                        } label: {
                            Text(language.tr("إلغاء", "Cancel"))
                                .font(YabaTypography.labelLargeBold)
                                .foregroundColor(CaptainColors.redSoftInk)
                                .lineLimit(1)
                                .frame(minWidth: 96)
                                .padding(.horizontal, 12)
                                .frame(height: 40)
                                .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.redBg))
                        }
                    }
                }
            }

            if trip.stage == .inProgress && trip.earlyEndStatus != nil {
                Button {
                    Task { await store.completeEarlyTermination() }
                } label: {
                    Text(language.tr("تأكيد الإنهاء المبكر عند الوقفة", "Confirm Early Dropoff"))
                        .font(YabaTypography.labelLargeExtraBold)
                        .foregroundColor(CaptainColors.creamDarkInk)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.amberGold))
                }
            }

            // Next Stage CTA
            let actionSpec: (action: String, label: String)? = {
                switch trip.stage {
                case .accepted:
                    return ("arrive", language.tr("وصلت لنقطة الانطلاق", "Arrived at Pickup"))
                case .arrived:
                    return ("start", language.tr("بدء الرحلة", "Start Trip"))
                case .inProgress:
                    return ("complete", language.tr("إنهاء الرحلة", "Complete Trip"))
                default:
                    return nil
                }
            }()

            if let spec = actionSpec {
                let isBusy = (store.isTransitioningTripAction == trip.tripId)
                Button {
                    Task { await store.transitionActiveTrip(action: spec.action) }
                } label: {
                    HStack(spacing: 8) {
                        if isBusy {
                            ProgressView()
                                .tint(CaptainColors.creamDarkInk)
                        }
                        Text(spec.label)
                            .font(YabaTypography.titleMediumExtraBold)
                    }
                    .foregroundColor(CaptainColors.creamDarkInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.cream))
                }
                .disabled(isBusy)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 16).fill(CaptainColors.surfaceElevated))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(CaptainColors.greenBorder, lineWidth: 1))
    }

    // MARK: - Ride Categories Sheet (Screen 07)

    private var radarClassesBottomSheet: some View {
        let classes = store.radarClasses.classes
        let vehicleLabel = store.radarClasses.vehicleLabel ?? language.tr("مركبة معتمدة", "Approved vehicle")
        let seats = store.radarClasses.seatCount ?? 4

        return VStack(alignment: .leading, spacing: 14) {
            Text(language.tr("فئات الطلبات", "Ride classes"))
                .font(YabaTypography.headlineSmall)
                .foregroundColor(CaptainColors.textPrimary)

            Text(
                language.tr(
                    "المركبة: \(seats) مقاعد • \(vehicleLabel)\nتظهر هنا فقط الفئات التي اعتمدتها الإدارة لمركبتك.",
                    "Vehicle: \(seats) seats • \(vehicleLabel)\nOnly admin-approved classes for your vehicle are shown."
                )
            )
            .font(YabaTypography.bodyMedium)
            .foregroundColor(CaptainColors.textMuted)

            Button {
                draftSelectAllClasses.toggle()
                if draftSelectAllClasses {
                    draftSelectedClasses = Set(classes.map(\.code))
                }
            } label: {
                HStack {
                    Text(language.tr("كل الفئات المعتمدة", "All approved classes"))
                        .font(YabaTypography.titleMedium)
                        .foregroundColor(CaptainColors.textPrimary)
                    Spacer()
                    Image(systemName: draftSelectAllClasses ? "checkmark.square.fill" : "square")
                        .font(.system(size: 20))
                        .foregroundColor(draftSelectAllClasses ? CaptainColors.cream : CaptainColors.textMuted)
                }
                .padding(.vertical, 6)
            }

            Divider().background(CaptainColors.cardBorder)

            ForEach(classes) { option in
                let isSelected = draftSelectAllClasses || draftSelectedClasses.contains(option.code)
                Button {
                    if draftSelectAllClasses {
                        draftSelectAllClasses = false
                        draftSelectedClasses = Set(classes.map(\.code).filter { $0 != option.code })
                    } else if draftSelectedClasses.contains(option.code) {
                        draftSelectedClasses.remove(option.code)
                    } else {
                        draftSelectedClasses.insert(option.code)
                        if draftSelectedClasses.count == classes.count {
                            draftSelectAllClasses = true
                        }
                    }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(language.tr(option.nameAr, option.nameEn))
                                .font(YabaTypography.titleSmallBold)
                                .foregroundColor(CaptainColors.textPrimary)
                            Text(language.tr("حتى \(option.maxPassengers) ركاب", "Up to \(option.maxPassengers) passengers"))
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(CaptainColors.textMuted)
                        }
                        Spacer()
                        Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                            .font(.system(size: 20))
                            .foregroundColor(isSelected ? CaptainColors.cream : CaptainColors.textMuted)
                    }
                    .padding(.vertical, 4)
                }
            }

            Spacer()

            Button {
                Task {
                    let payload: [String]? = draftSelectAllClasses ? nil : Array(draftSelectedClasses)
                    await store.saveRadarClasses(selectedCodes: payload)
                }
            } label: {
                HStack {
                    if store.isSavingRadarClasses {
                        ProgressView().tint(CaptainColors.creamDarkInk)
                    } else {
                        Text(language.tr("تم", "Done"))
                            .font(YabaTypography.titleMediumExtraBold)
                    }
                }
                .foregroundColor(CaptainColors.creamDarkInk)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.cream))
            }
            .disabled(store.isSavingRadarClasses)
        }
        .padding(20)
        .background(CaptainColors.surface.ignoresSafeArea())
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private var cancelTripReasonSheet: some View {
        let reasons: [(code: String, ar: String, en: String)] = [
            ("emergency_vehicle", "عطل مفاجئ في المركبة", "Vehicle issue"),
            ("passenger_no_show", "لم يظهر الراكب في نقطة الالتقاء", "Passenger no-show"),
            ("passenger_asked", "الراكب طلب الإلغاء", "Passenger asked to cancel"),
            ("other", "سبب آخر", "Other reason")
        ]
        return VStack(alignment: .leading, spacing: 12) {
            Text(language.tr("إلغاء الرحلة", "Cancel Trip"))
                .font(YabaTypography.headlineSmall)
                .foregroundColor(CaptainColors.textPrimary)

            ForEach(reasons, id: \.code) { r in
                Button {
                    cancelReasonCode = r.code
                } label: {
                    HStack {
                        Image(systemName: cancelReasonCode == r.code ? "largecircle.fill.circle" : "circle")
                            .foregroundColor(cancelReasonCode == r.code ? CaptainColors.cream : CaptainColors.textMuted)
                        Text(language.tr(r.ar, r.en))
                            .font(YabaTypography.bodyMediumBold)
                            .foregroundColor(CaptainColors.textPrimary)
                        Spacer()
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.card))
                }
            }

            TextField(language.tr("ملاحظة اختيارية...", "Optional note..."), text: $cancelNote)
                .font(YabaTypography.bodyMedium)
                .foregroundColor(CaptainColors.textPrimary)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.bgDeep))

            Button {
                showCancelTripSheet = false
                Task {
                    await store.transitionActiveTrip(action: "cancel", reason: cancelNote.isEmpty ? cancelReasonCode : cancelNote)
                    cancelNote = ""
                }
            } label: {
                Text(language.tr("تأكيد الإلغاء", "Confirm Cancellation"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.redDanger))
            }
        }
        .padding(20)
        .background(CaptainColors.surface.ignoresSafeArea())
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func prepareClassesSheetDraft() {
        draftSelectAllClasses = store.radarClasses.allSelected
        draftSelectedClasses = Set(store.radarClasses.selectedCodes)
    }

    private func openExternalNavigation(lat: Double, lng: Double, label: String? = nil) {
        navManager.requestNavigation(lat: lat, lng: lng, label: label)
    }

    @ViewBuilder
    private func captainDestinationChangeOverlay(_ change: TripDestinationChangeRecord) -> some View {
        CaptainDarkCard(background: CaptainColors.surfaceElevated, borderColor: CaptainColors.amberGold, cornerRadius: 18, padding: 14) {
            HStack {
                Text(language.tr("طلب تغيير الوجهة من الراكب", "Passenger Destination Change"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(CaptainColors.amberGold)
                Spacer()
                Text(BaghdadPeriodClock.formatIqd(change.newTotalFareIqd, language: language))
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(CaptainColors.greenBright)
                    .yabaTabularNumerals()
            }

            if let drop = change.dropoff {
                Text(drop.addressAr.isEmpty ? drop.addressEn : drop.addressAr)
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(CaptainColors.textPrimary)
                    .lineLimit(2)
            }

            Text(
                language.tr(
                    "السعر السابق: \(BaghdadPeriodClock.formatIqd(change.oldFareIqd, language: language)) • الفرق: +\(BaghdadPeriodClock.formatIqd(change.differenceIqd, language: language))",
                    "Previous: \(BaghdadPeriodClock.formatIqd(change.oldFareIqd, language: language))"
                )
            )
            .font(YabaTypography.labelSmall)
            .foregroundColor(CaptainColors.textMuted)
            .yabaTabularNumerals()

            HStack(spacing: 10) {
                Button {
                    Task { await store.respondDestinationChange(changeId: change.id, accept: false) }
                } label: {
                    Text(language.tr("رفض", "Decline"))
                        .font(YabaTypography.titleSmallBold)
                        .foregroundColor(CaptainColors.redSoftInk)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.redBg))
                }
                .disabled(store.isRespondingDestChange)

                Button {
                    Task { await store.respondDestinationChange(changeId: change.id, accept: true) }
                } label: {
                    Text(language.tr("موافقة على المسار الجديد", "Accept New Route"))
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(CaptainColors.creamDarkInk)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.cream))
                }
                .disabled(store.isRespondingDestChange)
            }
        }
    }

    private var emergencyTerminationSheet: some View {
        let reasons: [(code: String, ar: String, en: String)] = [
            ("safety_issue", "مشكلة أمنية أو سلامة شخصية", "Safety threat"),
            ("vehicle_breakdown", "عطل ميكانيكي يمنع إكمال المسير", "Vehicle breakdown"),
            ("medical_emergency", "حالة طبية طارئة", "Medical emergency"),
            ("passenger_misconduct", "سلوك غير مناسب من الراكب", "Passenger misconduct")
        ]
        return VStack(alignment: .leading, spacing: 12) {
            Text(language.tr("إنهاء طارئ للرحلة", "Emergency Trip Termination"))
                .font(YabaTypography.headlineSmall)
                .foregroundColor(CaptainColors.redSoftInk)

            ForEach(reasons, id: \.code) { r in
                Button {
                    emergencyReasonCode = r.code
                } label: {
                    HStack {
                        Image(systemName: emergencyReasonCode == r.code ? "largecircle.fill.circle" : "circle")
                            .foregroundColor(emergencyReasonCode == r.code ? CaptainColors.redDanger : CaptainColors.textMuted)
                        Text(language.tr(r.ar, r.en))
                            .font(YabaTypography.bodyMediumBold)
                            .foregroundColor(CaptainColors.textPrimary)
                        Spacer()
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.card))
                }
            }

            TextField(language.tr("تفاصيل إضافية (اختياري)...", "Optional notes..."), text: $emergencyNotes)
                .font(YabaTypography.bodyMedium)
                .foregroundColor(CaptainColors.textPrimary)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.bgDeep))

            Button {
                showEmergencyTermSheet = false
                let code = emergencyReasonCode
                let notes = emergencyNotes
                emergencyNotes = ""
                Task { await store.emergencyTerminateTrip(reasonCode: code, notes: notes) }
            } label: {
                Text(language.tr("تأكيد الإنهاء الطارئ", "Confirm Emergency End"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.redDanger))
            }
        }
        .padding(20)
        .background(CaptainColors.surface.ignoresSafeArea())
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func settlementSheet(_ trip: ActiveTripSummary) -> some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    CaptainDarkCard(background: CaptainColors.greenTintBg, borderColor: CaptainColors.greenBorder) {
                        Text(language.tr("تم إنهاء الرحلة بنجاح ✓", "Trip Completed ✓"))
                            .font(YabaTypography.titleMediumExtraBold)
                            .foregroundColor(CaptainColors.greenBright)
                        Text(BaghdadPeriodClock.formatIqd(trip.fareIqd, language: language))
                            .font(YabaTypography.displayLarge)
                            .foregroundColor(CaptainColors.textPrimary)
                            .yabaTabularNumerals()
                        Text(
                            trip.paymentMethod == "wallet"
                                ? language.tr("مدفوعة عبر محفظة الراكب", "Paid via passenger wallet")
                                : language.tr("نقداً عند الوصول (0% عمولة)", "Cash on arrival (0% commission)")
                        )
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(CaptainColors.textMuted)
                    }

                    CaptainDarkCard {
                        Text(language.tr("تقييم الراكب", "Rate Passenger"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.textPrimary)
                        HStack(spacing: 10) {
                            ForEach(1...5, id: \.self) { star in
                                Button {
                                    settlementStars = star
                                } label: {
                                    Image(systemName: star <= settlementStars ? "star.fill" : "star")
                                        .font(.system(size: 24))
                                        .foregroundColor(star <= settlementStars ? Color(hex: 0xD4AF37) : CaptainColors.textMuted)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        Button(language.tr("إرسال التقييم", "Submit Rating")) {
                            Task { await store.rateSettlementPassenger(tripId: trip.tripId, stars: settlementStars, comment: nil) }
                        }
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(CaptainColors.cream)
                    }

                    if showDisputeBox {
                        CaptainDarkCard {
                            TextField(language.tr("اشرح مشكلة الدفع...", "Describe cash dispute..."), text: $settlementDisputeReason)
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.bgDeep))
                            Button {
                                let reason = settlementDisputeReason
                                settlementDisputeReason = ""
                                Task { await store.disputeSettlementCash(tripId: trip.tripId, reason: reason) }
                            } label: {
                                Text(language.tr("إرسال النزاع للدعم", "Send Dispute"))
                                    .font(YabaTypography.titleSmallBold)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.redDanger))
                            }
                            .disabled(settlementDisputeReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }

                    Button {
                        Task { await store.confirmSettlementCash(tripId: trip.tripId) }
                    } label: {
                        Text(language.tr("تأكيد استلام المبلغ وإغلاق", "Confirm Payment & Close"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.creamDarkInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.cream))
                    }
                    .disabled(store.isSubmittingSettlement)

                    Button {
                        showDisputeBox.toggle()
                    } label: {
                        Text(language.tr("الإبلاغ عن نزاع بالدفع", "Report Cash Dispute"))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(CaptainColors.redSoftInk)
                    }
                }
                .padding(16)
            }
            .background(CaptainColors.bgDeep.ignoresSafeArea())
            .navigationTitle(language.tr("تسوية الرحلة", "Trip Settlement"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}

private struct CaptainDestinationModeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    @State private var query: String = ""
    @State private var results: [PlaceSuggestion] = []
    @State private var isSearching: Bool = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(
                        language.tr(
                            "المتبقي اليوم: \(store.serverDestinationMode.remainingUses) من \(store.serverDestinationMode.dailyLimit)",
                            "Remaining today: \(store.serverDestinationMode.remainingUses) of \(store.serverDestinationMode.dailyLimit)"
                        )
                    )
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(CaptainColors.cream)
                    .yabaTabularNumerals()

                    if store.returnToHomeEnabled {
                        HStack {
                            Text(language.tr("الوجهة النشطة: \(store.returnHomeDestinationZone)", "Active target: \(store.returnHomeDestinationZone)"))
                                .font(YabaTypography.bodySmallBold)
                                .foregroundColor(CaptainColors.textPrimary)
                            Spacer()
                            Button(language.tr("إيقاف", "Disable"), role: .destructive) {
                                Task {
                                    await store.setDestinationMode(enabled: false)
                                    dismiss()
                                }
                            }
                            .font(YabaTypography.labelMediumBold)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.surfaceElevated))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                TextField(language.tr("ابحث عن منطقة أو نقطة باتجاه بيتك...", "Search district or landmark toward home..."), text: $query)
                    .font(YabaTypography.bodyLarge)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.surfaceElevated))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cardBorder, lineWidth: 1))
                    .task(id: query) {
                        let clean = query.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard clean.count >= 2 else {
                            results = []
                            return
                        }
                        try? await Task.sleep(nanoseconds: 250_000_000)
                        guard !Task.isCancelled else { return }
                        isSearching = true
                        defer { isSearching = false }
                        let coord = store.hasGpsFix ? store.captainCoordinate : GeoMath.baghdadCenter.coordinate
                        results = (try? await store.apiClient.searchPlaces(
                            SearchPlacesRequest(query: clean, cityId: 1, latitude: coord.latitude, longitude: coord.longitude, limit: 12)
                        )) ?? []
                    }

                if isSearching {
                    ProgressView().tint(CaptainColors.cream)
                }

                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(results) { place in
                            Button {
                                Task {
                                    await store.setDestinationMode(
                                        enabled: true,
                                        zoneAr: place.nameAr,
                                        zoneEn: place.nameEn ?? place.nameAr,
                                        targetLat: place.latitude,
                                        targetLng: place.longitude
                                    )
                                    dismiss()
                                }
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(place.nameAr)
                                        .font(YabaTypography.titleSmallBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                    if let area = place.areaAr ?? place.districtNameAr {
                                        Text("\(place.governorateNameAr) • \(area)")
                                            .font(YabaTypography.labelSmall)
                                            .foregroundColor(CaptainColors.textMuted)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.surface))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cardBorder, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(16)
            .background(CaptainColors.bgDeep.ignoresSafeArea())
            .navigationTitle(language.tr("اتجاهي للبيت", "Toward Home Mode"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("إغلاق", "Close")) { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}

private struct CaptainTopRoundedShape: Shape {
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let bezier = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: [.topLeft, .topRight],
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(bezier.cgPath)
    }
}

private struct CaptainDraggableSheetContainer<Content: View>: View {
    let onToggleDetent: (Bool) -> Void
    @ViewBuilder let content: () -> Content
    @GestureState private var dragOffset: CGFloat = 0

    var body: some View {
        let clampedOffset = max(0, min(140, dragOffset))
        content()
            .offset(y: clampedOffset)
            .gesture(
                DragGesture(minimumDistance: 12, coordinateSpace: .local)
                    .updating($dragOffset) { value, state, _ in
                        if abs(value.translation.height) >= abs(value.translation.width) {
                            state = value.translation.height
                        }
                    }
                    .onEnded { value in
                        if value.translation.height < -48 {
                            onToggleDetent(true)
                        } else if value.translation.height > 48 {
                            onToggleDetent(false)
                        }
                    }
            )
    }
}

private struct CaptainRadarOfferCountdownView: View {
    @Environment(\.yabaLanguage) private var language
    let tripId: String
    let serverExpiresAtIso: String?
    let paymentMethod: String

    @State private var firstSeenAt: Date = Date()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let waveRemaining = max(0, 30 - Int(context.date.timeIntervalSince(firstSeenAt)))
            let serverRemaining = serverExpiresAtIso.flatMap(YabaDateParser.parseISO8601).map {
                max(0, Int($0.timeIntervalSince(context.date)))
            }
            let remSec: Int = {
                if let srv = serverRemaining {
                    // Use authentic offer window if server sends 5-45s, otherwise cap wave timer to 30s.
                    return srv <= 45 ? srv : min(waveRemaining, srv)
                }
                return waveRemaining
            }()

            HStack(spacing: 6) {
                Image(systemName: "clock.fill")
                    .font(.system(size: 11))
                Text(language.tr("ينتهي العرض خلال \(remSec) ث", "Offer expires in \(remSec)s"))
                    .font(YabaTypography.labelSmallBold)
                    .yabaTabularNumerals()
                Spacer()
            }
            .foregroundColor(remSec <= 15 ? CaptainColors.redSoftInk : CaptainColors.amberGold)
        }
        .onChange(of: tripId) { _ in
            firstSeenAt = Date()
        }
    }
}

private struct CaptainArrivalWaitBannerView: View {
    @Environment(\.yabaLanguage) private var language
    let arrivedDate: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let elapsed = max(0, Int(context.date.timeIntervalSince(arrivedDate)))
            let remaining = max(0, 300 - elapsed)
            HStack {
                Image(systemName: "hourglass")
                    .foregroundColor(remaining == 0 ? CaptainColors.greenBright : CaptainColors.amberGold)
                Text(
                    remaining > 0
                        ? language.tr("انتظار الراكب: \(BaghdadPeriodClock.formatCountdownMMSS(remaining))", "Waiting for rider: \(BaghdadPeriodClock.formatCountdownMMSS(remaining))")
                        : language.tr("انتهى الانتظار المجاني (5 د) — يمكنك الإلغاء لعدم حضور الراكب", "5 min wait elapsed — eligible for no-show cancel")
                )
                .font(YabaTypography.labelSmallBold)
                .foregroundColor(remaining == 0 ? CaptainColors.greenBright : CaptainColors.amberGold)
                .yabaTabularNumerals()
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.bgDeep))
        }
    }
}

private struct CaptainTripChatSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore
    @State private var draft = ""
    @State private var callError: String?

    private var quickReplies: [String] {
        [
            language.tr("أني قريب، دقائق وأصل", "I am close, arriving in a few mins"),
            language.tr("وصلت لنقطة الانطلاق", "Arrived at pickup"),
            language.tr("وين موقعك بالضبط؟", "Where is your exact location?"),
            language.tr("أوكف يم الشارع الرئيسي", "Waiting by the main street")
        ]
    }

    var body: some View {
        let trimmedDraft = draft.trimmingCharacters(in: .whitespacesAndNewlines)

        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            if store.tripChatMessages.isEmpty {
                                VStack(spacing: 8) {
                                    Image(systemName: "bubble.left.and.bubble.right.fill")
                                        .font(.system(size: 30))
                                        .foregroundColor(CaptainColors.greenBright.opacity(0.75))
                                    Text(language.tr("تواصل مع الراكب لتنسيق الوصول.", "Message passenger to coordinate pickup."))
                                        .font(YabaTypography.bodyMedium)
                                        .foregroundColor(CaptainColors.textMuted)
                                }
                                .padding(32)
                            } else {
                                ForEach(store.tripChatMessages) { msg in
                                    let isMe = !(store.currentSession?.userId ?? "").isEmpty && msg.senderId == store.currentSession?.userId
                                    HStack {
                                        if isMe { Spacer(minLength: 48) }
                                        VStack(alignment: isMe ? .trailing : .leading, spacing: 4) {
                                            Text(msg.body)
                                                .font(YabaTypography.bodyMedium)
                                                .foregroundColor(isMe ? CaptainColors.creamDarkInk : CaptainColors.textPrimary)
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 9)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                        .fill(isMe ? CaptainColors.cream : CaptainColors.surface)
                                                )
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                                        .stroke(isMe ? Color.clear : CaptainColors.cardBorder, lineWidth: 1)
                                                )

                                            HStack(spacing: 4) {
                                                if !msg.createdAt.isEmpty {
                                                    Text(YabaDateParser.formatLocalTimeHHMM(msg.createdAt))
                                                        .font(YabaTypography.labelSmall)
                                                        .foregroundColor(CaptainColors.textMuted)
                                                        .yabaTabularNumerals()
                                                }
                                                if isMe {
                                                    Text(msg.readAt != nil ? language.tr("تمت القراءة", "Read") : language.tr("أُرسلت", "Sent"))
                                                        .font(YabaTypography.labelSmall)
                                                        .foregroundColor(CaptainColors.textMuted)
                                                }
                                            }
                                        }
                                        if !isMe { Spacer(minLength: 48) }
                                    }
                                    .id(msg.id)
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                    }
                    .onChange(of: store.tripChatMessages.count) { _ in
                        if let last = store.tripChatMessages.last {
                            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }

                Divider()

                VStack(spacing: 8) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(quickReplies, id: \.self) { chip in
                                Button {
                                    Task { await store.sendTripChatMessage(chip) }
                                } label: {
                                    Text(chip)
                                        .font(YabaTypography.labelMediumBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                        .lineLimit(1)
                                        .fixedSize(horizontal: true, vertical: false)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(Capsule().fill(CaptainColors.creamSoft))
                                        .overlay(Capsule().stroke(CaptainColors.greenBorder, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 14)
                    }

                    HStack(spacing: 8) {
                        TextField(language.tr("اكتب رسالة للراكب...", "Message passenger..."), text: $draft)
                            .font(YabaTypography.bodyLarge)
                            .foregroundColor(CaptainColors.textPrimary)
                            .padding(.horizontal, 14)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.surfaceElevated))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1))

                        Button {
                            guard !trimmedDraft.isEmpty else { return }
                            let text = trimmedDraft
                            draft = ""
                            Task { await store.sendTripChatMessage(text) }
                        } label: {
                            Text(language.tr("إرسال", "Send"))
                                .font(YabaTypography.labelLargeExtraBold)
                                .foregroundColor(CaptainColors.creamDarkInk)
                                .padding(.horizontal, 16)
                                .frame(height: 44)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(trimmedDraft.isEmpty ? CaptainColors.textMuted : CaptainColors.cream)
                                )
                        }
                        .disabled(store.isSendingTripChat || trimmedDraft.isEmpty)
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 10)
                }
                .padding(.top, 8)
                .background(CaptainColors.surface)
            }
            .background(CaptainColors.bgDeep.ignoresSafeArea())
            .navigationTitle(language.tr("محادثة الرحلة", "Trip Chat"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("إغلاق", "Close")) { dismiss() }
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    if let tripId = store.activeTrip?.tripId {
                        Button {
                            Task {
                                callError = nil
                                if let contact = try? await store.apiClient.fetchActiveTripContact(tripId: tripId),
                                   contact.callAllowed,
                                   let phone = contact.phoneNumber?.filter({ $0.isNumber || $0 == "+" }),
                                   !phone.isEmpty,
                                   let telUrl = URL(string: "tel://\(phone)") {
                                    openURL(telUrl)
                                } else {
                                    callError = language.tr("رقم التواصل غير متاح لهذه الرحلة حالياً.", "Contact number unavailable.")
                                }
                            }
                        } label: {
                            Image(systemName: "phone.fill")
                        }
                        .accessibilityLabel(language.tr("اتصال", "Call"))
                    }
                }
            }
            .alert(language.tr("تنبيه الاتصال", "Call notice"), isPresented: Binding(get: { callError != nil }, set: { if !$0 { callError = nil } })) {
                Button(language.tr("حسناً", "OK"), role: .cancel) {}
            } message: {
                Text(callError ?? "")
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}
