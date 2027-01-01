import CoreLocation
import SwiftUI
import YabaCore

enum PlacePickTarget {
    case pickup
    case dropoff
    case secondStop

    func title(for language: YabaAppLanguage) -> String {
        switch self {
        case .pickup: return language.tr("اختر نقطة الانطلاق", "Select pickup point")
        case .dropoff: return language.tr("إلى أين تذهب؟", "Where to?")
        case .secondStop: return language.tr("اختر الوجهة الثانية", "Select second stop")
        }
    }
}

/// 1:1 SwiftUI parity with Android `PlaceSearchPanel.kt`.
struct PlaceSearchPanelView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let target: PlacePickTarget
    @Binding var tripMode: TripBookingMode
    let cityId: Int
    let biasCoordinate: CLLocationCoordinate2D
    let userCoordinate: CLLocationCoordinate2D?
    let savedPlaces: [SavedPlaceItem]
    let recentDestinations: [RecentDestinationItem]
    let isCoordinateAllowed: ((Double, Double) -> (allowed: Bool, governorateNameAr: String?))?
    let searchGovernorateCode: String
    let avoidSameCoordinate: CLLocationCoordinate2D?
    let pinnedPickupLabel: String?
    let onEditPickup: (() -> Void)?
    let onSelectPoint: (LatLngPoint) -> Void
    let onPickOnMap: (() -> Void)?

    init(
        target: PlacePickTarget,
        tripMode: Binding<TripBookingMode>,
        cityId: Int,
        biasCoordinate: CLLocationCoordinate2D,
        userCoordinate: CLLocationCoordinate2D?,
        savedPlaces: [SavedPlaceItem],
        recentDestinations: [RecentDestinationItem],
        isCoordinateAllowed: ((Double, Double) -> (allowed: Bool, governorateNameAr: String?))? = nil,
        searchGovernorateCode: String = "baghdad",
        avoidSameCoordinate: CLLocationCoordinate2D? = nil,
        pinnedPickupLabel: String? = nil,
        onEditPickup: (() -> Void)? = nil,
        onSelectPoint: @escaping (LatLngPoint) -> Void,
        onPickOnMap: (() -> Void)? = nil
    ) {
        self.target = target
        self._tripMode = tripMode
        self.cityId = cityId
        self.biasCoordinate = biasCoordinate
        self.userCoordinate = userCoordinate
        self.savedPlaces = savedPlaces
        self.recentDestinations = recentDestinations
        self.isCoordinateAllowed = isCoordinateAllowed
        self.searchGovernorateCode = searchGovernorateCode
        self.avoidSameCoordinate = avoidSameCoordinate
        self.pinnedPickupLabel = pinnedPickupLabel
        self.onEditPickup = onEditPickup
        self.onSelectPoint = onSelectPoint
        self.onPickOnMap = onPickOnMap
    }

    @State private var query: String = ""
    @State private var localResults: [BaghdadPlaceResult] = []
    @State private var remoteResults: [PlaceSuggestion] = []
    @State private var isSearchingRemote = false
    @State private var searchRequestID = UUID()
    @State private var coverageWarning: String?
    @State private var showMissingPlaceDialog = false
    @FocusState private var isQueryFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 10) {
                    if target != .pickup {
                        HStack(spacing: 8) {
                            modeChip(mode: .oneWay, title: language.tr("ذهاب فقط", "One-way"))
                            modeChip(mode: .twoStops, title: language.tr("وجهتين", "Two stops"))
                            modeChip(mode: .roundTrip, title: language.tr("ذهاب وإياب", "Round trip"))
                        }
                    }

                    // Pinned Pickup Reference Chip (`PlaceSearchPanel.kt`) when choosing destination
                    if target == .dropoff, let pinnedPickupLabel, !pinnedPickupLabel.isEmpty {
                        HStack(spacing: 8) {
                            YabaPlaceDot(isPickup: true, size: 8)
                            Text("\(language.tr("من:", "From:")) \(pinnedPickupLabel)")
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(palette.onSurface)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            if let onEditPickup {
                                Button {
                                    dismiss()
                                    onEditPickup()
                                } label: {
                                    Text(language.tr("تغيير", "Change"))
                                        .font(YabaTypography.labelSmallExtraBold)
                                        .foregroundColor(YabaColors.baghdadGreen)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(palette.subtleBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(palette.outline, lineWidth: 1)
                        )
                    }

                    // Elevated White 20pt Search Input Card (`PlaceSearchPanel.kt`)
                    HStack(spacing: 10) {
                        YabaPlaceDot(isPickup: target == .pickup)
                            .padding(.leading, 4)

                        TextField(
                            language.tr(
                                "اكتب اسم المنطقة، الشارع، أو معلم...",
                                "Search area, street, or landmark..."
                            ),
                            text: $query
                        )
                        .focused($isQueryFocused)
                        .font(YabaTypography.bodyLargeMedium)
                        .foregroundColor(palette.onSurface)
                        .submitLabel(.search)

                        if !query.isEmpty {
                            Button {
                                query = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundColor(palette.onSurfaceVariant)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(palette.accentText)
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(height: 54)
                    .yabaGlassCard(cornerRadius: YabaMetrics.Radius.searchCard, tintOpacity: palette.isDark ? 0.85 : 0.94)
                    .overlay(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.searchCard, style: .continuous)
                            .stroke(isQueryFocused ? palette.accentBorder : palette.accentBorder.opacity(0.30), lineWidth: isQueryFocused ? 1.6 : 1.0)
                    )

                    HStack(spacing: 8) {
                        Button {
                            isQueryFocused = true
                        } label: {
                            Label(
                                language.tr("البحث النصي", "Text search"),
                                systemImage: "magnifyingglass"
                            )
                            .font(YabaTypography.labelMediumExtraBold)
                            .foregroundColor(YabaColors.pureWhite)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Capsule().fill(YabaColors.baghdadGreen))
                        }
                        .buttonStyle(.plain)

                        if let onPickOnMap {
                            Button {
                                dismiss()
                                onPickOnMap()
                            } label: {
                                Label(
                                    language.tr("دبوس الخريطة", "Map pin"),
                                    systemImage: "mappin.and.ellipse"
                                )
                                .font(YabaTypography.labelMediumExtraBold)
                                .foregroundColor(YabaColors.baghdadGreenDeep)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(Capsule().fill(YabaColors.sandBeige))
                                .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }

                        if let userCoord = userCoordinate, target == .pickup {
                            Button {
                                let point = LatLngPoint(
                                    lat: userCoord.latitude,
                                    lng: userCoord.longitude,
                                    addressAr: "موقعي الحالي",
                                    addressEn: "Current location"
                                )
                                selectPointIfAllowed(point, govHint: nil)
                            } label: {
                                Image(systemName: "location.fill")
                                    .font(.system(size: 15, weight: .bold))
                                    .foregroundColor(palette.accentText)
                                    .frame(width: 40, height: 36)
                                    .background(Capsule().fill(palette.accentBg))
                                    .overlay(Capsule().stroke(palette.accentBorder.opacity(0.30), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(language.tr("استخدم موقعي الحالي", "Use my location"))
                        }
                    }

                    if !savedPlaces.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(savedPlaces) { place in
                                    Button {
                                        selectPointIfAllowed(
                                            LatLngPoint(
                                                lat: place.latitude,
                                                lng: place.longitude,
                                                addressAr: place.address.isEmpty ? place.label : place.address,
                                                addressEn: place.address.isEmpty ? place.label : place.address
                                            ),
                                            govHint: nil
                                        )
                                    } label: {
                                        HStack(spacing: 5) {
                                            Image(systemName: iconForSavedKind(place.category))
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundColor(YabaColors.baghdadGreen)
                                            Text(place.label)
                                                .font(YabaTypography.labelMediumBold)
                                                .foregroundColor(palette.onSurface)
                                                .lineLimit(1)
                                        }
                                        .padding(.horizontal, 11)
                                        .padding(.vertical, 6)
                                        .background(Capsule().fill(palette.accentBg))
                                        .overlay(Capsule().stroke(palette.accentBorder.opacity(0.28), lineWidth: 1))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }

                    if let coverageWarning {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(YabaColors.warningAmber)
                            Text(coverageWarning)
                                .font(YabaTypography.bodySmallBold)
                                .foregroundColor(palette.warnFg)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard, style: .continuous)
                                .fill(palette.warnBg)
                        )
                    }
                }
                .padding(.horizontal, YabaMetrics.Spacing.lg)
                .padding(.vertical, YabaMetrics.Spacing.md)
                .background(palette.surface)

                Divider()

                ScrollView {
                    LazyVStack(spacing: 0) {
                        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.count >= 2 {
                            searchResultsSection(trimmed: trimmed)
                        } else {
                            savedAndRecentSection()
                        }
                    }
                    .padding(.vertical, 8)
                }
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(target.title(for: language))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
            .onAppear {
                isQueryFocused = true
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
        .task(id: query) {
            await performHybridSearch()
        }
        .sheet(isPresented: $showMissingPlaceDialog) {
            SubmitMissingPlaceSheet(
                initialName: query,
                coordinate: biasCoordinate
            )
            .environmentObject(sessionStore)
        }
    }

    @ViewBuilder
    private func modeChip(mode: TripBookingMode, title: String) -> some View {
        let selected = tripMode == mode
        Button {
            tripMode = mode
        } label: {
            Text(title)
                .font(YabaTypography.labelMediumExtraBold)
                .foregroundColor(selected ? YabaColors.pureWhite : palette.onSurface)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    Capsule()
                        .fill(selected ? YabaColors.baghdadGreen : YabaColors.sandBeigeSoft)
                )
                .overlay(
                    Capsule()
                        .stroke(selected ? YabaColors.baghdadGreen : palette.outline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func searchResultsSection(trimmed: String) -> some View {
        let merged = mergedResults()
        if isSearchingRemote && merged.isEmpty {
            HStack(spacing: 10) {
                ProgressView()
                Text(language.tr("جارٍ البحث...", "Searching..."))
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)
            }
            .padding(24)
        } else if merged.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "mappin.slash")
                    .font(.system(size: 32))
                    .foregroundColor(palette.onSurfaceVariant)

                Text(
                    language.tr(
                        "لم نجد نتائج مطابقة لـ \"\(trimmed)\"",
                        "No places matched \"\(trimmed)\"",
                        "هیچ ئەنجامێک بۆ \"\(trimmed)\" نەدۆزرایەوە"
                    )
                )
                    .font(YabaTypography.titleSmall)
                    .foregroundColor(palette.onSurface)

                Button {
                    showMissingPlaceDialog = true
                } label: {
                    Label(
                        language.tr("اقترح إضافة هذا المكان", "Suggest missing place"),
                        systemImage: "plus.circle.fill"
                    )
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(palette.accentText)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(palette.accentBg))
                }
                .buttonStyle(.plain)
            }
            .padding(28)
        } else {
            ForEach(merged) { item in
                let coordCheck = isCoordinateAllowed?(item.latitude, item.longitude)
                let effectiveAvailable = item.serviceAvailable && (coordCheck?.allowed ?? true)
                let resolvedGovNameAr: String = {
                    if let name = coordCheck?.governorateNameAr, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return name
                    }
                    if !item.governorateNameAr.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return item.governorateNameAr
                    }
                    return "هذه المحافظة"
                }()
                Button {
                    guard effectiveAvailable else {
                        showOutsideAreaWarning(govNameAr: resolvedGovNameAr)
                        return
                    }
                    selectPointIfAllowed(item.toLatLngPoint(), govHint: resolvedGovNameAr)
                } label: {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(effectiveAvailable ? palette.accentBg : palette.warnBg)
                            .frame(width: 40, height: 40)
                            .overlay(
                                Image(systemName: effectiveAvailable ? "mappin.circle.fill" : "exclamationmark.triangle.fill")
                                    .foregroundColor(effectiveAvailable ? palette.primary : YabaColors.warningAmber)
                            )

                        VStack(alignment: .leading, spacing: 3) {
                            Text(item.nameAr.isEmpty ? (item.nameEn ?? "") : item.nameAr)
                                .font(YabaTypography.titleSmall)
                                .foregroundColor(palette.onSurface)
                                .lineLimit(1)

                            if !item.secondaryText.isEmpty {
                                Text(item.secondaryText)
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                                    .lineLimit(1)
                            }
                        }

                        Spacer()

                        if !effectiveAvailable {
                            Text(language.tr("خارج التغطية", "Outside area"))
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(YabaColors.lightWarnFg)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(YabaColors.softGoldSurface))
                        }
                    }
                    .padding(.horizontal, YabaMetrics.Spacing.lg)
                    .padding(.vertical, 12)
                    .background(palette.surface)
                }
                .buttonStyle(.plain)

                Divider()
                    .padding(.leading, 64)
            }
        }
    }

    @ViewBuilder
    private func savedAndRecentSection() -> some View {
        if !savedPlaces.isEmpty {
            sectionHeader(language.tr("الأماكن المحفوظة", "Saved places"))
            ForEach(savedPlaces) { place in
                Button {
                    selectPointIfAllowed(
                        LatLngPoint(
                            lat: place.latitude,
                            lng: place.longitude,
                            addressAr: place.address.isEmpty ? place.label : place.address,
                            addressEn: place.address.isEmpty ? place.label : place.address
                        ),
                        govHint: nil
                    )
                } label: {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(palette.accentBg)
                            .frame(width: 38, height: 38)
                            .overlay(
                                Image(systemName: iconForSavedKind(place.category))
                                    .foregroundColor(palette.primary)
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(place.label)
                                .font(YabaTypography.titleSmall)
                                .foregroundColor(palette.onSurface)
                            Text(place.address)
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(palette.onSurfaceVariant)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, YabaMetrics.Spacing.lg)
                    .padding(.vertical, 10)
                    .background(palette.surface)
                }
                .buttonStyle(.plain)
                Divider().padding(.leading, 62)
            }
        }

        if !recentDestinations.isEmpty {
            sectionHeader(language.tr("وجهاتك الأخيرة", "Recent destinations"))
            ForEach(recentDestinations) { recent in
                Button {
                    selectPointIfAllowed(
                        LatLngPoint(
                            lat: recent.dropoffLatitude,
                            lng: recent.dropoffLongitude,
                            addressAr: recent.dropoffAddress,
                            addressEn: recent.dropoffAddress
                        ),
                        govHint: nil
                    )
                } label: {
                    HStack(spacing: 12) {
                        Circle()
                            .fill(palette.surfaceVariant)
                            .frame(width: 38, height: 38)
                            .overlay(
                                Image(systemName: "clock.arrow.circlepath")
                                    .foregroundColor(palette.onSurfaceVariant)
                            )

                        Text(recent.dropoffAddress)
                            .font(YabaTypography.bodyMedium)
                            .foregroundColor(palette.onSurface)
                            .lineLimit(2)

                        Spacer()
                    }
                    .padding(.horizontal, YabaMetrics.Spacing.lg)
                    .padding(.vertical, 10)
                    .background(palette.surface)
                }
                .buttonStyle(.plain)
                Divider().padding(.leading, 62)
            }
        }

        if savedPlaces.isEmpty && recentDestinations.isEmpty {
            VStack(spacing: 8) {
                Image(systemName: "magnifyingglass.circle.fill")
                    .font(.system(size: 36))
                    .foregroundColor(YabaColors.turquoise.opacity(0.6))

                Text(language.tr("ابدأ بكتابة اسم المنطقة أو المعلم", "Type an area or landmark to search"))
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)
            }
            .padding(36)
        }
    }

    @ViewBuilder
    private func sectionHeader(_ text: String) -> some View {
        Text(text)
            .font(YabaTypography.labelLargeExtraBold)
            .foregroundColor(palette.onSurfaceVariant)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, YabaMetrics.Spacing.lg)
            .padding(.top, 14)
            .padding(.bottom, 6)
    }

    private func iconForSavedKind(_ kind: String) -> String {
        switch kind.lowercased() {
        case "home": return "house.fill"
        case "work": return "briefcase.fill"
        default: return "bookmark.fill"
        }
    }

    private func selectPointIfAllowed(_ point: LatLngPoint, govHint: String?) {
        if let check = isCoordinateAllowed?(point.lat, point.lng), !check.allowed {
            let govName = check.governorateNameAr
                ?? govHint
                ?? "هذه المحافظة"
            showOutsideAreaWarning(govNameAr: govName)
            return
        }
        if let avoid = avoidSameCoordinate,
           GeoMath.distanceMeters(lat1: point.lat, lng1: point.lng, lat2: avoid.latitude, lng2: avoid.longitude) < 50.0 {
            coverageWarning = language.tr(
                "نقطة الانطلاق والوجهة متطابقتان، يرجى اختيار وجهة مختلفة.",
                "Pickup and destination cannot be the same. Please choose a different location."
            )
            return
        }
        onSelectPoint(point)
        dismiss()
    }

    private func showOutsideAreaWarning(govNameAr: String) {
        coverageWarning = language.tr(
            "عذراً، خدمة تكسي يابا غير متوفرة حالياً في \(govNameAr).",
            "Sorry, Taxi Yaba service is not yet available in \(govNameAr).",
            "ببورە، خزمەتگوزاری تەکسی یابە لە ئێستادا لە \(govNameAr) بەردەست نییە."
        )
    }

    private func mergedResults() -> [BaghdadPlaceResult] {
        var out = localResults
        var seen = Set(localResults.map { $0.nameAr })
        for remote in remoteResults {
            if !seen.contains(remote.nameAr) {
                seen.insert(remote.nameAr)
                let secondary = [remote.areaAr, remote.districtNameAr, remote.governorateNameAr]
                    .compactMap { $0 }
                    .filter { !$0.isEmpty && $0 != remote.nameAr }
                    .joined(separator: " · ")
                out.append(
                    BaghdadPlaceResult(
                        id: remote.id,
                        nameAr: remote.nameAr,
                        nameEn: remote.nameEn,
                        secondaryText: secondary,
                        category: remote.category,
                        latitude: remote.latitude,
                        longitude: remote.longitude,
                        governorateCode: remote.governorateCode,
                        governorateNameAr: remote.governorateNameAr,
                        serviceAvailable: remote.serviceAvailable
                    )
                )
            }
        }
        return out
    }

    private func performHybridSearch() async {
        let requestID = UUID()
        searchRequestID = requestID
        coverageWarning = nil
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            localResults = []
            remoteResults = []
            isSearchingRemote = false
            return
        }

        let fetchedLocal = await sessionStore.placesSearchService.search(
            query: trimmed,
            cityId: cityId,
            biasLat: biasCoordinate.latitude,
            biasLng: biasCoordinate.longitude,
            limit: 15,
            includeAllIraq: true
        )
        guard !Task.isCancelled, searchRequestID == requestID else { return }
        localResults = fetchedLocal

        try? await Task.sleep(nanoseconds: 250_000_000)
        guard !Task.isCancelled, searchRequestID == requestID else { return }

        isSearchingRemote = true
        defer {
            if searchRequestID == requestID {
                isSearchingRemote = false
            }
        }

        let req = SearchPlacesRequest(
            query: trimmed,
            cityId: cityId,
            latitude: biasCoordinate.latitude,
            longitude: biasCoordinate.longitude,
            limit: 15
        )
        if let fetched = try? await sessionStore.apiClient.searchPlaces(req) {
            guard !Task.isCancelled, searchRequestID == requestID else { return }
            remoteResults = fetched
            if localResults.isEmpty && fetched.isEmpty {
                try? await sessionStore.apiClient.logSearchGap(query: trimmed, governorateCode: searchGovernorateCode)
            }
        }
    }
}

private struct SubmitMissingPlaceSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let initialName: String
    let coordinate: CLLocationCoordinate2D

    @State private var nameAr: String = ""
    @State private var areaAr: String = ""
    @State private var notes: String = ""
    @State private var isSubmitting = false
    @State private var statusMessage: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(
                        language.tr(
                            "ساعدنا نضيف المعالم والمناطق الناقصة في خرائط يابة:",
                            "Help us add missing landmarks and areas to YABA maps:"
                        )
                    )
                        .font(YabaTypography.bodyMedium)
                        .foregroundColor(palette.onSurfaceVariant)

                    YabaTextField(
                        title: language.tr("اسم المكان", "Place name"),
                        placeholder: language.tr("مثال: مجمع الواحة السكني", "e.g. Al Waha Complex"),
                        text: $nameAr
                    )
                    YabaTextField(
                        title: language.tr("المنطقة / الحي", "Area / District"),
                        placeholder: language.tr("مثال: زيونة", "e.g. Zayouna"),
                        text: $areaAr
                    )
                    YabaTextField(
                        title: language.tr("ملاحظات إضافية (اختياري)", "Additional notes (optional)"),
                        placeholder: language.tr("قرب تقاطع...", "Near intersection..."),
                        text: $notes
                    )

                    if let statusMessage {
                        Text(statusMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(palette.accentText)
                    }

                    YabaPrimaryButton(
                        language.tr("إرسال الاقتراح", "Submit suggestion"),
                        isLoading: isSubmitting,
                        isEnabled: nameAr.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2
                    ) {
                        Task { await submit() }
                    }
                }
                .padding(YabaMetrics.Spacing.xl)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("إضافة مكان مفقود", "Suggest missing place"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
            .onAppear {
                nameAr = initialName
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func submit() async {
        isSubmitting = true
        defer { isSubmitting = false }
        let req = SubmitMissingPlaceRequest(
            nameAr: nameAr,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            category: "landmark",
            areaAr: areaAr,
            notes: notes
        )
        do {
            try await sessionStore.apiClient.submitMissingPlace(req)
            statusMessage = language.tr(
                "تم استلام اقتراحك بنجاح، شكراً لمساهمتك!",
                "Thank you! Your place suggestion has been received."
            )
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            dismiss()
        } catch let apiError as ApiError {
            statusMessage = apiError.localizedMessage(for: language)
        } catch {
            statusMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }
}
