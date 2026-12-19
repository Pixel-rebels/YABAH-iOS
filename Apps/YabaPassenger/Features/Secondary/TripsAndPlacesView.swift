import CoreLocation
import SwiftUI
import YabaCore

enum TripsAndPlacesSectionFilter: String, CaseIterable {
    case all = "الكل"
    case trips = "الرحلات"
    case scheduled = "المجدولة"
    case places = "الأماكن المحفوظة"
    case supportAndNotifications = "الدعم والإشعارات"

    func title(for language: YabaAppLanguage) -> String {
        switch self {
        case .all: return language.tr("الكل", "All")
        case .trips: return language.tr("الرحلات", "Trips")
        case .scheduled: return language.tr("المجدولة", "Scheduled")
        case .places: return language.tr("الأماكن المحفوظة", "Saved places")
        case .supportAndNotifications: return language.tr("الدعم والإشعارات", "Support & Notifications")
        }
    }
}

enum TripHistorySubFilter: String, CaseIterable {
    case all = "الكل"
    case active = "القادمة"
    case completed = "السابقة"
    case cancelled = "الملغاة"

    func title(for language: YabaAppLanguage) -> String {
        switch self {
        case .all: return language.tr("الكل", "All")
        case .active: return language.tr("القادمة", "Upcoming")
        case .completed: return language.tr("السابقة", "Completed")
        case .cancelled: return language.tr("الملغاة", "Cancelled")
        }
    }
}

/// 1:1 SwiftUI parity with `TripsAndPlacesScreen.kt`.
struct TripsAndPlacesView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let initialFilter: TripsAndPlacesSectionFilter
    let pickupCoordinate: CLLocationCoordinate2D
    let onUseDestination: (LatLngPoint) -> Void
    let onOpenZeroAiSupport: () -> Void

    @State private var sectionFilter: TripsAndPlacesSectionFilter = .all
    @State private var tripFilter: TripHistorySubFilter = .all
    @State private var trips: [ActiveTripSummary] = []
    @State private var scheduledRides: [ScheduledRideItem] = []
    @State private var savedPlaces: [SavedPlaceItem] = []
    @State private var savedCommutes: [SavedCommuteItem] = []
    @State private var notifications: [UserNotificationItem] = []
    @State private var tickets: [SupportTicketItem] = []
    @State private var expandedTripIds: Set<String> = []
    @State private var ratingTargetTrip: ActiveTripSummary?
    @State private var editingPlace: SavedPlaceItem?
    @State private var showAddPlaceSheet = false
    @State private var showScheduleRideSheet = false
    @State private var selectedTicket: SupportTicketItem?
    @State private var isLoading = true

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Header Subtitle + Refresh
                    HStack {
                        Text(language.tr("سجل رحلاتك والأماكن المفضلة والإشعارات", "Your ride history, saved places, and notifications"))
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)
                        Spacer()
                        Button(language.tr("تحديث السجل", "Refresh")) {
                            Task { await loadAll() }
                        }
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.accentText)
                    }

                    // Top Filter Chips
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(TripsAndPlacesSectionFilter.allCases, id: \.self) { f in
                                let active = sectionFilter == f
                                Button {
                                    sectionFilter = f
                                } label: {
                                    Text(f.title(for: language))
                                        .font(YabaTypography.labelLargeBold)
                                        .foregroundColor(active ? YabaColors.pureWhite : palette.onSurface)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 8)
                                        .background(Capsule().fill(active ? YabaColors.turquoise : palette.surface))
                                        .overlay(Capsule().stroke(active ? YabaColors.turquoise : palette.outline, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(24)
                    } else {
                        if !savedCommutes.isEmpty && (sectionFilter == .all || sectionFilter == .places) {
                            savedCommutesSection
                        }

                        if sectionFilter == .all || sectionFilter == .places {
                            savedPlacesSection()
                        }

                        if sectionFilter == .all || sectionFilter == .scheduled {
                            scheduledRidesSection()
                        }

                        if sectionFilter == .all || sectionFilter == .trips {
                            tripHistorySection()
                        }

                        if sectionFilter == .all || sectionFilter == .supportAndNotifications {
                            notificationsAndTicketsSection()
                        }
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("مشاويري والأماكن المحفوظة", "Trips & Saved Places"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
            .onAppear {
                sectionFilter = initialFilter
            }
            .task {
                await loadAll()
            }
            .sheet(item: $ratingTargetTrip) { trip in
                NavigationStack {
                    ScrollView {
                        TripRatingCardView(
                            trip: trip,
                            onSubmitted: {
                                ratingTargetTrip = nil
                                await loadAll()
                            },
                            onSkipLater: {
                                ratingTargetTrip = nil
                            }
                        )
                        .padding(YabaMetrics.Spacing.lg)
                    }
                    .background(palette.background.ignoresSafeArea())
                    .navigationTitle(language.tr("تقييم الرحلة", "Rate trip"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            YabaBackButton { ratingTargetTrip = nil }
                        }
                    }
                }
                .environment(\.layoutDirection, language.layoutDirection)
                .environmentObject(sessionStore)
            }
            .sheet(isPresented: $showAddPlaceSheet) {
                SaveOrEditPlaceSheet(
                    existingPlace: nil,
                    coordinate: pickupCoordinate,
                    onSaved: { Task { await loadAll() } }
                )
                .environmentObject(sessionStore)
            }
            .sheet(isPresented: $showScheduleRideSheet) {
                CreateScheduledRideDialog(
                    initialPickup: LatLngPoint(lat: pickupCoordinate.latitude, lng: pickupCoordinate.longitude, addressAr: "موقعي الحالي"),
                    savedPlaces: savedPlaces,
                    onCreated: { Task { await loadAll() } }
                )
                .environmentObject(sessionStore)
            }
            .sheet(item: $editingPlace) { place in
                SaveOrEditPlaceSheet(
                    existingPlace: place,
                    coordinate: CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude),
                    onSaved: { Task { await loadAll() } }
                )
                .environmentObject(sessionStore)
            }
            .sheet(item: $selectedTicket) { ticket in
                SupportTicketThreadSheet(ticket: ticket) {
                    Task { await loadAll() }
                }
                .environmentObject(sessionStore)
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    // MARK: - Saved Commutes

    private var savedCommutesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(language.tr("مشاويري المعتادة", "Regular commutes"))
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(palette.onSurface)

            ForEach(savedCommutes) { commute in
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(commute.label)
                            .font(YabaTypography.titleSmallExtraBold)
                        Text("\(commute.pickupAddress) ← \(commute.dropoffAddress)")
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button(language.tr("احسب السعر", "Get fare")) {
                        onUseDestination(
                            LatLngPoint(
                                lat: commute.dropoffLatitude,
                                lng: commute.dropoffLongitude,
                                addressAr: commute.dropoffAddress,
                                addressEn: commute.dropoffAddress
                            )
                        )
                        dismiss()
                    }
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(palette.accentText)

                    Button {
                        Task {
                            try? await sessionStore.apiClient.deleteSavedCommute(id: commute.id)
                            await loadAll()
                        }
                    } label: {
                        Image(systemName: "trash")
                            .foregroundColor(YabaColors.dangerRed)
                    }
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))
            }
        }
    }

    // MARK: - Saved Places

    @ViewBuilder
    private func savedPlacesSection() -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(language.tr("الأماكن المحفوظة", "Saved places"))
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(palette.onSurface)
                Spacer()
                Button {
                    showAddPlaceSheet = true
                } label: {
                    Label(language.tr("إضافة مكان", "Add place"), systemImage: "plus.circle.fill")
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.accentText)
                }
            }

            if savedPlaces.isEmpty {
                Text(language.tr("لا توجد أماكن محفوظة بعد.", "No saved places yet."))
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
                    .padding(12)
            } else {
                ForEach(savedPlaces) { place in
                    HStack(spacing: 12) {
                        Circle()
                            .fill(palette.accentBg)
                            .frame(width: 40, height: 40)
                            .overlay(
                                Image(systemName: place.category == "home" ? "house.fill" : (place.category == "work" ? "briefcase.fill" : "bookmark.fill"))
                                    .foregroundColor(YabaColors.turquoiseDeep)
                            )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(place.label)
                                .font(YabaTypography.titleSmallExtraBold)
                            Text(place.address)
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(palette.onSurfaceVariant)
                                .lineLimit(1)
                            if let gate = place.gateLabel, !gate.isEmpty {
                                Text(language.tr("البوابة: \(gate)", "Gate: \(gate)", "دەروازە: \(gate)"))
                                    .font(YabaTypography.labelSmall)
                                    .foregroundColor(palette.accentText)
                            }
                        }

                        Spacer()

                        Button(language.tr("اختر كوجهة", "Select")) {
                            onUseDestination(
                                LatLngPoint(
                                    lat: place.latitude,
                                    lng: place.longitude,
                                    addressAr: place.address,
                                    addressEn: place.address
                                )
                            )
                            dismiss()
                        }
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(YabaColors.pureWhite)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 8).fill(YabaColors.turquoise))

                        Button {
                            editingPlace = place
                        } label: {
                            Image(systemName: "pencil")
                                .foregroundColor(palette.onSurfaceVariant)
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Trip History

    @ViewBuilder
    private func tripHistorySection() -> some View {
        let filteredTrips = trips.filter { t in
            switch tripFilter {
            case .all: return true
            case .active: return t.stage == .requested || t.stage == .accepted || t.stage == .arrived || t.stage == .inProgress
            case .completed: return t.stage == .completed
            case .cancelled: return t.stage == .cancelled || t.stage == .noDriver
            }
        }

        VStack(alignment: .leading, spacing: 10) {
            Text(language.tr("رحلاتي", "My trips"))
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(palette.onSurface)

            HStack(spacing: 8) {
                ForEach(TripHistorySubFilter.allCases, id: \.self) { sub in
                    let active = tripFilter == sub
                    Button {
                        tripFilter = sub
                    } label: {
                        Text(sub.title(for: language))
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(active ? YabaColors.pureWhite : palette.onSurface)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(active ? YabaColors.darkCharcoal : palette.surface))
                            .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }

            if filteredTrips.isEmpty {
                Text(language.tr("لا توجد رحلات في هذا التصنيف حالياً.", "No trips in this category."))
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)
                    .padding(14)
            } else {
                ForEach(filteredTrips) { trip in
                    let isExpanded = expandedTripIds.contains(trip.tripId)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(trip.stage.localizedTitle(for: language))
                                .font(YabaTypography.labelSmallExtraBold)
                                .foregroundColor(trip.stage == .completed ? YabaColors.successGreen : (trip.stage == .cancelled || trip.stage == .noDriver ? YabaColors.dangerRed : palette.accentText))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(palette.surfaceVariant))

                            Spacer()

                            Text(language.currency(trip.fareIqd))
                                .font(YabaTypography.titleSmallExtraBold)
                                .yabaTabularNumerals()
                        }

                        HStack(spacing: 8) {
                            YabaPlaceDot(isPickup: true)
                            Text("\(language.tr("من:", "From:", "لە:")) \(trip.pickup.addressAr)")
                                .font(YabaTypography.bodySmall)
                                .lineLimit(1)
                        }
                        HStack(spacing: 8) {
                            YabaPlaceDot(isPickup: false)
                            Text("\(language.tr("إلى:", "To:", "بۆ:")) \(trip.dropoff.addressAr)")
                                .font(YabaTypography.bodySmall)
                                .lineLimit(1)
                        }

                        HStack {
                            Text(trip.createdAtFormatted)
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(palette.onSurfaceVariant)
                            Spacer()
                            Button(
                                isExpanded
                                    ? language.tr("إخفاء الإيصال ▲", "Hide receipt ▲")
                                    : language.tr("تفاصيل الإيصال ▾", "Receipt details ▾")
                            ) {
                                if isExpanded {
                                    expandedTripIds.remove(trip.tripId)
                                } else {
                                    expandedTripIds.insert(trip.tripId)
                                }
                            }
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(palette.accentText)
                        }

                        if isExpanded {
                            Divider()
                            if let cap = trip.captain {
                                Text("\(language.tr("الكابتن:", "Captain:", "کاپتن:")) \(cap.fullName) · \(cap.vehicleMakeModel)")
                                    .font(YabaTypography.bodySmall)
                            }
                            let pmTitle = trip.paymentMethod == "wallet"
                                ? language.tr("محفظة يابا", "Yaba Wallet")
                                : language.tr("نقداً", "Cash")
                            Text("\(language.tr("طريقة الدفع:", "Payment method:", "شێوازی پارەدان:")) \(pmTitle)")
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(palette.onSurfaceVariant)

                            if let breakdown = trip.fareBreakdown, breakdown.hasDestinationChanges {
                                TripFareBreakdownCard(breakdown: breakdown)
                            }

                            if trip.stage == .completed && !trip.ratingSubmitted {
                                Button(language.tr("قيّم الرحلة", "Rate trip")) {
                                    ratingTargetTrip = trip
                                }
                                .font(YabaTypography.labelLargeExtraBold)
                                .foregroundColor(palette.accentText)
                            }
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Notifications & Support Tickets

    @ViewBuilder
    private func notificationsAndTicketsSection() -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(language.tr("الإشعارات والدعم الفني", "Notifications & Support"))
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(palette.onSurface)
                Spacer()
                if notifications.contains(where: { !$0.isRead }) {
                    Button(language.tr("قراءة الكل", "Mark all read")) {
                        Task {
                            try? await sessionStore.apiClient.markAllNotificationsRead()
                            await loadAll()
                        }
                    }
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(palette.accentText)
                }
            }

            if notifications.isEmpty {
                Text(language.tr("لا توجد إشعارات حالياً.", "No notifications yet."))
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
            } else {
                ForEach(notifications) { item in
                    Button {
                        Task {
                            if !item.isRead {
                                try? await sessionStore.apiClient.markNotificationRead(notificationId: item.id)
                                await loadAll()
                            }
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Circle()
                                .fill(item.isRead ? palette.outline : YabaColors.turquoise)
                                .frame(width: 9, height: 9)
                                .padding(.top, 6)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.titleAr)
                                    .font(YabaTypography.titleSmallBold)
                                    .foregroundColor(palette.onSurface)
                                Text(item.bodyAr)
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                            }
                            Spacer()
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(item.isRead ? palette.surface : palette.accentBg))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }

            Divider().padding(.vertical, 4)

            HStack {
                Text(language.tr("الدعم والتذاكر", "Support & Tickets"))
                    .font(YabaTypography.titleSmallExtraBold)
                Spacer()
                Button(language.tr("دعم يابه وتذكرة", "YABA Support & Ticket")) {
                    onOpenZeroAiSupport()
                }
                .font(YabaTypography.labelLargeBold)
                .foregroundColor(palette.accentText)
            }

            if tickets.isEmpty {
                Text(language.tr("لا توجد تذاكر دعم مفتوحة حالياً.", "No open support tickets right now."))
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
            } else {
                ForEach(tickets) { ticket in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ticket.subject)
                                .font(YabaTypography.titleSmallBold)
                            Text("\(ticket.status) · \(String(ticket.createdAt.prefix(10)))")
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(palette.onSurfaceVariant)
                        }
                        Spacer()
                        Button(language.tr("عرض", "View")) {
                            selectedTicket = ticket
                        }
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.accentText)
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.outline, lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Loader

    @ViewBuilder
    private func scheduledRidesSection() -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(language.tr("الرحلات المجدولة", "Scheduled Rides"))
                    .font(YabaTypography.titleSmallExtraBold)
                Spacer()
                Button(language.tr("+ جدولة جديدة", "+ New Schedule")) {
                    showScheduleRideSheet = true
                }
                .font(YabaTypography.labelLargeBold)
                .foregroundColor(palette.accentText)
            }

            if scheduledRides.isEmpty {
                Text(language.tr("لا توجد رحلات مجدولة حالياً.", "No scheduled rides."))
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
            } else {
                ForEach(scheduledRides) { ride in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(ride.targetTimeAt.prefix(16).replacingOccurrences(of: "T", with: " "))
                                .font(YabaTypography.titleSmallExtraBold)
                                .yabaTabularNumerals()
                            Spacer()
                            Text(ride.status)
                                .font(YabaTypography.labelSmallBold)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(palette.accentBg))
                        }
                        Text("\(ride.pickupAddress) ← \(ride.dropoffAddress)")
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)
                        if let pending = ride.pendingFareIqd {
                            HStack {
                                Text(
                                    language.tr(
                                        "سعر محدّث بانتظار موافقتك: \(pending) د.ع",
                                        "Updated fare awaiting approval: \(pending) IQD",
                                        "نرخی نوێ چاوەڕێی ڕەزامەندیتە: \(pending) د.ع"
                                    )
                                )
                                    .font(YabaTypography.labelMediumBold)
                                    .foregroundColor(YabaColors.warningAmber)
                                Spacer()
                                Button(language.tr("موافقة", "Approve")) {
                                    Task {
                                        try? await sessionStore.apiClient.approveScheduledRideFare(id: ride.id, approve: true)
                                        await loadAll()
                                    }
                                }
                                .font(YabaTypography.labelLargeBold)
                                .foregroundColor(YabaColors.successGreen)
                            }
                        }
                        HStack(spacing: 12) {
                            Button(language.tr("تأجيل +30 د", "Delay +30m")) {
                                Task {
                                    try? await sessionStore.apiClient.rescheduleScheduledRide(id: ride.id, deltaMinutes: 30)
                                    await loadAll()
                                }
                            }
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(palette.accentText)

                            Spacer()

                            Button(language.tr("إلغاء", "Cancel")) {
                                Task {
                                    try? await sessionStore.apiClient.cancelScheduledRide(id: ride.id)
                                    await loadAll()
                                }
                            }
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(YabaColors.dangerRed)
                        }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))
                }
            }
        }
    }

    private func loadAll() async {
        isLoading = true
        defer { isLoading = false }
        async let t = sessionStore.apiClient.fetchTripHistory()
        async let sched = sessionStore.apiClient.fetchScheduledRides()
        async let p = sessionStore.apiClient.fetchSavedPlaces()
        async let c = sessionStore.apiClient.fetchSavedCommutes()
        async let n = sessionStore.apiClient.fetchNotifications()
        async let s = sessionStore.apiClient.fetchSupportTickets()

        trips = (try? await t) ?? []
        scheduledRides = (try? await sched) ?? []
        savedPlaces = (try? await p) ?? []
        savedCommutes = (try? await c) ?? []
        notifications = (try? await n) ?? []
        tickets = (try? await s) ?? []
    }
}

// MARK: - Save / Edit Saved Place Dialog (`SaveOrEditPlaceDialog`)

private struct SaveOrEditPlaceSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let existingPlace: SavedPlaceItem?
    let coordinate: CLLocationCoordinate2D
    let onSaved: () -> Void

    @State private var label = ""
    @State private var kind = "other"
    @State private var address = ""
    @State private var gateLabel = ""
    @State private var landmarkNote = ""
    @State private var isSaving = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    YabaTextField(
                        title: language.tr("اسم المكان", "Place name"),
                        placeholder: language.tr("مثال: باب الدوام", "e.g. Work Gate"),
                        text: $label
                    )

                    HStack(spacing: 8) {
                        kindChip("home", title: language.tr("البيت", "Home"))
                        kindChip("work", title: language.tr("الدوام", "Work"))
                        kindChip("other", title: language.tr("آخر", "Other"))
                    }

                    YabaTextField(
                        title: language.tr("العنوان في بغداد", "Address in Baghdad"),
                        placeholder: language.tr("المنطقة / الشارع", "Area / Street"),
                        text: $address
                    )
                    YabaTextField(
                        title: language.tr("البوابة (اختياري)", "Gate (optional)"),
                        placeholder: language.tr("مثال: البوابة رقم 2", "e.g. Gate 2"),
                        text: $gateLabel
                    )
                    YabaTextField(
                        title: language.tr("نقطة دالة (اختياري)", "Landmark (optional)"),
                        placeholder: language.tr("مثال: قرب الصيدلية", "e.g. Near pharmacy"),
                        text: $landmarkNote
                    )

                    YabaPrimaryButton(
                        language.tr("حفظ", "Save"),
                        isLoading: isSaving,
                        isEnabled: !label.trimmingCharacters(in: .whitespaces).isEmpty
                    ) {
                        Task {
                            isSaving = true
                            defer { isSaving = false }
                            _ = try? await sessionStore.apiClient.upsertSavedPlace(
                                id: existingPlace?.id,
                                label: label,
                                kind: kind,
                                address: address.isEmpty ? label : address,
                                latitude: existingPlace?.latitude ?? coordinate.latitude,
                                longitude: existingPlace?.longitude ?? coordinate.longitude,
                                gateLabel: gateLabel.isEmpty ? nil : gateLabel,
                                landmarkNote: landmarkNote.isEmpty ? nil : landmarkNote
                            )
                            onSaved()
                            dismiss()
                        }
                    }

                    if let existingPlace {
                        Button(language.tr("حذف هذا المكان", "Delete this place")) {
                            Task {
                                try? await sessionStore.apiClient.deleteSavedPlace(id: existingPlace.id)
                                onSaved()
                                dismiss()
                            }
                        }
                        .font(YabaTypography.titleSmallBold)
                        .foregroundColor(YabaColors.dangerRed)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 6)
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(
                existingPlace == nil
                    ? language.tr("حفظ نقطة الالتقاط", "Save pickup spot")
                    : language.tr("تعديل المكان المحفوظ", "Edit saved place")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
            .onAppear {
                if let p = existingPlace {
                    label = p.label
                    kind = p.category
                    address = p.address
                    gateLabel = p.gateLabel ?? ""
                    landmarkNote = p.landmarkNote ?? ""
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    @ViewBuilder
    private func kindChip(_ value: String, title: String) -> some View {
        let active = kind == value
        Button {
            kind = value
        } label: {
            Text(title)
                .font(YabaTypography.labelMediumBold)
                .foregroundColor(active ? YabaColors.pureWhite : palette.onSurface)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 10).fill(active ? YabaColors.turquoise : palette.surface))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Ticket Thread Sheet

private struct SupportTicketThreadSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let ticket: SupportTicketItem
    let onUpdated: () -> Void

    @State private var messages: [SupportMessageItem] = []
    @State private var replyText = ""
    @State private var isSending = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(messages) { msg in
                            let mine = msg.senderId == sessionStore.currentSession?.userId
                            HStack {
                                if mine { Spacer(minLength: 40) }
                                VStack(alignment: mine ? .trailing : .leading, spacing: 3) {
                                    Text(
                                        mine
                                            ? language.tr("أنت", "You")
                                            : language.tr("رد فريق الدعم", "Support team reply")
                                    )
                                        .font(YabaTypography.labelSmallBold)
                                        .foregroundColor(palette.onSurfaceVariant)
                                    Text(msg.body)
                                        .font(YabaTypography.bodyMedium)
                                        .foregroundColor(mine ? YabaColors.pureWhite : palette.onSurface)
                                        .padding(10)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(mine ? YabaColors.turquoise : palette.surface))
                                }
                                if !mine { Spacer(minLength: 40) }
                            }
                        }
                    }
                    .padding(14)
                }

                Divider()
                HStack(spacing: 8) {
                    TextField(language.tr("اكتب ردك هنا", "Write your reply here"), text: $replyText)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(palette.surfaceVariant))
                    Button(language.tr("إرسال الرد", "Send reply")) {
                        let t = replyText.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !t.isEmpty else { return }
                        replyText = ""
                        Task {
                            isSending = true
                            if let created = try? await sessionStore.apiClient.replySupportTicket(ticketId: ticket.id, message: t) {
                                messages.append(created)
                            }
                            isSending = false
                            onUpdated()
                        }
                    }
                    .disabled(isSending)
                }
                .padding(12)
                .background(palette.surface)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(ticket.subject)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
            .task {
                messages = (try? await sessionStore.apiClient.fetchSupportMessages(ticketId: ticket.id)) ?? []
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}
