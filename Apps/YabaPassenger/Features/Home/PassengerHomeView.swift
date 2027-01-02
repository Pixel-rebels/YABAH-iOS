import Combine
import CoreLocation
import SwiftUI
import UIKit
import YabaCore

// MARK: - Local Sheet / Flow Types

private enum HomeBookingStep: Equatable {
    case plan
    case confirmRoute
    case selectTier
    case paymentAndPromo
}

private enum SheetDetent: Equatable {
    case collapsed
    case half
    case expanded

    func height(for step: HomeBookingStep) -> CGFloat {
        switch self {
        case .collapsed:
            return YabaMetrics.Height.sheetCollapsed
        case .half:
            switch step {
            case .plan: return YabaMetrics.Height.sheetDefault
            case .confirmRoute: return 420
            case .selectTier: return YabaMetrics.Height.sheetTierStep
            case .paymentAndPromo: return 395
            }
        case .expanded:
            return YabaMetrics.Height.sheetExpanded
        }
    }
}

private struct ActiveSearchTarget: Identifiable {
    let id = UUID()
    let target: PlacePickTarget
}

private struct BookingTierOption: Identifiable, Equatable {
    var id: String { code }
    let code: String
    let nameAr: String
    let nameEn: String
    let descriptionAr: String
    let capacity: Int
    let fareIqd: Int
    let originalFareIqd: Int?
    let vipDiscountIqd: Int
    let outboundFareIqd: Int?
    let returnFareIqd: Int?
    let sortOrder: Int
}

private struct FamilyTrackingSessionItem: Identifiable {
    let id: String
}

private struct YabaTopHeaderMaxYKey: PreferenceKey {
    static var defaultValue: CGFloat = 104
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct YabaBottomSheetHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 320
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

// MARK: - Main Home / Map / Booking / Active Trip Screen

/// 1:1 SwiftUI parity with Android `PassengerMapScreen.kt`, `YabaJourneyScreen.kt`,
/// `PlanningSheet.kt`, `DraggableThreeStateSheet.kt`, and `PassengerEnforcementUi.kt`.
struct PassengerHomeView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    // Location & Map Camera
    @StateObject private var locationManager = PassengerLocationManager()
    @StateObject private var mapCameraTracker = YabaMapCameraTracker()
    @State private var cameraTarget: CLLocationCoordinate2D = GeoMath.baghdadCenter.coordinate
    @State private var cameraZoom: Double = 14.0
    @State private var cameraCommandId: Int = 1
    @State private var didApplyInitialGpsSnap = false
    @State private var hasAutoCenteredOnUser = false
    @State private var hasUserManuallyMovedPickup = false
    @State private var isMapDragging = false

    // Map Settings (`nil` follows active Light/Dark app theme automatically unless overridden)
    @State private var showTraffic = true
    @State private var show3dBuildings = false
    @State private var showNearbyCars = true
    @State private var isDarkMapOverride: Bool? = nil

    // Points & Booking State
    @State private var pickupPoint: LatLngPoint = LatLngPoint(
        lat: GeoMath.baghdadCenter.lat,
        lng: GeoMath.baghdadCenter.lng,
        addressAr: "جاري تحديد موقعك...",
        addressEn: "Locating you..."
    )
    @State private var secondStopPoint: LatLngPoint? = nil
    @State private var dropoffPoint: LatLngPoint? = nil
    @State private var tripMode: TripBookingMode = .oneWay
    @State private var pickupLandmarkNote: String = ""

    @State private var bookingStep: HomeBookingStep = .plan
    @State private var sheetDetent: SheetDetent = .half

    // Interactive Map Pin Pick Mode
    @State private var mapPickTarget: PlacePickTarget? = nil
    @State private var pendingMapPickPoint: LatLngPoint? = nil
    @State private var isResolvingMapPoint = false
    @State private var isResolvingDropoff = false
    @State private var activeSearchSheet: ActiveSearchTarget? = nil

    // Server Reference & Account Context
    @State private var allCities: [IraqiCity] = []
    @State private var cities: [IraqiCity] = []
    @State private var selectedCity: IraqiCity? = nil
    @State private var resolvedGeoStatus: GeoResolveResponse? = nil
    @State private var lastGeoResolvedCoord: CLLocationCoordinate2D? = nil
    @State private var homePickupInsideServiceArea: Bool = true
    @State private var homePickupOutsideGovernorateNameAr: String? = nil
    @State private var serviceAreaAlertMessage: String? = nil
    @State private var vehicleClasses: [VehicleClassOption] = []
    @State private var nearbyCaptains: [NearbyCaptainMarker] = []
    @State private var savedPlaces: [SavedPlaceItem] = []
    @State private var savedCommutes: [SavedCommuteItem] = []
    @State private var recentDestinations: [RecentDestinationItem] = []
    @State private var followedFamilyTrips: [FollowedTripSummary] = []
    @State private var unreadNotificationsCount: Int = 0
    @State private var completedTripsCount: Int = 0
    @State private var walletBalanceIqd: Int = 0
    @State private var enforcement: EnforcementStatusSnapshot = EnforcementStatusSnapshot()
    @State private var vipStatus: UserVipStatus = UserVipStatus(role: "passenger")
    @State private var copiedVipReferralToast: String? = nil
    @State private var uiFeatures: MobileUiFeaturesConfig = MobileUiFeaturesConfig.loadCached(role: "passenger")

    // Route & Fare Quote State
    @State private var routePayload: VerifiedRoutePayload? = nil
    @State private var isLoadingRoute = false
    @State private var routeError: String? = nil

    @State private var fareQuote: ServerFareQuote? = nil
    @State private var classFareOptions: [ClassFareOption] = []
    @State private var isLoadingQuote = false
    @State private var quoteError: String? = nil
    @State private var selectedVehicleClassCode: String = "taxi"

    // Extra Ride Options (`vc23`: Preferences + Family + Maps Link + Schedule)
    @State private var showExtraOptions = false
    @State private var showInlineFamilyCard = false
    @State private var showScheduleRideSheet = false
    @State private var showMapsLinkDialog = false
    @State private var mapsLinkInput: String = ""
    @State private var mapsLinkError: String? = nil
    @State private var selectedRidePrefs: Set<String> = []
    @State private var passengerCount: Int = 1
    @State private var bookingForOther = false
    @State private var familyRide = false
    @State private var riderDisplayName: String = ""
    @State private var riderContactPhone: String = ""
    @State private var contactPreference: String = "both"
    @State private var passengerNote: String = ""
    @State private var saveAsCommute = false
    @State private var commuteLabel: String = ""

    // Payment & Promo
    @State private var selectedPayment: TripPaymentMethod = .cash
    @State private var activePromoCode: String = ""
    @State private var promoDiscountIqd: Int = 0
    @State private var isSubmittingTrip = false
    @State private var bookingError: String? = nil

    // Active Trip & Live Realtime
    @State private var activeTrip: ActiveTripSummary? = nil
    @State private var activeTripRoutePayload: VerifiedRoutePayload? = nil
    @State private var activeTripRouteSignature: String? = nil
    @State private var unreadChatCount: Int = 0
    @State private var liveCaptainCoordinate: CLLocationCoordinate2D? = nil
    @State private var previousCaptainCoordinate: CLLocationCoordinate2D? = nil
    @State private var liveCaptainBearing: Double? = nil
    @State private var openFareRevision: FareRevision? = nil
    @State private var isRespondingRevision = false

    // Drawer & Modal Routes
    @State private var isDrawerOpen = false
    @State private var showLogoutConfirmation = false
    @State private var presentedRoute: PassengerDestinationRoute? = nil
    @State private var tripSheetInitialFilter: TripsAndPlacesSectionFilter = .all
    @State private var deepLinkChatTrip: ActiveTripSummary? = nil
    @State private var activeFamilyTrackingSession: FamilyTrackingSessionItem? = nil
    @State private var showAppealSheet = false
    @State private var riderServicePricingEnabled: Bool = true

    // Tickers & Polling
    @State private var realtimeTask: Task<Void, Never>? = nil
    @State private var watchedTripKey: String? = nil
    @State private var lastReverseGeocodedKey: String = ""
    @State private var pickupGeocodeTask: Task<Void, Never>? = nil
    @State private var pickupGeocodeRequestID = UUID()
    @State private var mapPickGeocodeTask: Task<Void, Never>? = nil
    @State private var mapPickRequestID = UUID()
    @State private var routeFetchTask: Task<Void, Never>? = nil
    @State private var routeRequestID = UUID()
    @State private var quoteFetchTask: Task<Void, Never>? = nil
    @State private var quoteRequestID = UUID()
    @State private var recentlyClearedTripIds: [String: Date] = [:]
    @State private var dismissedCompletedTripIds: Set<String> = []
    @State private var timedOutSearchTripIds: Set<String> = []
    @State private var focusedSearchingTripId: String? = nil
    @State private var isRetryingSearch = false
    @State private var mapTopSafePadding: CGFloat = 104
    @State private var mapBottomSafePadding: CGFloat = 320

    private var isFetchingRoute: Bool { isLoadingRoute }

    var body: some View {
        let isRTL = language.isRTL

        ZStack(alignment: .bottom) {
            // 1. Fullscreen Interactive Mapbox Canvas
            MapboxMapView(
                cameraTarget: cameraTarget,
                cameraZoom: cameraZoom,
                cameraCommandId: cameraCommandId,
                pickupCoordinate: displayedPickupCoordinate,
                secondStopCoordinate: displayedSecondStopCoordinate,
                dropoffCoordinate: displayedDropoffCoordinate,
                anchorCoordinate: activeTrip?.pendingDestinationChange?.anchor.map {
                    CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
                },
                assignedCaptainCoordinate: effectiveCaptainCoordinate,
                assignedCaptainBearing: liveCaptainBearing,
                assignedCaptainColorHex: activeTrip?.captain?.vehicleColorCode,
                assignedCaptainVehicleClass: activeTrip?.vehicleClass,
                assignedCaptainColorAr: activeTrip?.captain?.vehicleColorAr,
                nearbyCaptains: (activeTrip == nil || activeTrip?.stage == .requested) ? nearbyCaptains : [],
                showNearbyCars: (activeTrip == nil || activeTrip?.stage == .requested) && showNearbyCars,
                enable3dVehicles: sessionStore.enable3dVehicles,
                routeCoordinates: displayedRouteCoordinates,
                speedIntervals: displayedSpeedIntervals,
                isRoundTrip: (tripMode == .roundTrip) || (activeTrip?.tripMode.lowercased() == "round_trip"),
                showTraffic: showTraffic,
                show3dBuildings: show3dBuildings,
                isDarkMapOverride: isDarkMapOverride,
                showRoutePins: !shouldShowCenterCrosshair,
                isSearchingCaptain: activeTrip?.stage == .requested && !(activeTrip.map { timedOutSearchTripIds.contains($0.tripId) } ?? false),
                topSafePadding: mapTopSafePadding,
                bottomSafePadding: mapBottomSafePadding,
                cameraTracker: mapCameraTracker,
                onDragStateChanged: { dragging in
                    if let target = mapPickTarget {
                        isMapDragging = dragging
                        if dragging {
                            mapPickGeocodeTask?.cancel()
                            mapPickGeocodeTask = nil
                            mapPickRequestID = UUID()
                            pendingMapPickPoint = nil
                            lastReverseGeocodedKey = ""
                            isResolvingMapPoint = true
                            if target == .dropoff {
                                isResolvingDropoff = true
                            }
                        }
                    } else if isIdlePickupPinMode {
                        isMapDragging = dragging
                        if dragging {
                            pickupGeocodeTask?.cancel()
                            pickupGeocodeTask = nil
                            pickupGeocodeRequestID = UUID()
                            lastReverseGeocodedKey = ""
                        }
                    } else if isMapDragging {
                        isMapDragging = false
                    }
                },
                onCameraSettled: { center, userInitiated in
                    handleCameraIdle(at: center, userInitiated: userInitiated)
                }
            )
            .id(sessionStore.isMapboxTokenReady)
            .ignoresSafeArea()

            // 2. Centered Pickup / Map-Pick Pin (`zIndex` above map `0`, below Header `10` & Bottom Sheet `15`)
            if shouldShowCenterCrosshair {
                GeometryReader { geo in
                    let insets = MapboxMapView.visibleCenterInsets(
                        top: mapTopSafePadding,
                        bottom: mapBottomSafePadding,
                        viewportHeight: geo.size.height
                    )
                    let visibleHeight = max(80, geo.size.height - insets.top - insets.bottom)
                    let visibleCenterY = insets.top + visibleHeight * 0.5
                    centerCrosshairView()
                        .position(x: geo.size.width * 0.5, y: visibleCenterY)
                }
                .allowsHitTesting(false)
                .ignoresSafeArea()
                .zIndex(5)
            }

            // 3. Top Header Bar (Menu, City Selector, Notifications, Traffic / Status Pills)
            VStack(spacing: 8) {
                VStack(spacing: 8) {
                    topHeaderBar(isRTL: isRTL)

                    if !sessionStore.broadcastBannerDismissed {
                        YabaBroadcastBannerView(
                            banner: sessionStore.broadcastBanner,
                            onAction: { route in
                                let r = route.lowercased()
                                if r.contains("vip") { openSheetRoute(.vipHub) }
                                else if r.contains("wallet") { openSheetRoute(.wallet) }
                                else if r.contains("promo") { openSheetRoute(.promos) }
                                else if r.contains("support") { openSheetRoute(.support) }
                            },
                            onDismiss: { sessionStore.dismissBroadcastBanner() }
                        )
                    }

                    if let uid = sessionStore.currentSession?.userId {
                        NewYearCampaignBannerView(
                            apiClient: sessionStore.apiClient,
                            refreshKey: uid
                        )
                    }

                    if let route = routePayload, activeTrip == nil, bookingStep != .plan, mapPickTarget == nil {
                        routeTrafficStatusBar(route: route)
                    }

                    if locationManager.isApproximateAccuracy {
                        approximateLocationBanner()
                    }

                    if activeTrip == nil, mapPickTarget == nil, !homePickupInsideServiceArea || (resolvedGeoStatus?.serviceAvailable == false) {
                        governorateUnavailableBanner()
                    } else if let alertMsg = serviceAreaAlertMessage, activeTrip == nil {
                        serviceAreaAlertPill(message: alertMsg)
                    }

                    if enforcement.restricted, activeTrip == nil {
                        restrictionStatusBanner()
                    }

                    if let quote = fareQuote, bookingStep == .selectTier || bookingStep == .paymentAndPromo, activeTrip == nil {
                        quoteCountdownPill(quote: quote)
                    }
                }
                .background(
                    GeometryReader { g in
                        Color.clear.preference(key: YabaTopHeaderMaxYKey.self, value: g.frame(in: .global).maxY)
                    }
                )

                Spacer()
            }
            .padding(.top, 10)
            .padding(.horizontal, YabaMetrics.Spacing.lg)
            .zIndex(10)

            // 4. Bottom-End Floating Map Controls & Bottom Sheet
            VStack(spacing: 10) {
                Spacer()

                if mapPickTarget == nil {
                    HStack {
                        Spacer()
                        floatingMapControls()
                    }
                    .padding(.horizontal, YabaMetrics.Spacing.lg)
                }

                Group {
                    if let pickTarget = mapPickTarget {
                        mapPickConfirmationCard(target: pickTarget)
                    } else if let trip = activeTrip {
                        YabaSheetContainer(
                            topCornerRadius: YabaMetrics.Radius.journeySheet,
                            showHandle: true,
                            horizontalPadding: YabaMetrics.Spacing.sheetHorizontal
                        ) {
                            ScrollView(showsIndicators: false) {
                                ActiveTripPanelView(
                                    trip: trip,
                                    unreadChatCount: unreadChatCount,
                                    enforcement: enforcement,
                                    savedPlaces: savedPlaces,
                                    recentDestinations: recentDestinations,
                                    userCoordinate: locationManager.userCoordinate,
                                    passengerVipLevel: vipStatus.currentLevel,
                                    isSearchTimedOut: timedOutSearchTripIds.contains(trip.tripId),
                                    isRetryingSearch: isRetryingSearch,
                                    onRefreshTrip: {
                                        await refreshActiveTripNow()
                                    },
                                    onTripCleared: {
                                        clearCompletedOrCancelledTrip(clearedTripId: trip.tripId)
                                    },
                                    onOpenSupport: {
                                        openSheetRoute(.support)
                                    },
                                    onDismissCompleted: {
                                        dismissedCompletedTripIds.insert(trip.tripId)
                                        clearCompletedOrCancelledTrip(clearedTripId: trip.tripId)
                                    },
                                    onSearchTimedOut: { tripId in
                                        timedOutSearchTripIds.insert(tripId)
                                    },
                                    onRetrySearch: { timedOutTrip in
                                        await retrySearchAfterNoCaptain(for: timedOutTrip)
                                    },
                                    onCancelTimedOutSearch: { timedOutTrip in
                                        await cancelAndClearTimedOutSearch(for: timedOutTrip)
                                    }
                                )
                                .padding(.bottom, 16)
                            }
                            .frame(maxHeight: UIScreen.main.bounds.height * 0.52)
                        }
                        .overlay(alignment: .top) {
                            if trip.stage == .requested, !timedOutSearchTripIds.contains(trip.tripId) {
                                SearchSweepLine()
                                    .frame(maxHeight: .infinity, alignment: .top)
                                    .clipShape(
                                        UnevenRoundedRectangle(
                                            topLeadingRadius: YabaMetrics.Radius.journeySheet,
                                            topTrailingRadius: YabaMetrics.Radius.journeySheet,
                                            style: .continuous
                                        )
                                    )
                                    .allowsHitTesting(false)
                            }
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                    } else {
                        bookingBottomSheet(isRTL: isRTL)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .background(
                    GeometryReader { g in
                        Color.clear.preference(key: YabaBottomSheetHeightKey.self, value: g.size.height)
                    }
                )
            }
            .ignoresSafeArea(edges: .bottom)
            .zIndex(15)

            // 5. RTL Side Drawer Scrim & Panel
            if isDrawerOpen {
                Color.black.opacity(0.45)
                    .ignoresSafeArea()
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.22)) {
                            isDrawerOpen = false
                        }
                    }
                    .zIndex(30)

                HStack(spacing: 0) {
                    YabaNavigationDrawerView(
                        session: sessionStore.currentSession,
                        completedTripsCount: completedTripsCount,
                        savedPlacesCount: savedPlaces.count,
                        followedTripsCount: followedFamilyTrips.count,
                        unreadNotificationsCount: unreadNotificationsCount,
                        activeCityLabel: displayedGovernorateNameAr,
                        avatarUrl: sessionStore.passengerAvatarUrl,
                        uiFeatures: uiFeatures,
                        vipEnabled: sessionStore.phase4Bootstrap.vipEnabled,
                        vipLevel: vipStatus.currentLevel,
                        vipSpinsCount: vipStatus.unredeemedSpins,
                        referralsEnabled: sessionStore.phase4Bootstrap.referralsEnabled,
                        onlinePaymentGatewaysEnabled: sessionStore.phase4Bootstrap.onlinePaymentGatewaysEnabled,
                        onCloseDrawer: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                isDrawerOpen = false
                            }
                        },
                        onSelectRoute: { route in
                            withAnimation(.easeInOut(duration: 0.2)) {
                                isDrawerOpen = false
                            }
                            handleDrawerSelection(route)
                        },
                        onSignOut: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                isDrawerOpen = false
                            }
                            showLogoutConfirmation = true
                        }
                    )
                    .frame(width: min(UIScreen.main.bounds.width * 0.82, YabaMetrics.Size.drawerWidthExtended))
                    .shadow(color: Color.black.opacity(0.24), radius: 16, x: -4, y: 0)

                    Spacer(minLength: 0)
                }
                .ignoresSafeArea(edges: .vertical)
                .transition(.move(edge: .leading))
                .zIndex(31)
            }
        }
        .task {
            locationManager.requestPermissionAndStart()
            snapToFirstGpsIfNeeded()
            await refreshMobileUiFeatures()
            await sessionStore.refreshMyAvatar()
            await bootstrapInitialData()
        }
        .onChange(of: isDrawerOpen) { opened in
            if opened {
                Task { await refreshMobileUiFeatures() }
            }
        }
        .onChange(of: locationManager.locationRevision) { _ in
            snapToFirstGpsIfNeeded()
            syncIdlePickupToAccurateGpsIfNeeded()
            refreshGovernorateIfMovedSignificantly()
        }
        .onChange(of: activeTrip?.tripId) { _ in
            syncRealtimeSubscription()
            focusSearchingCameraIfNeeded()
            sessionStore.hasProtectedActiveTrip = (activeTrip?.stage.isActive == true)
        }
        .onChange(of: activeTrip?.stage) { newStage in
            syncRealtimeSubscription()
            focusSearchingCameraIfNeeded()
            if let trip = activeTrip, newStage != .requested {
                timedOutSearchTripIds.remove(trip.tripId)
            }
            sessionStore.hasProtectedActiveTrip = (activeTrip?.stage.isActive == true)
        }
        .onPreferenceChange(YabaTopHeaderMaxYKey.self) { newMaxY in
            let next = min(150, max(84, newMaxY + 8))
            if abs(next - mapTopSafePadding) > 2 {
                mapTopSafePadding = next
            }
        }
        .onPreferenceChange(YabaBottomSheetHeightKey.self) { newHeight in
            let next = min(560, max(160, newHeight + 10))
            if abs(next - mapBottomSafePadding) > 2 {
                mapBottomSafePadding = next
            }
        }
        .onChange(of: activeTrip?.captain?.captainId) { _ in
            syncRealtimeSubscription()
        }
        .onChange(of: sessionStore.pendingDeepLink) { link in
            consumePendingDeepLinkIfNeeded(link)
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                syncRealtimeSubscription()
                Task {
                    await refreshMobileUiFeatures()
                    await periodicRefreshTick()
                }
            }
        }
        .task {
            while !Task.isCancelled {
                let intervalNs: UInt64 = (activeTrip?.stage == .requested || activeTrip?.stage == .accepted)
                    ? 3_000_000_000
                    : 5_000_000_000
                try? await Task.sleep(nanoseconds: intervalNs)
                if Task.isCancelled { break }
                await periodicRefreshTick()
            }
        }
        .onDisappear {
            realtimeTask?.cancel()
            realtimeTask = nil
            pickupGeocodeTask?.cancel()
            pickupGeocodeTask = nil
            mapPickGeocodeTask?.cancel()
            mapPickGeocodeTask = nil
            routeFetchTask?.cancel()
            routeFetchTask = nil
            quoteFetchTask?.cancel()
            quoteFetchTask = nil
        }
        // Modal Place Search Panel
        .sheet(item: $activeSearchSheet) { item in
            PlaceSearchPanelView(
                target: item.target,
                tripMode: $tripMode,
                cityId: selectedCity?.id ?? 1,
                biasCoordinate: mapCameraTracker.currentCenter ?? locationManager.userCoordinate ?? cameraTarget,
                userCoordinate: locationManager.userCoordinate,
                savedPlaces: savedPlaces,
                recentDestinations: recentDestinations,
                isCoordinateAllowed: { lat, lng in
                    let coord = CLLocationCoordinate2D(latitude: lat, longitude: lng)
                    let check = evaluateCoordinateForTarget(coord, target: item.target)
                    return (check.allowed, check.detectedGovNameAr)
                },
                searchGovernorateCode: selectedCity?.code ?? "baghdad",
                avoidSameCoordinate: {
                    switch item.target {
                    case .dropoff: return pickupPoint.coordinate
                    case .pickup: return dropoffPoint?.coordinate
                    case .secondStop: return nil
                    }
                }(),
                pinnedPickupLabel: homePickupInsideServiceArea
                    ? (pickupPoint.addressAr.isEmpty ? pickupPoint.addressEn : pickupPoint.addressAr)
                    : nil,
                onEditPickup: {
                    beginMapPickMode(for: .pickup)
                },
                onSelectPoint: { chosen in
                    applyPickedPlace(chosen, for: item.target)
                },
                onPickOnMap: {
                    beginMapPickMode(for: item.target)
                }
            )
            .environmentObject(sessionStore)
        }
        // Secondary Navigation Sheets
        .sheet(item: $presentedRoute) { route in
            secondaryDestinationSheet(for: route)
        }
        .sheet(item: $deepLinkChatTrip) { chatTrip in
            TripChatView(trip: chatTrip)
                .environmentObject(sessionStore)
        }
        .fullScreenCover(item: $activeFamilyTrackingSession) { item in
            FamilyTrackingScreenView(sessionId: item.id)
                .environmentObject(sessionStore)
        }
        .sheet(isPresented: $showScheduleRideSheet) {
            CreateScheduledRideDialog(
                initialPickup: pickupPoint,
                initialDropoff: dropoffPoint,
                savedPlaces: savedPlaces
            ) {
                Task { await refreshEnforcementAndMeta() }
            }
            .environmentObject(sessionStore)
        }
        .alert(language.tr("استيراد موقع من رابط خرائط", "Import Location from Map Link"), isPresented: $showMapsLinkDialog) {
            TextField("https://maps.app.goo.gl/...", text: $mapsLinkInput)
            Button(language.tr("إلغاء", "Cancel"), role: .cancel) {
                mapsLinkError = nil
            }
            Button(language.tr("تطبيق كوجهة", "Set Destination")) {
                if let parsed = parseGoogleMapsLinkCoordinates(mapsLinkInput) {
                    mapsLinkError = nil
                    applyPickedPlace(parsed, for: .dropoff)
                    mapsLinkInput = ""
                } else {
                    mapsLinkError = language.tr("تعذر استخراج الإحداثيات من الرابط.", "Could not extract coordinates from URL.")
                }
            }
        } message: {
            Text(mapsLinkError ?? language.tr("الصق رابط خرائط Google أو إحداثيات مثل 33.3152, 44.3661", "Paste a Google Maps link or coordinates (lat, lng)"))
        }
        .sheet(isPresented: $showAppealSheet) {
            if let restriction = enforcement.restriction {
                EnforcementAppealSheet(
                    restriction: restriction,
                    activeTripId: activeTrip?.tripId
                ) {
                    Task { await refreshEnforcementAndMeta() }
                }
                .environmentObject(sessionStore)
            }
        }
        // Fare Revision Consent Dialog (driver-initiated destination change / meter revision)
        .sheet(item: $openFareRevision) { revision in
            fareRevisionConsentSheet(revision: revision)
        }
        .alert(
            language.tr("تأكيد تسجيل الخروج", "Confirm Sign Out"),
            isPresented: $showLogoutConfirmation
        ) {
            Button(language.tr("إلغاء", "Cancel"), role: .cancel) {}
            Button(language.tr("تسجيل الخروج", "Sign out"), role: .destructive) {
                Task { await sessionStore.signOut() }
            }
        } message: {
            Text(language.tr("هل أنت متأكد من رغبتك بتسجيل الخروج من حسابك؟", "Are you sure you want to sign out of your account?"))
        }
    }

    // MARK: - Derived Map Coordinates & Route Data

    private var displayedPickupCoordinate: CLLocationCoordinate2D? {
        if let active = activeTrip {
            return active.pickup.coordinate
        }
        return pickupPoint.coordinate
    }

    private var displayedSecondStopCoordinate: CLLocationCoordinate2D? {
        if let active = activeTrip {
            return active.routeStops.first(where: { $0.role == .stop })?.point.coordinate
        }
        if tripMode == .twoStops {
            return secondStopPoint?.coordinate
        }
        return nil
    }

    private var displayedDropoffCoordinate: CLLocationCoordinate2D? {
        if let active = activeTrip {
            return active.dropoff.coordinate
        }
        return dropoffPoint?.coordinate
    }

    private var effectiveCaptainCoordinate: CLLocationCoordinate2D? {
        if let live = liveCaptainCoordinate {
            return live
        }
        guard let lat = activeTrip?.captain?.lastLocationLat,
              let lng = activeTrip?.captain?.lastLocationLng else {
            return nil
        }
        return CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    private var displayedRouteCoordinates: [CLLocationCoordinate2D] {
        let activeSource = (activeTrip != nil) ? activeTripRoutePayload : routePayload
        guard let pairs = activeSource?.geometry?.coordinates, !pairs.isEmpty else {
            return []
        }
        return pairs.compactMap { pair in
            guard pair.count >= 2 else { return nil }
            let lng = pair[0]
            let lat = pair[1]
            guard lat.isFinite, lng.isFinite else { return nil }
            return CLLocationCoordinate2D(latitude: lat, longitude: lng)
        }
    }

    private var displayedSpeedIntervals: [SpeedReadingInterval] {
        if activeTrip != nil { return activeTripRoutePayload?.speedIntervals ?? [] }
        return routePayload?.speedIntervals ?? []
    }

    private var isIdlePickupPinMode: Bool {
        activeTrip == nil && bookingStep == .plan && dropoffPoint == nil && mapPickTarget == nil
    }

    private var shouldShowCenterCrosshair: Bool {
        mapPickTarget != nil || isIdlePickupPinMode
    }

    // MARK: - Top Header Bar & Status Pills

    @ViewBuilder
    private func topHeaderBar(isRTL: Bool) -> some View {
        let isPlanningSubStep = (activeTrip == nil && bookingStep != .plan && mapPickTarget == nil)

        HStack(spacing: 10) {
            // Start slot: Back on map-pick / Steps 2-4, Hamburger Drawer on Step 1 / Active Trip
            if mapPickTarget != nil || isPlanningSubStep {
                YabaV2BackButton {
                    stepBackFromBooking()
                }
            } else {
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                        isDrawerOpen = true
                    }
                } label: {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(palette.onSurface)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(palette.surface))
                        .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                        .shadow(color: Color.black.opacity(palette.isDark ? 0.32 : 0.08), radius: 8, y: 3)
                }
                .buttonStyle(.plain)
            }

            // Center slot: Pick-Target Pill during Map Pick OR Official SandBeige YABA + City Pill
            if let pick = mapPickTarget {
                let isPickupStage = (pick == .pickup)
                Text(
                    isPickupStage
                        ? language.tr("1 / 2 · نقطة الانطلاق", "1 / 2 · Pickup")
                        : (pick == .secondStop
                           ? language.tr("التوقف الإضافي", "Extra stop")
                           : language.tr("2 / 2 · نقطة الوصول", "2 / 2 · Destination"))
                )
                .font(YabaTypography.labelLargeExtraBold)
                .foregroundColor(YabaColors.pureWhite)
                .lineLimit(1)
                .padding(.horizontal, 16)
                .frame(height: 42)
                .background(Capsule().fill(isPickupStage ? YabaColors.baghdadGreen : YabaColors.historicGold))
                .overlay(Capsule().stroke(YabaColors.pureWhite.opacity(0.35), lineWidth: 1))
                .shadow(color: Color.black.opacity(0.14), radius: 8, y: 3)
            } else {
                HStack(spacing: 8) {
                    YabaBrandWordmark(
                        lightOnDark: palette.isDark,
                        isEnglish: language == .english,
                        width: 48,
                        height: 24,
                        customColor: palette.isDark ? Color(hex: 0xF4F7F5) : YabaColors.baghdadGreen
                    )

                    Rectangle()
                        .fill(palette.outline)
                        .frame(width: 1, height: 14)

                    Text(displayedGovernorateNameAr)
                        .font(YabaTypography.labelMediumExtraBold)
                        .foregroundColor(palette.onSurface)
                        .lineLimit(1)
                }
                .padding(.horizontal, 14)
                .frame(height: 42)
                .background(
                    Capsule().fill(palette.surface.opacity(0.96))
                )
                .overlay(
                    Capsule().stroke(palette.outline, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(palette.isDark ? 0.36 : 0.08), radius: 12, y: 4)
                .onTapGesture {
                    if !homePickupInsideServiceArea, let allowed = selectedCity {
                        recenterToAllowedCity(allowed)
                    }
                }
            }

            Spacer(minLength: 0)

            // End slot: Search inside Map Pick, Home/Reset on Steps 2-4, Notifications on Home
            if let pick = mapPickTarget {
                Button {
                    mapPickGeocodeTask?.cancel()
                    mapPickGeocodeTask = nil
                    mapPickRequestID = UUID()
                    pendingMapPickPoint = nil
                    isResolvingMapPoint = false
                    isResolvingDropoff = false
                    isMapDragging = false
                    mapPickTarget = nil
                    activeSearchSheet = ActiveSearchTarget(target: pick)
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundColor(palette.accentText)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(palette.surface))
                        .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                        .shadow(color: Color.black.opacity(palette.isDark ? 0.32 : 0.08), radius: 8, y: 3)
                }
                .buttonStyle(.plain)
            } else if isPlanningSubStep {
                Button {
                    routeFetchTask?.cancel()
                    routeFetchTask = nil
                    routeRequestID = UUID()
                    quoteFetchTask?.cancel()
                    quoteFetchTask = nil
                    quoteRequestID = UUID()
                    isLoadingRoute = false
                    isLoadingQuote = false
                    isResolvingDropoff = false
                    routeError = nil
                    quoteError = nil
                    withAnimation(.easeInOut(duration: 0.2)) {
                        bookingStep = .plan
                        dropoffPoint = nil
                        secondStopPoint = nil
                        routePayload = nil
                        fareQuote = nil
                        sheetDetent = .half
                    }
                } label: {
                    Image(systemName: "house.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(palette.accentText)
                        .frame(width: 42, height: 42)
                        .background(Circle().fill(palette.surface))
                        .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                        .shadow(color: Color.black.opacity(palette.isDark ? 0.32 : 0.08), radius: 8, y: 3)
                }
                .buttonStyle(.plain)
            } else {
                Button {
                    tripSheetInitialFilter = .supportAndNotifications
                    openSheetRoute(.notifications)
                } label: {
                    ZStack(alignment: .topTrailing) {
                        Image(systemName: "bell.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(palette.onSurface)
                            .frame(width: 42, height: 42)
                            .background(Circle().fill(palette.surface))
                            .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                            .shadow(color: Color.black.opacity(palette.isDark ? 0.32 : 0.08), radius: 8, y: 3)

                        if unreadNotificationsCount > 0 {
                            Text(unreadNotificationsCount > 9 ? "9+" : "\(unreadNotificationsCount)")
                                .font(YabaTypography.labelSmallExtraBold)
                                .yabaTabularNumerals()
                                .foregroundColor(YabaColors.pureWhite)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(YabaColors.dangerRed))
                                .offset(x: 3, y: -3)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func routeTrafficStatusBar(route: VerifiedRoutePayload) -> some View {
        let minutes = max(1, Int(ceil(route.durationSeconds / 60.0)))
        let kmText = String(format: "%.1f", route.distanceMeters / 1000.0)
        let ratio = (route.staticDurationSeconds ?? 0) > 0
            ? route.durationSeconds / max(1, route.staticDurationSeconds ?? 1)
            : 1.0
        let trafficColor: Color = ratio >= 1.45
            ? YabaColors.dangerRed
            : (ratio >= 1.18 ? YabaColors.warningAmber : YabaColors.successGreen)

        HStack(spacing: 8) {
            Circle()
                .fill(trafficColor)
                .frame(width: 9, height: 9)

            Text("\(language.minutesShort(minutes)) • \(language.kmShort(kmText))")
                .font(YabaTypography.titleSmallExtraBold)
                .yabaTabularNumerals()
                .foregroundColor(palette.onSurface)
                .lineLimit(1)

            if route.trafficAvailable {
                Text(
                    ratio >= 1.45
                        ? language.tr("ازدحام", "Heavy")
                        : (ratio >= 1.18 ? language.tr("متوسط", "Moderate") : language.tr("سالك", "Clear"))
                )
                .font(YabaTypography.labelSmallBold)
                .foregroundColor(trafficColor)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(
            Capsule()
                .fill(palette.surface.opacity(0.95))
                .shadow(color: Color.black.opacity(0.12), radius: 8, y: 3)
        )
    }

    @ViewBuilder
    private func approximateLocationBanner() -> some View {
        HStack(spacing: 8) {
            Image(systemName: "location.slash.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(YabaColors.warningAmber)
            Text(
                language.tr(
                    "الموقع تقريبي حالياً. فعّل الموقع الدقيق من الإعدادات لدقة وصول الكابتن.",
                    "Location accuracy is approximate. Enable Precise Location for accurate pickup."
                )
            )
                .font(YabaTypography.labelSmallBold)
                .foregroundColor(palette.onSurface)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12).fill(palette.surface.opacity(0.95)))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(YabaColors.warningAmber.opacity(0.5), lineWidth: 1))
    }

    @ViewBuilder
    private func governorateUnavailableBanner() -> some View {
        let govName = homePickupOutsideGovernorateNameAr
            ?? resolvedGeoStatus?.governorate?.nameAr
        let titleText: String = {
            if let govName, !govName.isEmpty {
                return language.tr("محافظة \(govName)", "\(govName) Governorate", "پارێزگای \(govName)")
            }
            return language.tr("خارج نطاق الخدمة", "Outside service area")
        }()
        let subtitleText: String = {
            if language == .english {
                if let en = resolvedGeoStatus?.messageEn, !en.isEmpty {
                    return en
                }
                return "YABA service is not currently available in your governorate. We look forward to serving you soon."
            }
            return resolvedGeoStatus?.messageAr
                ?? outsideServiceAreaMessage(
                    govNameAr: govName,
                    outsideIraq: resolvedGeoStatus?.outsideIraq ?? (govName == nil)
                )
        }()

        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "location.slash.fill")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(YabaColors.baghdadGreen)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                Text(titleText)
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(palette.onSurface)
                Text(subtitleText)
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            if let allowed = selectedCity {
                Button {
                    recenterToAllowedCity(allowed)
                } label: {
                    Text(allowed.nameAr)
                        .font(YabaTypography.labelSmallExtraBold)
                        .foregroundColor(YabaColors.pureWhite)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(YabaColors.baghdadGreen))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface.opacity(0.97)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(YabaColors.warningAmber, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.12), radius: 8, y: 3)
    }

    @ViewBuilder
    private func serviceAreaAlertPill(message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(YabaColors.dangerRed)
            Text(message)
                .font(YabaTypography.bodySmallBold)
                .foregroundColor(palette.onSurface)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button {
                serviceAreaAlertMessage = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(palette.onSurfaceVariant)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface.opacity(0.97)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(YabaColors.dangerRed.opacity(0.55), lineWidth: 1))
        .shadow(color: Color.black.opacity(0.12), radius: 8, y: 3)
    }

    @ViewBuilder
    private func restrictionStatusBanner() -> some View {
        let rem = enforcement.restriction?.remainingSeconds ?? 0
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(YabaColors.warningAmber)

            VStack(alignment: .leading, spacing: 2) {
                Text(language.tr("تقييد مؤقت لطلبات الرحلات", "Temporary Booking Restriction"))
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(palette.onSurface)
                Text(
                    enforcement.restriction?.reasonAr.map { language.tr($0, $0) }
                        ?? language.tr(
                            "متبقي: \(formatCountdown(rem))",
                            "Remaining: \(formatCountdown(rem))",
                            "ماوە: \(formatCountdown(rem))"
                        )
                )
                    .font(YabaTypography.labelSmall)
                    .foregroundColor(palette.onSurfaceVariant)
            }

            Spacer(minLength: 0)

            Button {
                showAppealSheet = true
            } label: {
                Text(language.tr("اعتراض", "Appeal"))
                    .font(YabaTypography.labelSmallExtraBold)
                    .foregroundColor(YabaColors.pureWhite)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(YabaColors.turquoise))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface.opacity(0.96)))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(YabaColors.warningAmber, lineWidth: 1))
    }

    @ViewBuilder
    private func quoteCountdownPill(quote: ServerFareQuote) -> some View {
        QuoteCountdownPillView(quote: quote)
    }

    // MARK: - Map Center Crosshair & Map Pick Card

    @ViewBuilder
    private func centerCrosshairView() -> some View {
        let isDropoff = (mapPickTarget == .dropoff)
        let isSecondStop = (mapPickTarget == .secondStop)
        let liveCoord = mapCameraTracker.currentCenter
            ?? (mapPickTarget != nil ? pendingMapPickPoint?.coordinate : pickupPoint.coordinate)
            ?? cameraTarget
        let insideArea: Bool = {
            if let pick = mapPickTarget {
                return evaluateCoordinateForTarget(liveCoord, target: pick).allowed
            }
            return homePickupInsideServiceArea
        }()
        let tooClose: Bool = {
            guard let pick = mapPickTarget else { return false }
            return isCoordinateTooCloseToConflict(liveCoord, for: pick)
        }()
        let pinColor: Color = !insideArea
            ? YabaColors.dangerRed
            : (tooClose
                ? YabaColors.warningAmber
                : (isDropoff
                    ? YabaColors.historicGold
                    : (isSecondStop ? YabaColors.warningAmber : YabaColors.baghdadGreen)))

        let badgeText: String = {
            if !insideArea {
                return language.tr("خارج نطاق الخدمة", "Outside service area", "دەرەوەی سنووری خزمەتگوزاری")
            }
            if tooClose {
                return language.tr("حرّك الخريطة لاختيار نقطة تبعد عن الانطلاق", "Move map away from pickup", "نەخشەکە بجوڵێنە بۆ دووربوون لە خاڵی دەستپێک")
            }
            if let target = mapPickTarget {
                return target.title(for: language)
            }
            if isMapDragging {
                return language.tr("حرّك لتحديد نقطة الانطلاق...", "Release to set pickup...", "بەریبدە بۆ دیاریکردنی دەستپێک...")
            }
            return language.tr("اسحب الخريطة لتحديد نقطة الانطلاق", "Drag map to set pickup", "نەخشە ڕابکێشە بۆ دیاریکردنی خاڵی دەستپێک")
        }()

        ZStack(alignment: .center) {
            // Ground anchor shadow dot pinned right on the exact map coordinate
            Circle()
                .fill(pinColor.opacity(0.28))
                .frame(width: isMapDragging ? 18 : 12, height: isMapDragging ? 9 : 6)
            Circle()
                .fill(pinColor)
                .frame(width: 5, height: 5)

            // Bottom-anchored Pickup / Destination Teardrop Pin whose tip touches the ground dot
            VStack(spacing: 0) {
                ZStack {
                    Circle()
                        .fill(YabaColors.pureWhite)
                        .frame(width: 34, height: 34)
                        .shadow(color: Color.black.opacity(0.24), radius: 5, y: 2)
                    Circle()
                        .fill(pinColor)
                        .frame(width: 28, height: 28)
                    if isSecondStop {
                        Text("1")
                            .font(YabaTypography.font(size: 13, weight: .bold))
                            .foregroundColor(YabaColors.pureWhite)
                    } else if isDropoff {
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(YabaColors.deepCharcoal)
                            .frame(width: 10, height: 10)
                    } else {
                        Circle()
                            .fill(YabaColors.sandBeigeLight)
                            .frame(width: 10, height: 10)
                    }
                }
                Rectangle()
                    .fill(pinColor)
                    .frame(width: 3.5, height: 13)
                    .clipShape(Capsule())
            }
            .offset(y: -23.5 + (isMapDragging ? -7 : 0))
            .animation(.easeOut(duration: 0.16), value: isMapDragging)

            // Floating status badge above pin head
            Text(badgeText)
                .font(YabaTypography.labelSmallExtraBold)
                .foregroundColor(YabaColors.pureWhite)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill((!insideArea ? YabaColors.dangerRed : (tooClose ? YabaColors.warningAmber : YabaColors.deepCharcoal)).opacity(0.92))
                )
                .shadow(color: Color.black.opacity(0.18), radius: 4, y: 2)
                .offset(y: -72 + (isMapDragging ? -7 : 0))
                .animation(.easeOut(duration: 0.16), value: isMapDragging)
        }
        .frame(width: 48, height: 48)
    }

    @ViewBuilder
    private func mapPickConfirmationCard(target: PlacePickTarget) -> some View {
        let liveCoord = mapCameraTracker.currentCenter ?? pendingMapPickPoint?.coordinate ?? cameraTarget
        let pickEval = evaluateCoordinateForTarget(liveCoord, target: target)
        let tooClose = isCoordinateTooCloseToConflict(liveCoord, for: target)
        let isResolvingActive = isMapDragging || isResolvingMapPoint || (target == .dropoff && isResolvingDropoff)
        let matchingPending: LatLngPoint? = {
            guard !isResolvingActive, let pending = pendingMapPickPoint else { return nil }
            if let current = mapCameraTracker.currentCenter,
               GeoMath.distanceMeters(
                   lat1: pending.lat,
                   lng1: pending.lng,
                   lat2: current.latitude,
                   lng2: current.longitude
               ) > 80.0 {
                return nil
            }
            return pending
        }()
        let canConfirmPick = pickEval.allowed && !tooClose && !isResolvingActive && matchingPending != nil

        YabaSheetContainer(
            topCornerRadius: YabaMetrics.Radius.journeySheet,
            showHandle: true,
            horizontalPadding: YabaMetrics.Spacing.sheetHorizontal
        ) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(target.title(for: language))
                        .font(YabaTypography.titleMediumExtraBold)
                        .foregroundColor(palette.onSurface)
                    Spacer()
                    Button(language.tr("إلغاء", "Cancel")) {
                        mapPickGeocodeTask?.cancel()
                        mapPickGeocodeTask = nil
                        mapPickRequestID = UUID()
                        mapPickTarget = nil
                        pendingMapPickPoint = nil
                        isResolvingMapPoint = false
                        isResolvingDropoff = false
                        isMapDragging = false
                    }
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(palette.onSurfaceVariant)
                }

                if isResolvingActive {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(YabaColors.turquoise)
                        Text(language.tr("جاري تحديد الموقع الفعلي...", "Resolving location..."))
                            .font(YabaTypography.titleSmallBold)
                            .foregroundColor(palette.onSurfaceVariant)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(palette.surfaceVariant))
                } else if !pickEval.allowed {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundColor(YabaColors.dangerRed)
                        Text(pickEval.errorMessage ?? language.tr("هذه النقطة خارج نطاق خدمة المحافظة الفعالة.", "This point is outside the active governorate service area."))
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard).fill(YabaColors.dangerSurface))
                } else if tooClose {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.circle.fill")
                            .foregroundColor(YabaColors.warningAmber)
                        Text(sameLocationValidationMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(palette.onSurface)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard).fill(YabaColors.softGoldSurface))
                } else if let point = matchingPending {
                    HStack(spacing: 10) {
                        Image(systemName: "mappin.circle.fill")
                            .font(.system(size: 20))
                            .foregroundColor(target == .dropoff ? YabaColors.brandDarkSlate : YabaColors.turquoise)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(point.addressAr.isEmpty ? point.addressEn : point.addressAr)
                                .font(YabaTypography.titleSmallBold)
                                .foregroundColor(palette.onSurface)
                                .lineLimit(2)
                            if let neigh = point.neighborhoodAr, !neigh.isEmpty {
                                Text(neigh)
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(palette.surfaceVariant))
                } else {
                    HStack(spacing: 10) {
                        ProgressView()
                            .tint(YabaColors.turquoise)
                        Text(language.tr("جاري تحديث الموقع...", "Updating location..."))
                            .font(YabaTypography.titleSmallBold)
                            .foregroundColor(palette.onSurfaceVariant)
                        Spacer(minLength: 0)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(palette.surfaceVariant))
                }

                YabaPrimaryButton(
                    language.tr("تأكيد النقطة", "Confirm Location"),
                    isLoading: isResolvingMapPoint || (target == .dropoff && isResolvingDropoff),
                    isEnabled: canConfirmPick
                ) {
                    guard canConfirmPick, let resolved = matchingPending else { return }
                    let finalEval = evaluateCoordinateForTarget(resolved.coordinate, target: target)
                    guard finalEval.allowed else {
                        serviceAreaAlertMessage = finalEval.errorMessage
                        return
                    }
                    guard !isCoordinateTooCloseToConflict(resolved.coordinate, for: target) else {
                        serviceAreaAlertMessage = sameLocationValidationMessage
                        return
                    }
                    mapPickGeocodeTask?.cancel()
                    mapPickGeocodeTask = nil
                    mapPickRequestID = UUID()
                    mapPickTarget = nil
                    pendingMapPickPoint = nil
                    isResolvingMapPoint = false
                    isResolvingDropoff = false
                    applyPickedPlace(resolved, for: target)
                }
            }
            .padding(.bottom, 18)
        }
    }

    // MARK: - Floating Map Controls (Bottom-End)

    @ViewBuilder
    private func floatingMapControls() -> some View {
        VStack(spacing: 8) {
            // Traffic Toggle
            Button {
                showTraffic.toggle()
            } label: {
                mapControlIcon(
                    systemName: "car.2.fill",
                    tint: showTraffic ? YabaColors.turquoise : palette.onSurface
                )
            }
            .buttonStyle(.plain)

            // Map Style / Layer Settings Menu
            Menu {
                Toggle(language.tr("خريطة داكنة", "Dark map"), isOn: Binding(
                    get: { isDarkMapOverride ?? (colorScheme == .dark) },
                    set: { isDarkMapOverride = $0 }
                ))
                Toggle(language.tr("مباني ثلاثية الأبعاد", "3D buildings"), isOn: $show3dBuildings)
                Toggle(language.tr("عرض الكباتن القريبين", "Nearby cars"), isOn: $showNearbyCars)
                Divider()
                Button {
                    if let current = mapCameraTracker.currentCenter, CLLocationCoordinate2DIsValid(current) {
                        cameraTarget = current
                    }
                    cameraZoom = min(18.5, cameraZoom + 1.0)
                    cameraCommandId += 1
                } label: {
                    Label(language.tr("تكبير (+)", "Zoom in"), systemImage: "plus.magnifyingglass")
                }
                Button {
                    if let current = mapCameraTracker.currentCenter, CLLocationCoordinate2DIsValid(current) {
                        cameraTarget = current
                    }
                    cameraZoom = max(10.0, cameraZoom - 1.0)
                    cameraCommandId += 1
                } label: {
                    Label(language.tr("تصغير (-)", "Zoom out"), systemImage: "minus.magnifyingglass")
                }
            } label: {
                mapControlIcon(systemName: "map.fill", tint: palette.onSurface)
            }

            // Recenter to GPS / Active Trip
            Button {
                recenterMapToUserOrTrip()
            } label: {
                mapControlIcon(systemName: "location.fill", tint: YabaColors.turquoise)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func mapControlIcon(systemName: String, tint: Color) -> some View {
        Image(systemName: systemName)
            .font(.system(size: 16, weight: .semibold))
            .foregroundColor(tint == YabaColors.turquoise ? palette.accentText : tint)
            .frame(width: 42, height: 42)
            .background(Circle().fill(palette.surface))
            .overlay(Circle().stroke(palette.outline, lineWidth: 1))
            .shadow(color: Color.black.opacity(palette.isDark ? 0.32 : 0.08), radius: 8, y: 3)
    }

    // MARK: - 3-State Draggable Booking Sheet

    @ViewBuilder
    private func bookingBottomSheet(isRTL: Bool) -> some View {
        let baseHeight = sheetDetent.height(for: bookingStep)
        PassengerDraggableSheetContainer(
            baseHeight: baseHeight,
            isRTL: isRTL,
            canSwipeBack: bookingStep != .plan,
            onSwipeBack: { stepBackFromBooking() },
            onDragExpand: {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    sheetDetent = (sheetDetent == .collapsed) ? .half : .expanded
                }
            },
            onDragCollapse: {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                    sheetDetent = (sheetDetent == .expanded) ? .half : .collapsed
                }
            }
        ) {
            VStack(spacing: 0) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 14) {
                        switch bookingStep {
                        case .plan:
                            planStepContent()
                        case .confirmRoute:
                            confirmRouteStepContent(isRTL: isRTL)
                        case .selectTier:
                            selectTierStepContent(isRTL: isRTL)
                        case .paymentAndPromo:
                            paymentAndPromoStepContent(isRTL: isRTL)
                        }
                    }
                    .padding(.bottom, 22)
                }
            }
            .frame(height: baseHeight)
        }
    }

    // MARK: - Step 1: Plan / Where To (`PlanRouteStepCard` vc23)

    @ViewBuilder
    private func planStepContent() -> some View {
        let familyActive = familyRide || bookingForOther
        let familyTileActive = showInlineFamilyCard || familyActive

        // Minimal calm header row (tappable to collapse/expand sheet) + SandBeige "الآن / جدولة" Pill
        HStack {
            Button {
                withAnimation(.spring(response: 0.28, dampingFraction: 0.85)) {
                    sheetDetent = (sheetDetent == .collapsed) ? .half : .collapsed
                }
            } label: {
                HStack(spacing: 4) {
                    Text(language.tr("جاهز لمشوارك؟", "Ready to ride?"))
                        .font(YabaTypography.titleMediumExtraBold)
                        .foregroundColor(palette.onSurface)
                    Image(systemName: sheetDetent == .collapsed ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(palette.onSurfaceVariant)
                }
            }
            .buttonStyle(.plain)

            Spacer()

            Button {
                showScheduleRideSheet = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(palette.accentText)
                    Text(language.tr("الآن / جدولة", "Now / Schedule", "ئێستا / کاتدانان"))
                        .font(YabaTypography.labelSmallExtraBold)
                        .foregroundColor(palette.onSurface)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(Capsule().fill(palette.surfaceVariant))
                .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }

        // Pinned Pickup Reference Strip (`WarmIvory` 14.dp card with Bookmark + "تعديل" pill)
        HStack(spacing: 8) {
            Circle()
                .fill(homePickupInsideServiceArea ? YabaColors.baghdadGreen : YabaColors.warningAmber)
                .frame(width: 10, height: 10)

            VStack(alignment: .leading, spacing: 1) {
                Text(
                    homePickupInsideServiceArea
                        ? language.tr("نقطة الانطلاق المثبتة", "Pinned pickup")
                        : language.tr("خارج نطاق الخدمة", "Outside service area")
                )
                .font(YabaTypography.labelSmall)
                .foregroundColor(homePickupInsideServiceArea ? palette.onSurfaceVariant : YabaColors.warningAmber)
                .lineLimit(1)
                Text(
                    homePickupInsideServiceArea
                        ? (pickupPoint.addressAr.isEmpty ? pickupPoint.addressEn : pickupPoint.addressAr)
                        : outsideServiceAreaMessage(
                            govNameAr: homePickupOutsideGovernorateNameAr,
                            outsideIraq: homePickupOutsideGovernorateNameAr == nil
                        )
                )
                .font(YabaTypography.labelLargeBold)
                .foregroundColor(palette.onSurface)
                .lineLimit(1)
            }

            Spacer(minLength: 0)

            Button {
                tripSheetInitialFilter = .places
                openSheetRoute(.savedPlaces)
            } label: {
                Image(systemName: "bookmark")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(palette.accentText)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .disabled(enforcement.restricted)

            Button {
                beginMapPickMode(for: .pickup)
            } label: {
                Text(language.tr("تعديل", "Edit", "گۆڕین"))
                    .font(YabaTypography.labelSmallExtraBold)
                    .foregroundColor(palette.accentText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.accentBg))
                    .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .disabled(enforcement.restricted)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                .fill(palette.subtleBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                .stroke(homePickupInsideServiceArea ? palette.outline : YabaColors.warningAmber, lineWidth: homePickupInsideServiceArea ? 1 : 1.5)
        )

        // Primary 58pt Baghdad Green CTA: «إلى أين؟» (`yaba_set_trip_btn` vc23)
        Button {
            guard homePickupInsideServiceArea else {
                serviceAreaAlertMessage = outsideServiceAreaMessage(
                    govNameAr: homePickupOutsideGovernorateNameAr,
                    outsideIraq: homePickupOutsideGovernorateNameAr == nil
                )
                return
            }
            activeSearchSheet = ActiveSearchTarget(target: .dropoff)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: homePickupInsideServiceArea ? "magnifyingglass" : "mappin.and.ellipse")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundColor(YabaColors.pureWhite)
                Text(
                    homePickupInsideServiceArea
                        ? language.tr("إلى أين؟", "Where to?", "بۆ کوێ؟")
                        : language.tr("تعيين الرحلة", "Set Trip", "دیاریکردنی گەشت")
                )
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(YabaColors.pureWhite)
                .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: YabaMetrics.Height.setTripButton)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.setTripButton, style: .continuous)
                    .fill(enforcement.restricted ? YabaColors.baghdadGreen.opacity(0.45) : YabaColors.baghdadGreen)
            )
            .shadow(color: YabaColors.baghdadGreen.opacity(0.28), radius: 8, y: 4)
        }
        .buttonStyle(.plain)
        .disabled(enforcement.restricted)

        // 2 Equal Vertical 74pt `PlanFeatureTileButton` Cards: "رابط خريطة" | "أطلب لأهلي" (`YabaJourneyStepCards.kt:321-346`)
        HStack(spacing: 10) {
            planFeatureTileButton(
                systemIcon: "link",
                label: language.tr("رابط خريطة", "Maps link"),
                active: false,
                enabled: !enforcement.restricted
            ) {
                showMapsLinkDialog = true
            }

            planFeatureTileButton(
                systemIcon: familyActive ? "checkmark" : "figure.2.and.child.holdinghands",
                label: language.tr("أطلب لأهلي", "For family"),
                active: familyTileActive,
                enabled: !enforcement.restricted
            ) {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showInlineFamilyCard.toggle()
                    if showInlineFamilyCard && !familyRide && !bookingForOther {
                        familyRide = true
                    }
                    if showInlineFamilyCard && sheetDetent == .half {
                        sheetDetent = .expanded
                    }
                }
            }
        }

        // Saved Places quick-pick capsule row + "+ حفظ مكان" chip (`YabaJourneyStepCards.kt:349-418`)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(savedPlaces.prefix(5)) { place in
                    Button {
                        applyPickedPlace(
                            LatLngPoint(
                                lat: place.latitude,
                                lng: place.longitude,
                                addressAr: place.label,
                                addressEn: place.label,
                                neighborhoodAr: place.address
                            ),
                            for: .dropoff
                        )
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "bookmark.fill")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(YabaColors.baghdadGreen)
                            Text(place.label)
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(palette.onSurface)
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(palette.subtleBg))
                        .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(enforcement.restricted)
                }

                Button {
                    tripSheetInitialFilter = .places
                    openSheetRoute(.savedPlaces)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(palette.accentText)
                        Text(language.tr("حفظ مكان", "Save place", "پاشەکەوتکردنی شوێن"))
                            .font(YabaTypography.labelMediumExtraBold)
                            .foregroundColor(palette.onSurface)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(palette.surfaceVariant))
                    .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .disabled(enforcement.restricted)
            }
        }

        // Expandable «أطلب لأهلي» Card (`JourneyFamilyBookingCard` in `YabaJourneyStepCards.kt:2121-2562`)
        if showInlineFamilyCard {
            journeyFamilyBookingCard()
        }

        // Optional resume route button when a destination is already loaded (`YabaJourneyStepCards.kt:429-449`)
        if dropoffPoint != nil {
            Button {
                withAnimation {
                    bookingStep = .confirmRoute
                    sheetDetent = .half
                }
                if routePayload == nil {
                    Task { await fetchPreviewRoute() }
                }
            } label: {
                Text(language.tr("عرض المسار", "Show route"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(palette.accentText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                            .fill(palette.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                            .stroke(palette.accentBorder, lineWidth: 1.2)
                    )
            }
            .buttonStyle(.plain)
            .disabled(enforcement.restricted)
        }

        // Saved Commutes & Recent Destinations (100% real data from backend)
        if !savedCommutes.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(language.tr("مشاويرك المعتادة", "Saved Commutes"))
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(palette.onSurfaceVariant)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(savedCommutes.prefix(5)) { commute in
                            Button {
                                applySavedCommute(commute)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(commute.label)
                                        .font(YabaTypography.labelLargeBold)
                                        .foregroundColor(palette.onSurface)
                                        .lineLimit(1)
                                    Text(commute.dropoffAddress)
                                        .font(YabaTypography.labelSmall)
                                        .foregroundColor(palette.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard).fill(palette.subtleBg))
                                .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard).stroke(palette.outline, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }

        if savedPlaces.isEmpty, !recentDestinations.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(language.tr("وجهاتك الأخيرة", "Recent Destinations"))
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(palette.onSurfaceVariant)
                ForEach(recentDestinations.prefix(3)) { rec in
                    Button {
                        applyPickedPlace(
                            LatLngPoint(lat: rec.dropoffLatitude, lng: rec.dropoffLongitude, addressAr: rec.dropoffAddress),
                            for: .dropoff
                        )
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "clock.arrow.circlepath")
                                .font(.system(size: 14))
                                .foregroundColor(palette.onSurfaceVariant)
                            Text(rec.dropoffAddress)
                                .font(YabaTypography.bodyMedium)
                                .foregroundColor(palette.onSurface)
                                .lineLimit(1)
                            Spacer()
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func planFeatureTileButton(
        systemIcon: String,
        label: String,
        active: Bool,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Circle()
                    .fill(active ? YabaColors.pureWhite.opacity(0.18) : palette.surfaceVariant)
                    .frame(width: 32, height: 32)
                    .overlay(
                        Image(systemName: systemIcon)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(active ? YabaColors.pureWhite : palette.accentText)
                    )

                Text(label)
                    .font(YabaTypography.labelMediumExtraBold)
                    .foregroundColor(active ? YabaColors.pureWhite : palette.onSurface)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: YabaMetrics.Height.featureTileMin)
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                    .fill(active ? YabaColors.baghdadGreen : palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                    .stroke(active ? YabaColors.baghdadGreenDeep : palette.outline, lineWidth: active ? 1.5 : 1)
            )
            .shadow(color: Color.black.opacity(active ? 0.14 : 0.05), radius: active ? 6 : 3, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    @ViewBuilder
    private func journeyFamilyBookingCard() -> some View {
        let ridingWithThem = !bookingForOther
        let callRider = (contactPreference == "rider")
        let normalizedRiderPhone = GeoMath.normalizeIraqiPhone(riderContactPhone)
        let showRiderPhoneError = bookingForOther && (
            (!riderContactPhone.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && normalizedRiderPhone == nil) ||
            (callRider && normalizedRiderPhone == nil)
        )

        VStack(alignment: .leading, spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "figure.2.and.child.holdinghands")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(YabaColors.baghdadGreen)
                    Text(language.tr("أطلب لأهلي", "Book for family"))
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(palette.onSurface)
                }
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        bookingForOther = false
                        familyRide = false
                        riderDisplayName = ""
                        riderContactPhone = ""
                        contactPreference = "both"
                        showInlineFamilyCard = false
                    }
                } label: {
                    Text(language.tr("الطلب لي", "For myself"))
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(palette.onSurfaceVariant)
                }
                .buttonStyle(.plain)
            }

            // "أني وياهم" vs "أطلب لهم فقط"
            HStack(spacing: 8) {
                Button {
                    bookingForOther = false
                } label: {
                    Text(language.tr("أني وياهم", "I'm riding"))
                        .font(YabaTypography.labelMediumExtraBold)
                        .foregroundColor(ridingWithThem ? YabaColors.pureWhite : palette.onSurface)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(ridingWithThem ? YabaColors.baghdadGreen : palette.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(ridingWithThem ? YabaColors.baghdadGreen : palette.outline, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)

                Button {
                    bookingForOther = true
                } label: {
                    Text(language.tr("أطلب لهم فقط", "For them only"))
                        .font(YabaTypography.labelMediumExtraBold)
                        .foregroundColor(!ridingWithThem ? YabaColors.pureWhite : palette.onSurface)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(!ridingWithThem ? YabaColors.baghdadGreen : palette.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(!ridingWithThem ? YabaColors.baghdadGreen : palette.outline, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }

            // "رحلة عائلية" switch card
            HStack {
                Text(language.tr("رحلة عائلية", "Family ride"))
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(palette.onSurface)
                Spacer()
                Toggle("", isOn: $familyRide)
                    .labelsHidden()
                    .tint(YabaColors.baghdadGreen)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(familyRide ? palette.accentBg : palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(familyRide ? palette.accentBorder.opacity(0.55) : palette.outline, lineWidth: 1)
            )

            YabaTextField(
                title: language.tr("اسم الراكب", "Rider name"),
                placeholder: language.tr("مثال: أم علي", "e.g. Um Ali"),
                text: $riderDisplayName,
                systemImage: "person.fill",
                cornerRadius: 12
            )

            if bookingForOther {
                HStack(spacing: 8) {
                    Button {
                        contactPreference = "booker"
                    } label: {
                        Text(language.tr("الاتصال بي", "Call me"))
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(!callRider ? palette.accentText : palette.onSurface)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(!callRider ? palette.accentBg : palette.surface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(!callRider ? palette.accentBorder : palette.outline, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        contactPreference = "rider"
                    } label: {
                        Text(language.tr("الاتصال بالراكب", "Call rider"))
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(callRider ? palette.accentText : palette.onSurface)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(callRider ? palette.accentBg : palette.surface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(callRider ? palette.accentBorder : palette.outline, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }

                YabaTextField(
                    title: language.tr("رقم هاتف الراكب العراقي", "Rider Iraqi phone"),
                    placeholder: "7701234567",
                    text: $riderContactPhone,
                    keyboardType: .phonePad,
                    systemImage: "phone.fill",
                    prefixBadge: "+964",
                    cornerRadius: 12,
                    errorMessage: showRiderPhoneError
                        ? language.tr("أدخل رقم موبايل عراقي صحيح (مثال: 07701234567)", "Enter a valid Iraqi mobile number")
                        : nil
                )

                VStack(alignment: .leading, spacing: 8) {
                    Text(
                        language.tr(
                            "بيانات حسابك تبقى منفصلة عن المستفيد. حدّد موقع استلام المستفيد ووجهته:",
                            "Your account stays separate from the rider. Set their pickup & destination:"
                        )
                    )
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(palette.onSurface)

                    HStack(spacing: 8) {
                        Button {
                            beginMapPickMode(for: .pickup)
                        } label: {
                            Text(language.tr("موقع الاستلام", "Set pickup"))
                                .font(YabaTypography.labelSmallExtraBold)
                                .foregroundColor(palette.accentText)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 38)
                                .background(RoundedRectangle(cornerRadius: 10).fill(palette.surface))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.accentBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)

                        Button {
                            activeSearchSheet = ActiveSearchTarget(target: .dropoff)
                        } label: {
                            Text(language.tr("موقع الوجهة", "Set dropoff"))
                                .font(YabaTypography.labelSmallExtraBold)
                                .foregroundColor(palette.accentText)
                                .frame(maxWidth: .infinity)
                                .frame(minHeight: 38)
                                .background(RoundedRectangle(cornerRadius: 10).fill(palette.surface))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.accentBorder, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 12).fill(palette.accentBg))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.accentBorder.opacity(0.35), lineWidth: 1))
            }

            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showInlineFamilyCard = false
                }
            } label: {
                Text(language.tr("حفظ التفاصيل", "Save details"))
                    .font(YabaTypography.labelLargeExtraBold)
                    .foregroundColor(YabaColors.pureWhite)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(YabaColors.baghdadGreen))
            }
            .buttonStyle(.plain)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).fill(palette.subtleBg))
        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).stroke(palette.outline, lineWidth: 1))
    }

    @ViewBuilder
    private func journeyFamilySummaryBanner() -> some View {
        let needsRiderPhone = bookingForOther && contactPreference == "rider" && GeoMath.normalizeIraqiPhone(riderContactPhone) == nil
        let cleanName = riderDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let summaryText: String = {
            if needsRiderPhone {
                return language.tr("أكمل رقم هاتف الراكب العراقي للمتابعة", "Complete valid Iraqi rider phone to continue")
            }
            if !cleanName.isEmpty {
                return language.tr("طلب لأهلي • \(cleanName)", "Family ride • \(cleanName)")
            }
            if bookingForOther {
                return language.tr("طلب لأهلي (لشخص آخر)", "Booking for another person")
            }
            return language.tr("طلب لأهلي • رحلة عائلية", "Family ride")
        }()

        HStack(spacing: 8) {
            Image(systemName: "figure.2.and.child.holdinghands")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(needsRiderPhone ? palette.error : palette.accentText)

            Text(summaryText)
                .font(YabaTypography.labelMediumExtraBold)
                .foregroundColor(needsRiderPhone ? palette.error : palette.onSurface)
                .lineLimit(2)

            Spacer(minLength: 4)

            Button {
                withAnimation {
                    bookingStep = .plan
                    showInlineFamilyCard = true
                    sheetDetent = .expanded
                }
            } label: {
                Text(language.tr("تعديل", "Edit"))
                    .font(YabaTypography.labelMediumExtraBold)
                    .foregroundColor(palette.accentText)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                .fill(needsRiderPhone ? palette.errorSurface : palette.accentBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                .stroke(needsRiderPhone ? palette.error.opacity(0.45) : palette.accentBorder.opacity(0.35), lineWidth: 1)
        )
    }

    // MARK: - Step 2: Confirm Route (`ConfirmRouteStepCard` in `YabaJourneyStepCards.kt:515-1006`)

    @ViewBuilder
    private func confirmRouteStepContent(isRTL: Bool) -> some View {
        let pickupLabel = (pickupPoint.addressAr.isEmpty ? pickupPoint.addressEn : pickupPoint.addressAr)
        let dropoffLabel = dropoffPoint.map { $0.addressAr.isEmpty ? $0.addressEn : $0.addressAr }
            ?? language.tr("الوجهة", "Destination")
        let isRoundTripMode = (tripMode == .roundTrip)
        let isSamePickupDropoff = dropoffPoint.map { isPickupAndDropoffTooClose(pickup: pickupPoint, dropoff: $0) } ?? false

        // Header Row: Circular Back + "تفاصيل المسار" + Swap + "ذهاب وعودة" / "وجهتين" compact pills
        HStack(spacing: 8) {
            YabaV2BackButton {
                stepBackFromBooking()
            }

            Text(language.tr("تفاصيل المسار", "Route details"))
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(palette.onSurface)
                .lineLimit(1)

            Spacer(minLength: 4)

            if dropoffPoint != nil {
                Button {
                    swapPickupAndDropoff()
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(palette.accentText)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(palette.accentBg))
                        .overlay(Circle().stroke(palette.accentBorder.opacity(0.3), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(language.tr("عكس الوجهتين", "Swap locations"))
            }

            Button {
                tripMode = (tripMode == .twoStops) ? .oneWay : .twoStops
                if tripMode != .twoStops { secondStopPoint = nil }
                if dropoffPoint != nil { triggerFetchPreviewRoute() }
            } label: {
                Text(tripMode == .twoStops ? language.tr("وجهتين ✓", "2 stops ✓") : language.tr("وجهتين", "2 stops"))
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(tripMode == .twoStops ? YabaColors.pureWhite : palette.onSurface)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(tripMode == .twoStops ? YabaColors.baghdadGreen : palette.surfaceVariant))
                    .overlay(Capsule().stroke(tripMode == .twoStops ? YabaColors.baghdadGreen : palette.outline, lineWidth: 1))
            }
            .buttonStyle(.plain)

            Button {
                tripMode = isRoundTripMode ? .oneWay : .roundTrip
                if tripMode != .twoStops { secondStopPoint = nil }
                if dropoffPoint != nil { triggerFetchPreviewRoute() }
            } label: {
                Text(isRoundTripMode ? language.tr("ذهاب وعودة ✓", "Round-trip ✓") : language.tr("ذهاب وعودة", "Round-trip"))
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(isRoundTripMode ? YabaColors.pureWhite : palette.onSurface)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(isRoundTripMode ? YabaColors.baghdadGreen : palette.surfaceVariant))
                    .overlay(Capsule().stroke(isRoundTripMode ? YabaColors.baghdadGreen : palette.outline, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }

        if isSamePickupDropoff {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(YabaColors.dangerRed)
                Text(sameLocationValidationMessage)
                    .font(YabaTypography.bodySmallBold)
                    .foregroundColor(YabaColors.dangerRed)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                Button {
                    activeSearchSheet = ActiveSearchTarget(target: .dropoff)
                } label: {
                    Text(language.tr("تغيير الوجهة", "Change destination"))
                        .font(YabaTypography.labelMediumExtraBold)
                        .foregroundColor(YabaColors.baghdadGreen)
                }
                .buttonStyle(.plain)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(YabaColors.dangerSurface))
            .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(YabaColors.dangerRed.opacity(0.35), lineWidth: 1))
        } else if isResolvingDropoff || isFetchingRoute || (isLoadingRoute && routePayload == nil) {
            HStack(spacing: 12) {
                ProgressView()
                    .tint(YabaColors.baghdadGreen)
                Text(
                    isResolvingDropoff
                        ? language.tr("جاري تأكيد إحداثي الوجهة...", "Resolving destination coordinates...")
                        : language.tr("جارٍ حساب المسار والمسافة الفعلية…", "Calculating real route & ETA…")
                )
                .font(YabaTypography.bodySmallBold)
                .foregroundColor(palette.onSurface)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.subtleBg))
            .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))
        } else if let routeError {
            HStack(spacing: 8) {
                Text(routeError)
                    .font(YabaTypography.bodySmallBold)
                    .foregroundColor(YabaColors.dangerRed)
                Spacer()
                Button {
                    triggerFetchPreviewRoute()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .bold))
                        Text(language.tr("إعادة المحاولة", "Retry"))
                            .font(YabaTypography.labelLargeBold)
                    }
                    .foregroundColor(YabaColors.baghdadGreen)
                }
                .buttonStyle(.plain)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(YabaColors.dangerSurface))
            .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(YabaColors.dangerRed.opacity(0.35), lineWidth: 1))
        } else {
            // Clean structured WarmIvory Origin -> Destination Card + 3-Column MintSoft Metrics Strip (`YabaJourneyStepCards.kt:590-788`)
            VStack(spacing: 10) {
                VStack(spacing: 0) {
                    // Origin Row
                    HStack(spacing: 10) {
                        Circle()
                            .fill(YabaColors.mintSoft)
                            .frame(width: 24, height: 24)
                            .overlay(
                                Circle()
                                    .fill(YabaColors.baghdadGreen)
                                    .frame(width: 10, height: 10)
                            )

                        Button {
                            activeSearchSheet = ActiveSearchTarget(target: .pickup)
                        } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(language.tr("الانطلاق", "Pickup"))
                                    .font(YabaTypography.labelSmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                                Text(pickupLabel)
                                    .font(YabaTypography.labelLargeBold)
                                    .foregroundColor(palette.onSurface)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)

                        Button {
                            beginMapPickMode(for: .pickup)
                        } label: {
                            Image(systemName: "map")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(YabaColors.baghdadGreen.opacity(0.78))
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 3)

                    Divider()
                        .background(palette.outline)
                        .padding(.leading, 34)
                        .padding(.vertical, 5)

                    // Optional Middle Stop Row (`twoStops`)
                    if tripMode == .twoStops {
                        HStack(spacing: 10) {
                            Circle()
                                .fill(palette.surfaceVariant)
                                .frame(width: 24, height: 24)
                                .overlay(
                                    Text("1")
                                        .font(YabaTypography.labelSmallExtraBold)
                                        .foregroundColor(palette.onSurface)
                                        .yabaTabularNumerals()
                                )

                            Button {
                                activeSearchSheet = ActiveSearchTarget(target: .secondStop)
                            } label: {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(language.tr("التوقف الأول", "First stop"))
                                        .font(YabaTypography.labelSmall)
                                        .foregroundColor(palette.onSurfaceVariant)
                                    Text(
                                        secondStopPoint.map { $0.addressAr.isEmpty ? $0.addressEn : $0.addressAr }
                                            ?? language.tr("اضغط لاختيار التوقف الأول", "Tap to choose first stop")
                                    )
                                    .font(YabaTypography.labelLargeBold)
                                    .foregroundColor(palette.onSurface)
                                    .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)

                            Button {
                                beginMapPickMode(for: .secondStop)
                            } label: {
                                Image(systemName: "map")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundColor(YabaColors.historicGold)
                                    .frame(width: 28, height: 28)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 3)

                        Divider()
                            .background(palette.outline)
                            .padding(.leading, 34)
                            .padding(.vertical, 5)
                    }

                    // Destination Row
                    HStack(spacing: 10) {
                        Circle()
                            .fill(palette.accentBg)
                            .frame(width: 24, height: 24)
                            .overlay(
                                Image(systemName: "mappin.circle.fill")
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundColor(palette.accentText)
                            )

                        Button {
                            activeSearchSheet = ActiveSearchTarget(target: .dropoff)
                        } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(language.tr("الوجهة", "Destination"))
                                    .font(YabaTypography.labelSmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                                Text(dropoffLabel)
                                    .font(YabaTypography.labelLargeBold)
                                    .foregroundColor(palette.onSurface)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)

                        Button {
                            tripSheetInitialFilter = .places
                            openSheetRoute(.savedPlaces)
                        } label: {
                            Image(systemName: "bookmark")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(YabaColors.historicGold)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)

                        Button {
                            beginMapPickMode(for: .dropoff)
                        } label: {
                            Image(systemName: "map")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(YabaColors.historicGold.opacity(0.9))
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 3)
                }

                // 3-Column Metrics Strip: المسافة | الوقت | الكروة (`MintSoft` 12pt card)
                if let route = routePayload {
                    let mins = max(1, Int(ceil(route.durationSeconds / 60.0)))
                    let km = String(format: "%.1f", route.distanceMeters / 1000.0)
                    let step2FareIqd: Int? = {
                        let tiers = resolvedTierOptions()
                        if let matched = tiers.first(where: { $0.code == selectedVehicleClassCode }), matched.fareIqd > 0 {
                            return matched.fareIqd
                        }
                        if let firstTier = tiers.first, firstTier.fareIqd > 0 {
                            return firstTier.fareIqd
                        }
                        if let q = fareQuote, q.estimatedFareIqd > 0 {
                            return q.estimatedFareIqd
                        }
                        return nil
                    }()

                    HStack(spacing: 0) {
                        routeMetricCell(
                            label: language.tr("المسافة", "Distance"),
                            value: language.kmShort(km),
                            valueColor: palette.onSurface
                        )

                        Rectangle()
                            .fill(palette.accentBorder.opacity(0.24))
                            .frame(width: 1, height: 24)

                        routeMetricCell(
                            label: language.tr("الوقت", "ETA"),
                            value: language.minutesShort(mins),
                            valueColor: palette.onSurface
                        )

                        Rectangle()
                            .fill(palette.accentBorder.opacity(0.24))
                            .frame(width: 1, height: 24)

                        VStack(spacing: 2) {
                            Text(language.tr("الكروة", "Fare"))
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(palette.onSurfaceVariant)
                                .lineLimit(1)

                            if let step2FareIqd {
                                Text(language.currency(step2FareIqd))
                                    .font(YabaTypography.labelLargeExtraBold)
                                    .yabaTabularNumerals()
                                    .foregroundColor(palette.accentText)
                                    .lineLimit(1)
                            } else if isLoadingQuote {
                                ProgressView()
                                    .scaleEffect(0.75)
                                    .tint(palette.accentText)
                                    .frame(height: 18)
                            } else {
                                Text("—")
                                    .font(YabaTypography.labelLargeExtraBold)
                                    .foregroundColor(palette.onSurfaceVariant)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 4)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(palette.accentBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(palette.accentBorder.opacity(0.32), lineWidth: 1)
                    )
                }

                if isRoundTripMode {
                    let freeMins = fareQuote?.freeWaitingMinutes ?? 5
                    Text(
                        language.tr(
                            "ذهاب وإياب (خصم 30% على العودة + \(freeMins) د انتظار مجاني)",
                            "Round-trip (30% off return + \(freeMins) min free wait)",
                            "چوون و گەڕانەوە (٣٠٪ داشکاندن لە گەڕانەوە + \(freeMins) خولەک بێبەرامبەر)"
                        )
                    )
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(palette.warnFg)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 10).fill(palette.warnBg))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.warnBorder.opacity(0.5), lineWidth: 1))
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                    .fill(palette.subtleBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                    .stroke(palette.outline, lineWidth: 1)
            )

            if let route = routePayload {
                liveRouteCongestionCard(route: route)
            }
        }

        // Smart Two-Stop Reorder Suggestion (if stop order is longer by >= 500m)
        if tripMode == .twoStops, let stop = secondStopPoint, let drop = dropoffPoint,
           twoStopsSavingsMeters(pickup: pickupPoint, firstStop: stop, finalStop: drop) >= 500 {
            let savedKm = String(format: "%.1f", twoStopsSavingsMeters(pickup: pickupPoint, firstStop: stop, finalStop: drop) / 1000.0)
            HStack(spacing: 10) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .foregroundColor(palette.accentText)
                Text(
                    language.tr(
                        "عكس ترتيب الوجهتين يوفر حوالي \(savedKm) كم",
                        "Swapping stops saves ~\(savedKm) km",
                        "پێچەوانەکردنەوەی ڕیزبەندی دوو شوێنەکە نزیکەی \(savedKm) کم دەگەڕێنێتەوە"
                    )
                )
                .font(YabaTypography.labelMediumBold)
                .foregroundColor(palette.onSurface)
                Spacer()
                Button(language.tr("عكس", "Swap")) {
                    secondStopPoint = drop
                    dropoffPoint = stop
                    routePayload = nil
                    routeError = nil
                    triggerFetchPreviewRoute()
                }
                .font(YabaTypography.labelMediumExtraBold)
                .foregroundColor(palette.accentText)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12).fill(palette.accentBg))
        }

        // Schedule This Ride For Later (`YabaJourneyStepCards.kt:939-964`)
        if dropoffPoint != nil && !isSamePickupDropoff {
            Button {
                showScheduleRideSheet = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(palette.accentText)
                    Text(
                        language.tr(
                            "جدولة هذه الرحلة لوقت لاحق",
                            "Schedule this ride for later",
                            "خشتەکردنی ئەم گەشتە بۆ دواتر"
                        )
                    )
                    .font(YabaTypography.labelLargeExtraBold)
                    .foregroundColor(palette.onSurface)
                    .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .background(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                        .fill(palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                        .stroke(palette.accentBorder.opacity(0.45), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }

        Divider()
            .padding(.vertical, 2)

        // Bottom 2-Button Bar (`54pt`: "تعديل الموقع" + "تأكيد المسار", `YabaJourneyStepCards.kt:966-1004`)
        HStack(spacing: 10) {
            Button {
                activeSearchSheet = ActiveSearchTarget(target: .dropoff)
            } label: {
                Text(language.tr("تعديل الموقع", "Edit location"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(palette.onSurface)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .frame(height: YabaMetrics.Height.primaryButton)
                    .background(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                            .fill(palette.surface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                            .stroke(palette.outline, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)

            YabaPrimaryButton(
                language.tr("تأكيد المسار", "Confirm route"),
                isLoading: (isLoadingQuote && fareQuote == nil) || isResolvingDropoff || isFetchingRoute,
                isEnabled: dropoffPoint != nil && !isSamePickupDropoff && !isResolvingDropoff && !isFetchingRoute && routePayload != nil && (tripMode != .twoStops || secondStopPoint != nil)
            ) {
                if fareQuote != nil && !resolvedTierOptions().isEmpty {
                    withAnimation {
                        bookingStep = .selectTier
                        sheetDetent = .half
                    }
                } else {
                    triggerLoadQuoteAndAdvanceToTiers()
                }
            }
        }
    }

    @ViewBuilder
    private func routeMetricCell(label: String, value: String, valueColor: Color) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(YabaTypography.labelSmall)
                .foregroundColor(palette.onSurfaceVariant)
                .lineLimit(1)
            Text(value)
                .font(YabaTypography.labelLargeExtraBold)
                .yabaTabularNumerals()
                .foregroundColor(valueColor)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 4)
    }

    @ViewBuilder
    private func liveRouteCongestionCard(route: VerifiedRoutePayload) -> some View {
        let ratio = (route.staticDurationSeconds ?? 0) > 0
            ? route.durationSeconds / max(1, route.staticDurationSeconds ?? 1)
            : 1.0
        let delayMins = max(0, Int(round((route.durationSeconds - (route.staticDurationSeconds ?? route.durationSeconds)) / 60.0)))
        let hasJamInterval = route.speedIntervals.contains { $0.speed.uppercased() == "TRAFFIC_JAM" }
        let hasSlowInterval = route.speedIntervals.contains { $0.speed.uppercased() == "SLOW" }

        if !route.trafficAvailable && route.speedIntervals.isEmpty {
            HStack(spacing: 8) {
                Circle()
                    .fill(palette.onSurfaceVariant.opacity(0.6))
                    .frame(width: 8, height: 8)
                Text(language.tr("بيانات الازدحام غير متاحة", "Live traffic data unavailable"))
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(palette.onSurfaceVariant)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(palette.subtleBg))
            .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).stroke(palette.outline, lineWidth: 1))
        } else if ratio >= 1.45 || hasJamInterval || ratio >= 1.18 || hasSlowInterval {
            let isJam = ratio >= 1.45 || hasJamInterval
            let delaySuffixAr = delayMins > 0 ? " (+\(delayMins) د)" : ""
            let delaySuffixEn = delayMins > 0 ? " (+\(delayMins)m)" : ""
            HStack(spacing: 8) {
                Circle()
                    .fill(isJam ? YabaColors.dangerRed : YabaColors.warningAmber)
                    .frame(width: 9, height: 9)
                Text(language.tr("ازدحام على المسار\(delaySuffixAr)", "Traffic congestion on route\(delaySuffixEn)"))
                    .font(YabaTypography.labelMediumExtraBold)
                    .foregroundColor(palette.onSurface)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.input)
                    .fill(isJam ? YabaColors.dangerSurface : YabaColors.warningSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.input)
                    .stroke((isJam ? YabaColors.dangerRed : YabaColors.warningAmber).opacity(0.45), lineWidth: 1)
            )
        } else {
            HStack(spacing: 7) {
                Circle()
                    .fill(YabaColors.successGreen)
                    .frame(width: 8, height: 8)
                Text(language.tr("الطريق سالك الآن", "Road is clear"))
                    .font(YabaTypography.labelMediumExtraBold)
                    .foregroundColor(YabaColors.successGreen)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(YabaColors.successSurface))
            .overlay(Capsule().stroke(YabaColors.successGreen.opacity(0.35), lineWidth: 1))
        }
    }

    // MARK: - Step 3: Select Tier & Ride Options (`SelectTierStepCard` in `YabaJourneyStepCards.kt:1014-1446`)

    @ViewBuilder
    private func selectTierStepContent(isRTL: Bool) -> some View {
        let tiers = resolvedTierOptions()
        let selectedTier = tiers.first(where: { $0.code == selectedVehicleClassCode }) ?? tiers.first
        let selectedFareLabel = selectedTier.map { language.currency($0.fareIqd) }
        let invalidFamilyPhone = bookingForOther && contactPreference == "rider" && GeoMath.normalizeIraqiPhone(riderContactPhone) == nil

        HStack(spacing: 8) {
            YabaV2BackButton {
                stepBackFromBooking()
            }

            Text(language.tr("اختر الفئة والتسعيرة", "Choose ride class & fare"))
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(palette.onSurface)

            Spacer()

            if isLoadingQuote {
                ProgressView()
                    .scaleEffect(0.8)
                    .tint(YabaColors.baghdadGreen)
            }

            Button {
                triggerLoadQuoteAndAdvanceToTiers()
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(YabaColors.baghdadGreen)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)

            Button {
                withAnimation {
                    bookingStep = .confirmRoute
                    sheetDetent = .half
                }
            } label: {
                Text(language.tr("تعديل النقاط", "Edit points"))
                    .font(YabaTypography.labelSmallExtraBold)
                    .foregroundColor(YabaColors.baghdadGreen)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.subtleBg))
                    .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }

        // Trip Direction Toggle
        HStack(spacing: 8) {
            tripModeChip(.oneWay, title: language.tr("ذهاب فقط", "One-way"))
            tripModeChip(.twoStops, title: language.tr("وجهتين", "Two stops"))
            tripModeChip(.roundTrip, title: language.tr("ذهاب وعودة", "Round-trip"))
        }

        if vipStatus.isFrozen || fareQuote?.isFrozen == true {
            HStack(spacing: 8) {
                Image(systemName: "snowflake")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(YabaColors.warningAmber)
                Text(
                    language.tr(
                        "خصمك الدائم متجمد مؤقتاً — أكمل رحلة واحدة لإعادة تفعيله فوراً",
                        "Your permanent VIP discount is temporarily paused — complete 1 trip to reactivate it immediately."
                    )
                )
                .font(YabaTypography.labelSmallBold)
                .foregroundColor(palette.warnFg)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(palette.warnBg))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.warnBorder.opacity(0.45), lineWidth: 1))
        }

        if familyRide || bookingForOther {
            journeyFamilySummaryBanner()
        }

        if let quoteError {
            HStack(spacing: 8) {
                Text(quoteError)
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(YabaColors.dangerRed)
                Spacer()
                Button(language.tr("تحديث السعر", "Retry")) {
                    Task { await loadQuoteAndAdvanceToTiers() }
                }
                .font(YabaTypography.labelMediumExtraBold)
                .foregroundColor(YabaColors.baghdadGreen)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(YabaColors.dangerSurface))
            .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).stroke(YabaColors.dangerRed.opacity(0.35), lineWidth: 1))
        }

        if isLoadingQuote && tiers.isEmpty {
            ProgressView(language.tr("جاري تسعير الرحلة...", "Fetching official fare quote..."))
                .tint(YabaColors.baghdadGreen)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
        } else if tiers.isEmpty {
            HStack {
                Text(language.tr("تعذّر تحميل فئات المركبات.", "Could not load vehicle classes."))
                    .font(YabaTypography.bodySmallBold)
                    .foregroundColor(palette.onSurface)
                Spacer()
                Button(language.tr("إعادة المحاولة", "Retry")) {
                    Task {
                        await loadCitiesAndVehicleClasses()
                        await loadQuoteAndAdvanceToTiers()
                    }
                }
                .font(YabaTypography.labelLargeBold)
                .foregroundColor(YabaColors.baghdadGreen)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.subtleBg))
            .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))
        } else {
            // 1:1 Android Vehicle Tier Cards (`BaghdadGreen -> BaghdadGreenDeep` gradient when selected, `WarmIvory` when unselected)
            VStack(spacing: 8) {
                ForEach(tiers) { tier in
                    let isSelected = (selectedVehicleClassCode.lowercased() == tier.code.lowercased())
                    let isPopular = (tier.code.lowercased() == "taxi")
                    let subtitle = shortVehicleClassSubtitle(for: tier)

                    Button {
                        YabaHaptics.impact(.light)
                        selectedVehicleClassCode = tier.code
                        if passengerCount > tier.capacity {
                            passengerCount = max(1, tier.capacity)
                        }
                    } label: {
                        HStack(spacing: 12) {
                            YabaVehicleSilhouetteView(
                                vehicleClass: tier.code,
                                selected: isSelected,
                                previewImage: YabaBundleResources.tierShowcaseCarImage(for: tier.code)
                            )

                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(language.tr(tier.nameAr, tier.nameEn))
                                        .font(YabaTypography.titleSmallExtraBold)
                                        .foregroundColor(isSelected ? YabaColors.pureWhite : palette.onSurface)
                                        .lineLimit(1)

                                    Text(language.tr("\(tier.capacity) مقاعد", "\(tier.capacity) seats", "\(tier.capacity) کورسی"))
                                        .font(YabaTypography.labelSmallBold)
                                        .foregroundColor(isSelected ? YabaColors.pureWhite : palette.accentText)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(
                                            Capsule()
                                                .fill(isSelected ? YabaColors.pureWhite.opacity(0.18) : palette.accentBg)
                                        )

                                    if isPopular {
                                        Text(language.tr("الأكثر طلباً", "Popular", "باوترین"))
                                            .font(YabaTypography.labelSmallExtraBold)
                                            .foregroundColor(YabaColors.pureWhite)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(YabaColors.historicGold))
                                    }
                                }

                                if !subtitle.isEmpty {
                                    Text(subtitle)
                                        .font(YabaTypography.labelSmall)
                                        .foregroundColor(isSelected ? YabaColors.pureWhite.opacity(0.88) : palette.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                            }

                            Spacer(minLength: 4)

                            VStack(alignment: .trailing, spacing: 2) {
                                if let original = tier.originalFareIqd, original > tier.fareIqd {
                                    Text(language.currency(original))
                                        .font(YabaTypography.labelSmall)
                                        .strikethrough()
                                        .yabaTabularNumerals()
                                        .foregroundColor(isSelected ? YabaColors.pureWhite.opacity(0.75) : palette.onSurfaceVariant)
                                        .lineLimit(1)
                                }
                                Text(language.currency(tier.fareIqd))
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .yabaTabularNumerals()
                                    .foregroundColor(isSelected ? YabaColors.pureWhite : palette.accentText)
                                    .lineLimit(1)

                                if isSelected {
                                    Circle()
                                        .fill(YabaColors.pureWhite.opacity(0.22))
                                        .frame(width: 20, height: 20)
                                        .overlay(
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundColor(YabaColors.pureWhite)
                                        )
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [YabaColors.baghdadGreenBright, YabaColors.baghdadGreen, YabaColors.baghdadGreenDeep],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            } else {
                                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                    .fill(palette.subtleBg)
                            }
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                .stroke(
                                    isSelected
                                        ? YabaColors.baghdadGreenBright
                                        : palette.outline,
                                    lineWidth: isSelected ? 1.6 : 1
                                )
                        )
                        .shadow(
                            color: isSelected
                                ? YabaColors.baghdadGreen.opacity(palette.isDark ? 0.38 : 0.22)
                                : Color.black.opacity(palette.isDark ? 0.16 : 0.03),
                            radius: isSelected ? 12 : 4,
                            y: isSelected ? 5 : 2
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }

        // Round-Trip Fare Breakdown Card (`IraqiRoundTripFareBreakdownCard` vc23)
        if tripMode == .roundTrip, let selectedTier {
            let split = resolvedRoundTripSplit(tier: selectedTier, totalFare: selectedTier.fareIqd)
            let outbound = split.outbound
            let returnFare = split.returnFare
            let freeMins = fareQuote?.freeWaitingMinutes ?? 5
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .foregroundColor(YabaColors.baghdadGreen)
                    Text(
                        language.tr(
                            "رحلة ذهاب وإياب (خصم 30% على العودة + \(freeMins) د انتظار مجاني)",
                            "Round-trip (30% off return + \(freeMins)m free wait)",
                            "گەشتی چوون و گەڕانەوە (٣٠٪ داشکاندن لە گەڕانەوە + \(freeMins) خ چاوەڕوانی خۆڕایی)"
                        )
                    )
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(YabaColors.baghdadGreen)
                }
                HStack {
                    Text(
                        language.tr(
                            "الذهاب: \(outbound) د.ع • العودة: \(returnFare) د.ع",
                            "Out: \(outbound) IQD • Return: \(returnFare) IQD",
                            "چوون: \(outbound) د.ع • گەڕانەوە: \(returnFare) د.ع"
                        )
                    )
                    .font(YabaTypography.labelSmall)
                    .yabaTabularNumerals()
                    .foregroundColor(palette.onSurfaceVariant)
                    Spacer()
                    Text(language.tr("250 د.ع / 3 د بعد المجاني", "250 IQD / 3m after free"))
                        .font(YabaTypography.labelSmall)
                        .foregroundColor(palette.onSurfaceVariant)
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 12).fill(YabaColors.mintSoft))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(YabaColors.baghdadGreen.opacity(0.22), lineWidth: 1))
        }

        // Collapsible In-Car Ride Preferences (`YabaJourneyStepCards.kt:1355-1437`)
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) {
                    showExtraOptions.toggle()
                }
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(YabaColors.baghdadGreen)
                    Text(
                        selectedRidePrefs.isEmpty
                            ? language.tr("تفضيلات الرحلة (اختياري)", "Ride preferences (optional)")
                            : language.tr("تفضيلات الرحلة (\(selectedRidePrefs.count))", "Ride preferences (\(selectedRidePrefs.count))")
                    )
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(palette.onSurface)
                    Spacer()
                    Image(systemName: showExtraOptions ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(palette.onSurfaceVariant)
                }
            }
            .buttonStyle(.plain)

            if showExtraOptions {
                VStack(alignment: .leading, spacing: 10) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ridePrefChip("quiet_ride", label: language.tr("هدوء", "Quiet"))
                            ridePrefChip("ac_on", label: language.tr("تبريد", "A/C"))
                            ridePrefChip("luggage", label: language.tr("أمتعة", "Luggage"))
                            ridePrefChip("non_smoking", label: language.tr("بدون تدخين", "No smoking"))
                        }
                    }

                    HStack {
                        Text(language.tr("عدد الركاب", "Passengers"))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(palette.onSurface)
                        Spacer()
                        Stepper("\(passengerCount)", value: $passengerCount, in: 1...max(1, selectedTierCapacity(tiers: tiers)))
                            .labelsHidden()
                        Text("\(passengerCount)")
                            .font(YabaTypography.titleSmallExtraBold)
                            .yabaTabularNumerals()
                            .foregroundColor(YabaColors.baghdadGreen)
                    }

                    YabaTextField(
                        title: "",
                        placeholder: language.tr("ملاحظة للكابتن أو علامة دالة...", "Note or landmark for captain..."),
                        text: $passengerNote,
                        cornerRadius: 12
                    )

                    Toggle(language.tr("حفظ كمشوار معتاد", "Save as frequent commute"), isOn: $saveAsCommute)
                        .font(YabaTypography.bodySmallBold)
                        .tint(YabaColors.baghdadGreen)

                    if saveAsCommute {
                        YabaTextField(
                            title: "",
                            placeholder: language.tr("اسم المشوار (مثلاً: الدوام، الجامعة)", "Commute label"),
                            text: $commuteLabel,
                            cornerRadius: 12
                        )
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).fill(palette.subtleBg))
        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous).stroke(palette.outline, lineWidth: 1))

        // VIP Level Upgrade Hint & Captain Recruitment CTA (`VIP 1–10`)
        if uiFeatures.vipCenterEnabled {
        VStack(alignment: .leading, spacing: 8) {
            let effectiveVipLevel = fareQuote?.vipLevel ?? vipStatus.currentLevel
            let nextLevelNum = min(10, effectiveVipLevel + 1)
            let upgradeHint = fareQuote?.nextLevelHint
                ?? (effectiveVipLevel < 10
                    ? language.tr("صعّد مستواك إلى VIP \(nextLevelNum) لزيادة خصمك الدائم!", "Level up to VIP \(nextLevelNum) to increase your permanent discount!")
                    : language.tr("أنت في أعلى مستوى VIP 10 بأقصى خصم دائم!", "You are at VIP 10 with the highest permanent discount!"))

            HStack(spacing: 8) {
                Text("VIP \(effectiveVipLevel)")
                    .font(YabaTypography.labelSmallExtraBold)
                    .foregroundColor(YabaColors.pureWhite)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(YabaColors.baghdadGreen))
                Text(upgradeHint)
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(YabaColors.baghdadGreenDeep)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }

            if !vipStatus.referralCode.isEmpty {
                Button {
                    UIPasteboard.general.string = vipStatus.referralCode
                    copiedVipReferralToast = language.tr(
                        "تم نسخ كودك (\(vipStatus.referralCode)) — شاركه مع أي كابتن جديد واربح +2,500 XP!",
                        "Code copied (\(vipStatus.referralCode)) — share with a driver to earn +2,500 XP!"
                    )
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "gift.fill")
                            .foregroundColor(YabaColors.historicGold)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(language.tr("اربح رحلات مجانية من خلال دعوة سائق", "Earn free rides by inviting a driver"))
                                .font(YabaTypography.labelMediumExtraBold)
                                .foregroundColor(palette.onSurface)
                            Text(language.tr("كودك: \(vipStatus.referralCode) • +2,500 XP عند اشتراك الكابتن", "Your code: \(vipStatus.referralCode) • +2,500 XP"))
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(palette.onSurfaceVariant)
                                .yabaTabularNumerals()
                        }
                        Spacer()
                        Image(systemName: "doc.on.doc")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(YabaColors.baghdadGreen)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(palette.surfaceVariant))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.outline, lineWidth: 1))
                }
                .buttonStyle(.plain)

                if let copiedVipReferralToast {
                    Text(copiedVipReferralToast)
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(YabaColors.baghdadGreen)
                }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 14).fill(YabaColors.mintSoft))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(YabaColors.baghdadGreen.opacity(0.20), lineWidth: 1))
        }

        YabaPrimaryButton(
            language.tr("متابعة للدفع", "Continue to payment"),
            trailingText: selectedFareLabel,
            isEnabled: fareQuote != nil && !tiers.isEmpty && !invalidFamilyPhone
        ) {
            withAnimation {
                bookingStep = .paymentAndPromo
                sheetDetent = .half
            }
        }
    }

    private func shortVehicleClassSubtitle(for tier: BookingTierOption) -> String {
        switch tier.code.lowercased() {
        case "economy":
            return language.tr("أوفر سعر", "Best value")
        case "taxi":
            return language.tr("تكسي عادي", "Standard taxi")
        case "comfort", "plus":
            return language.tr("سيارة مريحة", "Comfort car")
        case "family", "super":
            return language.tr("عائلية 7 مقاعد", "7-seat family")
        default:
            return language.tr(tier.descriptionAr, tier.nameEn)
        }
    }

    // MARK: - Step 4: Payment, Promo & Confirm Booking (`PaymentPromoStepCard` in `YabaJourneyStepCards.kt:1454-1755`)

    @ViewBuilder
    private func paymentAndPromoStepContent(isRTL: Bool) -> some View {
        let tiers = resolvedTierOptions()
        let selectedTier = tiers.first(where: { $0.code.lowercased() == selectedVehicleClassCode.lowercased() }) ?? tiers.first
        let vipAdjustedFare = selectedTier?.fareIqd ?? fareQuote?.estimatedFareIqd ?? 0
        let originalUndiscountedFare = selectedTier?.originalFareIqd ?? vipAdjustedFare
        let vipDiscountAmount = selectedTier?.vipDiscountIqd ?? max(0, originalUndiscountedFare - vipAdjustedFare)
        let appliedNonStackingDiscount = max(vipDiscountAmount, promoDiscountIqd)
        let baseFare = promoDiscountIqd > 0 ? originalUndiscountedFare : vipAdjustedFare
        let finalFare = promoDiscountIqd > 0
            ? max(0, originalUndiscountedFare - appliedNonStackingDiscount)
            : vipAdjustedFare
        let invalidFamilyPhone = bookingForOther && contactPreference == "rider" && GeoMath.normalizeIraqiPhone(riderContactPhone) == nil

        HStack(spacing: 8) {
            YabaV2BackButton {
                stepBackFromBooking()
            }

            Text(language.tr("الدفع وتأكيد الطلب", "Payment & confirmation"))
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(palette.onSurface)

            Spacer()

            Button {
                withAnimation {
                    bookingStep = .confirmRoute
                    sheetDetent = .half
                }
            } label: {
                Text(language.tr("تعديل النقاط", "Edit points"))
                    .font(YabaTypography.labelSmallExtraBold)
                    .foregroundColor(palette.accentText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.subtleBg))
                    .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
            }
            .buttonStyle(.plain)
        }

        if vipStatus.isFrozen || fareQuote?.isFrozen == true {
            HStack(spacing: 8) {
                Image(systemName: "snowflake")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(YabaColors.warningAmber)
                Text(
                    language.tr(
                        "خصمك الدائم متجمد مؤقتاً — أكمل رحلة واحدة لإعادة تفعيله فوراً",
                        "Your permanent VIP discount is temporarily paused — complete 1 trip to reactivate it immediately."
                    )
                )
                .font(YabaTypography.labelSmallBold)
                .foregroundColor(palette.warnFg)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12).fill(palette.warnBg))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.warnBorder.opacity(0.5), lineWidth: 1))
        }

        if familyRide || bookingForOther {
            journeyFamilySummaryBanner()
        }

        // Unified `MintSoft` Summary + Verified Cash Payment Card (`YabaJourneyStepCards.kt:1533-1670`)
        VStack(spacing: 9) {
            HStack(spacing: 8) {
                Text(language.tr("الفئة المختارة", "Selected class"))
                    .font(YabaTypography.labelMedium)
                    .foregroundColor(palette.onSurfaceVariant)
                Spacer()
                Text(language.tr(selectedTier?.nameAr ?? "تكسي", selectedTier?.nameEn ?? "Taxi"))
                    .font(YabaTypography.labelLargeExtraBold)
                    .foregroundColor(palette.onSurface)
            }

            Divider()
                .background(palette.outline)

            HStack(spacing: 8) {
                Text(language.tr("طريقة الدفع", "Payment"))
                    .font(YabaTypography.labelMedium)
                    .foregroundColor(palette.onSurfaceVariant)
                Spacer()
                HStack(spacing: 6) {
                    Button {
                        selectedPayment = .cash
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "banknote.fill")
                                .font(.system(size: 12, weight: .bold))
                            Text(language.tr("نقداً", "Cash"))
                                .font(YabaTypography.labelSmallExtraBold)
                        }
                        .foregroundColor(selectedPayment == .cash ? YabaColors.pureWhite : palette.onSurface)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(selectedPayment == .cash ? YabaColors.baghdadGreen : palette.surfaceElevated))
                        .overlay(Capsule().stroke(selectedPayment == .cash ? YabaColors.baghdadGreen : palette.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    if uiFeatures.walletEnabled {
                        Button {
                            selectedPayment = .wallet
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "wallet.pass.fill")
                                    .font(.system(size: 12, weight: .bold))
                                Text(language.tr("المحفظة", "Wallet"))
                                    .font(YabaTypography.labelSmallExtraBold)
                            }
                            .foregroundColor(selectedPayment == .wallet ? YabaColors.pureWhite : palette.onSurface)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(selectedPayment == .wallet ? YabaColors.baghdadGreen : palette.surfaceElevated))
                            .overlay(Capsule().stroke(selectedPayment == .wallet ? YabaColors.baghdadGreen : palette.outline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider()
                .background(palette.outline)

            if tripMode == .roundTrip, let selectedTier {
                let split = resolvedRoundTripSplit(tier: selectedTier, totalFare: finalFare)
                let outbound = split.outbound
                let returnFare = split.returnFare
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(language.tr("الكروة المعتمدة (ذهاب وإياب)", "Estimated round-trip fare"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(palette.onSurface)
                        Spacer()
                        Text(fareQuote != nil ? language.currency(finalFare) : "—")
                            .font(YabaTypography.titleMediumExtraBold)
                            .yabaTabularNumerals()
                            .foregroundColor(palette.accentText)
                    }
                    Text(
                        language.tr(
                            "الذهاب: \(outbound) د.ع • العودة: \(returnFare) د.ع",
                            "Out: \(outbound) IQD • Return: \(returnFare) IQD"
                        )
                    )
                    .font(YabaTypography.labelSmall)
                    .yabaTabularNumerals()
                    .foregroundColor(palette.onSurfaceVariant)
                }
            } else {
                HStack(spacing: 8) {
                    Text(language.tr("الكروة المعتمدة", "Estimated fare"))
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(palette.onSurface)
                    Spacer()
                    HStack(spacing: 6) {
                        if promoDiscountIqd > 0 {
                            Text(language.currency(baseFare))
                                .font(YabaTypography.labelSmall)
                                .strikethrough()
                                .yabaTabularNumerals()
                                .foregroundColor(palette.onSurfaceVariant)
                        }
                        Text(fareQuote != nil ? language.currency(finalFare) : "—")
                            .font(YabaTypography.titleMediumExtraBold)
                            .yabaTabularNumerals()
                            .foregroundColor(palette.accentText)
                    }
                }
            }

            if fareQuote == nil {
                HStack {
                    Text(language.tr("انتهت صلاحية التسعيرة، حدّث السعر للمتابعة", "Fare quote expired, refresh to continue"))
                        .font(YabaTypography.labelSmall)
                        .foregroundColor(palette.error)
                    Spacer()
                    Button(language.tr("تحديث", "Refresh")) {
                        Task { await loadQuoteAndAdvanceToTiers() }
                    }
                    .font(YabaTypography.labelMediumExtraBold)
                    .foregroundColor(palette.accentText)
                }
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                .fill(palette.accentBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                .stroke(palette.accentBorder.opacity(0.32), lineWidth: 1)
        )

        // Promo Code Row (`WarmIvory` 14pt card matching `YabaJourneyStepCards.kt:1674-1711`)
        if uiFeatures.offersEnabled {
            Button {
                openSheetRoute(.promos)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "tag.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(YabaColors.historicGold)
                    Text(
                        activePromoCode.isEmpty
                            ? language.tr("لديك رمز خصم؟ أضفه هنا", "Have a promo code? Add it")
                            : language.tr(
                                "كود الخصم: \(activePromoCode) (- \(promoDiscountIqd) د.ع)",
                                "Promo: \(activePromoCode) (-\(promoDiscountIqd) IQD)",
                                "کۆدی داشکاندن: \(activePromoCode) (- \(promoDiscountIqd) د.ع)"
                            )
                    )
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(activePromoCode.isEmpty ? palette.onSurface : palette.accentText)
                    .lineLimit(1)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(palette.onSurfaceVariant)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                        .fill(palette.subtleBg)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                        .stroke(palette.outline, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }

        if let bookingError {
            Text(bookingError)
                .font(YabaTypography.bodySmallBold)
                .foregroundColor(YabaColors.dangerRed)
        }

        YabaPrimaryButton(
            language.tr("تأكيد الطلب", "Confirm ride"),
            trailingText: (fareQuote != nil && finalFare > 0) ? language.currency(finalFare) : nil,
            isLoading: isSubmittingTrip,
            isEnabled: fareQuote != nil && !enforcement.restricted && !invalidFamilyPhone
        ) {
            Task { await submitTripRequest() }
        }
    }

    // MARK: - Subcomponents

    @ViewBuilder
    private func tripModeChip(_ mode: TripBookingMode, title: String) -> some View {
        let selected = (tripMode == mode)
        Button {
            if mode == .twoStops && secondStopPoint == nil {
                tripMode = .twoStops
                quoteError = nil
                bookingError = nil
                withAnimation {
                    bookingStep = .confirmRoute
                    sheetDetent = .half
                }
                activeSearchSheet = ActiveSearchTarget(target: .secondStop)
                return
            }
            tripMode = mode
            if mode != .twoStops {
                secondStopPoint = nil
            }
            if dropoffPoint != nil {
                triggerFetchPreviewRoute()
            }
        } label: {
            Text(title)
                .font(YabaTypography.labelMediumBold)
                .foregroundColor(selected ? YabaColors.pureWhite : palette.onSurface)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Capsule().fill(selected ? YabaColors.turquoise : palette.surfaceVariant))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func routeStopRow(
        dotColor: Color,
        badgeNumber: Int? = nil,
        label: String,
        value: String,
        onTap: @escaping () -> Void,
        onMapTap: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 10) {
            if let badgeNumber {
                Circle()
                    .fill(dotColor)
                    .frame(width: 20, height: 20)
                    .overlay(
                        Text("\(badgeNumber)")
                            .font(YabaTypography.labelSmallExtraBold)
                            .foregroundColor(YabaColors.pureWhite)
                            .yabaTabularNumerals()
                    )
            } else {
                Circle()
                    .fill(dotColor)
                    .frame(width: YabaMetrics.Size.placeDot, height: YabaMetrics.Size.placeDot)
            }

            Button(action: onTap) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(label)
                        .font(YabaTypography.labelSmall)
                        .foregroundColor(palette.onSurfaceVariant)
                        .lineLimit(1)
                    Text(value)
                        .font(YabaTypography.titleSmallBold)
                        .foregroundColor(palette.onSurface)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)

            Button(action: onMapTap) {
                Image(systemName: "map")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(YabaColors.turquoiseDeep)
                    .padding(7)
                    .background(Circle().fill(palette.accentBg))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(language.tr("تحديد على الخريطة", "Pick on map"))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(palette.surfaceVariant))
    }

    @ViewBuilder
    private func paymentOptionButton(
        _ method: TripPaymentMethod,
        title: String,
        subtitle: String,
        icon: String
    ) -> some View {
        let selected = (selectedPayment == method)
        Button {
            selectedPayment = method
        } label: {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(selected ? YabaColors.turquoiseDeep : palette.onSurfaceVariant)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(YabaTypography.titleSmallBold)
                        .foregroundColor(palette.onSurface)
                    Text(subtitle)
                        .font(YabaTypography.labelSmall)
                        .yabaTabularNumerals()
                        .foregroundColor(palette.onSurfaceVariant)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard).fill(selected ? palette.accentBg : palette.surface))
            .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard).stroke(selected ? YabaColors.turquoise : palette.border, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func secondaryDestinationSheet(for route: PassengerDestinationRoute) -> some View {
        switch route {
        case .tripsAndPlaces, .savedPlaces, .notifications:
            TripsAndPlacesView(
                initialFilter: tripSheetInitialFilter,
                pickupCoordinate: pickupPoint.coordinate,
                onUseDestination: { dest in
                    presentedRoute = nil
                    applyPickedPlace(dest, for: .dropoff)
                },
                onOpenZeroAiSupport: {
                    switchPresentedRouteAfterDismiss(.support)
                }
            )
            .environmentObject(sessionStore)

        case .wallet:
            WalletAndPaymentsSheetView(
                selectedPayment: $selectedPayment,
                walletBalanceIqd: $walletBalanceIqd
            )
            .environmentObject(sessionStore)

        case .promos:
            let base = resolvedTierOptions().first(where: { $0.code == selectedVehicleClassCode })?.fareIqd
                ?? fareQuote?.estimatedFareIqd
                ?? 5000
            PromoCodesSheetView(
                activePromoCode: $activePromoCode,
                promoDiscountIqd: $promoDiscountIqd,
                baseFareIqd: base,
                cityId: selectedCity?.id ?? 1,
                vipStatus: vipStatus
            )
            .environmentObject(sessionStore)

        case .vipHub:
            VipHubView(
                apiClient: sessionStore.apiClient,
                role: .passenger,
                holderName: sessionStore.currentSession?.fullName ?? "",
                bootstrap: sessionStore.phase4Bootstrap
            )

        case .medals:
            YabaMedalsView(
                apiClient: sessionStore.apiClient,
                role: "passenger"
            )

        case .support:
            ZeroAiSupportChatView()
                .environmentObject(sessionStore)

        case .profile:
            ProfileSettingsAndLegalView(
                onOpenSupport: {
                    switchPresentedRouteAfterDismiss(.support)
                },
                onOpenNotifications: {
                    tripSheetInitialFilter = .supportAndNotifications
                    switchPresentedRouteAfterDismiss(.notifications)
                }
            )
            .environmentObject(sessionStore)

        case .familyTracking:
            FamilyTrackingJoinDialog { sessionId in
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    activeFamilyTrackingSession = FamilyTrackingSessionItem(id: sessionId)
                }
            }
            .environmentObject(sessionStore)

        case .homeMap:
            EmptyView()
        }
    }

    @ViewBuilder
    private func fareRevisionConsentSheet(revision: FareRevision) -> some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text(language.tr("طلب تعديل الأجرة والوجهة", "Fare & Destination Revision"))
                    .font(YabaTypography.titleLargeExtraBold)
                    .foregroundColor(palette.onSurface)

                Text(
                    language.tr(
                        "تم تعديل مسار الرحلة إلى: \(revision.newDropoffAddress)",
                        "Destination updated to: \(revision.newDropoffAddress)",
                        "ڕێڕەوی گەشت گۆڕدرا بۆ: \(revision.newDropoffAddress)"
                    )
                )
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)

                VStack(spacing: 8) {
                    HStack {
                        Text(language.tr("الأجرة السابقة", "Previous fare"))
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)
                        Spacer()
                        Text(language.currency(revision.oldFareIqd))
                            .font(YabaTypography.titleSmallBold)
                            .yabaTabularNumerals()
                    }
                    HStack {
                        Text(language.tr("الفرق", "Difference"))
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)
                        Spacer()
                        let diffSign = revision.differenceIqd >= 0 ? "+" : ""
                        Text("\(diffSign)\(language.currency(revision.differenceIqd))")
                            .font(YabaTypography.titleSmallBold)
                            .yabaTabularNumerals()
                            .foregroundColor(revision.differenceIqd > 0 ? YabaColors.warningAmber : YabaColors.successGreen)
                    }
                    Divider()
                    HStack {
                        Text(language.tr("الأجرة الجديدة الإجمالية", "New total fare"))
                            .font(YabaTypography.titleSmallExtraBold)
                        Spacer()
                        Text(language.currency(revision.newFareIqd))
                            .font(YabaTypography.titleMediumExtraBold)
                            .yabaTabularNumerals()
                            .foregroundColor(YabaColors.turquoiseDeep)
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 14).fill(palette.surfaceVariant))

                HStack(spacing: 10) {
                    Button {
                        Task { await respondToFareRevision(revision, accept: false) }
                    } label: {
                        Text(language.tr("رفض", "Decline"))
                            .font(YabaTypography.titleSmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                            .frame(maxWidth: .infinity)
                            .frame(height: YabaMetrics.Height.secondaryButton)
                            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(YabaColors.dangerRed, lineWidth: 1.2))
                    }
                    .buttonStyle(.plain)
                    .disabled(isRespondingRevision)

                    YabaPrimaryButton(language.tr("موافقة", "Accept"), isLoading: isRespondingRevision) {
                        Task { await respondToFareRevision(revision, accept: true) }
                    }
                }

                Spacer()
            }
            .padding(YabaMetrics.Spacing.lg)
            .background(palette.background.ignoresSafeArea())
        }
        .presentationDetents([.medium])
        .environment(\.layoutDirection, language.layoutDirection)
    }

    // MARK: - Actions & Networking Logic

    private func bootstrapInitialData() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await sessionStore.placesSearchService.preload() }
            group.addTask { await loadCitiesAndVehicleClasses() }
            group.addTask { await refreshActiveTripNow() }
            group.addTask { await refreshEnforcementAndMeta() }
            group.addTask { await refreshNearbyCaptains() }
        }
        consumePendingDeepLinkIfNeeded(sessionStore.pendingDeepLink)
    }

    private func loadCitiesAndVehicleClasses() async {
        do {
            async let citiesTask = sessionStore.apiClient.fetchCities()
            async let classesTask = sessionStore.apiClient.fetchVehicleClasses()
            let (fetchedCities, fetchedClasses) = try await (citiesTask, classesTask)
            allCities = fetchedCities
            let allowed = fetchedCities.filter { $0.isActive && $0.ridesEnabled }
            cities = allowed
            if let current = selectedCity, let refreshedCurrent = allowed.first(where: { $0.id == current.id }) {
                selectedCity = refreshedCurrent
            } else {
                selectedCity = allowed.first(where: {
                    ServiceAreaGeometry.canonicalGovernorateCode($0.code) == "baghdad"
                }) ?? allowed.first
            }
            if let userCoord = locationManager.userCoordinate {
                await refreshServerGovernorateStatus(for: userCoord)
            }
            vehicleClasses = fetchedClasses.filter(\.isEnabledOnServer).sorted { $0.sortOrder < $1.sortOrder }
        } catch {
            // Keep screen interactive even if initial reference lists are momentarily unreachable.
        }
    }

    private func refreshEnforcementAndMeta() async {
        let userId = sessionStore.currentSession?.userId ?? ""
        if let riderStatus = try? await sessionStore.apiClient.fetchRiderServiceStatus() {
            riderServicePricingEnabled = riderStatus.pricingEnabled
            if !riderStatus.pricingEnabled {
                serviceAreaAlertMessage = language.tr("طلب المشاوير متوقف مؤقتاً حالياً.", "Ride requests are paused right now.")
            }
        }
        do {
            let wallet = try await sessionStore.apiClient.fetchWalletSummary(limit: 5)
            walletBalanceIqd = wallet.wallet.balanceIqd
        } catch {}

        do {
            savedPlaces = try await sessionStore.apiClient.fetchSavedPlaces()
        } catch {}

        do {
            savedCommutes = try await sessionStore.apiClient.fetchSavedCommutes()
        } catch {}

        if !userId.isEmpty {
            do {
                recentDestinations = try await sessionStore.apiClient.fetchRecentDestinations(passengerId: userId, limit: 8)
            } catch {}
        }

        do {
            let notifications = try await sessionStore.apiClient.fetchNotifications()
            unreadNotificationsCount = notifications.filter { !$0.isRead }.count
        } catch {}

        do {
            let history = try await sessionStore.apiClient.fetchTripHistory()
            completedTripsCount = history.filter { $0.stage == .completed }.count
        } catch {}

        do {
            let enforcementSnap = try await sessionStore.apiClient.fetchPassengerEnforcementStatus()
            enforcement = enforcementSnap
        } catch {}

        do {
            followedFamilyTrips = try await sessionStore.apiClient.fetchFollowedFamilyTrips()
        } catch {}

        if let fetchedVip = try? await sessionStore.apiClient.fetchVipStatus(role: "passenger") {
            vipStatus = fetchedVip
        }
    }

    private func refreshNearbyCaptains() async {
        guard activeTrip == nil else { return }
        let center = pickupPoint
        do {
            nearbyCaptains = try await sessionStore.apiClient.fetchNearbyCaptains(lat: center.lat, lng: center.lng, radiusM: 5000)
        } catch {}
    }

    private func refreshActiveTripNow() async {
        do {
            let loaded = try await sessionStore.apiClient.fetchActiveTripDetails()
            if let loaded {
                let cutoff = Date().addingTimeInterval(-15)
                recentlyClearedTripIds = recentlyClearedTripIds.filter { $0.value > cutoff }
                let wasRecentlyCleared = recentlyClearedTripIds[loaded.tripId] != nil
                let wasDismissedCompleted = dismissedCompletedTripIds.contains(loaded.tripId) && loaded.stage == .completed
                let isSameCompletedAlreadyDismissed = (activeTrip == nil && loaded.stage.isTerminal && loaded.ratingSubmitted)
                if !isSameCompletedAlreadyDismissed && !wasRecentlyCleared && !wasDismissedCompleted {
                    activeTrip = loaded
                    focusSearchingCameraIfNeeded()
                    if let cLat = loaded.captain?.lastLocationLat,
                       let cLng = loaded.captain?.lastLocationLng {
                        updateCaptainLocation(lat: cLat, lng: cLng)
                    }
                    await refreshActiveTripRouteIfNeeded(for: loaded)
                    if loaded.stage.isCommunicationActive {
                        unreadChatCount = (try? await sessionStore.apiClient.fetchTripUnreadCount(tripId: loaded.tripId)) ?? 0
                    } else {
                        unreadChatCount = 0
                    }
                    if loaded.stage.isInProgress {
                        openFareRevision = try? await sessionStore.apiClient.fetchOpenFareRevision(tripId: loaded.tripId)
                    } else {
                        openFareRevision = nil
                    }
                }
            } else if let current = activeTrip, !current.stage.isTerminal {
                if let finalCheck = try? await sessionStore.apiClient.fetchTripDetails(tripId: current.tripId) {
                    activeTrip = finalCheck
                } else {
                    activeTrip = nil
                    activeTripRoutePayload = nil
                    activeTripRouteSignature = nil
                }
            }
        } catch {}
    }

    private func periodicRefreshTick() async {
        await refreshActiveTripNow()
        if activeTrip == nil {
            await refreshNearbyCaptains()
        }
    }

    private func syncRealtimeSubscription() {
        let desiredKey: String? = activeTrip.map { "\($0.tripId):\($0.captain?.captainId ?? "")" }
        guard desiredKey != watchedTripKey else { return }
        watchedTripKey = desiredKey
        realtimeTask?.cancel()
        realtimeTask = nil

        guard let trip = activeTrip, trip.stage.isActive else { return }
        let tripId = trip.tripId
        let captainId = trip.captain?.captainId

        realtimeTask = Task {
            let stream = await sessionStore.realtimeClient.watchTrip(tripId: tripId, captainId: captainId)
            for await event in stream {
                if Task.isCancelled { break }
                switch event {
                case .captainMoved(let lat, let lng, _):
                    updateCaptainLocation(lat: lat, lng: lng)
                case .postgresChange:
                    await refreshActiveTripNow()
                case .subscribed:
                    await refreshActiveTripNow()
                case .forceLogout(let reasonAr):
                    await sessionStore.handleInstantBanForceLogout(reasonAr: reasonAr)
                    return
                case .disconnected:
                    break
                case .rideOffer, .rideTaken:
                    break
                }
            }
        }
    }

    private func updateCaptainLocation(lat: Double, lng: Double) {
        let next = CLLocationCoordinate2D(latitude: lat, longitude: lng)
        if let prev = liveCaptainCoordinate {
            let movedMeters = GeoMath.distanceMeters(lat1: prev.latitude, lng1: prev.longitude, lat2: next.latitude, lng2: next.longitude)
            if movedMeters >= 4 {
                liveCaptainBearing = GeoMath.bearingDegrees(
                    lat1: prev.latitude,
                    lng1: prev.longitude,
                    lat2: next.latitude,
                    lng2: next.longitude
                )
                previousCaptainCoordinate = prev
            }
        }
        liveCaptainCoordinate = next
        if let trip = activeTrip, trip.stage == .accepted {
            Task { await refreshActiveTripRouteIfNeeded(for: trip) }
        }
    }

    private func snapToFirstGpsIfNeeded() {
        guard !hasAutoCenteredOnUser,
              !didApplyInitialGpsSnap,
              !hasUserManuallyMovedPickup,
              let coord = locationManager.userCoordinate else { return }
        if let acc = locationManager.horizontalAccuracyMeters, acc > 100 {
            return
        }
        hasAutoCenteredOnUser = true
        didApplyInitialGpsSnap = true
        cameraTarget = coord
        cameraZoom = 15.0
        cameraCommandId += 1

        Task {
            await refreshServerGovernorateStatus(for: coord)
        }

        let eval = evaluatePointInAnyAllowedCity(lat: coord.latitude, lng: coord.longitude)
        guard eval.allowed else {
            homePickupInsideServiceArea = false
            homePickupOutsideGovernorateNameAr = eval.detectedGovNameAr
            return
        }

        if let matched = eval.matchedCity {
            selectedCity = matched
        }
        homePickupInsideServiceArea = true
        homePickupOutsideGovernorateNameAr = nil
        serviceAreaAlertMessage = nil

        if activeTrip == nil, bookingStep == .plan, dropoffPoint == nil, mapPickTarget == nil {
            lastReverseGeocodedKey = ""
            pickupGeocodeTask?.cancel()
            let geocodeReqID = UUID()
            pickupGeocodeRequestID = geocodeReqID
            pickupPoint = LatLngPoint(
                lat: coord.latitude,
                lng: coord.longitude,
                addressAr: "موقعي الحالي",
                addressEn: "Current location"
            )
            pickupGeocodeTask = Task {
                let resolved = await reverseGeocodePoint(coord)
                guard !Task.isCancelled, pickupGeocodeRequestID == geocodeReqID else { return }
                if let resolved,
                   !hasUserManuallyMovedPickup,
                   activeTrip == nil,
                   dropoffPoint == nil,
                   mapPickTarget == nil {
                    pickupPoint = resolved
                }
                await refreshNearbyCaptains()
            }
        }
    }

    private func recenterMapToUserOrTrip() {
        if let cap = effectiveCaptainCoordinate, let active = activeTrip, active.stage.isActive {
            cameraTarget = cap
            cameraZoom = 15.0
            cameraCommandId += 1
        } else if let coord = locationManager.userCoordinate {
            cameraTarget = coord
            cameraZoom = 15.2
            cameraCommandId += 1
            Task {
                await refreshServerGovernorateStatus(for: coord)
            }
            let eval = evaluatePointInAnyAllowedCity(lat: coord.latitude, lng: coord.longitude)
            if !eval.allowed {
                homePickupInsideServiceArea = false
                homePickupOutsideGovernorateNameAr = eval.detectedGovNameAr
                serviceAreaAlertMessage = outsideServiceAreaMessage(
                    govNameAr: eval.detectedGovNameAr,
                    outsideIraq: eval.outsideIraq
                )
                return
            }
            if let matched = eval.matchedCity {
                selectedCity = matched
            }
            homePickupInsideServiceArea = true
            homePickupOutsideGovernorateNameAr = nil
            serviceAreaAlertMessage = nil
            if activeTrip == nil && bookingStep == .plan && mapPickTarget == nil {
                hasUserManuallyMovedPickup = false
                lastReverseGeocodedKey = ""
                pickupGeocodeTask?.cancel()
                let geocodeReqID = UUID()
                pickupGeocodeRequestID = geocodeReqID
                pickupPoint = LatLngPoint(
                    lat: coord.latitude,
                    lng: coord.longitude,
                    addressAr: "موقعي الحالي",
                    addressEn: "Current location"
                )
                pickupGeocodeTask = Task {
                    let resolved = await reverseGeocodePoint(coord)
                    guard !Task.isCancelled, pickupGeocodeRequestID == geocodeReqID else { return }
                    if let resolved,
                       !hasUserManuallyMovedPickup,
                       activeTrip == nil,
                       bookingStep == .plan,
                       mapPickTarget == nil {
                        pickupPoint = resolved
                    }
                }
            }
        } else {
            locationManager.requestPermissionAndStart()
            if let city = selectedCity {
                cameraTarget = CLLocationCoordinate2D(latitude: city.centerLat, longitude: city.centerLng)
                cameraZoom = 13.5
                cameraCommandId += 1
            }
        }
    }

    private func handleCameraIdle(at center: CLLocationCoordinate2D, userInitiated: Bool) {
        guard CLLocationCoordinate2DIsValid(center),
              center.latitude.isFinite,
              center.longitude.isFinite,
              !(abs(center.latitude) < 0.0001 && abs(center.longitude) < 0.0001) else {
            return
        }
        if let target = mapPickTarget {
            resolveMapPickCandidate(at: center, for: target)
            return
        }
        // In Home Idle mode (no active trip, plan step, no dropoff chosen yet), ONLY genuine
        // user pan/zoom gestures update the pinned pickup coordinate (`dropoff` stays untouched).
        if isIdlePickupPinMode && userInitiated {
            resolveIdlePickupCandidate(at: center)
        }
    }

    private func resolveIdlePickupCandidate(at center: CLLocationCoordinate2D) {
        let pickCheck = evaluateCoordinateForTarget(center, target: .pickup)
        guard pickCheck.allowed else {
            pickupGeocodeTask?.cancel()
            pickupGeocodeTask = nil
            pickupGeocodeRequestID = UUID()
            lastReverseGeocodedKey = ""
            hasUserManuallyMovedPickup = true
            homePickupInsideServiceArea = false
            homePickupOutsideGovernorateNameAr = pickCheck.detectedGovNameAr
            return
        }

        let key = "idle-pickup:" + String(format: "%.5f,%.5f", center.latitude, center.longitude)
        if key == lastReverseGeocodedKey && pickupGeocodeTask != nil {
            return
        }
        lastReverseGeocodedKey = key

        hasUserManuallyMovedPickup = true
        homePickupInsideServiceArea = true
        homePickupOutsideGovernorateNameAr = nil
        serviceAreaAlertMessage = nil

        if let matched = pickCheck.matchedCity, matched.id != selectedCity?.id {
            selectedCity = matched
            Task { await refreshNearbyCaptains() }
        }

        pickupGeocodeTask?.cancel()
        let requestID = UUID()
        pickupGeocodeRequestID = requestID
        pickupGeocodeTask = Task {
            // 300ms debounce prevents reverse-geocoding & SwiftUI state thrashing during rapid pin drags
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled,
                  pickupGeocodeRequestID == requestID,
                  isIdlePickupPinMode,
                  !isMapDragging else {
                return
            }
            pickupPoint = LatLngPoint(
                lat: center.latitude,
                lng: center.longitude,
                addressAr: language.tr("جاري تحديد العنوان...", "Resolving pickup address...", "دیاریکردنی ناونیشان..."),
                addressEn: "Resolving pickup address..."
            )
            let resolved = await reverseGeocodePoint(center)
            guard !Task.isCancelled,
                  pickupGeocodeRequestID == requestID,
                  isIdlePickupPinMode,
                  !isMapDragging else {
                return
            }
            pickupPoint = resolved ?? LatLngPoint(
                lat: center.latitude,
                lng: center.longitude,
                addressAr: "نقطة الانطلاق المحددة",
                addressEn: "Pinned pickup location"
            )
        }
    }

    private func resolveMapPickCandidate(at center: CLLocationCoordinate2D, for target: PlacePickTarget) {
        let pickCheck = evaluateCoordinateForTarget(center, target: target)
        guard pickCheck.allowed else {
            mapPickGeocodeTask?.cancel()
            mapPickGeocodeTask = nil
            mapPickRequestID = UUID()
            lastReverseGeocodedKey = ""
            pendingMapPickPoint = nil
            isResolvingMapPoint = false
            isResolvingDropoff = false
            return
        }
        if isCoordinateTooCloseToConflict(center, for: target) {
            mapPickGeocodeTask?.cancel()
            mapPickGeocodeTask = nil
            mapPickRequestID = UUID()
            lastReverseGeocodedKey = ""
            pendingMapPickPoint = nil
            isResolvingMapPoint = false
            isResolvingDropoff = false
            return
        }

        let key = "\(target):" + String(format: "%.5f,%.5f", center.latitude, center.longitude)
        if key == lastReverseGeocodedKey {
            if isResolvingMapPoint && mapPickGeocodeTask != nil {
                return
            }
            if let pending = pendingMapPickPoint,
               !isResolvingMapPoint,
               GeoMath.distanceMeters(lat1: pending.lat, lng1: pending.lng, lat2: center.latitude, lng2: center.longitude) <= 5.0 {
                if target == .dropoff {
                    isResolvingDropoff = false
                }
                return
            }
        }
        lastReverseGeocodedKey = key

        mapPickGeocodeTask?.cancel()
        let requestID = UUID()
        mapPickRequestID = requestID
        pendingMapPickPoint = nil
        isResolvingMapPoint = true
        if target == .dropoff {
            isResolvingDropoff = true
        }

        mapPickGeocodeTask = Task {
            // 300ms debounce before reverse geocoding pinned coordinate
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled,
                  mapPickRequestID == requestID,
                  mapPickTarget == target,
                  !isMapDragging else {
                return
            }
            let resolved = await reverseGeocodePoint(center)
            guard !Task.isCancelled,
                  mapPickRequestID == requestID,
                  mapPickTarget == target,
                  !isMapDragging else {
                return
            }
            pendingMapPickPoint = resolved ?? LatLngPoint(
                lat: center.latitude,
                lng: center.longitude,
                addressAr: "موقع محدد على الخريطة",
                addressEn: "Pinned location"
            )
            isResolvingMapPoint = false
            if target == .dropoff {
                isResolvingDropoff = false
            }
        }
    }

    private func reverseGeocodePoint(_ coordinate: CLLocationCoordinate2D) async -> LatLngPoint? {
        guard !Task.isCancelled else { return nil }

        // 1. Exact immediate landmark/POI match within 60m only (never grab a 550m-away clinic/shop).
        if let exactPoi = await sessionStore.placesSearchService.nearestPlace(
            lat: coordinate.latitude,
            lng: coordinate.longitude,
            maxDistanceMeters: 60
        ) {
            guard !Task.isCancelled else { return nil }
            let arabicLabel = exactPoi.nameAr.isEmpty ? (exactPoi.nameEn ?? "") : exactPoi.nameAr
            if !arabicLabel.isEmpty {
                return LatLngPoint(
                    lat: coordinate.latitude,
                    lng: coordinate.longitude,
                    addressAr: arabicLabel,
                    addressEn: arabicLabel,
                    neighborhoodAr: exactPoi.secondaryText.isEmpty ? nil : exactPoi.secondaryText
                )
            }
        }

        guard !Task.isCancelled else { return nil }

        // 2. Real street + district lookup for this exact coordinate via CLGeocoder (3.5s bounded timeout).
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let geocoder = CLGeocoder()
        let timeoutTask = Task {
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            geocoder.cancelGeocode()
        }
        defer { timeoutTask.cancel() }
        let placemarks = try? await withTaskCancellationHandler {
            try await geocoder.reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "ar_IQ"))
        } onCancel: {
            timeoutTask.cancel()
            geocoder.cancelGeocode()
        }
        timeoutTask.cancel()
        if let placemarks,
           !Task.isCancelled,
           let first = placemarks.first {
            var uniqueParts: [String] = []
            for raw in [first.thoroughfare, first.subLocality, first.locality] {
                if let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !trimmed.isEmpty,
                   !uniqueParts.contains(trimmed) {
                    uniqueParts.append(trimmed)
                }
            }
            if !uniqueParts.isEmpty {
                let label = uniqueParts.prefix(2).joined(separator: " - ")
                let district = first.subLocality?.trimmingCharacters(in: .whitespacesAndNewlines)
                return LatLngPoint(
                    lat: coordinate.latitude,
                    lng: coordinate.longitude,
                    addressAr: label,
                    addressEn: label,
                    neighborhoodAr: (district?.isEmpty == false && district != label) ? district : nil
                )
            }
        }

        guard !Task.isCancelled else { return nil }

        // 3. Fallback to bundled index within 220m if CLGeocoder had no street/district.
        if let nearbyMatch = await sessionStore.placesSearchService.nearestPlace(
            lat: coordinate.latitude,
            lng: coordinate.longitude,
            maxDistanceMeters: 220
        ) {
            guard !Task.isCancelled else { return nil }
            let arabicLabel = nearbyMatch.nameAr.isEmpty ? (nearbyMatch.nameEn ?? "") : nearbyMatch.nameAr
            if !arabicLabel.isEmpty {
                return LatLngPoint(
                    lat: coordinate.latitude,
                    lng: coordinate.longitude,
                    addressAr: arabicLabel,
                    addressEn: arabicLabel,
                    neighborhoodAr: nearbyMatch.secondaryText.isEmpty ? nil : nearbyMatch.secondaryText
                )
            }
        }

        return LatLngPoint(
            lat: coordinate.latitude,
            lng: coordinate.longitude,
            addressAr: String(format: "%.4f, %.4f", coordinate.latitude, coordinate.longitude),
            addressEn: String(format: "%.4f, %.4f", coordinate.latitude, coordinate.longitude)
        )
    }

    private func beginMapPickMode(for target: PlacePickTarget) {
        mapPickGeocodeTask?.cancel()
        mapPickGeocodeTask = nil
        let sessionRequestID = UUID()
        mapPickRequestID = sessionRequestID
        mapPickTarget = target
        lastReverseGeocodedKey = ""
        isMapDragging = false

        let base: CLLocationCoordinate2D
        let existingPoint: LatLngPoint?
        switch target {
        case .pickup:
            base = pickupPoint.coordinate
            existingPoint = pickupPoint
        case .dropoff:
            base = dropoffPoint?.coordinate ?? locationManager.userCoordinate ?? mapCameraTracker.currentCenter ?? cameraTarget
            existingPoint = dropoffPoint
        case .secondStop:
            base = secondStopPoint?.coordinate ?? dropoffPoint?.coordinate ?? mapCameraTracker.currentCenter ?? cameraTarget
            existingPoint = secondStopPoint
        }

        cameraTarget = base
        cameraZoom = 15.2
        cameraCommandId += 1

        let alreadyNearTarget: Bool = {
            guard let current = mapCameraTracker.currentCenter else { return false }
            return GeoMath.distanceMeters(
                lat1: current.latitude,
                lng1: current.longitude,
                lat2: base.latitude,
                lng2: base.longitude
            ) <= 5.0
        }()

        if alreadyNearTarget {
            if let existingPoint,
               !isCoordinateTooCloseToConflict(base, for: target),
               evaluateCoordinateForTarget(base, target: target).allowed {
                pendingMapPickPoint = existingPoint
                isResolvingMapPoint = false
                isResolvingDropoff = false
            } else {
                resolveMapPickCandidate(at: base, for: target)
            }
        } else {
            pendingMapPickPoint = nil
            isResolvingMapPoint = true
            isResolvingDropoff = (target == .dropoff)
            // Safety fallback in case the camera animation finishes without emitting an idle delta.
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 700_000_000)
                guard mapPickRequestID == sessionRequestID,
                      mapPickTarget == target,
                      isResolvingMapPoint,
                      !isMapDragging else { return }
                let settled = mapCameraTracker.currentCenter ?? base
                resolveMapPickCandidate(at: settled, for: target)
            }
        }
    }

    private func applyResolvedLabelIfCoordinatesMatch(
        _ labeled: LatLngPoint,
        for target: PlacePickTarget,
        expected: CLLocationCoordinate2D
    ) {
        switch target {
        case .pickup:
            if GeoMath.distanceMeters(lat1: pickupPoint.lat, lng1: pickupPoint.lng, lat2: expected.latitude, lng2: expected.longitude) <= 5.0 {
                pickupPoint = labeled
            }
        case .dropoff:
            if let drop = dropoffPoint,
               GeoMath.distanceMeters(lat1: drop.lat, lng1: drop.lng, lat2: expected.latitude, lng2: expected.longitude) <= 5.0 {
                dropoffPoint = labeled
            }
        case .secondStop:
            if let stop = secondStopPoint,
               GeoMath.distanceMeters(lat1: stop.lat, lng1: stop.lng, lat2: expected.latitude, lng2: expected.longitude) <= 5.0 {
                secondStopPoint = labeled
            }
        }
    }

    private func applyPickedPlace(_ point: LatLngPoint, for target: PlacePickTarget) {
        let check = evaluateCoordinateForTarget(point.coordinate, target: target)
        guard check.allowed else {
            serviceAreaAlertMessage = check.errorMessage
            return
        }
        guard !isCoordinateTooCloseToConflict(point.coordinate, for: target) else {
            serviceAreaAlertMessage = sameLocationValidationMessage
            return
        }
        serviceAreaAlertMessage = nil

        switch target {
        case .pickup:
            pickupGeocodeTask?.cancel()
            hasUserManuallyMovedPickup = true
            homePickupInsideServiceArea = true
            homePickupOutsideGovernorateNameAr = nil
            if let matched = check.matchedCity, matched.id != selectedCity?.id {
                selectedCity = matched
                if let drop = dropoffPoint, !ServiceAreaGeometry.shared.contains(city: matched, lat: drop.lat, lng: drop.lng) {
                    dropoffPoint = nil
                    secondStopPoint = nil
                }
                Task { await refreshNearbyCaptains() }
            }
            pickupPoint = point
        case .secondStop:
            secondStopPoint = point
            tripMode = .twoStops
        case .dropoff:
            dropoffPoint = point
        }

        cameraTarget = point.coordinate
        cameraZoom = 14.2
        cameraCommandId += 1

        if dropoffPoint != nil {
            routePayload = nil
            routeError = nil
            isResolvingDropoff = false
            withAnimation {
                bookingStep = .confirmRoute
                sheetDetent = .half
            }
            triggerFetchPreviewRoute()
        }
    }

    private func applySavedCommute(_ commute: SavedCommuteItem) {
        let pickupCoord = CLLocationCoordinate2D(latitude: commute.pickupLatitude, longitude: commute.pickupLongitude)
        let pickupCheck = evaluatePointInAnyAllowedCity(lat: pickupCoord.latitude, lng: pickupCoord.longitude)
        guard pickupCheck.allowed, let matchedCity = pickupCheck.matchedCity else {
            serviceAreaAlertMessage = outsideServiceAreaMessage(
                govNameAr: pickupCheck.detectedGovNameAr,
                outsideIraq: pickupCheck.outsideIraq
            )
            return
        }
        guard ServiceAreaGeometry.shared.contains(city: matchedCity, lat: commute.dropoffLatitude, lng: commute.dropoffLongitude) else {
            let dropEval = evaluatePointInAnyAllowedCity(lat: commute.dropoffLatitude, lng: commute.dropoffLongitude)
            serviceAreaAlertMessage = outsideServiceAreaMessage(
                govNameAr: dropEval.detectedGovNameAr,
                outsideIraq: dropEval.outsideIraq
            )
            return
        }
        guard GeoMath.distanceMeters(
            lat1: commute.pickupLatitude,
            lng1: commute.pickupLongitude,
            lat2: commute.dropoffLatitude,
            lng2: commute.dropoffLongitude
        ) >= 50.0 else {
            serviceAreaAlertMessage = sameLocationValidationMessage
            return
        }
        serviceAreaAlertMessage = nil
        selectedCity = matchedCity
        homePickupInsideServiceArea = true
        homePickupOutsideGovernorateNameAr = nil
        hasUserManuallyMovedPickup = true
        pickupGeocodeTask?.cancel()
        pickupPoint = LatLngPoint(lat: commute.pickupLatitude, lng: commute.pickupLongitude, addressAr: commute.pickupAddress, addressEn: commute.pickupAddress)
        dropoffPoint = LatLngPoint(lat: commute.dropoffLatitude, lng: commute.dropoffLongitude, addressAr: commute.dropoffAddress, addressEn: commute.dropoffAddress)
        selectedVehicleClassCode = commute.preferredVehicleClass
        tripMode = .oneWay
        secondStopPoint = nil
        routePayload = nil
        routeError = nil
        cameraTarget = dropoffPoint?.coordinate ?? GeoMath.baghdadCenter.coordinate
        cameraZoom = 13.8
        cameraCommandId += 1
        withAnimation {
            bookingStep = .confirmRoute
            sheetDetent = .half
        }
        triggerFetchPreviewRoute()
    }

    private func swapPickupAndDropoff() {
        guard let drop = dropoffPoint else { return }
        let dropCheck = evaluateCoordinateForTarget(drop.coordinate, target: .pickup)
        guard dropCheck.allowed else {
            serviceAreaAlertMessage = dropCheck.errorMessage
            return
        }
        serviceAreaAlertMessage = nil
        homePickupInsideServiceArea = true
        homePickupOutsideGovernorateNameAr = nil
        hasUserManuallyMovedPickup = true
        pickupGeocodeTask?.cancel()
        pickupGeocodeRequestID = UUID()
        let oldPickup = pickupPoint
        pickupPoint = drop
        dropoffPoint = oldPickup
        routePayload = nil
        routeError = nil
        triggerFetchPreviewRoute()
    }

    private func triggerFetchPreviewRoute() {
        routeFetchTask?.cancel()
        let requestID = UUID()
        routeRequestID = requestID
        routeFetchTask = Task {
            await fetchPreviewRoute(requestID: requestID)
        }
    }

    private func fetchPreviewRoute(requestID: UUID? = nil) async {
        let activeRequestID: UUID
        if let requestID {
            activeRequestID = requestID
        } else {
            let newID = UUID()
            routeRequestID = newID
            activeRequestID = newID
        }

        guard let dropoff = dropoffPoint else {
            if routeRequestID == activeRequestID {
                routePayload = nil
                routeError = nil
                isLoadingRoute = false
            }
            return
        }
        guard !isPickupAndDropoffTooClose(pickup: pickupPoint, dropoff: dropoff) else {
            if routeRequestID == activeRequestID {
                routePayload = nil
                routeError = sameLocationValidationMessage
                isLoadingRoute = false
            }
            return
        }
        isLoadingRoute = true
        routeError = nil
        fareQuote = nil
        classFareOptions = []
        quoteError = nil
        defer {
            if routeRequestID == activeRequestID {
                isLoadingRoute = false
            }
        }

        let waypoints: [LatLngPoint]
        if tripMode == .twoStops {
            guard let secondStopPoint else {
                isLoadingQuote = false
                quoteError = language.tr("يرجى اختيار نقطة التوقف الأول لإكمال رحلة الوجهتين.", "Please pick the first stop to complete your 2-stop trip.")
                withAnimation {
                    bookingStep = .confirmRoute
                    sheetDetent = .half
                }
                activeSearchSheet = ActiveSearchTarget(target: .secondStop)
                return
            }
            waypoints = [secondStopPoint]
        } else {
            waypoints = []
        }

        if tripMode == .twoStops && secondStopPoint == nil {
            isLoadingRoute = false
            return
        }

        do {
            let req = PassengerRouteRequest(
                pickup: pickupPoint,
                dropoff: dropoff,
                cityId: selectedCity?.id ?? 1,
                purpose: "route_preview",
                tripMode: tripMode,
                waypoints: waypoints
            )
            let fetched = try await sessionStore.apiClient.fetchPassengerRoute(request: req)
            guard !Task.isCancelled, routeRequestID == activeRequestID else { return }
            routePayload = fetched
            Task { await prefetchFareQuoteForCurrentRoute(pickup: pickupPoint, dropoff: dropoff, waypoints: waypoints) }
        } catch {
            guard !Task.isCancelled, routeRequestID == activeRequestID else { return }
            routePayload = nil
            routeError = error.localizedDescription
        }
    }

    private func prefetchFareQuoteForCurrentRoute(
        pickup: LatLngPoint,
        dropoff: LatLngPoint,
        waypoints: [LatLngPoint]
    ) async {
        guard !isLoadingQuote, !isResolvingDropoff, !isFetchingRoute else { return }
        guard !isPickupAndDropoffTooClose(pickup: pickup, dropoff: dropoff) else { return }
        let prefetchRequestID = UUID()
        quoteRequestID = prefetchRequestID
        isLoadingQuote = true
        defer {
            if quoteRequestID == prefetchRequestID {
                isLoadingQuote = false
            }
        }

        do {
            let quote = try await sessionStore.apiClient.fetchFareQuote(
                request: QuoteFareRequest(
                    pickup: pickup,
                    dropoff: dropoff,
                    cityId: selectedCity?.id ?? 1,
                    tripMode: tripMode,
                    waypoints: waypoints,
                    includeGeometry: true
                )
            )
            guard !Task.isCancelled, quoteRequestID == prefetchRequestID, let quote else { return }
            guard GeoMath.distanceMeters(from: pickupPoint, to: pickup) <= 5.0,
                  let currentDrop = dropoffPoint,
                  GeoMath.distanceMeters(from: currentDrop, to: dropoff) <= 5.0 else {
                return
            }
            fareQuote = quote
            if !quote.options.isEmpty {
                classFareOptions = quote.options.compactMap { $0.asClassFareOption() }
            } else {
                classFareOptions = (try? await sessionStore.apiClient.fetchQuoteClassFares(quoteId: quote.id)) ?? []
            }
            let resolved = resolvedTierOptions()
            if !resolved.contains(where: { $0.code.lowercased() == selectedVehicleClassCode.lowercased() }),
               let firstCode = resolved.first?.code {
                selectedVehicleClassCode = firstCode
            }
        } catch {
            // Silent prefetch in Step 2; explicit error surfaces if user taps Confirm Route and retry fails.
        }
    }

    private func triggerLoadQuoteAndAdvanceToTiers() {
        guard !isResolvingDropoff, !isFetchingRoute else { return }
        quoteFetchTask?.cancel()
        let requestID = UUID()
        quoteRequestID = requestID
        quoteFetchTask = Task {
            await loadQuoteAndAdvanceToTiers(requestID: requestID)
        }
    }

    private func loadQuoteAndAdvanceToTiers(requestID: UUID? = nil) async {
        let activeRequestID: UUID
        if let requestID {
            activeRequestID = requestID
        } else {
            let newID = UUID()
            quoteRequestID = newID
            activeRequestID = newID
        }
        guard !isResolvingDropoff, !isFetchingRoute, let dropoff = dropoffPoint else { return }
        if !riderServicePricingEnabled {
            quoteError = language.tr("طلب المشاوير متوقف مؤقتاً حالياً.", "Ride requests are paused right now.")
            serviceAreaAlertMessage = quoteError
            return
        }
        guard !isPickupAndDropoffTooClose(pickup: pickupPoint, dropoff: dropoff) else {
            if quoteRequestID == activeRequestID {
                quoteError = sameLocationValidationMessage
                serviceAreaAlertMessage = sameLocationValidationMessage
            }
            return
        }
        isLoadingQuote = true
        quoteError = nil
        bookingError = nil
        defer {
            if quoteRequestID == activeRequestID {
                isLoadingQuote = false
            }
        }

        let waypoints: [LatLngPoint]
        if tripMode == .twoStops {
            guard let secondStopPoint else {
                isLoadingQuote = false
                quoteError = language.tr("يرجى اختيار نقطة التوقف الأول لإكمال رحلة الوجهتين.", "Please pick the first stop to complete your 2-stop trip.")
                withAnimation {
                    bookingStep = .confirmRoute
                    sheetDetent = .half
                }
                activeSearchSheet = ActiveSearchTarget(target: .secondStop)
                return
            }
            waypoints = [secondStopPoint]
        } else {
            waypoints = []
        }

        do {
            let quote = try await sessionStore.apiClient.fetchFareQuote(
                request: QuoteFareRequest(
                    pickup: pickupPoint,
                    dropoff: dropoff,
                    cityId: selectedCity?.id ?? 1,
                    tripMode: tripMode,
                    waypoints: waypoints,
                    includeGeometry: true
                )
            )
            guard !Task.isCancelled, quoteRequestID == activeRequestID else { return }
            guard let quote else {
                quoteError = language.tr("تعذر الحصول على تسعيرة من الخادم.", "Could not fetch fare quote from server.")
                return
            }
            fareQuote = quote

            if !quote.options.isEmpty {
                classFareOptions = quote.options.compactMap { $0.asClassFareOption() }
            } else {
                let fetchedOptions = (try? await sessionStore.apiClient.fetchQuoteClassFares(quoteId: quote.id)) ?? []
                guard !Task.isCancelled, quoteRequestID == activeRequestID else { return }
                classFareOptions = fetchedOptions
            }

            let resolved = resolvedTierOptions()
            if !resolved.contains(where: { $0.code == selectedVehicleClassCode }),
               let firstCode = resolved.first?.code {
                selectedVehicleClassCode = firstCode
            }

            if !activePromoCode.isEmpty,
               let selectedPrice = resolved.first(where: { $0.code == selectedVehicleClassCode })?.fareIqd {
                if let promo = try? await sessionStore.apiClient.previewPromo(code: activePromoCode, amountIqd: selectedPrice, cityId: selectedCity?.id ?? 1),
                   promo.valid {
                    guard !Task.isCancelled, quoteRequestID == activeRequestID else { return }
                    promoDiscountIqd = promo.discountIqd
                } else {
                    guard !Task.isCancelled, quoteRequestID == activeRequestID else { return }
                    promoDiscountIqd = 0
                    activePromoCode = ""
                }
            }

            guard !Task.isCancelled, quoteRequestID == activeRequestID else { return }
            withAnimation {
                bookingStep = .selectTier
                sheetDetent = .half
            }
        } catch let apiError as ApiError {
            guard !Task.isCancelled, quoteRequestID == activeRequestID else { return }
            quoteError = apiError.localizedMessage(for: language)
        } catch {
            guard !Task.isCancelled, quoteRequestID == activeRequestID else { return }
            quoteError = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private func submitTripRequest() async {
        guard !isSubmittingTrip, let quote = fareQuote, let dropoff = dropoffPoint else { return }
        if let expDate = YabaDateParser.parseISO8601(quote.expiresAtIso), expDate <= Date() {
            bookingError = language.tr("انتهت صلاحية التسعيرة. جاري تحديث السعر...", "Quote expired. Refreshing fare...")
            await loadQuoteAndAdvanceToTiers()
            return
        }

        bookingError = nil
        isSubmittingTrip = true
        defer { isSubmittingTrip = false }

        let trimmedName = riderDisplayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedPhone = riderContactPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefLabels = selectedRidePrefs.sorted().map { pref -> String in
            switch pref {
            case "quiet_ride": return "هدوء"
            case "ac_on": return "تبريد"
            case "luggage": return "أمتعة"
            case "non_smoking": return "بدون تدخين"
            default: return pref
            }
        }
        let userNoteRaw = passengerNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let combinedNoteParts = ([userNoteRaw] + (prefLabels.isEmpty ? [] : [prefLabels.joined(separator: " • ")])).filter { !$0.isEmpty }
        let trimmedNote = combinedNoteParts.joined(separator: " | ")
        let trimmedLandmark = pickupLandmarkNote.trimmingCharacters(in: .whitespacesAndNewlines)

        let payload = RequestTripPayload(
            fareQuoteId: quote.id,
            vehicleClass: selectedVehicleClassCode,
            paymentMethod: selectedPayment.rawValue,
            passengerCount: passengerCount,
            preferredCaptainGender: "any",
            passengerNote: trimmedNote.isEmpty ? nil : trimmedNote,
            promoCode: activePromoCode.isEmpty ? nil : activePromoCode,
            pickupVenueGateId: nil,
            pickupGateLabel: nil,
            pickupLandmarkNote: trimmedLandmark.isEmpty ? nil : trimmedLandmark,
            bookerRiding: !bookingForOther,
            bookingForOther: bookingForOther,
            familyRide: familyRide,
            riderDisplayName: (bookingForOther && !trimmedName.isEmpty) ? trimmedName : nil,
            contactPreference: contactPreference,
            riderContactPhone: (bookingForOther && !trimmedPhone.isEmpty) ? trimmedPhone : nil
        )

        do {
            if let created = try await sessionStore.apiClient.requestTrip(payload) {
                recentlyClearedTripIds.removeValue(forKey: created.tripId)
                dismissedCompletedTripIds.remove(created.tripId)
                timedOutSearchTripIds.remove(created.tripId)
                activeTrip = created
                focusSearchingCameraIfNeeded()
                resetBookingFormAfterCreation()
                if saveAsCommute {
                    let label = commuteLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                    Task {
                        try? await sessionStore.apiClient.upsertSavedCommute(
                            label: label.isEmpty ? dropoff.addressAr : label,
                            pickup: pickupPoint,
                            dropoff: dropoff,
                            preferredVehicleClass: selectedVehicleClassCode
                        )
                    }
                }
            } else {
                await refreshActiveTripNow()
                if activeTrip == nil {
                    try? await Task.sleep(nanoseconds: 400_000_000)
                    await refreshActiveTripNow()
                }
                if activeTrip != nil {
                    focusSearchingCameraIfNeeded()
                    resetBookingFormAfterCreation()
                } else {
                    bookingError = language.tr(
                        "تعذر تأكيد إنشاء الطلب حالياً، يرجى المحاولة مرة أخرى.",
                        "Could not confirm ride request right now. Please try again."
                    )
                }
            }
        } catch let apiError as ApiError {
            bookingError = apiError.localizedMessage(for: language)
        } catch {
            bookingError = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private func focusSearchingCameraIfNeeded() {
        guard let trip = activeTrip,
              trip.stage == .requested,
              !timedOutSearchTripIds.contains(trip.tripId),
              focusedSearchingTripId != trip.tripId else {
            return
        }
        let targetCoord = trip.pickup.coordinate
        guard CLLocationCoordinate2DIsValid(targetCoord),
              targetCoord.latitude.isFinite,
              targetCoord.longitude.isFinite,
              !(abs(targetCoord.latitude) < 0.0001 && abs(targetCoord.longitude) < 0.0001) else {
            return
        }
        focusedSearchingTripId = trip.tripId
        cameraTarget = targetCoord
        cameraZoom = 15.2
        cameraCommandId += 1
    }

    private func cancelAndClearTimedOutSearch(for timedOutTrip: ActiveTripSummary) async {
        if timedOutTrip.stage == .requested {
            _ = try? await sessionStore.apiClient.cancelPassengerTripControlled(
                tripId: timedOutTrip.tripId,
                reasonCode: "no_driver_timeout",
                reasonNote: nil,
                reasonText: "انتهاء مهلة البحث",
                onlyIfSearching: true
            )
        }
        clearCompletedOrCancelledTrip(clearedTripId: timedOutTrip.tripId)
    }

    private func retrySearchAfterNoCaptain(for timedOutTrip: ActiveTripSummary) async {
        guard !isRetryingSearch else { return }
        isRetryingSearch = true
        defer { isRetryingSearch = false }

        if timedOutTrip.stage == .requested {
            _ = try? await sessionStore.apiClient.cancelPassengerTripControlled(
                tripId: timedOutTrip.tripId,
                reasonCode: "no_driver_timeout",
                reasonNote: nil,
                reasonText: "إعادة المحاولة بعد عدم العثور على كابتن",
                onlyIfSearching: true
            )
        }

        let retryPickup = timedOutTrip.pickup
        let retryDropoff = timedOutTrip.dropoff
        let retryWaypoints = timedOutTrip.routeStops
            .filter { $0.role == .stop }
            .sorted { $0.order < $1.order }
            .map(\.point)
        let retryMode: TripBookingMode = {
            switch timedOutTrip.tripMode.lowercased() {
            case "two_stops", "multi_stop": return .twoStops
            case "round_trip": return .roundTrip
            default: return .oneWay
            }
        }()

        do {
            if let quote = try await sessionStore.apiClient.fetchFareQuote(
                request: QuoteFareRequest(
                    pickup: retryPickup,
                    dropoff: retryDropoff,
                    cityId: selectedCity?.id ?? 1,
                    tripMode: retryMode,
                    waypoints: retryWaypoints,
                    includeGeometry: true
                )
            ) {
                let payload = RequestTripPayload(
                    fareQuoteId: quote.id,
                    vehicleClass: timedOutTrip.vehicleClass,
                    paymentMethod: timedOutTrip.paymentMethod.isEmpty ? selectedPayment.rawValue : timedOutTrip.paymentMethod,
                    passengerCount: passengerCount,
                    preferredCaptainGender: "any",
                    passengerNote: nil,
                    promoCode: nil,
                    pickupVenueGateId: nil,
                    pickupGateLabel: nil,
                    pickupLandmarkNote: nil,
                    bookerRiding: true,
                    bookingForOther: false,
                    familyRide: false,
                    riderDisplayName: nil,
                    contactPreference: contactPreference,
                    riderContactPhone: nil
                )
                if let created = try await sessionStore.apiClient.requestTrip(payload) {
                    recentlyClearedTripIds[timedOutTrip.tripId] = Date()
                    timedOutSearchTripIds.remove(timedOutTrip.tripId)
                    timedOutSearchTripIds.remove(created.tripId)
                    focusedSearchingTripId = nil
                    activeTrip = created
                    focusSearchingCameraIfNeeded()
                    return
                }
            }
        } catch {
            // Fall back cleanly to Confirm Route / Tier Selection with points intact.
        }

        recentlyClearedTripIds[timedOutTrip.tripId] = Date()
        realtimeTask?.cancel()
        realtimeTask = nil
        watchedTripKey = nil
        Task { await sessionStore.realtimeClient.stop() }
        activeTrip = nil
        activeTripRoutePayload = nil
        activeTripRouteSignature = nil
        focusedSearchingTripId = nil
        timedOutSearchTripIds.remove(timedOutTrip.tripId)
        pickupPoint = retryPickup
        dropoffPoint = retryDropoff
        tripMode = retryMode
        secondStopPoint = retryWaypoints.first
        selectedVehicleClassCode = timedOutTrip.vehicleClass
        withAnimation {
            bookingStep = .confirmRoute
            sheetDetent = .half
        }
        triggerFetchPreviewRoute()
    }

    private func respondToFareRevision(_ revision: FareRevision, accept: Bool) async {
        isRespondingRevision = true
        defer { isRespondingRevision = false }
        do {
            _ = try await sessionStore.apiClient.respondFareRevision(revisionId: revision.id, accept: accept)
            openFareRevision = nil
            await refreshActiveTripNow()
        } catch {
            // Keep sheet visible so user can retry or let driver cancel.
        }
    }

    private func stepBackFromBooking() {
        if mapPickTarget != nil {
            mapPickGeocodeTask?.cancel()
            mapPickGeocodeTask = nil
            mapPickRequestID = UUID()
            mapPickTarget = nil
            pendingMapPickPoint = nil
            isResolvingMapPoint = false
            isResolvingDropoff = false
            isMapDragging = false
            return
        }

        withAnimation(.easeInOut(duration: 0.22)) {
            switch bookingStep {
            case .paymentAndPromo:
                bookingError = nil
                bookingStep = .selectTier
                sheetDetent = .half

            case .selectTier:
                quoteFetchTask?.cancel()
                quoteFetchTask = nil
                quoteRequestID = UUID()
                isLoadingQuote = false
                quoteError = nil
                bookingError = nil
                bookingStep = .confirmRoute
                sheetDetent = .half

            case .confirmRoute:
                routeFetchTask?.cancel()
                routeFetchTask = nil
                routeRequestID = UUID()
                quoteFetchTask?.cancel()
                quoteFetchTask = nil
                quoteRequestID = UUID()
                isLoadingRoute = false
                isLoadingQuote = false
                isResolvingDropoff = false
                dropoffPoint = nil
                secondStopPoint = nil
                tripMode = .oneWay
                routePayload = nil
                routeError = nil
                fareQuote = nil
                classFareOptions = []
                quoteError = nil
                bookingError = nil
                activePromoCode = ""
                promoDiscountIqd = 0
                bookingStep = .plan
                sheetDetent = .half
                recenterToIdleUserLocation()
                Task { await refreshNearbyCaptains() }

            case .plan:
                break
            }
        }
    }

    private func recenterToIdleUserLocation() {
        if let coord = locationManager.userCoordinate {
            let eval = evaluatePointInAnyAllowedCity(lat: coord.latitude, lng: coord.longitude)
            if eval.allowed {
                hasUserManuallyMovedPickup = false
                lastReverseGeocodedKey = ""
                pickupGeocodeTask?.cancel()
                let geocodeReqID = UUID()
                pickupGeocodeRequestID = geocodeReqID
                homePickupInsideServiceArea = true
                homePickupOutsideGovernorateNameAr = nil
                serviceAreaAlertMessage = nil
                if let matched = eval.matchedCity {
                    selectedCity = matched
                }
                cameraTarget = coord
                cameraZoom = 15.0
                cameraCommandId += 1
                pickupPoint = LatLngPoint(
                    lat: coord.latitude,
                    lng: coord.longitude,
                    addressAr: "موقعي الحالي",
                    addressEn: "Current location"
                )
                pickupGeocodeTask = Task {
                    let resolved = await reverseGeocodePoint(coord)
                    guard !Task.isCancelled, pickupGeocodeRequestID == geocodeReqID else { return }
                    if let resolved,
                       !hasUserManuallyMovedPickup,
                       activeTrip == nil {
                        pickupPoint = resolved
                    }
                }
                return
            }
        }
        if let allowed = selectedCity {
            recenterToAllowedCity(allowed)
        } else {
            locationManager.requestPermissionAndStart()
            cameraTarget = GeoMath.baghdadCenter.coordinate
            cameraZoom = 14.0
            cameraCommandId += 1
        }
    }

    private func clearCompletedOrCancelledTrip(clearedTripId: String? = nil) {
        if let clearedTripId, !clearedTripId.isEmpty {
            recentlyClearedTripIds[clearedTripId] = Date()
        }
        realtimeTask?.cancel()
        realtimeTask = nil
        watchedTripKey = nil
        Task { await sessionStore.realtimeClient.stop() }
        sessionStore.hasProtectedActiveTrip = false

        focusedSearchingTripId = nil
        if let clearedTripId {
            timedOutSearchTripIds.remove(clearedTripId)
        } else {
            timedOutSearchTripIds.removeAll()
        }

        activeTrip = nil
        activeTripRoutePayload = nil
        activeTripRouteSignature = nil
        liveCaptainCoordinate = nil
        previousCaptainCoordinate = nil
        liveCaptainBearing = nil
        openFareRevision = nil
        unreadChatCount = 0
        deepLinkChatTrip = nil

        mapPickGeocodeTask?.cancel()
        mapPickGeocodeTask = nil
        mapPickRequestID = UUID()
        routeFetchTask?.cancel()
        routeFetchTask = nil
        routeRequestID = UUID()
        quoteFetchTask?.cancel()
        quoteFetchTask = nil
        quoteRequestID = UUID()
        isLoadingRoute = false
        isLoadingQuote = false
        isResolvingDropoff = false
        isMapDragging = false

        mapPickTarget = nil
        pendingMapPickPoint = nil
        isResolvingMapPoint = false
        activeSearchSheet = nil

        withAnimation(.easeInOut(duration: 0.22)) {
            bookingStep = .plan
            sheetDetent = .half
        }
        dropoffPoint = nil
        secondStopPoint = nil
        tripMode = .oneWay
        routePayload = nil
        routeError = nil
        fareQuote = nil
        classFareOptions = []
        quoteError = nil
        bookingError = nil
        activePromoCode = ""
        promoDiscountIqd = 0

        recenterToIdleUserLocation()
        Task {
            await refreshNearbyCaptains()
            await refreshEnforcementAndMeta()
        }
    }

    private func refreshActiveTripRouteIfNeeded(for trip: ActiveTripSummary) async {
        guard trip.stage.isActive else {
            activeTripRoutePayload = nil
            activeTripRouteSignature = nil
            return
        }
        let baseWaypoints = trip.routeStops
            .filter { $0.role == .stop }
            .sorted { $0.order < $1.order }
            .map(\.point)

        let captainCoord: CLLocationCoordinate2D? = (trip.stage == .accepted) ? effectiveCaptainCoordinate : nil
        // Quantize captain coordinate to ~250m grid (~0.0025 deg) so smooth WebSocket steps
        // keep the captain->pickup->dropoff route updated without spamming every 4 meters.
        let capBucket: String = captainCoord.map {
            String(format: "%.3f,%.3f", ($0.latitude * 400).rounded() / 400, ($0.longitude * 400).rounded() / 400)
        } ?? "none"
        let stopSig = baseWaypoints.map { "\($0.lat),\($0.lng)" }.joined(separator: "|")
        let signature = "\(trip.tripId):\(trip.stage.rawValue):\(capBucket):\(trip.pickup.lat),\(trip.pickup.lng)->\(trip.dropoff.lat),\(trip.dropoff.lng):\(trip.tripMode):\(stopSig)"
        guard signature != activeTripRouteSignature else { return }
        activeTripRouteSignature = signature

        let mode: TripBookingMode
        switch trip.tripMode.lowercased() {
        case "two_stops", "multi_stop": mode = .twoStops
        case "round_trip": mode = .roundTrip
        default: mode = .oneWay
        }

        let routePickup: LatLngPoint
        let routeWaypoints: [LatLngPoint]
        let routeMode: TripBookingMode
        if let cap = captainCoord {
            routePickup = LatLngPoint(lat: cap.latitude, lng: cap.longitude, addressAr: "موقع الكابتن", addressEn: "موقع الكابتن")
            routeWaypoints = [trip.pickup] + baseWaypoints
            routeMode = .twoStops
        } else {
            routePickup = trip.pickup
            routeWaypoints = baseWaypoints
            routeMode = mode
        }

        if let fetched = try? await sessionStore.apiClient.fetchPassengerRoute(
            request: PassengerRouteRequest(
                pickup: routePickup,
                dropoff: trip.dropoff,
                cityId: selectedCity?.id ?? 1,
                purpose: "active_trip",
                tripMode: routeMode,
                waypoints: routeWaypoints
            )
        ) {
            activeTripRoutePayload = fetched
        }
    }

    private func resetBookingFormAfterCreation() {
        bookingStep = .plan
        sheetDetent = .half
        dropoffPoint = nil
        secondStopPoint = nil
        routePayload = nil
        fareQuote = nil
        activePromoCode = ""
        promoDiscountIqd = 0
        bookingError = nil
        passengerNote = ""
    }

    @MainActor
    private func refreshMobileUiFeatures() async {
        guard let remote = await sessionStore.apiClient.fetchMobileUiFeatures(role: "passenger") else {
            return
        }
        uiFeatures = remote
        if !remote.walletEnabled {
            if selectedPayment == .wallet {
                selectedPayment = .cash
            }
            if presentedRoute == .wallet {
                presentedRoute = nil
            }
        }
        if !remote.vipCenterEnabled && presentedRoute == .vipHub {
            presentedRoute = nil
        }
        if !remote.offersEnabled {
            activePromoCode = ""
            promoDiscountIqd = 0
            if presentedRoute == .promos {
                presentedRoute = nil
            }
        }
    }

    private func openSheetRoute(_ route: PassengerDestinationRoute) {
        if route == .wallet && !uiFeatures.walletEnabled { return }
        if route == .vipHub && !uiFeatures.vipCenterEnabled { return }
        if route == .promos && !uiFeatures.offersEnabled { return }
        activeSearchSheet = nil
        showScheduleRideSheet = false
        showAppealSheet = false
        openFareRevision = nil
        deepLinkChatTrip = nil
        presentedRoute = route
    }

    private func switchPresentedRouteAfterDismiss(_ route: PassengerDestinationRoute) {
        presentedRoute = nil
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 280_000_000)
            openSheetRoute(route)
        }
    }

    private func handleDrawerSelection(_ route: PassengerDestinationRoute) {
        switch route {
        case .homeMap:
            presentedRoute = nil
        case .familyTracking:
            openSheetRoute(.familyTracking)
        case .tripsAndPlaces:
            tripSheetInitialFilter = .trips
            openSheetRoute(.tripsAndPlaces)
        case .savedPlaces:
            tripSheetInitialFilter = .places
            openSheetRoute(.savedPlaces)
        case .notifications:
            tripSheetInitialFilter = .supportAndNotifications
            openSheetRoute(.notifications)
        case .wallet, .promos, .vipHub, .medals, .support, .profile:
            openSheetRoute(route)
        }
    }

    private func consumePendingDeepLinkIfNeeded(_ link: PassengerPushDeepLink?) {
        guard let link else { return }
        sessionStore.pendingDeepLink = nil

        switch link {
        case .notifications:
            tripSheetInitialFilter = .supportAndNotifications
            openSheetRoute(.notifications)
        case .supportTicket:
            openSheetRoute(.support)
        case .familyTracking(let sessionId):
            activeFamilyTrackingSession = FamilyTrackingSessionItem(id: sessionId)
        case .trip(let tripId, let openChat, _):
            Task {
                if let fetched = try? await sessionStore.apiClient.fetchTripDetails(tripId: tripId) {
                    activeTrip = fetched
                    if openChat {
                        deepLinkChatTrip = fetched
                    }
                }
            }
        }
    }

    private func selectCity(_ city: IraqiCity) {
        guard city.isActive && city.ridesEnabled else {
            serviceAreaAlertMessage = outsideServiceAreaMessage(
                govNameAr: city.nameAr,
                outsideIraq: false
            )
            return
        }
        serviceAreaAlertMessage = nil
        selectedCity = city
        homePickupOutsideGovernorateNameAr = nil
        if !ServiceAreaGeometry.shared.contains(city: city, lat: pickupPoint.lat, lng: pickupPoint.lng) {
            hasUserManuallyMovedPickup = false
            pickupPoint = LatLngPoint(
                lat: city.centerLat,
                lng: city.centerLng,
                addressAr: city.nameAr,
                addressEn: city.nameEn
            )
        }
        if let drop = dropoffPoint,
           !ServiceAreaGeometry.shared.contains(city: city, lat: drop.lat, lng: drop.lng) {
            routeFetchTask?.cancel()
            routeFetchTask = nil
            routeRequestID = UUID()
            quoteFetchTask?.cancel()
            quoteFetchTask = nil
            quoteRequestID = UUID()
            isLoadingRoute = false
            isLoadingQuote = false
            isResolvingDropoff = false
            dropoffPoint = nil
            secondStopPoint = nil
            routePayload = nil
            routeError = nil
            fareQuote = nil
            quoteError = nil
            bookingStep = .plan
        }
        homePickupInsideServiceArea = true
        cameraTarget = CLLocationCoordinate2D(latitude: city.centerLat, longitude: city.centerLng)
        cameraZoom = 12.8
        cameraCommandId += 1
        Task { await refreshNearbyCaptains() }
    }

    private func recenterToAllowedCity(_ city: IraqiCity) {
        selectCity(city)
        cameraZoom = 14.2
        cameraCommandId += 1
    }

    private func syncIdlePickupToAccurateGpsIfNeeded() {
        guard didApplyInitialGpsSnap,
              !hasUserManuallyMovedPickup,
              activeTrip == nil,
              bookingStep == .plan,
              dropoffPoint == nil,
              mapPickTarget == nil,
              let coord = locationManager.userCoordinate else { return }

        let movedMeters = GeoMath.distanceMeters(
            lat1: pickupPoint.lat,
            lng1: pickupPoint.lng,
            lat2: coord.latitude,
            lng2: coord.longitude
        )
        guard movedMeters >= 25.0 else { return }

        let eval = evaluatePointInAnyAllowedCity(lat: coord.latitude, lng: coord.longitude)
        guard eval.allowed else { return }

        if let matched = eval.matchedCity {
            selectedCity = matched
        }
        homePickupInsideServiceArea = true
        homePickupOutsideGovernorateNameAr = nil
        pickupGeocodeTask?.cancel()
        let geocodeReqID = UUID()
        pickupGeocodeRequestID = geocodeReqID
        pickupPoint = LatLngPoint(
            lat: coord.latitude,
            lng: coord.longitude,
            addressAr: "موقعي الحالي",
            addressEn: "Current location"
        )
        pickupGeocodeTask = Task {
            let resolved = await reverseGeocodePoint(coord)
            guard !Task.isCancelled, pickupGeocodeRequestID == geocodeReqID else { return }
            if let resolved,
               !hasUserManuallyMovedPickup,
               activeTrip == nil,
               bookingStep == .plan,
               dropoffPoint == nil,
               mapPickTarget == nil {
                pickupPoint = resolved
            }
        }
    }

    private func refreshGovernorateIfMovedSignificantly() {
        guard didApplyInitialGpsSnap, let coord = locationManager.userCoordinate else { return }
        if let prev = lastGeoResolvedCoord,
           GeoMath.distanceMeters(lat1: prev.latitude, lng1: prev.longitude, lat2: coord.latitude, lng2: coord.longitude) < 300 {
            return
        }
        lastGeoResolvedCoord = coord
        let eval = evaluatePointInAnyAllowedCity(lat: coord.latitude, lng: coord.longitude)
        if eval.allowed, let matched = eval.matchedCity, matched.id != selectedCity?.id, activeTrip == nil, dropoffPoint == nil {
            selectedCity = matched
        }
        Task { await refreshServerGovernorateStatus(for: coord) }
    }

    private func refreshServerGovernorateStatus(for coord: CLLocationCoordinate2D) async {
        guard coord.latitude.isFinite, coord.longitude.isFinite else { return }
        if let resolved = try? await sessionStore.apiClient.resolveGovernorate(
            lat: coord.latitude,
            lng: coord.longitude,
            accuracyM: locationManager.horizontalAccuracyMeters
        ) {
            resolvedGeoStatus = resolved
            if !resolved.serviceAvailable {
                homePickupInsideServiceArea = false
                homePickupOutsideGovernorateNameAr = resolved.governorate?.nameAr
            } else if let cid = resolved.governorate?.cityId,
                      let matched = cities.first(where: { $0.id == cid && $0.isActive && $0.ridesEnabled }) {
                selectedCity = matched
                homePickupInsideServiceArea = true
                homePickupOutsideGovernorateNameAr = nil
            }
        }
    }

    private var displayedGovernorateNameAr: String {
        if let serverName = resolvedGeoStatus?.governorate?.nameAr, !serverName.isEmpty {
            return serverName
        }
        if let coord = locationManager.userCoordinate,
           let govCode = ServiceAreaGeometry.shared.resolveOperationalGovernorateCode(lat: coord.latitude, lng: coord.longitude) {
            let canonical = ServiceAreaGeometry.canonicalGovernorateCode(govCode)
            if let match = allCities.first(where: { ServiceAreaGeometry.canonicalGovernorateCode($0.code) == canonical }) {
                return match.nameAr
            }
            if let nameAr = ServiceAreaGeometry.governorateNameAr(forCode: canonical) {
                return nameAr
            }
        }
        return selectedCity?.nameAr ?? "بغداد"
    }

    private func allowedCitiesPool() -> [IraqiCity] {
        let enabled = cities.filter { $0.isActive && $0.ridesEnabled }
        if !enabled.isEmpty {
            return enabled
        }
        return [
            IraqiCity(
                id: 1,
                code: "baghdad",
                nameAr: "بغداد",
                nameEn: "Baghdad",
                isActive: true,
                ridesEnabled: true,
                centerLat: 33.3152,
                centerLng: 44.3661,
                serviceRadiusM: 45_000
            )
        ]
    }

    private func evaluatePointInAnyAllowedCity(
        lat: Double,
        lng: Double
    ) -> (allowed: Bool, matchedCity: IraqiCity?, detectedGovNameAr: String?, outsideIraq: Bool) {
        let pool = allowedCitiesPool()
        let geometry = ServiceAreaGeometry.shared

        if let current = selectedCity,
           pool.contains(where: { $0.id == current.id }),
           geometry.contains(city: current, lat: lat, lng: lng) {
            return (true, current, current.nameAr, false)
        }

        if let matched = pool.first(where: { geometry.contains(city: $0, lat: lat, lng: lng) }) {
            return (true, matched, matched.nameAr, false)
        }

        if let govCode = geometry.resolveOperationalGovernorateCode(lat: lat, lng: lng) {
            let canonical = ServiceAreaGeometry.canonicalGovernorateCode(govCode)
            let cityMatch = allCities.first {
                ServiceAreaGeometry.canonicalGovernorateCode($0.code) == canonical
            }
            let govName = cityMatch?.nameAr ?? ServiceAreaGeometry.governorateNameAr(forCode: canonical)
            return (false, nil, govName, false)
        }

        if let nearbyDisabled = allCities.first(where: {
            !($0.isActive && $0.ridesEnabled) && GeoMath.isWithinCityServiceRadius(city: $0, lat: lat, lng: lng)
        }) {
            return (false, nil, nearbyDisabled.nameAr, false)
        }

        return (false, nil, nil, true)
    }

    private func evaluateCoordinateForTarget(
        _ coord: CLLocationCoordinate2D,
        target: PlacePickTarget
    ) -> (allowed: Bool, matchedCity: IraqiCity?, detectedGovNameAr: String?, outsideIraq: Bool, errorMessage: String?) {
        let eval = evaluatePointInAnyAllowedCity(lat: coord.latitude, lng: coord.longitude)
        guard eval.allowed, let matched = eval.matchedCity else {
            return (
                false,
                nil,
                eval.detectedGovNameAr,
                eval.outsideIraq,
                outsideServiceAreaMessage(govNameAr: eval.detectedGovNameAr, outsideIraq: eval.outsideIraq)
            )
        }

        // Rides require pickup, second stop, and dropoff within the same enabled governorate.
        if target != .pickup, let activeCity = selectedCity, activeCity.id != matched.id {
            return (
                false,
                nil,
                matched.nameAr,
                false,
                language.tr(
                    "يجب أن تكون الوجهة ضمن نطاق محافظة الانطلاق (\(activeCity.nameAr)).",
                    "Destination must be within the active governorate (\(activeCity.nameAr)).",
                    "پێویستە شوێنی مەبەست لە ناو سنووری پارێزگای دەستپێک (\(activeCity.nameAr)) بێت."
                )
            )
        }

        return (true, matched, matched.nameAr, false, nil)
    }

    private var sameLocationValidationMessage: String {
        language.tr(
            "نقطة الانطلاق والوجهة متطابقتان، يرجى اختيار وجهة مختلفة.",
            "Pickup and destination are identical. Please choose a different destination."
        )
    }

    private func isPickupAndDropoffTooClose(pickup: LatLngPoint, dropoff: LatLngPoint) -> Bool {
        GeoMath.distanceMeters(from: pickup, to: dropoff) < 50.0
    }

    private func isCoordinateTooCloseToConflict(_ coord: CLLocationCoordinate2D, for target: PlacePickTarget) -> Bool {
        switch target {
        case .dropoff:
            if GeoMath.distanceMeters(lat1: pickupPoint.lat, lng1: pickupPoint.lng, lat2: coord.latitude, lng2: coord.longitude) < 50.0 {
                return true
            }
            if let stop = secondStopPoint,
               GeoMath.distanceMeters(lat1: stop.lat, lng1: stop.lng, lat2: coord.latitude, lng2: coord.longitude) < 50.0 {
                return true
            }
            return false
        case .pickup:
            if let drop = dropoffPoint,
               GeoMath.distanceMeters(lat1: drop.lat, lng1: drop.lng, lat2: coord.latitude, lng2: coord.longitude) < 50.0 {
                return true
            }
            if let stop = secondStopPoint,
               GeoMath.distanceMeters(lat1: stop.lat, lng1: stop.lng, lat2: coord.latitude, lng2: coord.longitude) < 50.0 {
                return true
            }
            return false
        case .secondStop:
            if GeoMath.distanceMeters(lat1: pickupPoint.lat, lng1: pickupPoint.lng, lat2: coord.latitude, lng2: coord.longitude) < 50.0 {
                return true
            }
            if let drop = dropoffPoint,
               GeoMath.distanceMeters(lat1: drop.lat, lng1: drop.lng, lat2: coord.latitude, lng2: coord.longitude) < 50.0 {
                return true
            }
            return false
        }
    }

    private func outsideServiceAreaMessage(govNameAr: String?, outsideIraq: Bool) -> String {
        let enabledNames = allowedCitiesPool().map(\.nameAr).joined(separator: "، ")
        if let govNameAr, !govNameAr.isEmpty {
            return language.tr(
                "عذراً، خدمة يابا غير متوفرة حالياً في \(govNameAr). الخدمة متاحة حالياً في: \(enabledNames) فقط.",
                "Sorry, YABA service is not yet available in \(govNameAr). Currently available in: \(enabledNames) only.",
                "ببورە، خزمەتگوزاری یابە لە ئێستادا لە \(govNameAr) بەردەست نییە. لە ئێستادا تەنها لە: \(enabledNames) بەردەستە."
            )
        }
        if outsideIraq {
            return language.tr(
                "خدمة يابا متاحة داخل العراق فقط ضمن: \(enabledNames).",
                "YABA service is available in Iraq only within: \(enabledNames).",
                "خزمەتگوزاری یابە تەنها لە ناو عێراق لە سنووری: \(enabledNames) بەردەستە."
            )
        }
        return language.tr(
            "الموقع خارج نطاق الخدمة المتاح حالياً (\(enabledNames) فقط).",
            "Location is outside the active service area (\(enabledNames) only).",
            "شوێنەکە لە دەرەوەی سنووری خزمەتگوزاری بەردەستە (تەنها \(enabledNames))."
        )
    }

    // MARK: - Formatting & Domain Helpers

    private func resolvedTierOptions() -> [BookingTierOption] {
        var metaByCode: [String: VehicleClassOption] = [:]
        for vc in vehicleClasses {
            metaByCode[vc.code] = vc
        }

        // Preserve exact server / BaghdadCatalog order (`SelectTierStepCard` vc23: no client re-sort)
        return classFareOptions.enumerated().map { idx, opt in
            let meta = metaByCode[opt.vehicleClass]
            return BookingTierOption(
                code: opt.vehicleClass,
                nameAr: meta?.nameAr ?? opt.nameAr,
                nameEn: meta?.nameEn ?? opt.nameEn,
                descriptionAr: meta?.descriptionAr ?? "سيارة مكيفة ومريحة",
                capacity: meta?.capacity ?? opt.maxPassengers,
                fareIqd: opt.fareIqd,
                originalFareIqd: opt.originalFareIqd,
                vipDiscountIqd: opt.vipDiscountIqd ?? max(0, (opt.originalFareIqd ?? opt.fareIqd) - opt.fareIqd),
                outboundFareIqd: opt.outboundFareIqd,
                returnFareIqd: opt.returnFareIqd,
                sortOrder: idx
            )
        }
    }

    private func resolvedRoundTripSplit(tier: BookingTierOption, totalFare: Int) -> (outbound: Int, returnFare: Int) {
        let safeTotal = max(0, totalFare)
        guard safeTotal > 0 else { return (0, 0) }
        if let tOut = tier.outboundFareIqd, let tRet = tier.returnFareIqd, tOut > 0, tRet >= 0, (tOut + tRet) == safeTotal {
            return (tOut, tRet)
        }
        if safeTotal == fareQuote?.estimatedFareIqd,
           let qOut = fareQuote?.outboundFareIqd,
           let qRet = fareQuote?.returnFareIqd,
           qOut > 0, qRet >= 0, (qOut + qRet) == safeTotal {
            return (qOut, qRet)
        }
        let roundedOut = Int((Double(safeTotal) / 1.7 / 250.0).rounded()) * 250
        let outbound = min(safeTotal, max(min(safeTotal, 250), roundedOut))
        let returnFare = max(0, safeTotal - outbound)
        return (outbound, returnFare)
    }

    @ViewBuilder
    private func ridePrefChip(_ code: String, label: String) -> some View {
        let active = selectedRidePrefs.contains(code)
        Button {
            if active { selectedRidePrefs.remove(code) } else { selectedRidePrefs.insert(code) }
        } label: {
            Text(label)
                .font(YabaTypography.labelSmallBold)
                .foregroundColor(active ? YabaColors.pureWhite : palette.onSurface)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(active ? YabaColors.baghdadGreen : palette.surface))
                .overlay(Capsule().stroke(active ? YabaColors.baghdadGreen : palette.outline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func parseGoogleMapsLinkCoordinates(_ raw: String) -> LatLngPoint? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let patterns = [
            #"@(-?\d{1,2}\.\d+),\s*(-?\d{1,3}\.\d+)"#,
            #"[?&](?:q|ll|destination)=(-?\d{1,2}\.\d+),\s*(-?\d{1,3}\.\d+)"#,
            #"(-?\d{1,2}\.\d{3,}),\s*(-?\d{1,3}\.\d{3,})"#
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: trimmed, range: NSRange(trimmed.startIndex..., in: trimmed)),
               match.numberOfRanges >= 3,
               let r1 = Range(match.range(at: 1), in: trimmed),
               let r2 = Range(match.range(at: 2), in: trimmed),
               let lat = Double(trimmed[r1]),
               let lng = Double(trimmed[r2]),
               (28.5...38.0).contains(lat),
               (38.0...49.0).contains(lng) {
                return LatLngPoint(
                    lat: lat,
                    lng: lng,
                    addressAr: String(format: "موقع محدد (%.4f, %.4f)", lat, lng),
                    addressEn: String(format: "Pinned Location (%.4f, %.4f)", lat, lng)
                )
            }
        }
        return nil
    }

    private func tierSortPriority(_ code: String) -> Int {
        switch code {
        case "economy": return 1
        case "taxi": return 2
        case "comfort", "plus": return 3
        case "family", "super": return 4
        default: return 10
        }
    }

    private func selectedTierCapacity(tiers: [BookingTierOption]) -> Int {
        tiers.first(where: { $0.code == selectedVehicleClassCode })?.capacity ?? 4
    }

    private func iconForVehicleClass(_ code: String) -> String {
        switch code {
        case "family", "super": return "car.side.fill"
        case "comfort", "plus": return "bolt.car.fill"
        default: return "car.fill"
        }
    }

    private func placeIcon(for category: String) -> String {
        switch category {
        case "home": return "house.fill"
        case "work": return "briefcase.fill"
        default: return "star.fill"
        }
    }

    private func twoStopsSavingsMeters(
        pickup: LatLngPoint,
        firstStop: LatLngPoint,
        finalStop: LatLngPoint
    ) -> Double {
        let currentDist = GeoMath.distanceMeters(lat1: pickup.lat, lng1: pickup.lng, lat2: firstStop.lat, lng2: firstStop.lng)
            + GeoMath.distanceMeters(lat1: firstStop.lat, lng1: firstStop.lng, lat2: finalStop.lat, lng2: finalStop.lng)
        let swappedDist = GeoMath.distanceMeters(lat1: pickup.lat, lng1: pickup.lng, lat2: finalStop.lat, lng2: finalStop.lng)
            + GeoMath.distanceMeters(lat1: finalStop.lat, lng1: finalStop.lng, lat2: firstStop.lat, lng2: firstStop.lng)
        return max(0, currentDist - swappedDist)
    }

    private func formatCountdown(_ seconds: Int) -> String {
        let safe = max(0, seconds)
        let mins = safe / 60
        let secs = safe % 60
        return String(format: "%02d:%02d", mins, secs)
    }
}

// MARK: - Enforcement Appeal Sheet (`PassengerEnforcementUi.kt` parity)

private struct EnforcementAppealSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let restriction: PassengerRestrictionInfo
    let activeTripId: String?
    let onSubmitted: () -> Void

    @State private var reasonText: String = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text(
                    language.tr(
                        "توضيح سبب الإلغاء لمراجعة رفع التقييد المؤقت عن حسابك.",
                        "Explain why cancellation occurred so support can review your restriction."
                    )
                )
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)

                YabaTextField(
                    title: language.tr("سبب الاعتراض", "Appeal reason"),
                    placeholder: language.tr("اكتب تفاصيل الموقف بوضوح...", "Write details clearly..."),
                    text: $reasonText
                )

                if let errorMessage {
                    Text(errorMessage)
                        .font(YabaTypography.bodySmallBold)
                        .foregroundColor(YabaColors.dangerRed)
                }

                YabaPrimaryButton(
                    language.tr("إرسال الاعتراض", "Submit Appeal"),
                    isLoading: isSubmitting,
                    isEnabled: reasonText.trimmingCharacters(in: .whitespacesAndNewlines).count >= 6
                ) {
                    Task { await submit() }
                }

                Spacer()
            }
            .padding(YabaMetrics.Spacing.lg)
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("اعتراض على التقييد", "Restriction Appeal"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("إلغاء", "Cancel")) { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func submit() async {
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            _ = try await sessionStore.apiClient.submitPassengerEnforcementAppeal(
                EnforcementAppealRequest(
                    restrictionId: restriction.id,
                    tripId: activeTripId,
                    reasonText: reasonText.trimmingCharacters(in: .whitespacesAndNewlines)
                )
            )
            onSubmitted()
            dismiss()
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }
}

private struct PassengerDraggableSheetContainer<Content: View>: View {
    @Environment(\.yabaPalette) private var palette
    let baseHeight: CGFloat
    let isRTL: Bool
    let canSwipeBack: Bool
    let onSwipeBack: () -> Void
    let onDragExpand: () -> Void
    let onDragCollapse: () -> Void
    @ViewBuilder let content: () -> Content

    @GestureState private var dragOffset: CGFloat = 0

    var body: some View {
        let clampedY = max(-52, min(140, dragOffset))
        VStack(spacing: 0) {
            Capsule()
                .fill(palette.onSurfaceVariant.opacity(0.35))
                .frame(width: 40, height: 4)
                .padding(.top, 10)
                .padding(.bottom, 10)

            content()
                .padding(.horizontal, YabaMetrics.Spacing.sheetHorizontal)
        }
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(palette.surface)
                .ignoresSafeArea(edges: .bottom)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(palette.outline, lineWidth: 1)
                .ignoresSafeArea(edges: .bottom)
        )
        .shadow(color: Color.black.opacity(palette.isDark ? 0.38 : 0.10), radius: 18, y: -4)
        .offset(y: clampedY)
        .gesture(
            DragGesture(minimumDistance: 12, coordinateSpace: .local)
                .updating($dragOffset) { value, state, _ in
                    if abs(value.translation.height) >= abs(value.translation.width) {
                        state = value.translation.height
                    }
                }
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    if canSwipeBack && abs(dy) < 40 && ((isRTL && dx < -70) || (!isRTL && dx > 70)) {
                        onSwipeBack()
                        return
                    }
                    if dy < -55 {
                        onDragExpand()
                    } else if dy > 55 {
                        onDragCollapse()
                    }
                }
        )
    }
}

private struct QuoteCountdownPillView: View {
    @Environment(\.yabaLanguage) private var language
    let quote: ServerFareQuote

    var body: some View {
        if let expDate = YabaDateParser.parseISO8601(quote.expiresAtIso) {
            TimelineView(.periodic(from: .now, by: 1.0)) { context in
                let remaining = Int(expDate.timeIntervalSince(context.date))
                if remaining <= 180 {
                    let mm = max(0, remaining) / 60
                    let ss = max(0, remaining) % 60
                    let formatted = String(format: "%d:%02d", mm, ss)
                    HStack(spacing: 6) {
                        Image(systemName: remaining > 0 ? "timer" : "exclamationmark.circle.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text(
                            remaining > 0
                                ? language.tr(
                                    "صلاحية التسعيرة: \(formatted)",
                                    "Quote expires in \(formatted)",
                                    "ماوەی بەسەرچوونی نرخ: \(formatted)"
                                )
                                : language.tr("انتهت صلاحية التسعيرة — حدّث السعر", "Quote expired — refresh")
                        )
                        .font(YabaTypography.labelSmallBold)
                        .yabaTabularNumerals()
                    }
                    .foregroundColor(YabaColors.pureWhite)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule().fill((remaining > 30 ? YabaColors.deepCharcoal : YabaColors.dangerRed).opacity(0.92))
                    )
                }
            }
        }
    }
}
