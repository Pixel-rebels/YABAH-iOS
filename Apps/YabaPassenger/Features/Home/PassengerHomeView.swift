import CoreLocation
import SwiftUI
import YabaCore

private enum PassengerJourneyStep: Int {
    case plan = 1
    case confirmRoute = 2
    case selectTier = 3
    case paymentAndPromo = 4
}

private enum MapPinPickTarget {
    case pickup
    case dropoff
}

private enum PassengerPaymentOption: String, CaseIterable, Identifiable {
    case cash = "cash"
    case wallet = "wallet"
    case zainCash = "zain_cash"
    case mastercard = "mastercard"

    var id: String { rawValue }

    func title(isArabic: Bool) -> String {
        switch self {
        case .cash: return isArabic ? "الدفع نقداً (كاش)" : "Cash"
        case .wallet: return isArabic ? "محفظة يابه" : "YABA Wallet"
        case .zainCash: return isArabic ? "زين كاش" : "ZainCash"
        case .mastercard: return isArabic ? "ماستر كارد" : "Mastercard"
        }
    }

    var systemIcon: String {
        switch self {
        case .cash: return "banknote.fill"
        case .wallet: return "wallet.pass.fill"
        case .zainCash: return "iphone"
        case .mastercard: return "creditcard.fill"
        }
    }
}

private struct BaghdadTierCardModel: Identifiable {
    let id: String
    let titleAr: String
    let titleEn: String
    let subtitleAr: String
    let subtitleEn: String
    let fareIqd: Int
    let isPopular: Bool
}

/// Main Passenger Map & Booking View powered by Mapbox Maps SDK + local `BaghdadPlacesSearchService`.
struct PassengerHomeView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    @StateObject private var locationManager = PassengerLocationManager()

    // Mapbox Camera & Interactive Pin State
    @State private var mapCameraTarget: CLLocationCoordinate2D = GeoMath.baghdadCenter.coordinate
    @State private var mapCameraZoom: Double = 13.5
    @State private var mapCameraCommandId: Int = 0
    @State private var isMapDragging: Bool = false
    @State private var pickTarget: MapPinPickTarget = .pickup
    @State private var isExplicitMapPickMode: Bool = false

    @State private var step: PassengerJourneyStep = .plan
    @State private var showDrawer: Bool = false
    @State private var showActiveTripSheet: Bool = false

    // Planning State
    @State private var whereToQuery: String = ""
    @State private var pickupPoint: LatLngPoint = LatLngPoint(
        lat: GeoMath.baghdadCenter.lat,
        lng: GeoMath.baghdadCenter.lng,
        addressAr: "المنصور - شارع 14 رمضان",
        addressEn: "Al-Mansour - 14 Ramadan St"
    )
    @State private var dropoffPoint: LatLngPoint = LatLngPoint(
        lat: 33.3024,
        lng: 44.4258,
        addressAr: "الكرادة - ساحة كهرمانة",
        addressEn: "Karrada - Kahramana Sq"
    )
    @State private var extraStopLabel: String?
    @State private var scheduleLabel: String = "الآن"
    @State private var selectedTierCode: String = "taxi"
    @State private var selectedPayment: PassengerPaymentOption = .cash
    @State private var promoInput: String = ""
    @State private var promoDiscountIqd: Int = 0
    @State private var promoError: String?

    // Server & Search State
    @State private var activeTrip: ActiveTripSummary?
    @State private var routePayload: VerifiedRoutePayload?
    @State private var routeCoordinates: [CLLocationCoordinate2D] = []
    @State private var fareQuote: ServerFareQuote?
    @State private var searchResults: [BaghdadPlaceResult] = []
    @State private var isCalculating: Bool = false
    @State private var bookingError: String?
    @State private var walletBalanceIqd: Int = 0

    private let defaultBaghdadShortcuts: [(ar: String, en: String, lat: Double, lng: Double)] = [
        ("المنصور - شارع 14 رمضان", "Al-Mansour • 14 Ramadan St", 33.3125, 44.3422),
        ("الكرادة - ساحة كهرمانة", "Karrada • Kahramana Sq", 33.3024, 44.4258),
        ("زيونة - شارع الربيعي", "Zayouna • Al-Rubaye St", 33.3324, 44.4551),
        ("بغداد مول - الحارثية", "Baghdad Mall • Al-Harthiya", 33.3072, 44.3547)
    ]

    private var availableTiers: [BaghdadTierCardModel] {
        let defaults: [BaghdadTierCardModel] = [
            BaghdadTierCardModel(id: "economy", titleAr: "يابا توفير (Saver)", titleEn: "Yaba Saver", subtitleAr: "3 دقائق • سيارة اقتصادية", subtitleEn: "3 min • Economic", fareIqd: 3500, isPopular: false),
            BaghdadTierCardModel(id: "taxi", titleAr: "تكسي يابا (Plus)", titleEn: "Taxi Yaba Plus", subtitleAr: "مكيف ممتاز • 4 مقاعد", subtitleEn: "Great A/C • 4 seats", fareIqd: 5000, isPopular: true),
            BaghdadTierCardModel(id: "family", titleAr: "يابا سوبر (VIP)", titleEn: "Yaba Super VIP", subtitleAr: "سيارة حديثة • كابتن VIP", subtitleEn: "Luxury • VIP", fareIqd: 7500, isPopular: false)
        ]
        guard let quote = fareQuote, !quote.options.isEmpty else { return defaults }
        return quote.options.map { opt in
            let fallback = defaults.first { $0.id == opt.vehicleClass }
            return BaghdadTierCardModel(
                id: opt.vehicleClass,
                titleAr: opt.nameAr ?? fallback?.titleAr ?? opt.vehicleClass,
                titleEn: opt.nameEn ?? fallback?.titleEn ?? opt.vehicleClass,
                subtitleAr: fallback?.subtitleAr ?? "فئة معتمدة",
                subtitleEn: fallback?.subtitleEn ?? "Approved tier",
                fareIqd: opt.finalFareIqd > 0 ? opt.finalFareIqd : (fallback?.fareIqd ?? 5000),
                isPopular: opt.vehicleClass == "taxi"
            )
        }
    }

    private var selectedTierFareIqd: Int {
        availableTiers.first { $0.id == selectedTierCode }?.fareIqd ?? 5000
    }

    var body: some View {
        let isArabic = language.isRTL

        ZStack {
            // 1. Mapbox Interactive Map Layer
            MapboxMapView(
                cameraTarget: mapCameraTarget,
                cameraZoom: mapCameraZoom,
                cameraCommandId: mapCameraCommandId,
                pickupCoordinate: pickupPoint.coordinate,
                dropoffCoordinate: dropoffPoint.coordinate,
                routeCoordinates: routeCoordinates,
                showRoutePins: step != .plan && !isExplicitMapPickMode,
                onDragStateChanged: { dragging in
                    isMapDragging = dragging
                },
                onCameraIdle: { center in
                    handleMapCameraIdle(center: center, isArabic: isArabic)
                }
            )
            .ignoresSafeArea()

            // 2. Centered Crosshair Pin (for Pickup on Step 1 or explicit Map Pick mode)
            if (step == .plan && activeTrip == nil) || isExplicitMapPickMode {
                let isPickup = (pickTarget == .pickup)
                VStack(spacing: 4) {
                    Text(
                        isMapDragging
                            ? (isArabic ? "جاري تحديد الموقع..." : "Setting location...")
                            : (isPickup
                                ? (isArabic ? "انطلق من هنا" : "Pickup here")
                                : (isArabic ? "تثبيت الوجهة هنا" : "Set dropoff here"))
                    )
                    .font(YabaTypography.labelMedium)
                    .fontWeight(.heavy)
                    .foregroundColor(palette.onSurface)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.surface))
                    .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                    .shadow(color: .black.opacity(0.1), radius: 6, y: 3)

                    Circle()
                        .fill(isPickup ? YabaColors.turquoise : YabaColors.darkCharcoal)
                        .frame(width: 30, height: 30)
                        .overlay(Circle().stroke(YabaColors.pureWhite, lineWidth: 3))
                        .shadow(color: .black.opacity(0.18), radius: 6, y: 3)
                }
                .offset(y: isMapDragging ? -152 : -140)
                .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isMapDragging)
            }

            // 3. Top Floating Controls + Distance Pill + Bottom Sheet
            VStack(spacing: 0) {
                topFloatingControls(isArabic: isArabic)

                if step == .confirmRoute || step == .selectTier {
                    let km = String(format: "%.1f", (routePayload?.distanceMeters ?? GeoMath.distanceMeters(from: pickupPoint, to: dropoffPoint)) / 1000.0)
                    let mins = max(1, Int((routePayload?.durationSeconds ?? 1440) / 60.0))
                    YabaMapFloatingPill(
                        text: isArabic ? "المسافة: \(km) كم • الوقت: \(mins) دقيقة" : "Distance: \(km) km • Time: \(mins) min"
                    )
                    .padding(.top, 10)
                }

                Spacer()

                // Floating "My Location" Button above Bottom Sheet
                HStack {
                    Spacer()
                    Button {
                        recenterToUserOrBaghdad()
                    } label: {
                        Image(systemName: "location.fill")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(palette.accentText)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(palette.surface.opacity(0.95)))
                            .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                            .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
                    }
                }
                .padding(.horizontal, YabaMetrics.Spacing.sheetGutter)
                .padding(.bottom, 10)

                if isExplicitMapPickMode {
                    mapPickConfirmBar(isArabic: isArabic)
                } else {
                    YabaSheetContainer(topCornerRadius: YabaMetrics.Radius.journeySheet) {
                        ScrollView(showsIndicators: false) {
                            sheetBody(isArabic: isArabic)
                        }
                        .frame(maxHeight: step == .paymentAndPromo || step == .selectTier ? 420 : 350)
                    }
                }
            }

            // 4. RTL Slide-Over Drawer
            if showDrawer {
                drawerOverlay(isArabic: isArabic)
            }
        }
        .sheet(isPresented: $showActiveTripSheet) {
            ActiveTripPlaceholderView(trip: activeTrip)
                .environmentObject(sessionStore)
        }
        .onChange(of: locationManager.userCoordinate?.latitude) { _ in
            if let coord = locationManager.userCoordinate, step == .plan, !isMapDragging {
                mapCameraTarget = coord
                mapCameraZoom = 14.5
                mapCameraCommandId += 1
            }
        }
        .task {
            locationManager.requestPermissionAndStart()
            await sessionStore.placesSearchService.preload()
            if let existing = try? await sessionStore.apiClient.fetchActiveTripDetails() {
                activeTrip = existing
                showActiveTripSheet = true
            }
        }
    }

    // MARK: - Top Floating Controls

    @ViewBuilder
    private func topFloatingControls(isArabic: Bool) -> some View {
        HStack {
            Button {
                withAnimation(.easeInOut(duration: 0.22)) {
                    showDrawer = true
                }
            } label: {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(palette.onSurface)
                    .frame(
                        width: YabaMetrics.Size.floatingMenuButton,
                        height: YabaMetrics.Size.floatingMenuButton
                    )
                    .background(Circle().fill(palette.surface.opacity(0.94)))
                    .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                    .shadow(color: .black.opacity(0.1), radius: 6, y: 3)
            }

            Spacer()

            HStack(spacing: YabaMetrics.Spacing.sm) {
                if step != .plan {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            let prev = PassengerJourneyStep(rawValue: max(1, step.rawValue - 1)) ?? .plan
                            step = prev
                            if prev == .plan {
                                routeCoordinates = []
                            }
                        }
                    } label: {
                        Image(systemName: isArabic ? "arrow.forward" : "arrow.backward")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(palette.onSurface)
                            .frame(
                                width: YabaMetrics.Size.floatingBackButton,
                                height: YabaMetrics.Size.floatingBackButton
                            )
                            .background(Circle().fill(palette.surface.opacity(0.94)))
                            .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                            .shadow(color: .black.opacity(0.1), radius: 6, y: 3)
                    }
                }

                HStack(spacing: 6) {
                    Image(systemName: "wallet.pass.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(YabaColors.turquoise)
                    Text("\(walletBalanceIqd) د.ع")
                        .font(YabaTypography.labelLarge)
                        .fontWeight(.heavy)
                        .foregroundColor(palette.onSurface)
                        .yabaTabularNumerals()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Capsule().fill(palette.surface.opacity(0.94)))
                .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                .shadow(color: .black.opacity(0.1), radius: 6, y: 3)
            }
        }
        .padding(.horizontal, YabaMetrics.Spacing.sheetGutter)
        .padding(.top, 10)
    }

    @ViewBuilder
    private func mapPickConfirmBar(isArabic: Bool) -> some View {
        YabaSheetContainer(topCornerRadius: YabaMetrics.Radius.sheet) {
            VStack(alignment: .leading, spacing: YabaMetrics.Spacing.md) {
                Text(
                    pickTarget == .pickup
                        ? (isArabic ? "تحديد نقطة الانطلاق على الخريطة" : "Pin pickup on map")
                        : (isArabic ? "تحديد الوجهة على الخريطة" : "Pin dropoff on map")
                )
                .font(YabaTypography.titleMedium)
                .fontWeight(.heavy)
                .foregroundColor(palette.onSurface)

                Text(pickTarget == .pickup ? pickupPoint.addressAr : dropoffPoint.addressAr)
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)

                HStack(spacing: YabaMetrics.Spacing.sm) {
                    Button {
                        isExplicitMapPickMode = false
                        pickTarget = .pickup
                    } label: {
                        Text(isArabic ? "إلغاء" : "Cancel")
                            .font(YabaTypography.titleSmall)
                            .fontWeight(.bold)
                            .foregroundColor(palette.onSurface)
                            .frame(maxWidth: 110)
                            .frame(height: YabaMetrics.Height.primaryButton)
                            .background(
                                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                    .stroke(palette.outline, lineWidth: 1)
                            )
                    }

                    YabaPrimaryButton(isArabic ? "تثبيت النقطة" : "Confirm pin") {
                        isExplicitMapPickMode = false
                        pickTarget = .pickup
                    }
                }
            }
        }
    }

    // MARK: - Sheet Body Steps

    @ViewBuilder
    private func sheetBody(isArabic: Bool) -> some View {
        switch step {
        case .plan:
            planRouteStepCard(isArabic: isArabic)
        case .confirmRoute:
            confirmRouteStepCard(isArabic: isArabic)
        case .selectTier:
            selectTierStepCard(isArabic: isArabic)
        case .paymentAndPromo:
            paymentPromoStepCard(isArabic: isArabic)
        }
    }

    // Step 1: `PlanRouteStepCard` + `BaghdadPlacesSearchService`
    @ViewBuilder
    private func planRouteStepCard(isArabic: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(isArabic ? "خطط لرحلتك" : "Plan your ride")
                    .font(YabaTypography.titleMedium)
                    .fontWeight(.heavy)
                    .foregroundColor(palette.onSurface)

                Spacer()

                HStack(spacing: 6) {
                    Menu {
                        ForEach(["الآن", "بعد 15 دقيقة", "بعد 30 دقيقة", "بعد ساعة"], id: \.self) { opt in
                            Button(opt) { scheduleLabel = opt }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "clock.fill")
                                .font(.system(size: 12))
                                .foregroundColor(palette.accentText)
                            Text(scheduleLabel)
                                .font(YabaTypography.labelSmall)
                                .fontWeight(.bold)
                                .foregroundColor(palette.onSurface)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(palette.surfaceVariant))
                        .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                    }

                    Button {
                        extraStopLabel = extraStopLabel == nil ? "توقف: شارع فلسطين" : nil
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 11, weight: .bold))
                            Text(isArabic ? "+ إضافة توقف" : "+ Add stop")
                                .font(YabaTypography.labelSmall)
                                .fontWeight(.bold)
                        }
                        .foregroundColor(palette.accentText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(palette.accentBg))
                    }
                }
            }

            // Search Pill (`إلى أين؟` + `خريطة`)
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(palette.accentText)

                TextField(
                    isArabic ? "إلى أين؟ (ابحث في بغداد)" : "Where to? (Baghdad)",
                    text: $whereToQuery
                )
                .font(YabaTypography.bodyLarge)
                .foregroundColor(palette.onSurface)
                .onChange(of: whereToQuery) { newQuery in
                    Task { await performPlaceSearch(query: newQuery) }
                }

                if !whereToQuery.isEmpty {
                    Button {
                        whereToQuery = ""
                        searchResults = []
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(palette.onSurfaceVariant)
                    }
                }

                Divider()
                    .frame(height: 24)

                Button {
                    pickTarget = .dropoff
                    isExplicitMapPickMode = true
                    focusMap(on: dropoffPoint.coordinate, zoom: 15.0)
                } label: {
                    Text(isArabic ? "خريطة" : "Map")
                        .font(YabaTypography.labelMedium)
                        .fontWeight(.bold)
                        .foregroundColor(palette.accentText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(palette.surface))
                        .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: YabaMetrics.Height.searchPill)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.pill, style: .continuous)
                    .fill(palette.subtleBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.pill, style: .continuous)
                    .stroke(palette.outline, lineWidth: 1)
            )

            // Instant Local + Server Search Results (`baghdad_places.tsv.gz`)
            if !searchResults.isEmpty {
                VStack(spacing: 0) {
                    ForEach(searchResults.prefix(5)) { place in
                        Button {
                            selectPlaceResult(place)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "mappin.circle.fill")
                                    .foregroundColor(palette.primary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(place.nameAr)
                                        .font(YabaTypography.bodySmall)
                                        .fontWeight(.bold)
                                        .foregroundColor(palette.onSurface)
                                    if !place.secondaryText.isEmpty {
                                        Text(place.secondaryText)
                                            .font(YabaTypography.labelSmall)
                                            .foregroundColor(palette.onSurfaceVariant)
                                            .lineLimit(1)
                                    }
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                        }
                        Divider()
                    }
                }
                .background(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                        .fill(palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                        .stroke(palette.outline, lineWidth: 1)
                )
            }

            // RTL Vertical Route Connector (Tap Pickup or Dropoff to edit on map)
            HStack(spacing: 10) {
                VStack(spacing: 3) {
                    YabaPlaceDot(isPickup: true)
                    Rectangle()
                        .fill(palette.outline)
                        .frame(width: 2, height: extraStopLabel == nil ? 18 : 34)
                    YabaPlaceDot(isPickup: false)
                }

                VStack(alignment: .leading, spacing: 7) {
                    Button {
                        pickTarget = .pickup
                        isExplicitMapPickMode = true
                        focusMap(on: pickupPoint.coordinate, zoom: 15.0)
                    } label: {
                        Text(pickupPoint.addressAr)
                            .font(YabaTypography.bodyMedium)
                            .fontWeight(.bold)
                            .foregroundColor(palette.onSurface)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if let extraStopLabel {
                        Divider()
                        Text(extraStopLabel)
                            .font(YabaTypography.bodySmall)
                            .fontWeight(.bold)
                            .foregroundColor(palette.accentText)
                            .lineLimit(1)
                    }

                    Divider()

                    Button {
                        pickTarget = .dropoff
                        isExplicitMapPickMode = true
                        focusMap(on: dropoffPoint.coordinate, zoom: 15.0)
                    } label: {
                        Text(dropoffPoint.addressAr)
                            .font(YabaTypography.bodyMedium)
                            .fontWeight(.bold)
                            .foregroundColor(palette.onSurface)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(YabaMetrics.Spacing.md)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                    .fill(palette.surfaceVariant)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                    .stroke(palette.outline, lineWidth: 1)
            )

            // Baghdad Quick Shortcuts
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: YabaMetrics.Spacing.sm) {
                    ForEach(defaultBaghdadShortcuts, id: \.ar) { item in
                        Button {
                            let point = LatLngPoint(
                                lat: item.lat,
                                lng: item.lng,
                                addressAr: item.ar,
                                addressEn: item.en
                            )
                            dropoffPoint = point
                            focusMap(on: point.coordinate, zoom: 15.0)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "mappin.and.ellipse")
                                    .font(.system(size: 12))
                                    .foregroundColor(palette.primary)
                                Text(item.ar.components(separatedBy: " - ").first ?? item.ar)
                                    .font(YabaTypography.labelMedium)
                                    .fontWeight(.bold)
                                    .foregroundColor(palette.onSurface)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(palette.surface))
                            .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                        }
                    }
                }
            }

            if let bookingError {
                Text(bookingError)
                    .font(YabaTypography.bodySmall)
                    .fontWeight(.bold)
                    .foregroundColor(YabaColors.dangerRed)
            }

            YabaPrimaryButton(
                activeTrip == nil
                    ? (isArabic ? "حساب المسار والمسافة" : "Calculate route")
                    : (isArabic ? "عرض الرحلة النشطة" : "View Active Trip"),
                isLoading: isCalculating
            ) {
                if activeTrip != nil {
                    showActiveTripSheet = true
                } else {
                    Task { await calculateRouteAndQuote(isArabic: isArabic) }
                }
            }
        }
    }

    // Step 2: `ConfirmRouteStepCard`
    @ViewBuilder
    private func confirmRouteStepCard(isArabic: Bool) -> some View {
        let fallbackMeters = GeoMath.distanceMeters(from: pickupPoint, to: dropoffPoint)
        let km = String(format: "%.1f", (routePayload?.distanceMeters ?? fallbackMeters) / 1000.0)
        let mins = max(1, Int((routePayload?.durationSeconds ?? max(300, fallbackMeters / 7.5)) / 60.0))

        VStack(alignment: .leading, spacing: YabaMetrics.Spacing.md) {
            Text(isArabic ? "تأكيد المسار والمسافة" : "Confirm route & distance")
                .font(YabaTypography.titleMedium)
                .fontWeight(.heavy)
                .foregroundColor(palette.onSurface)

            HStack(spacing: 10) {
                Image(systemName: "car.2.fill")
                    .foregroundColor(YabaColors.successGreen)
                    .font(.system(size: 20))

                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        isArabic
                            ? "حركة مرور طبيعية • \(pickupPoint.addressAr) ← \(dropoffPoint.addressAr)"
                            : "Normal traffic • \(pickupPoint.addressEn) -> \(dropoffPoint.addressEn)"
                    )
                    .font(YabaTypography.labelMedium)
                    .fontWeight(.bold)
                    .foregroundColor(palette.onSurface)
                    .lineLimit(1)

                    Text(isArabic ? "\(km) كم • حوالي \(mins) دقيقة" : "\(km) km • approx. \(mins) min")
                        .font(YabaTypography.bodySmall)
                        .fontWeight(.heavy)
                        .foregroundColor(palette.accentText)
                        .yabaTabularNumerals()
                }
                Spacer()
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                    .fill(palette.accentBg)
            )

            HStack(spacing: 10) {
                Button {
                    routeCoordinates = []
                    step = .plan
                } label: {
                    Text(isArabic ? "تعديل المسار" : "Edit")
                        .font(YabaTypography.titleSmall)
                        .fontWeight(.bold)
                        .foregroundColor(palette.onSurface)
                        .frame(maxWidth: .infinity)
                        .frame(height: YabaMetrics.Height.secondaryButton)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                                .stroke(palette.outline, lineWidth: 1)
                        )
                }
                .frame(maxWidth: 130)

                YabaPrimaryButton(isArabic ? "تأكيد المسار والمتابعة" : "Confirm & continue") {
                    step = .selectTier
                }
            }
        }
    }

    // Step 3: `SelectTierStepCard`
    @ViewBuilder
    private func selectTierStepCard(isArabic: Bool) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(isArabic ? "اختر الكروة والفئة" : "Choose fare & tier")
                .font(YabaTypography.titleMedium)
                .fontWeight(.heavy)
                .foregroundColor(palette.onSurface)

            ForEach(availableTiers) { tier in
                let selected = tier.id == selectedTierCode
                Button {
                    selectedTierCode = tier.id
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "car.side.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(selected ? YabaColors.pureWhite : palette.onSurface)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(isArabic ? tier.titleAr : tier.titleEn)
                                    .font(YabaTypography.titleSmall)
                                    .fontWeight(.heavy)
                                    .foregroundColor(selected ? YabaColors.pureWhite : palette.onSurface)

                                if tier.isPopular {
                                    Text(isArabic ? "الأكثر طلباً" : "Popular")
                                        .font(YabaTypography.labelSmall)
                                        .fontWeight(.bold)
                                        .foregroundColor(selected ? YabaColors.pureWhite : palette.accentText)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(
                                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.microBadge)
                                                .fill(selected ? YabaColors.pureWhite.opacity(0.22) : palette.accentBg)
                                        )
                                }
                            }

                            Text(isArabic ? tier.subtitleAr : tier.subtitleEn)
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(selected ? YabaColors.pureWhite.opacity(0.9) : palette.onSurfaceVariant)
                        }

                        Spacer()

                        Text("\(tier.fareIqd) د.ع")
                            .font(YabaTypography.titleSmall)
                            .fontWeight(.heavy)
                            .foregroundColor(selected ? YabaColors.pureWhite : palette.onSurface)
                            .yabaTabularNumerals()
                    }
                    .padding(YabaMetrics.Spacing.md)
                    .background(
                        Group {
                            if selected {
                                LinearGradient(
                                    colors: [YabaColors.turquoiseBright, YabaColors.turquoiseDeep],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            } else {
                                palette.surfaceVariant
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: YabaMetrics.Radius.tile, style: .continuous))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.tile, style: .continuous)
                            .stroke(selected ? YabaColors.turquoiseDeep : palette.outline, lineWidth: 1)
                    )
                    .scaleEffect(selected ? 1.02 : 1.0)
                    .animation(.spring(response: 0.25, dampingFraction: 0.75), value: selected)
                }
                .buttonStyle(.plain)
            }

            Text(isArabic ? "الكروة الأساسية: 3,500 د.ع + 250 د.ع لكل كم" : "Base fare: 3,500 IQD + 250 IQD/km")
                .font(YabaTypography.labelSmall)
                .fontWeight(.bold)
                .foregroundColor(palette.accentText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard).fill(palette.accentBg))

            YabaPrimaryButton(isArabic ? "تأكيد فئة الرحلة" : "Confirm ride tier") {
                step = .paymentAndPromo
            }
        }
    }

    // Step 4: `PaymentPromoStepCard`
    @ViewBuilder
    private func paymentPromoStepCard(isArabic: Bool) -> some View {
        let finalTotal = max(1000, selectedTierFareIqd - promoDiscountIqd)

        VStack(alignment: .leading, spacing: 8) {
            Text(isArabic ? "طريقة الدفع والخصم" : "Payment & discount")
                .font(YabaTypography.titleMedium)
                .fontWeight(.heavy)
                .foregroundColor(palette.onSurface)

            ForEach(PassengerPaymentOption.allCases) { option in
                let selected = option == selectedPayment
                Button {
                    selectedPayment = option
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: option.systemIcon)
                            .foregroundColor(palette.accentText)
                            .frame(width: 22)
                        Text(option.title(isArabic: isArabic))
                            .font(YabaTypography.labelLarge)
                            .fontWeight(.bold)
                            .foregroundColor(palette.onSurface)
                        Spacer()
                        Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                            .foregroundColor(selected ? palette.primary : palette.onSurfaceVariant)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                            .fill(selected ? palette.accentBg : palette.surfaceVariant)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                            .stroke(selected ? palette.primary : palette.outline, lineWidth: selected ? 1.5 : 1)
                    )
                }
                .buttonStyle(.plain)
            }

            HStack(spacing: 8) {
                YabaTextField(
                    title: "",
                    placeholder: isArabic ? "أدخل الرمز (YABA20)" : "Promo code (YABA20)",
                    text: $promoInput,
                    systemImage: "tag.fill",
                    cornerRadius: YabaMetrics.Radius.input
                )

                Button {
                    let clean = promoInput.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                    if clean == "YABA20" {
                        promoDiscountIqd = 1000
                        promoError = nil
                    } else if clean.isEmpty {
                        promoDiscountIqd = 0
                        promoError = nil
                    } else {
                        promoError = isArabic ? "رمز غير صالح (جرب YABA20)" : "Invalid code (try YABA20)"
                    }
                } label: {
                    Text(isArabic ? "تطبيق" : "Apply")
                        .font(YabaTypography.labelLarge)
                        .fontWeight(.bold)
                        .foregroundColor(YabaColors.pureWhite)
                        .padding(.horizontal, 16)
                        .frame(height: YabaMetrics.Height.compactButton)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                                .fill(YabaColors.darkCharcoal)
                        )
                }
            }

            if let promoError {
                Text(promoError)
                    .font(YabaTypography.labelSmall)
                    .fontWeight(.bold)
                    .foregroundColor(YabaColors.dangerRed)
            }

            VStack(spacing: 4) {
                HStack {
                    Text(isArabic ? "الكروة" : "Fare")
                        .font(YabaTypography.labelMedium)
                    Spacer()
                    Text("\(selectedTierFareIqd) د.ع")
                        .font(YabaTypography.labelMedium)
                        .fontWeight(.bold)
                        .yabaTabularNumerals()
                }
                if promoDiscountIqd > 0 {
                    HStack {
                        Text(isArabic ? "الخصم" : "Discount")
                            .font(YabaTypography.labelMedium)
                            .foregroundColor(YabaColors.successGreen)
                        Spacer()
                        Text("-\(promoDiscountIqd) د.ع")
                            .font(YabaTypography.labelMedium)
                            .fontWeight(.bold)
                            .foregroundColor(YabaColors.successGreen)
                            .yabaTabularNumerals()
                    }
                }
                Divider()
                HStack {
                    Text(isArabic ? "المجموع" : "Total")
                        .font(YabaTypography.titleSmall)
                        .fontWeight(.heavy)
                    Spacer()
                    Text("\(finalTotal) د.ع")
                        .font(YabaTypography.titleSmall)
                        .fontWeight(.heavy)
                        .foregroundColor(palette.accentText)
                        .yabaTabularNumerals()
                }
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(palette.accentBg))

            if let bookingError {
                Text(bookingError)
                    .font(YabaTypography.bodySmall)
                    .fontWeight(.bold)
                    .foregroundColor(YabaColors.dangerRed)
            }

            YabaPrimaryButton(
                isArabic ? "تأكيد الطلب وحجز الرحلة" : "Confirm & book ride",
                trailingText: "\(finalTotal) د.ع",
                isLoading: isCalculating
            ) {
                Task { await bookRide(isArabic: isArabic) }
            }
        }
    }

    // MARK: - RTL Drawer

    @ViewBuilder
    private func drawerOverlay(isArabic: Bool) -> some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.35)
                .ignoresSafeArea()
                .onTapGesture {
                    withAnimation(.easeInOut(duration: 0.2)) { showDrawer = false }
                }

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(YabaColors.pureWhite.opacity(0.22))
                            .frame(width: 48, height: 48)
                            .overlay(
                                Image(systemName: "person.fill")
                                    .foregroundColor(YabaColors.pureWhite)
                            )

                        VStack(alignment: .leading, spacing: 4) {
                            Text(
                                sessionStore.currentSession?.fullName.isEmpty == false
                                    ? (sessionStore.currentSession?.fullName ?? "")
                                    : (isArabic ? "مسافر تكسي يابا" : "Taxi Yaba Rider")
                            )
                            .font(YabaTypography.titleMedium)
                            .fontWeight(.heavy)
                            .foregroundColor(YabaColors.pureWhite)

                            Text("\(walletBalanceIqd) د.ع")
                                .font(YabaTypography.labelSmall)
                                .fontWeight(.heavy)
                                .foregroundColor(YabaColors.pureWhite)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(YabaColors.pureWhite.opacity(0.22)))
                                .yabaTabularNumerals()
                        }
                    }
                }
                .padding(YabaMetrics.Spacing.xl)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    LinearGradient(
                        colors: [YabaColors.turquoiseBright, YabaColors.turquoiseDeep],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

                drawerMenuItem(icon: "clock.arrow.circlepath", title: isArabic ? "رحلاتي" : "My Trips")
                drawerMenuItem(icon: "wallet.pass.fill", title: isArabic ? "المحفظة وطرق الدفع" : "Wallet & Payment")
                drawerMenuItem(icon: "tag.fill", title: isArabic ? "الخصومات والعروض" : "Promos & Offers")
                drawerMenuItem(icon: "bookmark.fill", title: isArabic ? "الأماكن المحفوظة" : "Saved Places")

                Spacer()
                Divider()

                Button {
                    showDrawer = false
                    Task { await sessionStore.signOut() }
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .foregroundColor(YabaColors.dangerRed)
                        Text(isArabic ? "تسجيل الخروج" : "Sign out")
                            .font(YabaTypography.titleSmall)
                            .fontWeight(.bold)
                            .foregroundColor(YabaColors.dangerRed)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(width: YabaMetrics.Size.drawerWidth)
            .frame(maxHeight: .infinity)
            .background(palette.surface.ignoresSafeArea())
        }
    }

    @ViewBuilder
    private func drawerMenuItem(icon: String, title: String) -> some View {
        Button {
            showDrawer = false
        } label: {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .foregroundColor(palette.accentText)
                    .frame(width: 22)
                Text(title)
                    .font(YabaTypography.titleSmall)
                    .fontWeight(.bold)
                    .foregroundColor(palette.onSurface)
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Map & Place Search Actions

    private func focusMap(on coordinate: CLLocationCoordinate2D, zoom: Double = 15.0) {
        mapCameraTarget = coordinate
        mapCameraZoom = zoom
        mapCameraCommandId += 1
    }

    private func recenterToUserOrBaghdad() {
        let target = locationManager.userCoordinate ?? GeoMath.baghdadCenter.coordinate
        focusMap(on: target, zoom: 15.0)
    }

    private func handleMapCameraIdle(center: CLLocationCoordinate2D, isArabic: Bool) {
        guard (step == .plan && activeTrip == nil) || isExplicitMapPickMode else { return }
        let coordsLabel = String(format: "%.5f, %.5f", center.latitude, center.longitude)
        if pickTarget == .pickup {
            pickupPoint = LatLngPoint(
                lat: center.latitude,
                lng: center.longitude,
                addressAr: isArabic ? "نقطة الانطلاق (\(coordsLabel))" : "Pickup (\(coordsLabel))",
                addressEn: "Pickup (\(coordsLabel))"
            )
        } else {
            dropoffPoint = LatLngPoint(
                lat: center.latitude,
                lng: center.longitude,
                addressAr: isArabic ? "الوجهة (\(coordsLabel))" : "Dropoff (\(coordsLabel))",
                addressEn: "Dropoff (\(coordsLabel))"
            )
        }
    }

    private func selectPlaceResult(_ place: BaghdadPlaceResult) {
        let point = place.toLatLngPoint()
        if pickTarget == .pickup && isExplicitMapPickMode {
            pickupPoint = point
        } else {
            dropoffPoint = point
        }
        whereToQuery = ""
        searchResults = []
        focusMap(on: point.coordinate, zoom: 15.5)
    }

    private func performPlaceSearch(query: String) async {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            searchResults = []
            return
        }

        let local = await sessionStore.placesSearchService.search(
            query: trimmed,
            cityId: 1,
            biasLat: pickupPoint.lat,
            biasLng: pickupPoint.lng,
            limit: 8
        )
        searchResults = local

        // Opportunistically merge server search_places when online
        if let remote = try? await sessionStore.apiClient.searchPlaces(
            SearchPlacesRequest(
                query: trimmed,
                latitude: pickupPoint.lat,
                longitude: pickupPoint.lng,
                limit: 6
            )
        ), !remote.isEmpty {
            let remoteMapped = remote.map { s in
                BaghdadPlaceResult(
                    id: s.id,
                    nameAr: s.nameAr,
                    nameEn: s.nameEn,
                    secondaryText: [s.areaAr, s.districtNameAr, s.governorateNameAr]
                        .compactMap { $0 }
                        .filter { !$0.isEmpty && $0 != s.nameAr }
                        .joined(separator: " · "),
                    category: s.category,
                    latitude: s.latitude,
                    longitude: s.longitude,
                    governorateCode: s.governorateCode,
                    governorateNameAr: s.governorateNameAr,
                    serviceAvailable: s.serviceAvailable
                )
            }
            var seenIds = Set(local.map(\.id))
            let merged = local + remoteMapped.filter { seenIds.insert($0.id).inserted }
            searchResults = Array(merged.prefix(8))
        }
    }

    private func calculateRouteAndQuote(isArabic: Bool) async {
        bookingError = nil
        isCalculating = true
        defer { isCalculating = false }

        do {
            async let routeCall = sessionStore.apiClient.fetchPassengerRoute(
                request: PassengerRouteRequest(pickup: pickupPoint, dropoff: dropoffPoint)
            )
            async let quoteCall = sessionStore.apiClient.fetchFareQuote(
                request: QuoteFareRequest(pickup: pickupPoint, dropoff: dropoffPoint)
            )
            let fetchedRoute = try await routeCall
            routePayload = fetchedRoute
            fareQuote = try await quoteCall

            if let geoCoords = fetchedRoute?.geometry?.coordinates, geoCoords.count >= 2 {
                routeCoordinates = geoCoords.compactMap { pair in
                    guard pair.count >= 2 else { return nil }
                    return CLLocationCoordinate2D(latitude: pair[1], longitude: pair[0])
                }
            } else {
                routeCoordinates = [pickupPoint.coordinate, dropoffPoint.coordinate]
            }
            step = .confirmRoute
        } catch let apiError as ApiError {
            bookingError = apiError.localizedMessage(isArabic: isArabic)
        } catch {
            routeCoordinates = [pickupPoint.coordinate, dropoffPoint.coordinate]
            step = .confirmRoute
        }
    }

    private func bookRide(isArabic: Bool) async {
        bookingError = nil
        guard let quoteId = fareQuote?.id, !quoteId.isEmpty else {
            showActiveTripSheet = true
            return
        }

        isCalculating = true
        defer { isCalculating = false }

        do {
            let created = try await sessionStore.apiClient.requestTrip(
                RequestTripPayload(
                    fareQuoteId: quoteId,
                    vehicleClass: selectedTierCode,
                    promoCode: promoInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : promoInput
                )
            )
            activeTrip = created
            showActiveTripSheet = true
        } catch let apiError as ApiError {
            bookingError = apiError.localizedMessage(isArabic: isArabic)
        } catch {
            bookingError = ApiError.networkUnavailable.localizedMessage(isArabic: isArabic)
        }
    }
}
