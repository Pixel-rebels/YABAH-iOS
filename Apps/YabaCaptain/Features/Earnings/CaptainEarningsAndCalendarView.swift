import SwiftUI
import YabaCore

struct CaptainEarningsAndCalendarView: View {
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    @State private var activeTab: Int = 0 // 0 = الملخص, 1 = التقويم المالي

    var body: some View {
        let monthTitle = "\(BaghdadPeriodClock.monthName(month: store.selectedMonth, language: language)) \(store.selectedYear)"
        let nextMonth = BaghdadPeriodClock.stepMonth(year: store.selectedYear, month: store.selectedMonth, deltaMonths: 1)
        let canStepForward = !BaghdadPeriodClock.isFutureMonth(year: nextMonth.year, month: nextMonth.month)

        VStack(spacing: 0) {
            CaptainTopSubBar(
                title: language.tr("الأرباح والإحصائيات", "Earnings & Statistics"),
                subtitle: language.tr("توقيت بغداد • عرض شهري بدون تصفير المحفظة", "Baghdad time • Monthly view (never resets)"),
                onBack: { store.activeDestination = .homeRadar },
                onRefresh: {
                    Task {
                        async let s: () = store.loadFinancialSummary()
                        async let c: () = store.loadFinancialCalendar()
                        async let p: () = store.loadProInsights()
                        _ = await (s, c, p)
                    }
                },
                onOpenMenu: {
                    withAnimation(DesignSystem.Motion.sheetSpring) { store.isDrawerOpen = true }
                },
                hasUnreadBadge: store.unreadNotificationCount > 0
            )

            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // Sub-Tabs: الملخص | التقويم المالي (Screens 10 & 14)
                    HStack(spacing: 6) {
                        tabPill(title: language.tr("الملخص", "Summary"), selected: activeTab == 0) {
                            activeTab = 0
                        }
                        tabPill(title: language.tr("التقويم المالي", "Financial Calendar"), selected: activeTab == 1) {
                            activeTab = 1
                            if store.financialCalendar == nil {
                                Task { await store.loadFinancialCalendar() }
                            }
                        }
                    }
                    .padding(4)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CaptainColors.surface))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1))

                    // Month Switcher: < كانون الأول 2026 >
                    HStack {
                        Button {
                            Task { await store.stepMonth(-1) }
                        } label: {
                            Image(systemName: language.isRTL ? "chevron.right" : "chevron.left")
                                .foregroundColor(CaptainColors.textPrimary)
                                .frame(width: 38, height: 38)
                        }

                        Spacer()
                        HStack(spacing: 8) {
                            Image(systemName: "calendar")
                                .foregroundColor(CaptainColors.cream)
                            Text(monthTitle)
                                .font(YabaTypography.titleMediumExtraBold)
                                .foregroundColor(CaptainColors.textPrimary)
                        }
                        Spacer()

                        Button {
                            if canStepForward {
                                Task { await store.stepMonth(1) }
                            }
                        } label: {
                            Image(systemName: language.isRTL ? "chevron.left" : "chevron.right")
                                .foregroundColor(canStepForward ? CaptainColors.textPrimary : CaptainColors.textMuted.opacity(0.3))
                                .frame(width: 38, height: 38)
                        }
                        .disabled(!canStepForward)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CaptainColors.surface))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1))

                    if activeTab == 0 {
                        summaryContent(monthTitle: monthTitle)
                        suggestedWorkHoursCard
                    } else {
                        calendarContent(monthTitle: monthTitle)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
            }
        }
        .background(CaptainColors.bgDeep.ignoresSafeArea())
        .task {
            if store.financialSummary == nil {
                await store.loadFinancialSummary()
            }
            if store.financialCalendar == nil {
                await store.loadFinancialCalendar()
            }
            await store.loadProInsights()
        }
        .sheet(isPresented: Binding(
            get: { store.selectedDayDate != nil },
            set: { if !$0 { store.selectedDayDate = nil } }
        )) {
            dayDetailsSheet
                .presentationDetents([.medium, .large])
        }
    }

    private func tabPill(title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(YabaTypography.titleSmallExtraBold)
                .foregroundColor(selected ? CaptainColors.creamDarkInk : CaptainColors.textMuted)
                .frame(maxWidth: .infinity)
                .frame(height: 42)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(selected ? CaptainColors.cream : Color.clear)
                )
        }
    }

    // MARK: - Summary Tab (Screens 09, 10, 11, 12, 13)

    @ViewBuilder
    private func summaryContent(monthTitle: String) -> some View {
        if store.isLoadingEarnings && store.financialSummary == nil {
            VStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { _ in
                    CaptainDarkCard {
                        CaptainSkeletonBar(height: 16, width: 120)
                        CaptainSkeletonBar(height: 28)
                    }
                }
            }
        } else if let err = store.earningsError, store.financialSummary == nil {
            CaptainDarkCard {
                Text(err)
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(CaptainColors.redSoftInk)
                Button {
                    Task { await store.loadFinancialSummary() }
                } label: {
                    Text(language.tr("إعادة المحاولة", "Retry"))
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(CaptainColors.creamDarkInk)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(Capsule().fill(CaptainColors.cream))
                }
            }
        } else {
            let s = store.financialSummary ?? CaptainFinancialSummary()
            let m = s.month

            // Period Switcher: اليوم | الأسبوع | الشهر (Screen 10)
            HStack(spacing: 8) {
                periodPill(code: "today", title: language.tr("اليوم", "Today"))
                periodPill(code: "week", title: language.tr("الأسبوع", "Week"))
                periodPill(code: "month", title: language.tr("الشهر", "Month"))
            }

            // Hero Period Earnings + 7-day strip (Screen 10)
            let heroAmount: Int = {
                switch store.earningsPeriodFilter {
                case "today": return s.today.grossTripRevenueIqd
                case "month": return m.grossTripRevenueIqd
                default: return s.week.grossTripRevenueIqd
                }
            }()
            let heroTrips: Int = {
                switch store.earningsPeriodFilter {
                case "today": return s.today.completedTrips
                case "month": return m.completedTrips
                default: return s.week.completedTrips
                }
            }()
            let heroTitle: String = {
                switch store.earningsPeriodFilter {
                case "today": return language.tr("إجمالي أرباح اليوم", "Total Today Earnings")
                case "month": return language.tr("إجمالي أرباح الشهر", "Total Month Earnings")
                default: return language.tr("إجمالي أرباح الأسبوع", "Total Week Earnings")
                }
            }()

            CaptainDarkCard {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(heroTitle)
                            .font(YabaTypography.bodyMedium)
                            .foregroundColor(CaptainColors.textMuted)
                        Text(BaghdadPeriodClock.formatIqd(heroAmount, language: language))
                            .font(YabaTypography.displayLarge)
                            .foregroundColor(CaptainColors.textPrimary)
                            .yabaTabularNumerals()
                    }
                    Spacer()
                    Text(language.tr("\(heroTrips) رحلة", "\(heroTrips) trips"))
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(CaptainColors.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(CaptainColors.card))
                }

                let chartPoints = Array((store.financialSummary?.dailyChart ?? []).filter { !$0.isFuture }.suffix(7))
                let maxChartVal = max(1, chartPoints.map(\.grossRevenueIqd).max() ?? 1)
                if !chartPoints.isEmpty {
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(chartPoints) { point in
                            let ratio = CGFloat(point.grossRevenueIqd) / CGFloat(maxChartVal)
                            let barHeight = max(6, 54 * ratio)
                            VStack(spacing: 5) {
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(point.isToday ? CaptainColors.cream : CaptainColors.amberGold.opacity(0.75))
                                    .frame(height: barHeight)
                                Text("\(point.day)")
                                    .font(YabaTypography.labelSmall)
                                    .foregroundColor(point.isToday ? CaptainColors.cream : CaptainColors.textMuted)
                                    .yabaTabularNumerals()
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .frame(height: 82, alignment: .bottom)
                    .padding(.top, 4)
                } else {
                    let days = language.isRTL
                        ? ["سبت", "أحد", "اثنين", "ثلاثاء", "أربعاء", "خميس", "جمعة"]
                        : ["Sat", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri"]
                    HStack(spacing: 8) {
                        ForEach(days, id: \.self) { day in
                            VStack(spacing: 8) {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(CaptainColors.cardBorder)
                                    .frame(height: 6)
                                Text(day)
                                    .font(YabaTypography.labelSmall)
                                    .foregroundColor(CaptainColors.textMuted)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.top, 4)
                }

                Text(
                    language.tr(
                        "ستظهر أرباحك اليومية والرسوم البيانية هنا تلقائياً فور إتمام رحلاتك.",
                        "Your daily earnings and charts appear here automatically after completing rides."
                    )
                )
                .font(YabaTypography.bodySmall)
                .foregroundColor(CaptainColors.textMuted)
            }

            // 3 Quick Stat Tiles: الرحلات | القبول | التقييم (Screen 10)
            let ratingText: String = {
                if let avg = store.profileStatus?.ratingAvg, (store.profileStatus?.ratingCount ?? 0) > 0 {
                    return String(format: "%.1f", avg)
                }
                return "—"
            }()
            HStack(spacing: 10) {
                triMetricBox(value: "\(heroTrips) \(language.tr("رحلة", "trips"))", label: language.tr("الرحلات", "Trips"), color: CaptainColors.textPrimary)
                triMetricBox(value: "\(store.profileStatus?.acceptanceRatePct ?? 100)%", label: language.tr("القبول", "Acceptance"), color: CaptainColors.greenBright)
                triMetricBox(value: ratingText, label: language.tr("التقييم", "Rating"), color: CaptainColors.amberGold)
            }

            // Green-accent Subscription + Wallet Strip (Screens 10 & 11)
            subscriptionWalletCard(s: s)

            // 2x2 Revenue Grid (Screen 11)
            HStack(spacing: 10) {
                kpiSquareCard(
                    title: language.tr("إيراد اليوم", "Today"),
                    value: BaghdadPeriodClock.formatIqd(s.today.grossTripRevenueIqd, language: language),
                    sub: language.tr("\(s.today.completedTrips) رحلة مكتملة", "\(s.today.completedTrips) completed"),
                    color: CaptainColors.greenBright
                )
                kpiSquareCard(
                    title: language.tr("هذا الأسبوع", "This Week"),
                    value: BaghdadPeriodClock.formatIqd(s.week.grossTripRevenueIqd, language: language),
                    sub: language.tr("\(s.week.completedTrips) رحلة مكتملة", "\(s.week.completedTrips) completed"),
                    color: CaptainColors.cream
                )
            }
            HStack(spacing: 10) {
                kpiSquareCard(
                    title: language.tr("الشهر المحدد", "Selected Month"),
                    value: BaghdadPeriodClock.formatIqd(m.grossTripRevenueIqd, language: language),
                    sub: "\(monthTitle) • \(m.completedTrips) \(language.tr("رحلة", "trips"))",
                    color: CaptainColors.textPrimary
                )
                kpiSquareCard(
                    title: language.tr("منذ إنشاء الحساب", "All-Time"),
                    value: BaghdadPeriodClock.formatIqd(s.allTime.grossTripRevenueIqd, language: language),
                    sub: language.tr("\(s.allTime.completedTrips) رحلة مكتملة", "\(s.allTime.completedTrips) trips"),
                    color: CaptainColors.amberGold
                )
            }

            // Performance Metrics 2x3 (Screen 11)
            CaptainDarkCard {
                Text(language.tr("مؤشرات الأداء لشهر \(monthTitle)", "Performance Metrics (\(monthTitle))"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(CaptainColors.textPrimary)

                HStack(spacing: 10) {
                    miniStatBox(title: language.tr("الرحلات المكتملة", "Completed"), value: "\(m.completedTrips)", color: CaptainColors.greenBright)
                    miniStatBox(title: language.tr("متوسط الأجرة", "Avg Fare"), value: BaghdadPeriodClock.formatIqd(m.avgFareIqd, language: language), color: CaptainColors.cream)
                }
                HStack(spacing: 10) {
                    miniStatBox(title: language.tr("متوسط اليومي", "Avg Daily"), value: BaghdadPeriodClock.formatIqd(m.avgDailyRevenueIqd, language: language), color: CaptainColors.textPrimary)
                    miniStatBox(title: language.tr("أيام العمل", "Working Days"), value: "\(m.workingDays)", color: CaptainColors.amberGold)
                }
                HStack(spacing: 10) {
                    let km = String(format: "%.1f", Double(m.totalDistanceM) / 1000.0)
                    miniStatBox(title: language.tr("المسافة المدفوعة", "Paid Distance"), value: "\(km) \(language.tr("كم", "km"))", color: CaptainColors.cream)
                    miniStatBox(
                        title: language.tr("ملغاة / مبكرة / طارئة", "Canc / Early / Emg"),
                        value: "\(m.cancelledTrips) / \(m.earlyEndedTrips) / \(m.emergencyTrips)",
                        color: CaptainColors.textMuted
                    )
                }
            }

            // Comparison vs Previous Month (Screen 12)
            comparisonCard(comp: s.comparison)

            // 7-Row Accounting Breakdown + Disclaimer (Screen 12)
            accountingBreakdownCard(m: m, noteAr: s.accountingNoteAr)

            // Daily Chart (Screen 13)
            dailyRevenueChartCard(points: s.dailyChart, monthTitle: monthTitle)

            // Last 6 Months Chart (Screen 13)
            monthlyRevenueChartCard(points: s.monthlyChart)
        }
    }

    private func periodPill(code: String, title: String) -> some View {
        let selected = store.earningsPeriodFilter == code
        return Button {
            CaptainSoundManager.shared.playInteractiveTap()
            store.earningsPeriodFilter = code
        } label: {
            Text(title)
                .font(YabaTypography.titleSmallExtraBold)
                .foregroundColor(selected ? CaptainColors.creamDarkInk : CaptainColors.textSecondary)
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(
                    Capsule().fill(selected ? CaptainColors.cream : CaptainColors.surface)
                )
                .overlay(
                    Capsule().stroke(selected ? CaptainColors.cream : CaptainColors.cardBorder, lineWidth: 1)
                )
        }
    }

    private func triMetricBox(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 6) {
            Text(value)
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(color)
                .yabaTabularNumerals()
            Text(label)
                .font(YabaTypography.labelSmall)
                .foregroundColor(CaptainColors.textMuted)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.surface))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(CaptainColors.cardBorder, lineWidth: 1))
    }

    private func subscriptionWalletCard(s: CaptainFinancialSummary) -> some View {
        let phase = CaptainSubscriptionRules.phase(
            subscription: store.profileStatus?.subscription,
            trial: store.profileStatus?.trial
        )
        let statusPillText: String = {
            switch phase {
            case .activePaid(_, let days):
                return language.tr("نشط • \(BaghdadPeriodClock.daysCountText(days, language: language))", "Active • \(days)d")
            case .trial(let days, _, _, _):
                return language.tr("تجربة • \(BaghdadPeriodClock.daysCountText(days, language: language))", "Trial • \(days)d")
            case .expired:
                return language.tr("منتهي", "Expired")
            case .none:
                return language.tr("غير مفعل", "Inactive")
            }
        }()

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(store.profileStatus?.subscriptionPlanNameAr ?? language.tr("الاشتراك الشهري لكابتن يابه", "YABA Captain Monthly Subscription"))
                        .font(YabaTypography.titleMediumExtraBold)
                        .foregroundColor(CaptainColors.textPrimary)
                    if store.uiFeatures.walletEnabled {
                        Text(
                            language.tr(
                                "رصيد المحفظة: \(BaghdadPeriodClock.formatIqd(s.wallet.balanceIqd, language: language))",
                                "Wallet balance: \(BaghdadPeriodClock.formatIqd(s.wallet.balanceIqd, language: language))"
                            )
                        )
                        .font(YabaTypography.bodyMedium)
                        .foregroundColor(CaptainColors.textMuted)
                    }
                }
                Spacer()
                Text(statusPillText)
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(CaptainColors.greenBright)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(CaptainColors.greenTintBg))
                    .overlay(Capsule().stroke(CaptainColors.greenBorder, lineWidth: 1))
            }

            Button {
                store.activeDestination = .subscriptions
            } label: {
                Text(language.tr("إدارة المحفظة والاشتراك", "Manage Wallet & Subscription"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(CaptainColors.creamDarkInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.cream))
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18).fill(CaptainColors.surface))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(CaptainColors.greenBorder, lineWidth: 1))
    }

    private func kpiSquareCard(title: String, value: String, sub: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(YabaTypography.labelMedium)
                .foregroundColor(CaptainColors.textMuted)
            Text(value)
                .font(YabaTypography.headlineSmallExtraBold)
                .foregroundColor(color)
                .yabaTabularNumerals()
                .lineLimit(1)
            Text(sub)
                .font(YabaTypography.labelSmall)
                .foregroundColor(CaptainColors.textMuted)
                .lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16).fill(CaptainColors.surface))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(CaptainColors.cardBorder, lineWidth: 1))
    }

    private func miniStatBox(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(YabaTypography.labelSmall)
                .foregroundColor(CaptainColors.textMuted)
                .lineLimit(1)
            Text(value)
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(color)
                .yabaTabularNumerals()
                .lineLimit(1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.card))
    }

    private func comparisonCard(comp: CaptainPeriodComparison) -> some View {
        let prevName = comp.previousMonth > 0
            ? "\(BaghdadPeriodClock.monthName(month: comp.previousMonth, language: language)) \(comp.previousYear)"
            : language.tr("الشهر السابق", "Previous Month")
        let isPositive = comp.deltaIqd >= 0

        return HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill((isPositive ? CaptainColors.greenBright : CaptainColors.redDanger).opacity(0.16))
                    .frame(width: 42, height: 42)
                Image(systemName: isPositive ? "chart.line.uptrend.xyaxis" : "chart.line.downtrend.xyaxis")
                    .foregroundColor(isPositive ? CaptainColors.greenBright : CaptainColors.redSoftInk)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(language.tr("مقارنة مع نفس الفترة من \(prevName)", "Comparison vs same period in \(prevName)"))
                    .font(YabaTypography.labelMedium)
                    .foregroundColor(CaptainColors.textMuted)
                Text(BaghdadPeriodClock.formatIqd(comp.deltaIqd, language: language))
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(isPositive ? CaptainColors.greenBright : CaptainColors.redSoftInk)
                    .yabaTabularNumerals()
                Text(
                    language.tr(
                        "الفترة الحالية: \(BaghdadPeriodClock.formatIqd(comp.currentPeriodRevenueIqd, language: language)) (\(comp.currentPeriodTrips) رحلة) · السابقة: \(BaghdadPeriodClock.formatIqd(comp.previousPeriodRevenueIqd, language: language)) (\(comp.previousPeriodTrips) رحلة)",
                        "Current: \(BaghdadPeriodClock.formatIqd(comp.currentPeriodRevenueIqd, language: language)) (\(comp.currentPeriodTrips)) · Prev: \(BaghdadPeriodClock.formatIqd(comp.previousPeriodRevenueIqd, language: language)) (\(comp.previousPeriodTrips))"
                    )
                )
                .font(YabaTypography.labelSmall)
                .foregroundColor(CaptainColors.textMuted)
            }
            Spacer()
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18).fill(CaptainColors.surface))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(CaptainColors.greenBorder, lineWidth: 1))
    }

    private func accountingBreakdownCard(m: CaptainMonthFinancials, noteAr: String) -> some View {
        CaptainDarkCard {
            Text(language.tr("التفصيل المالي والمحاسبي", "Accounting & Settlement Breakdown"))
                .font(YabaTypography.titleSmallExtraBold)
                .foregroundColor(CaptainColors.textPrimary)

            CaptainAccountingRow(
                label: language.tr("إجمالي إيرادات الرحلات", "Gross trip revenue"),
                value: BaghdadPeriodClock.formatIqd(m.grossTripRevenueIqd, language: language),
                isBold: true
            )
            CaptainAccountingRow(
                label: language.tr("الرسوم والعمولات المسجلة", "Recorded fees & commissions"),
                value: BaghdadPeriodClock.formatIqd(m.recordedFeesIqd, language: language),
                valueColor: CaptainColors.amberGold
            )
            CaptainAccountingRow(
                label: language.tr("الصافي بعد الرسوم المسجلة", "Net after recorded fees"),
                value: BaghdadPeriodClock.formatIqd(m.netAfterRecordedFeesIqd, language: language),
                valueColor: CaptainColors.greenBright,
                isBold: true
            )

            Divider().background(CaptainColors.cardBorder)

            CaptainAccountingRow(
                label: language.tr("المستحق للدفع (Payable)", "Total payable"),
                value: BaghdadPeriodClock.formatIqd(m.payableIqd, language: language)
            )
            CaptainAccountingRow(
                label: language.tr("المقبوض فعلياً", "Actually collected"),
                value: BaghdadPeriodClock.formatIqd(m.actuallyCollectedIqd, language: language),
                valueColor: CaptainColors.greenBright,
                isBold: true
            )
            CaptainAccountingRow(
                label: language.tr("• نقد محصّل ومؤكد", "• Cash collected"),
                value: BaghdadPeriodClock.formatIqd(m.cashCollectedIqd, language: language),
                valueColor: CaptainColors.textMuted
            )
            CaptainAccountingRow(
                label: language.tr("• نقد بانتظار التأكيد", "• Cash pending confirmation"),
                value: BaghdadPeriodClock.formatIqd(m.cashPendingIqd, language: language),
                valueColor: m.cashPendingIqd > 0 ? CaptainColors.amberGold : CaptainColors.textMuted
            )

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle.fill")
                    .foregroundColor(CaptainColors.cream)
                Text(
                    (!noteAr.isEmpty && language == .arabic)
                        ? noteAr
                        : language.tr(
                            "الأرقام تمثل إجمالي إيرادات الرحلات المعتمدة بعد التسوية المالية (لا تشمل خصم مصاريف الوقود أو الصيانة الشخصية).",
                            "Figures reflect approved trip revenue after settlement (excluding personal fuel or maintenance costs)."
                        )
                )
                .font(YabaTypography.labelSmall)
                .foregroundColor(CaptainColors.textMuted)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.card))
        }
    }

    private func dailyRevenueChartCard(points: [CaptainDailyChartPoint], monthTitle: String) -> some View {
        let maxVal = max(1, points.map(\.grossRevenueIqd).max() ?? 0)
        let peak = points.map(\.grossRevenueIqd).max() ?? 0
        let count = max(1, points.count)

        return CaptainDarkCard {
            HStack {
                Text(language.tr("الإيراد اليومي خلال \(monthTitle)", "Daily Revenue (\(monthTitle))"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(CaptainColors.textPrimary)
                Spacer()
                Text(language.tr("الأعلى: ", "Peak: ") + BaghdadPeriodClock.formatIqd(peak, language: language))
                    .font(YabaTypography.labelSmall)
                    .foregroundColor(CaptainColors.cream)
            }

            GeometryReader { geo in
                let gap: CGFloat = 3
                let barW = max(3, (geo.size.width - gap * CGFloat(max(0, count - 1))) / CGFloat(count))
                HStack(alignment: .bottom, spacing: gap) {
                    ForEach(0..<count, id: \.self) { idx in
                        let pt = idx < points.count ? points[idx] : nil
                        let rev = pt?.grossRevenueIqd ?? 0
                        let ratio = Double(rev) / Double(maxVal)
                        let h = rev > 0 ? max(8, CGFloat(ratio) * 90) : 4
                        let color: Color = (pt?.isToday == true)
                            ? CaptainColors.cream
                            : (rev > 0 ? CaptainColors.greenBright : CaptainColors.card)
                        RoundedRectangle(cornerRadius: 3)
                            .fill(color)
                            .frame(width: barW, height: h)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
            .frame(height: 100)

            HStack {
                Text("1")
                Spacer()
                Text("\(max(1, count / 2))")
                Spacer()
                Text("\(max(30, count))")
            }
            .font(YabaTypography.labelSmall)
            .foregroundColor(CaptainColors.textMuted)
        }
    }

    private func monthlyRevenueChartCard(points: [CaptainMonthlyChartPoint]) -> some View {
        let displayPoints: [(label: String, revenue: Int, highlight: Bool)] = {
            if !points.isEmpty {
                return points.enumerated().map { idx, pt in
                    (pt.label.isEmpty ? "\(pt.year)-\(String(format: "%02d", pt.month))" : pt.label, pt.grossRevenueIqd, idx == points.count - 1)
                }
            }
            let cur = BaghdadPeriodClock.currentYearMonth()
            return (0..<6).reversed().map { offset in
                let ym = BaghdadPeriodClock.stepMonth(year: cur.year, month: cur.month, deltaMonths: -offset)
                return ("\(ym.year)-\(String(format: "%02d", ym.month))", 0, offset == 0)
            }
        }()
        let maxVal = max(1, displayPoints.map(\.revenue).max() ?? 0)

        return CaptainDarkCard {
            Text(language.tr("إيرادات آخر 6 أشهر", "Last 6 Months Revenue"))
                .font(YabaTypography.titleSmallExtraBold)
                .foregroundColor(CaptainColors.textPrimary)

            HStack(alignment: .bottom, spacing: 10) {
                ForEach(Array(displayPoints.enumerated()), id: \.offset) { _, pt in
                    VStack(spacing: 6) {
                        let ratio = Double(pt.revenue) / Double(maxVal)
                        let h = pt.revenue > 0 ? max(10, CGFloat(ratio) * 76) : 5
                        RoundedRectangle(cornerRadius: 4)
                            .fill(pt.highlight ? CaptainColors.cream : CaptainColors.cardBorder)
                            .frame(height: h)
                        Text(pt.label)
                            .font(YabaTypography.labelSmall)
                            .foregroundColor(CaptainColors.textMuted)
                            .lineLimit(1)
                        Text(BaghdadPeriodClock.compactIqd(pt.revenue))
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(CaptainColors.textPrimary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 8)
        }
    }

    private var suggestedWorkHoursCard: some View {
        CaptainDarkCard {
            HStack {
                HStack(spacing: 8) {
                    Image(systemName: "clock")
                        .foregroundColor(CaptainColors.amberGold)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(language.tr("ساعات العمل المقترحة", "Suggested Work Hours"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.textPrimary)
                        Text(language.tr("توقّع من السجل التاريخي", "Historical Forecast"))
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(CaptainColors.cream)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(CaptainColors.card))
                    }
                }
                Spacer()
                Button {
                    Task { await store.loadProInsights() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .foregroundColor(CaptainColors.cream)
                        .frame(width: 34, height: 34)
                }
            }

            Text(
                language.tr(
                    "ملاحظة: هذه الأوقات مبنية على «توقّع من السجل التاريخي» وليست «الطلب الحالي المباشر».",
                    "Note: Based on historical patterns rather than live real-time demand."
                )
            )
            .font(YabaTypography.bodySmall)
            .foregroundColor(CaptainColors.textMuted)

            if store.isLoadingProInsights {
                ProgressView().tint(CaptainColors.cream)
            } else if store.proInsights.suggestedWorkHours.isEmpty {
                Text(
                    language.tr(
                        "البيانات التاريخية غير كافية بعد لبناء توقع ساعات العمل في محافظتك.",
                        "Historical data is not sufficient yet to forecast peak hours in your area."
                    )
                )
                .font(YabaTypography.bodySmall)
                .foregroundColor(CaptainColors.textMuted)
            } else {
                ForEach(store.proInsights.suggestedWorkHours) { slot in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(slot.dayLabelAr)
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(CaptainColors.cream)
                            Text(slot.timeWindowAr)
                                .font(YabaTypography.titleSmall)
                                .foregroundColor(CaptainColors.textPrimary)
                        }
                        Spacer()
                        Text(slot.demandLevel)
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(CaptainColors.greenBright)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.card))
                }
            }
        }
    }

    // MARK: - Financial Calendar Tab (Screen 14)

    @ViewBuilder
    private func calendarContent(monthTitle: String) -> some View {
        let cal = store.financialCalendar
        CaptainDarkCard {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(language.tr("إجمالي \(monthTitle)", "Total for \(monthTitle)"))
                        .font(YabaTypography.labelMedium)
                        .foregroundColor(CaptainColors.textMuted)
                    Text(BaghdadPeriodClock.formatIqd(cal?.monthTotalRevenueIqd ?? 0, language: language))
                        .font(YabaTypography.headlineSmallExtraBold)
                        .foregroundColor(CaptainColors.greenBright)
                        .yabaTabularNumerals()
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(language.tr("\(cal?.monthCompletedTrips ?? 0) رحلة مكتملة", "\(cal?.monthCompletedTrips ?? 0) completed"))
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(CaptainColors.textPrimary)
                    Text(language.tr("\(cal?.workingDays ?? 0) يوم عمل", "\(cal?.workingDays ?? 0) work days"))
                        .font(YabaTypography.labelSmall)
                        .foregroundColor(CaptainColors.cream)
                }
            }
        }

        let headers = language.isRTL
            ? ["سبت", "أحد", "اثنين", "ثلاثاء", "أربعاء", "خميس", "جمعة"]
            : ["Sat", "Sun", "Mon", "Tue", "Wed", "Thu", "Fri"]
        let offset = BaghdadPeriodClock.saturdayBasedFirstDayOffset(year: store.selectedYear, month: store.selectedMonth)
        let days = cal?.days ?? []
        let cells: [CaptainCalendarDay?] = Array(repeating: nil, count: offset) + days.map { Optional($0) }

        CaptainDarkCard(padding: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 6) {
                ForEach(headers, id: \.self) { h in
                    Text(h)
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(CaptainColors.textMuted)
                        .frame(maxWidth: .infinity)
                }

                ForEach(0..<cells.count, id: \.self) { idx in
                    if let day = cells[idx] {
                        Button {
                            if !day.isFuture {
                                Task { await store.loadDayDetails(date: day.date) }
                            }
                        } label: {
                            VStack(spacing: 4) {
                                Text("\(day.day)")
                                    .font(YabaTypography.labelMediumBold)
                                    .foregroundColor(
                                        day.isFuture ? CaptainColors.textMuted.opacity(0.4)
                                        : (day.isToday ? CaptainColors.cream : CaptainColors.textPrimary)
                                    )
                                if !day.isFuture {
                                    Text(day.hasCompletedTrips ? BaghdadPeriodClock.compactIqd(day.grossRevenueIqd) : "—")
                                        .font(YabaTypography.labelSmall)
                                        .foregroundColor(day.hasCompletedTrips ? CaptainColors.greenBright : CaptainColors.textMuted.opacity(0.5))
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(
                                        day.isFuture ? CaptainColors.bgDeep.opacity(0.5)
                                        : (day.isToday ? CaptainColors.cream.opacity(0.16)
                                        : (day.hasCompletedTrips ? CaptainColors.greenTintBg : CaptainColors.card))
                                    )
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(
                                        day.isToday ? CaptainColors.cream
                                        : (day.hasCompletedTrips && !day.isFuture ? CaptainColors.greenBorder : CaptainColors.cardBorder.opacity(day.isFuture ? 0.35 : 0.8)),
                                        lineWidth: day.isToday ? 1.8 : 1
                                    )
                            )
                        }
                        .disabled(day.isFuture)
                    } else {
                        Color.clear.frame(height: 56)
                    }
                }
            }

            // Legend (Screen 14)
            HStack {
                legendDot(color: CaptainColors.greenBright, label: language.tr("أيام عمل", "Worked"))
                Spacer()
                legendDot(color: CaptainColors.cream, label: language.tr("اليوم", "Today"))
                Spacer()
                legendDot(color: CaptainColors.card, label: language.tr("بلا رحلات", "0 trips"))
                Spacer()
                legendDot(color: CaptainColors.textMuted.opacity(0.4), label: language.tr("قادمة", "Upcoming"))
            }
            .padding(.top, 6)
        }
    }

    private func legendDot(color: Color, label: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(label)
                .font(YabaTypography.labelSmall)
                .foregroundColor(CaptainColors.textMuted)
        }
    }

    private var dayDetailsSheet: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    if store.isLoadingDayDetails {
                        ProgressView().tint(CaptainColors.cream).padding(24)
                    } else if let d = store.dayDetails {
                        CaptainDarkCard {
                            CaptainAccountingRow(
                                label: language.tr("إجمالي اليوم", "Day Revenue"),
                                value: BaghdadPeriodClock.formatIqd(d.grossRevenueIqd, language: language),
                                valueColor: CaptainColors.greenBright,
                                isBold: true
                            )
                            CaptainAccountingRow(
                                label: language.tr("الرحلات المكتملة", "Completed Trips"),
                                value: "\(d.completedTrips)"
                            )
                        }
                        if d.trips.isEmpty {
                            Text(language.tr("لا توجد رحلات في هذا اليوم.", "No trips on this day."))
                                .font(YabaTypography.bodyMedium)
                                .foregroundColor(CaptainColors.textMuted)
                        } else {
                            ForEach(d.trips) { trip in
                                CaptainDarkCard {
                                    HStack {
                                        Text(trip.shortCode).font(YabaTypography.labelMediumBold).foregroundColor(CaptainColors.cream)
                                        Spacer()
                                        Text(BaghdadPeriodClock.formatIqd(trip.finalFareIqd, language: language))
                                            .font(YabaTypography.titleSmallExtraBold)
                                            .foregroundColor(CaptainColors.greenBright)
                                    }
                                    Text("\(trip.pickupAddress) → \(trip.dropoffAddress)")
                                        .font(YabaTypography.bodySmall)
                                        .foregroundColor(CaptainColors.textMuted)
                                }
                            }
                        }
                    } else {
                        Text(language.tr("لا توجد تفاصيل لهذا اليوم.", "No details for this day."))
                            .foregroundColor(CaptainColors.textMuted)
                    }
                }
                .padding(16)
            }
            .background(CaptainColors.bgDeep.ignoresSafeArea())
            .navigationTitle(store.selectedDayDate ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("إغلاق", "Close")) { store.selectedDayDate = nil }
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}
