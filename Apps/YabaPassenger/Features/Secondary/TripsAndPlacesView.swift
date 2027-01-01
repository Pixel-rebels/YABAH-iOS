import CoreLocation
import MapKit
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
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    // Header Subtitle + Refresh
                    HStack {
                        Text(language.tr("سجل رحلاتك والأماكن المفضلة", "Your ride history and saved places"))
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)
                        Spacer()
                        Button(language.tr("تحديث السجل", "Refresh")) {
                            Task { await loadAll() }
                        }
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(YabaColors.baghdadGreen)
                    }
                    .padding(.horizontal, YabaMetrics.Spacing.lg)

                    // Edge-to-edge horizontal tabs so first RTL chip on the right is never clipped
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
                                        .background(Capsule().fill(active ? YabaColors.baghdadGreen : palette.surface))
                                        .overlay(Capsule().stroke(active ? YabaColors.baghdadGreen : palette.outline, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, YabaMetrics.Spacing.lg)
                    }
                    .scrollIndicators(.hidden)

                    VStack(alignment: .leading, spacing: 16) {
                        if isLoading {
                            YabaSkeletonListView(count: 4)
                                .padding(.vertical, 8)
                        } else {
                            if sectionFilter == .all || sectionFilter == .trips {
                                tripHistorySection()
                            }

                            if sectionFilter == .all || sectionFilter == .places {
                                if !savedCommutes.isEmpty {
                                    savedCommutesSection
                                }
                                savedPlacesSection()
                            }

                            if sectionFilter == .scheduled || (sectionFilter == .all && !scheduledRides.isEmpty) {
                                scheduledRidesSection()
                            }

                            if sectionFilter == .supportAndNotifications {
                                notificationsAndTicketsSection()
                            }
                        }
                    }
                    .padding(.horizontal, YabaMetrics.Spacing.lg)
                    .padding(.bottom, 24)
                }
                .padding(.top, YabaMetrics.Spacing.md)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: 16)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("مشاويري والأماكن المحفوظة", "Trips & Saved Places"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaV2BackButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    YabaV2CloseButton { dismiss() }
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
                            YabaV2BackButton { ratingTargetTrip = nil }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            YabaV2CloseButton { ratingTargetTrip = nil }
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
                .environment(\.yabaPalette, YabaSemanticPalette.light)
                .preferredColorScheme(.light)
            }
            .sheet(isPresented: $showScheduleRideSheet) {
                CreateScheduledRideDialog(
                    initialPickup: LatLngPoint(lat: pickupCoordinate.latitude, lng: pickupCoordinate.longitude, addressAr: "موقعي الحالي"),
                    savedPlaces: savedPlaces,
                    onCreated: { Task { await loadAll() } }
                )
                .environmentObject(sessionStore)
                .environment(\.yabaPalette, YabaSemanticPalette.light)
                .preferredColorScheme(.light)
            }
            .sheet(item: $editingPlace) { place in
                SaveOrEditPlaceSheet(
                    existingPlace: place,
                    coordinate: CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude),
                    onSaved: { Task { await loadAll() } }
                )
                .environmentObject(sessionStore)
                .environment(\.yabaPalette, YabaSemanticPalette.light)
                .preferredColorScheme(.light)
            }
            .sheet(item: $selectedTicket) { ticket in
                SupportTicketThreadSheet(ticket: ticket) {
                    Task { await loadAll() }
                }
                .environmentObject(sessionStore)
                .environment(\.yabaPalette, YabaSemanticPalette.light)
                .preferredColorScheme(.light)
            }
        }
        .environment(\.yabaPalette, YabaSemanticPalette.light)
        .preferredColorScheme(.light)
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
                            .foregroundColor(active ? YabaColors.pureWhite : YabaSemanticPalette.light.onSurface)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(active ? YabaColors.baghdadGreen : YabaSemanticPalette.light.surface))
                            .overlay(Capsule().stroke(active ? YabaColors.baghdadGreen : YabaSemanticPalette.light.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }

            if filteredTrips.isEmpty {
                Text(language.tr("لا توجد رحلات في هذا التصنيف حالياً.", "No trips in this category."))
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(YabaSemanticPalette.light.onSurfaceVariant)
                    .padding(14)
            } else {
                ForEach(filteredTrips) { trip in
                    let isExpanded = expandedTripIds.contains(trip.tripId)
                    let isCancelledStage = trip.stage == .cancelled || trip.stage == .noDriver
                    let badgeTextColor: Color = trip.stage == .completed
                        ? YabaColors.successGreen
                        : (isCancelledStage ? YabaColors.dangerRed : YabaColors.baghdadGreen)
                    let badgeFillColor: Color = trip.stage == .completed
                        ? Color(hex: 0xE6F4ED)
                        : (isCancelledStage ? Color(hex: 0xFDECEC) : YabaColors.mintSoft)
                    let badgeBorderColor: Color = trip.stage == .completed
                        ? YabaColors.successGreen.opacity(0.28)
                        : (isCancelledStage ? YabaColors.dangerRed.opacity(0.32) : YabaColors.baghdadGreen.opacity(0.22))

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(trip.stage.localizedTitle(for: language))
                                .font(YabaTypography.labelSmallExtraBold)
                                .foregroundColor(badgeTextColor)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(badgeFillColor))
                                .overlay(Capsule().stroke(badgeBorderColor, lineWidth: 1))

                            Spacer()

                            Text(language.currency(trip.fareIqd))
                                .font(YabaTypography.titleSmallExtraBold)
                                .foregroundColor(YabaSemanticPalette.light.onSurface)
                                .yabaTabularNumerals()
                        }

                        HStack(spacing: 6) {
                            YabaPlaceDot(isPickup: true)
                            Text(language.tr("من:", "From:", "لە:"))
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(YabaColors.baghdadGreen)
                            Text(trip.pickup.addressAr)
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(YabaSemanticPalette.light.onSurface)
                                .multilineTextAlignment(.leading)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        HStack(spacing: 6) {
                            YabaPlaceDot(isPickup: false)
                            Text(language.tr("إلى:", "To:", "بۆ:"))
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(YabaColors.historicGold)
                            Text(trip.dropoff.addressAr)
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(YabaSemanticPalette.light.onSurface)
                                .multilineTextAlignment(.leading)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }

                        HStack {
                            Text(trip.createdAtFormatted)
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(YabaSemanticPalette.light.onSurfaceVariant)
                                .yabaTabularNumerals()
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
                            .foregroundColor(YabaColors.baghdadGreen)
                        }

                        if isExpanded {
                            Divider()
                            if let cap = trip.captain {
                                HStack(spacing: 6) {
                                    Text(language.tr("الكابتن:", "Captain:", "کاپتن:"))
                                        .font(YabaTypography.labelSmallBold)
                                        .foregroundColor(YabaSemanticPalette.light.onSurfaceVariant)
                                    Text("\(cap.fullName) · \(cap.vehicleMakeModel)")
                                        .font(YabaTypography.bodySmall)
                                        .foregroundColor(YabaSemanticPalette.light.onSurface)
                                    Spacer(minLength: 0)
                                }
                            }
                            let pmTitle = trip.paymentMethod == "wallet"
                                ? language.tr("محفظة يابا", "Yaba Wallet")
                                : language.tr("نقداً", "Cash")
                            HStack(spacing: 6) {
                                Text(language.tr("طريقة الدفع:", "Payment method:", "شێوازی پارەدان:"))
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(YabaSemanticPalette.light.onSurfaceVariant)
                                Text(pmTitle)
                                    .font(YabaTypography.bodySmallBold)
                                    .foregroundColor(YabaSemanticPalette.light.onSurface)
                                Spacer(minLength: 0)
                            }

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
                Button(language.tr("دعم يابة وتذكرة", "YABA Support & Ticket")) {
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
                            Text("\(ticket.status) · \(YabaDateParser.formatLocalDateTime(ticket.createdAt))")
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
                            Text(YabaDateParser.formatLocalDateTime(ride.targetTimeAt))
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
        let fetchedNotifs = (try? await n) ?? []
        var seenNotifIds = Set<String>()
        notifications = fetchedNotifs.filter { seenNotifIds.insert($0.id).inserted }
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
    @State private var selectedCoordinate: CLLocationCoordinate2D
    @State private var recenterNonce = 0
    @State private var isGeocoding = false
    @State private var suppressNextGeocode = false
    @State private var geocodeTask: Task<Void, Never>?

    @State private var searchQuery = ""
    @State private var suggestions: [BaghdadPlaceResult] = []
    @State private var isSearching = false
    @State private var searchTask: Task<Void, Never>?
    @State private var isSaving = false
    @State private var saveErrorMessage: String?

    init(
        existingPlace: SavedPlaceItem?,
        coordinate: CLLocationCoordinate2D,
        onSaved: @escaping () -> Void
    ) {
        self.existingPlace = existingPlace
        self.coordinate = coordinate
        self.onSaved = onSaved
        let initialCoord: CLLocationCoordinate2D = existingPlace.map {
            CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
        } ?? coordinate
        _selectedCoordinate = State(initialValue: initialCoord)
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    // Autocomplete Search across all Iraq (no "in Baghdad only" restriction)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass")
                                .foregroundColor(YabaColors.baghdadGreen)
                            TextField(
                                language.tr("ابحث عن منطقة أو شارع أو معلم...", "Search area, street, or landmark..."),
                                text: $searchQuery
                            )
                            .font(YabaTypography.bodyMedium)
                            .foregroundColor(palette.onSurface)
                            .onChange(of: searchQuery) { next in
                                scheduleAutocomplete(query: next)
                            }
                            if isSearching {
                                ProgressView().scaleEffect(0.8)
                            } else if !searchQuery.isEmpty {
                                Button {
                                    searchQuery = ""
                                    suggestions = []
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(palette.onSurfaceVariant)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 12).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.outline, lineWidth: 1))

                        if !suggestions.isEmpty {
                            VStack(spacing: 0) {
                                ForEach(suggestions.prefix(5)) { item in
                                    Button {
                                        applyAutocompleteSelection(item)
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: "mappin.circle.fill")
                                                .foregroundColor(YabaColors.baghdadGreen)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(item.nameAr.isEmpty ? (item.nameEn ?? "") : item.nameAr)
                                                    .font(YabaTypography.bodyMediumBold)
                                                    .foregroundColor(palette.onSurface)
                                                    .lineLimit(1)
                                                if !item.secondaryText.isEmpty {
                                                    Text(item.secondaryText)
                                                        .font(YabaTypography.labelSmall)
                                                        .foregroundColor(palette.onSurfaceVariant)
                                                        .lineLimit(1)
                                                }
                                            }
                                            Spacer()
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 9)
                                    }
                                    .buttonStyle(.plain)
                                    if item.id != suggestions.prefix(5).last?.id {
                                        Divider()
                                    }
                                }
                            }
                            .background(RoundedRectangle(cornerRadius: 12).fill(palette.surface))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.outline, lineWidth: 1))
                        }
                    }

                    // Interactive Map with Centered Pin + Auto Reverse Geocoding + "My Location" button
                    ZStack {
                        SavedPlacePinPickerMapView(
                            centerCoordinate: $selectedCoordinate,
                            recenterNonce: recenterNonce,
                            onRegionSettled: { coord in
                                if suppressNextGeocode {
                                    suppressNextGeocode = false
                                    return
                                }
                                scheduleReverseGeocode(coord)
                            }
                        )
                        .frame(height: 210)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(palette.outline, lineWidth: 1)
                        )

                        // Centered Floating Pin
                        VStack(spacing: 2) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.system(size: 32))
                                .foregroundColor(YabaColors.baghdadGreen)
                                .background(Circle().fill(YabaColors.pureWhite).padding(5))
                                .shadow(color: Color.black.opacity(0.22), radius: 4, y: 2)
                            Ellipse()
                                .fill(Color.black.opacity(0.22))
                                .frame(width: 10, height: 4)
                        }
                        .offset(y: -14)
                        .allowsHitTesting(false)

                        // My Location Button & Geocoding Status Pill
                        VStack {
                            HStack {
                                if isGeocoding {
                                    HStack(spacing: 6) {
                                        ProgressView().scaleEffect(0.75)
                                        Text(language.tr("تحديد العنوان...", "Resolving address..."))
                                            .font(YabaTypography.labelSmallBold)
                                            .foregroundColor(palette.onSurface)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(YabaColors.pureWhite.opacity(0.94)))
                                    .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                                }
                                Spacer()
                                Button {
                                    movePinToCurrentLocation()
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(systemName: "location.fill")
                                            .font(.system(size: 12, weight: .bold))
                                        Text(language.tr("موقعي الحالي", "My location"))
                                            .font(YabaTypography.labelMediumBold)
                                    }
                                    .foregroundColor(YabaColors.pureWhite)
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7)
                                    .background(Capsule().fill(YabaColors.baghdadGreen))
                                    .shadow(color: Color.black.opacity(0.18), radius: 4, y: 2)
                                }
                                .buttonStyle(.plain)
                            }
                            Spacer()
                            Text(language.tr("حرّك الخريطة لتحديد الموقع بدقة", "Pan map to pinpoint exact spot"))
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(palette.onSurface)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(YabaColors.pureWhite.opacity(0.92)))
                        }
                        .padding(10)
                    }

                    YabaTextField(
                        title: language.tr("اسم المكان", "Place name"),
                        placeholder: language.tr("مثال: البيت، باب الدوام", "e.g. Home, Work Gate"),
                        text: $label
                    )

                    VStack(alignment: .leading, spacing: 6) {
                        Text(language.tr("التصنيف", "Category"))
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(palette.onSurfaceVariant)
                        HStack(spacing: 8) {
                            kindChip("home", title: language.tr("البيت", "Home"))
                            kindChip("work", title: language.tr("الدوام", "Work"))
                            kindChip("other", title: language.tr("آخر", "Other"))
                        }
                    }

                    YabaTextField(
                        title: language.tr("العنوان التفصيلي", "Address"),
                        placeholder: language.tr("المنطقة، الشارع، أو اختر من الخريطة", "Area, street, or pick on map"),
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

                    if let saveErrorMessage {
                        Text(saveErrorMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(palette.error)
                    }

                    YabaPrimaryButton(
                        language.tr("حفظ", "Save"),
                        isLoading: isSaving,
                        isEnabled: !label.trimmingCharacters(in: .whitespaces).isEmpty && !isSaving
                    ) {
                        Task {
                            guard !isSaving else { return }
                            saveErrorMessage = nil
                            isSaving = true
                            defer { isSaving = false }
                            do {
                                _ = try await sessionStore.apiClient.upsertSavedPlace(
                                    id: existingPlace?.id,
                                    label: label.trimmingCharacters(in: .whitespacesAndNewlines),
                                    kind: kind,
                                    address: address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? label : address,
                                    latitude: selectedCoordinate.latitude,
                                    longitude: selectedCoordinate.longitude,
                                    gateLabel: gateLabel.isEmpty ? nil : gateLabel,
                                    landmarkNote: landmarkNote.isEmpty ? nil : landmarkNote
                                )
                                onSaved()
                                dismiss()
                            } catch let apiError as ApiError {
                                saveErrorMessage = apiError.localizedMessage(for: language)
                            } catch {
                                saveErrorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
                            }
                        }
                    }

                    if let existingPlace {
                        Button(language.tr("حذف هذا المكان", "Delete this place")) {
                            Task {
                                guard !isSaving else { return }
                                saveErrorMessage = nil
                                isSaving = true
                                defer { isSaving = false }
                                do {
                                    try await sessionStore.apiClient.deleteSavedPlace(id: existingPlace.id)
                                    onSaved()
                                    dismiss()
                                } catch let apiError as ApiError {
                                    saveErrorMessage = apiError.localizedMessage(for: language)
                                } catch {
                                    saveErrorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
                                }
                            }
                        }
                        .font(YabaTypography.titleSmallBold)
                        .foregroundColor(palette.error)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 6)
                        .disabled(isSaving)
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(
                existingPlace == nil
                    ? language.tr("حفظ نقطة الالتقاط", "Save pickup spot")
                    : language.tr("تعديل المكان المحفوظ", "Edit saved place")
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaV2BackButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    YabaV2CloseButton { dismiss() }
                }
            }
            .onAppear {
                if let p = existingPlace {
                    label = p.label
                    kind = p.category
                    address = p.address
                    gateLabel = p.gateLabel ?? ""
                    landmarkNote = p.landmarkNote ?? ""
                    selectedCoordinate = CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude)
                    suppressNextGeocode = true
                    recenterNonce += 1
                } else {
                    scheduleReverseGeocode(selectedCoordinate)
                }
            }
            .onDisappear {
                geocodeTask?.cancel()
                searchTask?.cancel()
            }
        }
        .environment(\.yabaPalette, YabaSemanticPalette.light)
        .preferredColorScheme(.light)
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func movePinToCurrentLocation() {
        let manager = CLLocationManager()
        let resolved: CLLocationCoordinate2D
        if let liveCoord = manager.location?.coordinate,
           abs(liveCoord.latitude) > 0.001 || abs(liveCoord.longitude) > 0.001 {
            resolved = liveCoord
        } else {
            resolved = coordinate
        }
        selectedCoordinate = resolved
        suppressNextGeocode = false
        recenterNonce += 1
        scheduleReverseGeocode(resolved)
    }

    private func applyAutocompleteSelection(_ item: BaghdadPlaceResult) {
        let chosenCoord = CLLocationCoordinate2D(latitude: item.latitude, longitude: item.longitude)
        let title = item.nameAr.isEmpty ? (item.nameEn ?? "") : item.nameAr
        let resolvedAddress = item.secondaryText.isEmpty || item.secondaryText == title
            ? title
            : "\(title) - \(item.secondaryText)"
        address = resolvedAddress
        if label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            label = title
        }
        searchQuery = ""
        suggestions = []
        suppressNextGeocode = true
        selectedCoordinate = chosenCoord
        recenterNonce += 1
    }

    private func scheduleAutocomplete(query: String) {
        searchTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 2 else {
            suggestions = []
            isSearching = false
            return
        }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 220_000_000)
            guard !Task.isCancelled else { return }
            isSearching = true
            defer { isSearching = false }

            let local = await sessionStore.placesSearchService.search(
                query: trimmed,
                cityId: 1,
                biasLat: selectedCoordinate.latitude,
                biasLng: selectedCoordinate.longitude,
                limit: 8,
                includeAllIraq: true
            )
            guard !Task.isCancelled else { return }
            var merged = local
            let remoteReq = SearchPlacesRequest(
                query: trimmed,
                cityId: 1,
                latitude: selectedCoordinate.latitude,
                longitude: selectedCoordinate.longitude,
                limit: 8
            )
            if let remote = try? await sessionStore.apiClient.searchPlaces(remoteReq), !Task.isCancelled {
                var seen = Set(local.map(\.nameAr))
                for r in remote where !seen.contains(r.nameAr) {
                    seen.insert(r.nameAr)
                    let sec = [r.areaAr, r.districtNameAr, r.governorateNameAr]
                        .compactMap { $0 }
                        .filter { !$0.isEmpty && $0 != r.nameAr }
                        .joined(separator: " · ")
                    merged.append(
                        BaghdadPlaceResult(
                            id: r.id,
                            nameAr: r.nameAr,
                            nameEn: r.nameEn,
                            secondaryText: sec,
                            category: r.category,
                            latitude: r.latitude,
                            longitude: r.longitude,
                            governorateCode: r.governorateCode,
                            governorateNameAr: r.governorateNameAr,
                            serviceAvailable: r.serviceAvailable
                        )
                    )
                }
            }
            suggestions = merged
        }
    }

    private func scheduleReverseGeocode(_ coord: CLLocationCoordinate2D) {
        geocodeTask?.cancel()
        geocodeTask = Task {
            try? await Task.sleep(nanoseconds: 280_000_000)
            guard !Task.isCancelled else { return }
            isGeocoding = true
            defer { isGeocoding = false }

            if let near = await sessionStore.placesSearchService.nearestPlace(
                lat: coord.latitude,
                lng: coord.longitude,
                maxDistanceMeters: 80
            ) {
                let name = near.nameAr.isEmpty ? (near.nameEn ?? "") : near.nameAr
                if !name.isEmpty {
                    address = near.secondaryText.isEmpty ? name : "\(name) - \(near.secondaryText)"
                    return
                }
            }

            let location = CLLocation(latitude: coord.latitude, longitude: coord.longitude)
            let geocoder = CLGeocoder()
            if let placemarks = try? await geocoder.reverseGeocodeLocation(location, preferredLocale: Locale(identifier: "ar_IQ")),
               let first = placemarks.first,
               !Task.isCancelled {
                var parts: [String] = []
                for p in [first.thoroughfare, first.subLocality, first.locality] {
                    if let s = p?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !s.isEmpty,
                       !parts.contains(s) {
                        parts.append(s)
                    }
                }
                if !parts.isEmpty {
                    address = parts.prefix(2).joined(separator: " - ")
                    return
                }
            }

            if let nearby = await sessionStore.placesSearchService.nearestPlace(
                lat: coord.latitude,
                lng: coord.longitude,
                maxDistanceMeters: 250
            ), !Task.isCancelled {
                let name = nearby.nameAr.isEmpty ? (nearby.nameEn ?? "") : nearby.nameAr
                if !name.isEmpty {
                    address = name
                }
            }
        }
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
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 10).fill(active ? YabaColors.baghdadGreen : palette.surface))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? YabaColors.baghdadGreen : palette.outline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

private struct SavedPlacePinPickerMapView: UIViewRepresentable {
    @Binding var centerCoordinate: CLLocationCoordinate2D
    let recenterNonce: Int
    let onRegionSettled: (CLLocationCoordinate2D) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.delegate = context.coordinator
        map.overrideUserInterfaceStyle = .light
        map.showsUserLocation = true
        map.showsCompass = false
        map.showsScale = false
        let region = MKCoordinateRegion(
            center: centerCoordinate,
            span: MKCoordinateSpan(latitudeDelta: 0.008, longitudeDelta: 0.008)
        )
        map.setRegion(region, animated: false)
        context.coordinator.lastRecenterNonce = recenterNonce
        return map
    }

    func updateUIView(_ uiView: MKMapView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.lastRecenterNonce != recenterNonce {
            context.coordinator.lastRecenterNonce = recenterNonce
            let region = MKCoordinateRegion(
                center: centerCoordinate,
                span: uiView.region.span.latitudeDelta > 0.001
                    ? uiView.region.span
                    : MKCoordinateSpan(latitudeDelta: 0.008, longitudeDelta: 0.008)
            )
            uiView.setRegion(region, animated: true)
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var parent: SavedPlacePinPickerMapView
        var lastRecenterNonce: Int = 0

        init(parent: SavedPlacePinPickerMapView) {
            self.parent = parent
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            let center = mapView.centerCoordinate
            DispatchQueue.main.async {
                self.parent.centerCoordinate = center
                self.parent.onRegionSettled(center)
            }
        }
    }
}

// MARK: - Ticket Thread Sheet

private struct SupportTicketThreadSheet: View {
    private let palette = YabaSemanticPalette.light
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
                    YabaV2BackButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    YabaV2CloseButton { dismiss() }
                }
            }
            .task {
                messages = (try? await sessionStore.apiClient.fetchSupportMessages(ticketId: ticket.id)) ?? []
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}
