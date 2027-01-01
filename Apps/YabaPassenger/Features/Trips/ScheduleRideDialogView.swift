import CoreLocation
import SwiftUI
import YabaCore

/// 1:1 SwiftUI parity with `ScheduleRideDialog.kt` (`vc23`).
struct CreateScheduledRideDialog: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let initialPickup: LatLngPoint
    let initialDropoff: LatLngPoint?
    let savedPlaces: [SavedPlaceItem]
    let onCreated: () -> Void

    @State private var pickupPoint: LatLngPoint
    @State private var dropoffPoint: LatLngPoint?
    @State private var dayOffset: Int = 0
    @State private var selectedHour: Int = 9
    @State private var selectedMinute: Int = 0
    @State private var vehicleClass: String = "economy"
    @State private var notes: String = ""
    @State private var isSubmitting = false
    @State private var isLoadingQuote = false
    @State private var quoteError: String?
    @State private var errorMessage: String?
    @State private var serverQuotedFareIqd: Int?

    private let baghdadTimeZone = TimeZone(identifier: "Asia/Baghdad") ?? TimeZone(secondsFromGMT: 3 * 3600) ?? .current

    init(
        initialPickup: LatLngPoint,
        initialDropoff: LatLngPoint? = nil,
        savedPlaces: [SavedPlaceItem] = [],
        onCreated: @escaping () -> Void = {}
    ) {
        self.initialPickup = initialPickup
        self.initialDropoff = initialDropoff
        self.savedPlaces = savedPlaces
        self.onCreated = onCreated
        self._pickupPoint = State(initialValue: initialPickup)
        self._dropoffPoint = State(initialValue: initialDropoff)
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? TimeZone(secondsFromGMT: 3 * 3600) ?? .current
        let oneHourLater = Date().addingTimeInterval(3600)
        let comps = cal.dateComponents([.hour, .minute], from: oneHourLater)
        self._selectedHour = State(initialValue: comps.hour ?? 9)
        let rawMin = comps.minute ?? 0
        self._selectedMinute = State(initialValue: ((rawMin + 7) / 15) * 15 % 60)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // Pickup summary
                    VStack(alignment: .leading, spacing: 4) {
                        Text(language.tr("نقطة الانطلاق", "Pickup"))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(palette.onSurfaceVariant)
                        Text(pickupPoint.addressAr.isEmpty ? pickupPoint.addressEn : pickupPoint.addressAr)
                            .font(YabaTypography.titleSmallBold)
                            .foregroundColor(palette.onSurface)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(palette.surfaceVariant))

                    // Dropoff selector via savedPlaces quick chips or current dropoff
                    VStack(alignment: .leading, spacing: 6) {
                        Text(language.tr("الوجهة", "Destination"))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(palette.onSurfaceVariant)

                        if let dropoffPoint {
                            Text(dropoffPoint.addressAr.isEmpty ? dropoffPoint.addressEn : dropoffPoint.addressAr)
                                .font(YabaTypography.titleSmallExtraBold)
                                .foregroundColor(YabaColors.baghdadGreen)
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(palette.accentBg))
                        }

                        if !savedPlaces.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(savedPlaces.prefix(5)) { place in
                                        Button {
                                            dropoffPoint = LatLngPoint(
                                                lat: place.latitude,
                                                lng: place.longitude,
                                                addressAr: place.label,
                                                addressEn: place.label
                                            )
                                        } label: {
                                            Text(place.label)
                                                .font(YabaTypography.labelMediumBold)
                                                .foregroundColor(palette.onSurface)
                                                .padding(.horizontal, 12)
                                                .padding(.vertical, 7)
                                                .background(Capsule().fill(palette.surfaceVariant))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            }
                        }
                    }

                    // Baghdad Date Pills (Today / Tomorrow / +2 Days)
                    HStack(spacing: 8) {
                        dayChip(0, title: language.tr("اليوم", "Today"))
                        dayChip(1, title: language.tr("غداً", "Tomorrow"))
                        dayChip(2, title: language.tr("بعد غد", "In 2 days"))
                    }

                    // Quick Offsets (+30m, +1h, +2h)
                    HStack(spacing: 8) {
                        offsetChip(minutes: 30, title: language.tr("+30 د", "+30m"))
                        offsetChip(minutes: 60, title: language.tr("+1 س", "+1h"))
                        offsetChip(minutes: 120, title: language.tr("+2 س", "+2h"))
                    }

                    // Hour Stepper & Quarter-hour Chips
                    HStack {
                        Text(language.tr("الساعة (توقيت بغداد):", "Hour (Baghdad):"))
                            .font(YabaTypography.titleSmallBold)
                        Spacer()
                        Stepper("\(String(format: "%02d", selectedHour)):\(String(format: "%02d", selectedMinute))", value: $selectedHour, in: 0...23)
                            .labelsHidden()
                        Text(String(format: "%02d:%02d", selectedHour, selectedMinute))
                            .font(YabaTypography.titleMediumExtraBold)
                            .yabaTabularNumerals()
                            .foregroundColor(YabaColors.baghdadGreen)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14).fill(palette.surfaceVariant))

                    HStack(spacing: 8) {
                        ForEach([0, 15, 30, 45], id: \.self) { min in
                            let selected = (selectedMinute == min)
                            Button {
                                selectedMinute = min
                            } label: {
                                Text(String(format: ":%02d", min))
                                    .font(YabaTypography.labelLargeBold)
                                    .yabaTabularNumerals()
                                    .foregroundColor(selected ? YabaColors.pureWhite : palette.onSurface)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(Capsule().fill(selected ? YabaColors.baghdadGreen : palette.surfaceVariant))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Official Vehicle Categories from bootstrap (fallback to 4 official categories)
                    let categories = effectiveVehicleCategories
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        ForEach(categories, id: \.code) { item in
                            tierPill(item.code, title: item.localizedName(for: language))
                        }
                    }

                    if isLoadingQuote {
                        HStack(spacing: 8) {
                            ProgressView().tint(YabaColors.baghdadGreen)
                            Text(language.tr("جاري حساب التسعيرة من الخادم...", "Fetching server fare quote..."))
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(palette.onSurfaceVariant)
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 12).fill(palette.surfaceVariant))
                    } else if let est = estimatedFareIqd {
                        HStack {
                            Text(language.tr("الأجرة التقديرية المعتمدة", "Server-quoted fare"))
                                .font(YabaTypography.bodyMedium)
                                .foregroundColor(palette.onSurfaceVariant)
                            Spacer()
                            Text(language.currency(est))
                                .font(YabaTypography.titleMediumExtraBold)
                                .yabaTabularNumerals()
                                .foregroundColor(YabaColors.baghdadGreen)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(palette.accentBg))
                    } else if dropoffPoint != nil, let quoteError {
                        HStack(spacing: 8) {
                            Text(quoteError)
                                .font(YabaTypography.bodySmallBold)
                                .foregroundColor(YabaColors.dangerRed)
                            Spacer()
                            Button(language.tr("إعادة المحاولة", "Retry")) {
                                Task { await refreshServerFareQuote() }
                            }
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(YabaColors.baghdadGreen)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(YabaColors.dangerSurface))
                    }

                    YabaTextField(
                        title: language.tr("ملاحظة للكابتن (اختياري)", "Note (optional)"),
                        placeholder: language.tr("أي تفاصيل إضافية...", "Extra details..."),
                        text: Binding(
                            get: { notes },
                            set: { notes = String($0.prefix(200)) }
                        )
                    )

                    if let errorMessage {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                    }

                    YabaPrimaryButton(
                        language.tr("تأكيد جدولة الرحلة", "Confirm Scheduled Ride"),
                        isLoading: isSubmitting,
                        isEnabled: dropoffPoint != nil
                    ) {
                        Task { await submit() }
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("جدولة رحلة مسبقة", "Schedule a Ride"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(palette.onSurface)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(palette.surfaceVariant))
                            .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .task(id: "\(dropoffPoint?.lat ?? 0):\(dropoffPoint?.lng ?? 0):\(vehicleClass)") {
                await refreshServerFareQuote()
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func refreshServerFareQuote() async {
        guard let dropoffPoint else {
            serverQuotedFareIqd = nil
            quoteError = nil
            return
        }
        isLoadingQuote = true
        quoteError = nil
        defer { isLoadingQuote = false }
        let req = QuoteFareRequest(
            pickup: pickupPoint,
            dropoff: dropoffPoint,
            cityId: 1,
            includeGeometry: false
        )
        do {
            if let quote = try await sessionStore.apiClient.fetchFareQuote(request: req) {
                let matched = quote.options.first(where: { $0.vehicleClass == vehicleClass })?.finalFareIqd ?? quote.estimatedFareIqd
                if matched > 0 {
                    serverQuotedFareIqd = matched
                } else {
                    serverQuotedFareIqd = nil
                    quoteError = language.tr("تعذّر الحصول على التسعيرة من الخادم.", "Unable to fetch server fare quote.")
                }
            } else {
                serverQuotedFareIqd = nil
                quoteError = language.tr("تعذّر الحصول على التسعيرة من الخادم.", "Unable to fetch server fare quote.")
            }
        } catch let apiError as ApiError {
            serverQuotedFareIqd = nil
            quoteError = apiError.localizedMessage(for: language)
        } catch {
            serverQuotedFareIqd = nil
            quoteError = language.tr("تعذّر الاتصال بخدمة التسعيرة.", "Could not reach pricing service.")
        }
    }

    private var estimatedFareIqd: Int? {
        guard let serverQuotedFareIqd, serverQuotedFareIqd > 0 else { return nil }
        return serverQuotedFareIqd
    }

    private func dayChip(_ offset: Int, title: String) -> some View {
        let selected = (dayOffset == offset)
        return Button {
            dayOffset = offset
        } label: {
            Text(title)
                .font(YabaTypography.labelMediumBold)
                .foregroundColor(selected ? YabaColors.pureWhite : palette.onSurface)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(Capsule().fill(selected ? YabaColors.baghdadGreen : palette.surfaceVariant))
        }
        .buttonStyle(.plain)
    }

    private func offsetChip(minutes: Int, title: String) -> some View {
        Button {
            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = baghdadTimeZone
            let target = Date().addingTimeInterval(TimeInterval(minutes * 60))
            let comps = cal.dateComponents([.hour, .minute, .day], from: target)
            let todayComps = cal.dateComponents([.day], from: Date())
            dayOffset = (comps.day == todayComps.day) ? 0 : 1
            selectedHour = comps.hour ?? selectedHour
            selectedMinute = comps.minute ?? selectedMinute
        } label: {
            Text(title)
                .font(YabaTypography.labelMediumBold)
                .yabaTabularNumerals()
                .foregroundColor(palette.accentText)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 7)
                .background(Capsule().fill(palette.accentBg))
        }
        .buttonStyle(.plain)
    }

    private var effectiveVehicleCategories: [Phase4VehicleClassItem] {
        let live = sessionStore.phase4Bootstrap.vehicleClasses
        if !live.isEmpty {
            return live
        }
        return [
            Phase4VehicleClassItem(code: "economy", nameAr: "أوفر", nameKu: "ئابووری", nameEn: "Economy", iconUrl: nil),
            Phase4VehicleClassItem(code: "taxi", nameAr: "تكسي", nameKu: "تاکسی", nameEn: "Taxi", iconUrl: nil),
            Phase4VehicleClassItem(code: "comfort", nameAr: "مريح", nameKu: "ئاسوودە", nameEn: "Comfort", iconUrl: nil),
            Phase4VehicleClassItem(code: "family", nameAr: "عائلي", nameKu: "خێزانی", nameEn: "Family", iconUrl: nil)
        ]
    }

    private func tierPill(_ code: String, title: String) -> some View {
        let selected = (vehicleClass == code)
        return Button {
            vehicleClass = code
        } label: {
            Text(title)
                .font(YabaTypography.titleSmallBold)
                .foregroundColor(selected ? YabaColors.pureWhite : palette.onSurface)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12).fill(selected ? YabaColors.baghdadGreen : palette.surfaceVariant))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(selected ? YabaColors.baghdadGreen : palette.outline, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    private func submit() async {
        errorMessage = nil
        guard let dropoffPoint else { return }
        if GeoMath.distanceMeters(lat1: pickupPoint.lat, lng1: pickupPoint.lng, lat2: dropoffPoint.lat, lng2: dropoffPoint.lng) < 50 {
            errorMessage = language.tr(
                "يجب أن تختلف الوجهة عن نقطة الانطلاق بـ 50 متراً على الأقل.",
                "Pickup and destination must be at least 50m apart."
            )
            return
        }

        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = baghdadTimeZone
        guard let baseDay = cal.date(byAdding: .day, value: dayOffset, to: Date()) else { return }
        var comps = cal.dateComponents([.year, .month, .day], from: baseDay)
        comps.hour = selectedHour
        comps.minute = selectedMinute
        comps.second = 0
        guard let targetDate = cal.date(from: comps) else { return }

        let lead = targetDate.timeIntervalSince(Date())
        guard lead >= 600 && lead <= 14 * 86400 else {
            errorMessage = language.tr(
                "يجب أن يكون الموعد بعد 10 دقائق على الأقل وحتى 14 يوماً.",
                "Schedule time must be between 10 minutes and 14 days ahead."
            )
            return
        }

        let fmt = ISO8601DateFormatter()
        fmt.formatOptions = [.withInternetDateTime]
        fmt.timeZone = baghdadTimeZone
        let iso = fmt.string(from: targetDate)

        isSubmitting = true
        defer { isSubmitting = false }
        do {
            let trimmedNote = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            _ = try await sessionStore.apiClient.createScheduledRide(
                CreateScheduledRideRequest(
                    pickup: pickupPoint,
                    dropoff: dropoffPoint,
                    targetTimeIso: iso,
                    primaryVehicleClass: vehicleClass,
                    notes: trimmedNote.isEmpty ? nil : trimmedNote
                )
            )
            onCreated()
            dismiss()
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }
}
