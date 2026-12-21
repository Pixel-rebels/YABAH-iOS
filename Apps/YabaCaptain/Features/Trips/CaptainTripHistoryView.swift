import SwiftUI
import YabaCore

struct CaptainTripHistoryView: View {
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    @State private var showDateRangeSheet = false
    @State private var customFrom = Calendar.current.date(byAdding: .day, value: -7, to: Date()) ?? Date()
    @State private var customTo = Date()

    private let categories: [(code: String, ar: String, en: String)] = [
        ("all", "الكل", "All"),
        ("completed", "المكتملة", "Completed"),
        ("cancelled", "الملغاة", "Cancelled"),
        ("early_ended", "المنتهية مبكراً", "Early Ended"),
        ("emergency", "الطارئة", "Emergency")
    ]

    private let periods: [(code: String, ar: String, en: String)] = [
        ("all", "الكل", "All"),
        ("today", "اليوم", "Today"),
        ("week", "الأسبوع", "Week"),
        ("month", "الشهر", "Month"),
        ("custom", "فترة مخصصة", "Custom")
    ]

    var body: some View {
        VStack(spacing: 0) {
            CaptainTopSubBar(
                title: language.tr("سجل الرحلات", "Trip History"),
                subtitle: language.tr("كافة رحلاتك مع التصفية والتفاصيل الكاملة", "All your trips with filters & full details"),
                onBack: { store.activeDestination = .homeRadar },
                onRefresh: { Task { await store.loadTripHistory(reset: true) } },
                onOpenMenu: {
                    withAnimation(DesignSystem.Motion.sheetSpring) { store.isDrawerOpen = true }
                },
                hasUnreadBadge: store.unreadNotificationCount > 0
            )

            // Filter Row 1: Category (Green selected border matching Screen 15)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(categories, id: \.code) { cat in
                        let selected = store.historyCategory == cat.code
                        CaptainFilterChip(
                            label: language.tr(cat.ar, cat.en),
                            selected: selected,
                            selectedFill: selected ? CaptainColors.greenTintBg : CaptainColors.surface,
                            selectedBorder: selected ? CaptainColors.greenBright : CaptainColors.cardBorder,
                            selectedText: CaptainColors.textPrimary
                        ) {
                            store.historyCategory = cat.code
                            Task { await store.loadTripHistory(reset: true) }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
            }

            // Filter Row 2: Period (Cream selected border matching Screen 15)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(periods, id: \.code) { per in
                        let selected = store.historyPeriod == per.code
                        CaptainFilterChip(
                            label: language.tr(per.ar, per.en),
                            selected: selected,
                            selectedFill: CaptainColors.surfaceElevated,
                            selectedBorder: CaptainColors.cream,
                            selectedText: CaptainColors.textPrimary
                        ) {
                            if per.code == "custom" {
                                showDateRangeSheet = true
                            } else {
                                store.historyPeriod = per.code
                                store.historyDateFrom = nil
                                store.historyDateTo = nil
                                Task { await store.loadTripHistory(reset: true) }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }

            if store.isLoadingHistory && store.historyTrips.isEmpty {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(0..<4, id: \.self) { _ in
                            CaptainDarkCard {
                                CaptainSkeletonBar(height: 16, width: 140)
                                CaptainSkeletonBar(height: 12)
                                CaptainSkeletonBar(height: 12, width: 200)
                            }
                        }
                    }
                    .padding(16)
                }
            } else if let err = store.historyError, store.historyTrips.isEmpty {
                VStack(spacing: 14) {
                    CaptainDarkCard {
                        Text(err).font(YabaTypography.bodyMedium).foregroundColor(CaptainColors.redSoftInk)
                        Button(language.tr("إعادة المحاولة", "Retry")) {
                            Task { await store.loadTripHistory(reset: true) }
                        }
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(CaptainColors.cream)
                    }
                    Spacer()
                }
                .padding(16)
            } else if store.historyTrips.isEmpty {
                // Exact Empty State Card (Screen 15)
                Spacer()
                CaptainDarkCard(padding: 24) {
                    VStack(spacing: 10) {
                        Image(systemName: "point.topleft.down.curvedto.point.bottomright.up")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(CaptainColors.cream)
                        Text(language.tr("لا توجد رحلات ضمن هذا التصفية", "No trips match this filter"))
                            .font(YabaTypography.titleMediumExtraBold)
                            .foregroundColor(CaptainColors.textPrimary)
                        Text(language.tr("جرّب تغيير نوع الرحلة أو الفترة الزمنية لعرض المزيد.", "Try changing the trip category or period filter."))
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(CaptainColors.textMuted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 24)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(store.historyTrips) { trip in
                            Button {
                                Task { await store.openTripDetail(tripId: trip.id) }
                            } label: {
                                CaptainDarkCard(padding: 14) {
                                    HStack {
                                        Text("#\(trip.shortCode)")
                                            .font(YabaTypography.labelLargeBold)
                                            .foregroundColor(CaptainColors.cream)
                                        Spacer()
                                        Text(BaghdadPeriodClock.formatIqd(trip.finalFareIqd, language: language))
                                            .font(YabaTypography.titleSmallExtraBold)
                                            .foregroundColor(CaptainColors.greenBright)
                                            .yabaTabularNumerals()
                                    }
                                    Text(trip.pickupAddress.isEmpty ? "—" : trip.pickupAddress)
                                        .font(YabaTypography.bodyMediumBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                        .lineLimit(1)
                                    Text(trip.dropoffAddress.isEmpty ? "—" : trip.dropoffAddress)
                                        .font(YabaTypography.bodySmall)
                                        .foregroundColor(CaptainColors.textMuted)
                                        .lineLimit(1)
                                    HStack {
                                        Text(BaghdadPeriodClock.formatBaghdadIsoDateTime(trip.completedAt ?? trip.cancelledAt ?? trip.requestedAt))
                                            .font(YabaTypography.labelSmall)
                                            .foregroundColor(CaptainColors.textMuted)
                                        Spacer()
                                        Text(trip.status)
                                            .font(YabaTypography.labelSmallBold)
                                            .foregroundColor(CaptainColors.cream)
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }

                        if store.historyHasMore {
                            Button {
                                Task { await store.loadTripHistory(reset: false) }
                            } label: {
                                Text(store.isLoadingMoreHistory ? language.tr("جاري التحميل...", "Loading...") : language.tr("تحميل المزيد", "Load more"))
                                    .font(YabaTypography.labelLargeBold)
                                    .foregroundColor(CaptainColors.cream)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 44)
                                    .background(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cream, lineWidth: 1))
                            }
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(CaptainColors.bgDeep.ignoresSafeArea())
        .task {
            if store.historyTrips.isEmpty {
                await store.loadTripHistory(reset: true)
            }
        }
        .sheet(isPresented: $showDateRangeSheet) {
            NavigationStack {
                Form {
                    DatePicker(language.tr("من تاريخ", "From"), selection: $customFrom, displayedComponents: .date)
                    DatePicker(language.tr("إلى تاريخ", "To"), selection: $customTo, displayedComponents: .date)
                }
                .navigationTitle(language.tr("فترة مخصصة", "Custom Period"))
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(language.tr("تطبيق", "Apply")) {
                            let fmt = DateFormatter()
                            fmt.locale = Locale(identifier: "en_US_POSIX")
                            fmt.dateFormat = "yyyy-MM-dd"
                            store.historyPeriod = "custom"
                            store.historyDateFrom = fmt.string(from: customFrom)
                            store.historyDateTo = fmt.string(from: customTo)
                            showDateRangeSheet = false
                            Task { await store.loadTripHistory(reset: true) }
                        }
                    }
                    ToolbarItem(placement: .cancellationAction) {
                        Button(language.tr("إلغاء", "Cancel")) { showDateRangeSheet = false }
                    }
                }
            }
        }
        .sheet(isPresented: Binding(
            get: { store.selectedTripDetail != nil },
            set: { if !$0 { store.selectedTripDetail = nil } }
        )) {
            if let detail = store.selectedTripDetail {
                NavigationStack {
                    ScrollView {
                        VStack(spacing: 12) {
                            CaptainDarkCard {
                                CaptainAccountingRow(label: language.tr("الرمز", "Code"), value: "#\(detail.trip.shortCode)", valueColor: CaptainColors.cream)
                                CaptainAccountingRow(label: language.tr("الأجرة", "Fare"), value: BaghdadPeriodClock.formatIqd(detail.trip.finalFareIqd, language: language), valueColor: CaptainColors.greenBright, isBold: true)
                                if let pName = detail.passengerName {
                                    CaptainAccountingRow(label: language.tr("الراكب", "Passenger"), value: pName)
                                }
                                CaptainAccountingRow(label: language.tr("الانطلاق", "Pickup"), value: detail.trip.pickupAddress)
                                CaptainAccountingRow(label: language.tr("الوجهة", "Dropoff"), value: detail.trip.dropoffAddress)
                            }
                        }
                        .padding(16)
                    }
                    .background(CaptainColors.bgDeep.ignoresSafeArea())
                    .navigationTitle(language.tr("تفاصيل الرحلة", "Trip Detail"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(language.tr("إغلاق", "Close")) { store.selectedTripDetail = nil }
                        }
                    }
                }
                .environment(\.layoutDirection, language.layoutDirection)
            }
        }
    }
}
