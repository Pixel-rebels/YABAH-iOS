import CoreLocation
import SwiftUI
import YabaCore

/// 1:1 SwiftUI parity with `DestinationChangeSheet.kt` («غيّر وجهتي» mid-trip destination change).
struct DestinationChangeSheetView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let trip: ActiveTripSummary
    let savedPlaces: [SavedPlaceItem]
    let recentDestinations: [RecentDestinationItem]
    let onChangeRequested: () async -> Void

    @State private var initData: DestinationChangeInitData?
    @State private var selectedMode: TripBookingMode = .oneWay
    @State private var returnToOriginalPickup: Bool = true
    @State private var newDropoff: LatLngPoint?
    @State private var secondStop: LatLngPoint?
    @State private var preview: DestinationChangePreview?
    @State private var isLoadingInit = true
    @State private var isPreviewing = false
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var searchTarget: PlacePickTarget?
    @State private var resolvedCityId: Int = 1

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if isLoadingInit {
                        ProgressView(language.tr("جارٍ تثبيت موقعك الحالي...", "Locking current location..."))
                            .frame(maxWidth: .infinity)
                            .padding(24)
                    } else {
                        // Anchor Lock Banner (`destination_change_anchor_banner`)
                        HStack(spacing: 10) {
                            Image(systemName: "mappin.and.ellipse")
                                .foregroundColor(YabaColors.baghdadGreenDeep)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(language.tr("ننطلق من هنا", "Start from here"))
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .foregroundColor(YabaColors.baghdadGreenDeep)
                                Text(initData?.anchor?.address ?? language.tr("نقطة الانطلاق المثبتة على المسار", "Locked anchor point"))
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurface)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                                .fill(YabaColors.turquoiseSoft)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                                .stroke(YabaColors.turquoise.opacity(0.45), lineWidth: 1)
                        )

                        // 1-Tap Return-to-Pickup Shortcut (`return_to_pickup_shortcut_button`)
                        if let originalPickup = initData?.originalPickup ?? Optional(trip.pickup) {
                            Button {
                                selectedMode = .oneWay
                                newDropoff = originalPickup
                                secondStop = nil
                                Task { await runPreview(isShortcut: true) }
                            } label: {
                                HStack {
                                    Image(systemName: "arrow.uturn.backward.circle.fill")
                                        .foregroundColor(YabaColors.softGoldDark)
                                    Text(language.tr("رجّعني لمكان الركوب", "Return me to original pickup"))
                                        .font(YabaTypography.titleSmallExtraBold)
                                        .foregroundColor(palette.onSurface)
                                    Spacer()
                                    Image(systemName: language.isRTL ? "chevron.left" : "chevron.right")
                                        .foregroundColor(palette.onSurfaceVariant)
                                }
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                                        .fill(YabaColors.softGoldSurface)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                                        .stroke(YabaColors.softGold, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        // 3 Mode Tabs (`ONE_WAY`, `TWO_STOPS`, `ROUND_TRIP`)
                        HStack(spacing: 8) {
                            modeTab(.oneWay, title: language.tr("وجهة وحدة", "One destination"))
                            modeTab(.twoStops, title: language.tr("وجهتين بالترتيب", "Two ordered stops"))
                            modeTab(.roundTrip, title: language.tr("ذهاب ورجوع", "Round trip"))
                        }

                        // Stop Pickers
                        if selectedMode == .twoStops {
                            stopPickerButton(
                                label: language.tr("المحطة الثانية (أولاً)", "Stop 2 (first)"),
                                address: secondStop?.addressAr ?? language.tr("اختر المحطة الأولى بعد التغيير", "Choose first stop"),
                                dotIsPickup: true
                            ) {
                                searchTarget = .secondStop
                            }
                        }

                        stopPickerButton(
                            label: language.tr("الوجهة الجديدة", "New destination"),
                            address: newDropoff?.addressAr ?? language.tr("ابحث عن الوجهة الجديدة في بغداد", "Search new destination"),
                            dotIsPickup: false
                        ) {
                            searchTarget = .dropoff
                        }

                        if selectedMode == .roundTrip {
                            HStack(spacing: 8) {
                                returnEndpointChip(
                                    title: language.tr("العودة لمكان الركوب الأصلي", "Return to original pickup"),
                                    selected: returnToOriginalPickup
                                ) {
                                    returnToOriginalPickup = true
                                    Task { await runPreview(isShortcut: false) }
                                }
                                returnEndpointChip(
                                    title: language.tr("العودة لموقعي الحالي", "Return to current stop"),
                                    selected: !returnToOriginalPickup
                                ) {
                                    returnToOriginalPickup = false
                                    Task { await runPreview(isShortcut: false) }
                                }
                            }
                        }

                        if isPreviewing {
                            ProgressView(language.tr("جارٍ حساب الأجرة الجديدة...", "Calculating updated fare..."))
                                .frame(maxWidth: .infinity)
                                .padding(12)
                        } else if let preview {
                            threeAmountPreviewCard(preview: preview)
                        }

                        if let errorMessage {
                            Text(errorMessage)
                                .font(YabaTypography.bodySmallBold)
                                .foregroundColor(YabaColors.dangerRed)
                        }

                        YabaPrimaryButton(
                            language.tr("إرسال طلب التغيير للكابتن", "Send change request to captain"),
                            isLoading: isSubmitting,
                            isEnabled: preview != nil && newDropoff != nil && (selectedMode != .twoStops || secondStop != nil)
                        ) {
                            Task { await submitRequest() }
                        }
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("غيّر وجهتي", "Change destination"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
        .task {
            await loadInit()
        }
        .sheet(item: Binding(
            get: { searchTarget.map { IdentifiableTarget(target: $0) } },
            set: { searchTarget = $0?.target }
        )) { wrapper in
            let bias = CLLocationCoordinate2D(
                latitude: initData?.anchor?.latitude ?? trip.pickup.lat,
                longitude: initData?.anchor?.longitude ?? trip.pickup.lng
            )
            PlaceSearchPanelView(
                target: wrapper.target,
                tripMode: $selectedMode,
                cityId: resolvedCityId,
                biasCoordinate: bias,
                userCoordinate: bias,
                savedPlaces: savedPlaces,
                recentDestinations: recentDestinations,
                onSelectPoint: { point in
                    if wrapper.target == .secondStop {
                        secondStop = point
                    } else {
                        newDropoff = point
                    }
                    Task { await runPreview(isShortcut: false) }
                },
                onPickOnMap: nil
            )
            .environmentObject(sessionStore)
        }
    }

    @ViewBuilder
    private func modeTab(_ mode: TripBookingMode, title: String) -> some View {
        let selected = selectedMode == mode
        Button {
            selectedMode = mode
            Task { await runPreview(isShortcut: false) }
        } label: {
            Text(title)
                .font(YabaTypography.labelSmallBold)
                .foregroundColor(selected ? YabaColors.pureWhite : palette.onSurface)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.badge, style: .continuous)
                        .fill(selected ? YabaColors.turquoise : palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.badge, style: .continuous)
                        .stroke(selected ? YabaColors.turquoise : palette.outline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func returnEndpointChip(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(YabaTypography.labelSmallBold)
                .foregroundColor(selected ? palette.accentText : palette.onSurfaceVariant)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.badge, style: .continuous)
                        .fill(selected ? palette.accentBg : palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.badge, style: .continuous)
                        .stroke(selected ? YabaColors.turquoise : palette.outline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func stopPickerButton(label: String, address: String, dotIsPickup: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                YabaPlaceDot(isPickup: dotIsPickup)
                VStack(alignment: .leading, spacing: 2) {
                    Text(label)
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(palette.onSurfaceVariant)
                    Text(address)
                        .font(YabaTypography.titleSmall)
                        .foregroundColor(palette.onSurface)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "magnifyingglass")
                    .foregroundColor(YabaColors.turquoiseDeep)
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                    .fill(palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                    .stroke(palette.outline, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func threeAmountPreviewCard(preview: DestinationChangePreview) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(language.tr("تفاصيل التسعيرة المحدّثة", "Updated fare preview"))
                .font(YabaTypography.titleSmallExtraBold)
                .foregroundColor(palette.onSurface)

            fareRow(label: language.tr("أجرة الطريق المقطوع", "Traveled segment"), value: language.currency(preview.traveledFareIqd))
            fareRow(label: language.tr("أجرة المسار الجديد", "New route segment"), value: language.currency(preview.newRouteFareIqd))
            if preview.minFareAdjustmentIqd > 0 {
                fareRow(label: language.tr("تعديل الحد الأدنى", "Min fare adjustment"), value: language.currency(preview.minFareAdjustmentIqd))
            }

            Divider()

            HStack {
                Text(language.tr("الإجمالي الجديد", "New total"))
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(palette.onSurface)
                Spacer()
                Text(language.currency(preview.newTotalFareIqd))
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(palette.accentText)
                    .yabaTabularNumerals()
            }

            Text(
                language.tr(
                    "الأجرة السابقة: \(preview.oldFareIqd) د.ع • تُدفع مرة واحدة بنهاية الرحلة",
                    "Previous: \(preview.oldFareIqd) IQD • Paid once at trip end",
                    "کرێی پێشوو: \(preview.oldFareIqd) د.ع • تەنها یەک جار لە کۆتایی گەشتدا دەدرێت"
                )
            )
                .font(YabaTypography.bodySmall)
                .foregroundColor(palette.onSurfaceVariant)
                .yabaTabularNumerals()
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                .stroke(YabaColors.turquoise.opacity(0.4), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func fareRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .font(YabaTypography.bodySmall)
                .foregroundColor(palette.onSurfaceVariant)
            Spacer()
            Text(value)
                .font(YabaTypography.labelLargeBold)
                .foregroundColor(palette.onSurface)
                .yabaTabularNumerals()
        }
    }

    private func loadInit() async {
        isLoadingInit = true
        let anchorLat = trip.pickup.lat
        let anchorLng = trip.pickup.lng
        if let cities = try? await sessionStore.apiClient.fetchCities(),
           let govCode = ServiceAreaGeometry.shared.resolveOperationalGovernorateCode(lat: anchorLat, lng: anchorLng) {
            let canonical = ServiceAreaGeometry.canonicalGovernorateCode(govCode)
            if let matched = cities.first(where: { ServiceAreaGeometry.canonicalGovernorateCode($0.code) == canonical }) {
                resolvedCityId = matched.id
            }
        }
        defer { isLoadingInit = false }
        do {
            initData = try await sessionStore.apiClient.initDestinationChange(tripId: trip.tripId)
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private func runPreview(isShortcut: Bool) async {
        guard let drop = newDropoff else { return }
        if selectedMode == .twoStops && secondStop == nil { return }
        errorMessage = nil
        isPreviewing = true
        defer { isPreviewing = false }
        do {
            preview = try await sessionStore.apiClient.previewDestinationChange(
                tripId: trip.tripId,
                tripMode: selectedMode,
                isReturnToPickupShortcut: isShortcut,
                returnEndpointType: selectedMode == .roundTrip ? (returnToOriginalPickup ? "original_pickup" : "current_stop") : nil,
                dropoff: drop,
                secondStop: selectedMode == .twoStops ? secondStop : nil,
                anchor: initData?.anchor
            )
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private func submitRequest() async {
        guard let drop = newDropoff else { return }
        errorMessage = nil
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            _ = try await sessionStore.apiClient.requestDestinationChange(
                tripId: trip.tripId,
                tripMode: selectedMode,
                isReturnToPickupShortcut: preview?.isReturnToPickupShortcut ?? false,
                returnEndpointType: selectedMode == .roundTrip ? (returnToOriginalPickup ? "original_pickup" : "current_stop") : nil,
                dropoff: drop,
                secondStop: selectedMode == .twoStops ? secondStop : nil,
                anchor: initData?.anchor
            )
            await onChangeRequested()
            dismiss()
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private struct IdentifiableTarget: Identifiable {
        let id = UUID()
        let target: PlacePickTarget
    }
}
