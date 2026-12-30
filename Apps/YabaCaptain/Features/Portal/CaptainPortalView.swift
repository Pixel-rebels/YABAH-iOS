import PhotosUI
import SwiftUI
import UniformTypeIdentifiers
import YabaCore

struct CaptainPortalView: View {
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    @State private var showLostItemsSheet = false

    var body: some View {
        let profile = store.profileStatus ?? CaptainProfileStatus()
        let monthYm = BaghdadPeriodClock.currentYearMonth()
        let monthName = "\(BaghdadPeriodClock.monthName(month: monthYm.month, language: language)) \(monthYm.year)"
        let phase = CaptainSubscriptionRules.phase(subscription: profile.subscription, trial: profile.trial)
        let summary = store.financialSummary
        let vehicle = profile.activeVehicle
        let vehicleLine: String = {
            guard let v = vehicle else { return language.tr("بانتظار تسجيل المركبة", "Pending vehicle") }
            let model = [v.make, v.model].filter { !$0.isEmpty }.joined(separator: " ")
            if !model.isEmpty && !v.plateNumber.isEmpty { return "\(model) • \(v.plateNumber)" }
            return v.plateNumber.isEmpty ? model : v.plateNumber
        }()

        VStack(spacing: 0) {
            CaptainTopSubBar(
                title: language.tr("بوابة الكابتن والوثائق", "Captain Portal & Docs"),
                subtitle: language.tr("الوثائق، المركبة، الفئات والاشتراك", "Documents, vehicle, classes & subscription"),
                onBack: { store.activeDestination = .homeRadar },
                onRefresh: {
                    Task {
                        await store.refreshAllCoreData()
                        await store.loadDocuments()
                    }
                },
                onOpenMenu: {
                    withAnimation(DesignSystem.Motion.sheetSpring) { store.isDrawerOpen = true }
                },
                hasUnreadBadge: store.unreadNotificationCount > 0
            )

            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // Hero Row with YABA Wordmark (Screen 16)
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(language.tr("بوابة كابتن يابه", "YABA Captain Portal"))
                                .font(YabaTypography.headlineSmall)
                                .foregroundColor(CaptainColors.textPrimary)
                            Text(language.tr("قمرة قيادة ذكية بأرباح يومية واضحة", "Smart cockpit with clear daily earnings"))
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(CaptainColors.textMuted)
                        }
                        Spacer()
                        YabaBrandWordmark(
                            lightOnDark: true,
                            isEnglish: language == .english,
                            width: 78,
                            height: 36
                        )
                    }
                    .padding(.top, 4)

                    // Android-Parity Application & 4-Step Onboarding Wizard Banner
                    onboardingApplicationSummaryCard

                    // Captain Main Card + Shift Readiness (Screen 16)
                    CaptainDarkCard {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 8) {
                                    Text(language.isRTL ? "يابه" : "YABA")
                                        .font(YabaTypography.font(size: 22, weight: .bold))
                                        .foregroundColor(CaptainColors.cream)
                                    Text(language.tr("كابتن يابه • شريك القيادة", "YABA Captain • Partner"))
                                        .font(YabaTypography.labelSmallBold)
                                        .foregroundColor(CaptainColors.textSecondary)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 5)
                                        .background(Capsule().fill(CaptainColors.card))
                                        .overlay(Capsule().stroke(CaptainColors.cardBorder, lineWidth: 1))
                                }

                                HStack(spacing: 8) {
                                    Text(profile.fullName)
                                        .font(YabaTypography.titleLargeExtraBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                    Text(
                                        profile.captainClassification == "female"
                                            ? language.tr("نسائي", "Female")
                                            : language.tr("رجالي", "Male")
                                    )
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(CaptainColors.textSecondary)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(CaptainColors.card))
                                    .overlay(Capsule().stroke(CaptainColors.cardBorder, lineWidth: 1))
                                }

                                HStack(spacing: 6) {
                                    Text(
                                        profile.approvalStatus == "approved"
                                            ? language.tr("معتمد", "Approved")
                                            : language.tr("قيد المراجعة", "Under Review")
                                    )
                                    .font(YabaTypography.labelLargeBold)
                                    .foregroundColor(profile.approvalStatus == "approved" ? CaptainColors.greenBright : CaptainColors.amberGold)

                                    Text("•")
                                        .foregroundColor(CaptainColors.textMuted)

                                    if let avg = profile.ratingAvg, profile.ratingCount > 0 {
                                        Text(String(format: "%.1f ★ (%d)", avg, profile.ratingCount))
                                            .font(YabaTypography.bodySmallBold)
                                            .foregroundColor(CaptainColors.amberGold)
                                    } else {
                                        Text(language.tr("كابتن جديد — لا توجد تقييمات بعد", "New captain — no ratings yet"))
                                            .font(YabaTypography.bodySmall)
                                            .foregroundColor(CaptainColors.amberGold)
                                    }
                                }
                            }

                            Spacer()

                            Button {
                                store.activeDestination = .notifications
                            } label: {
                                ZStack(alignment: .topTrailing) {
                                    Image(systemName: "bell.fill")
                                        .font(.system(size: 16))
                                        .foregroundColor(CaptainColors.textPrimary)
                                        .frame(width: 42, height: 42)
                                        .background(Circle().fill(CaptainColors.card))
                                        .overlay(Circle().stroke(CaptainColors.cardBorder, lineWidth: 1))
                                    if store.unreadNotificationCount > 0 {
                                        Circle().fill(CaptainColors.redDanger).frame(width: 9, height: 9)
                                    }
                                }
                            }
                        }

                        Divider().background(CaptainColors.cardBorder)

                        Text(language.tr("جاهزية الوردية اليوم", "Today's Shift Readiness"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.textPrimary)

                        // GPS Toggle Row
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Circle().fill(store.hasGpsFix ? CaptainColors.greenBright : CaptainColors.cream).frame(width: 8, height: 8)
                                    Text(language.tr("نظام المواقع والرادار (GPS)", "GPS & Radar System"))
                                        .font(YabaTypography.titleSmallBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                }
                                Text(language.tr("متصل بـ GPS • فعّل الزر لبدء الوردية", "Connected to GPS • Toggle to start shift"))
                                    .font(YabaTypography.labelSmall)
                                    .foregroundColor(CaptainColors.textMuted)
                            }
                            Spacer()
                            Toggle("", isOn: Binding(
                                get: { store.isOnline },
                                set: { next in Task { await store.toggleOnline(next) } }
                            ))
                            .labelsHidden()
                            .tint(CaptainColors.greenSwitch)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.card))

                        // Vehicle Approved Row
                        HStack {
                            Text(vehicleLine)
                                .font(YabaTypography.bodyMediumBold)
                                .foregroundColor(CaptainColors.textPrimary)
                            Spacer()
                            Text(profile.activeVehicle?.isActive == true ? language.tr("معتمدة", "Approved") : language.tr("قيد المراجعة", "Pending"))
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(CaptainColors.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(CaptainColors.surfaceElevated))
                                .overlay(Capsule().stroke(CaptainColors.cardBorder, lineWidth: 1))
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.card))

                        // Subscription Row
                        Button {
                            store.activeDestination = .subscriptions
                        } label: {
                            HStack {
                                Text(profile.subscriptionPlanNameAr)
                                    .font(YabaTypography.bodyMediumBold)
                                    .foregroundColor(CaptainColors.textPrimary)
                                Spacer()
                                let badgeText: String = {
                                    switch phase {
                                    case .activePaid(_, let days):
                                        return language.tr("نشط • \(BaghdadPeriodClock.daysCountText(days, language: language))", "Active • \(days)d")
                                    case .trial(let days, _, _, _):
                                        return language.tr("تجربة • \(BaghdadPeriodClock.daysCountText(days, language: language))", "Trial • \(days)d")
                                    case .expired:
                                        return language.tr("منتهي", "Expired")
                                    case .none:
                                        return language.tr("غير مشترك", "Inactive")
                                    }
                                }()
                                Text(badgeText)
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(CaptainColors.greenBright)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Capsule().fill(CaptainColors.greenTintBg))
                                    .overlay(Capsule().stroke(CaptainColors.greenBorder, lineWidth: 1))
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.card))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(CaptainColors.greenBorder, lineWidth: 1))
                        }

                        // Cream Primary CTA: ابدأ الوردية • الرادار
                        Button {
                            CaptainSoundManager.shared.playInteractiveTap()
                            store.activeDestination = .homeRadar
                            if !store.isOnline {
                                Task { await store.toggleOnline(true) }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "dot.radiowaves.left.and.right")
                                Text(language.tr("ابدأ الوردية • الرادار", "Start Shift • Radar"))
                            }
                            .font(YabaTypography.titleMediumExtraBold)
                            .foregroundColor(CaptainColors.creamDarkInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CaptainColors.cream))
                        }
                    }

                    // Monthly Revenue Snapshot Card (Screen 17)
                    CaptainDarkCard {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(language.tr("إيرادات الشهر الحالي (\(monthName))", "This Month (\(monthName))"))
                                    .font(YabaTypography.labelMedium)
                                    .foregroundColor(CaptainColors.textMuted)
                                Text(BaghdadPeriodClock.formatIqd(summary?.month.grossTripRevenueIqd ?? 0, language: language))
                                    .font(YabaTypography.headlineSmallExtraBold)
                                    .foregroundColor(CaptainColors.textPrimary)
                                    .yabaTabularNumerals()
                            }
                            Spacer()
                            Button(language.tr("التفاصيل", "Details")) {
                                store.activeDestination = .earnings
                            }
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(CaptainColors.cream)
                        }

                        HStack(spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(language.tr("إيراد اليوم", "Today"))
                                    .font(YabaTypography.labelSmall)
                                    .foregroundColor(CaptainColors.textMuted)
                                Text(BaghdadPeriodClock.formatIqd(summary?.today.grossTripRevenueIqd ?? 0, language: language))
                                    .font(YabaTypography.titleMediumExtraBold)
                                    .foregroundColor(CaptainColors.greenBright)
                                    .yabaTabularNumerals()
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.card))

                            VStack(alignment: .leading, spacing: 4) {
                                Text(language.tr("رحلات الشهر", "Month Trips"))
                                    .font(YabaTypography.labelSmall)
                                    .foregroundColor(CaptainColors.textMuted)
                                Text("\(summary?.month.completedTrips ?? 0)")
                                    .font(YabaTypography.titleMediumExtraBold)
                                    .foregroundColor(CaptainColors.textPrimary)
                                    .yabaTabularNumerals()
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.card))
                        }

                        Button {
                            store.activeDestination = .subscriptions
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: "creditcard.fill")
                                    .foregroundColor(CaptainColors.cream)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(language.tr("اشتراك فعال • \(profile.subscriptionPlanNameAr)", "Active plan • \(profile.subscriptionPlanNameAr)"))
                                        .font(YabaTypography.labelLargeBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                        .lineLimit(1)
                                    Text(language.tr("فعال حتى \(profile.subscriptionExpiresAtAr)", "Valid until \(profile.subscriptionExpiresAtAr)"))
                                        .font(YabaTypography.labelSmall)
                                        .foregroundColor(CaptainColors.textMuted)
                                }
                                Spacer()
                                Text(language.tr("الاشتراك", "Plan"))
                                    .font(YabaTypography.labelMediumBold)
                                    .foregroundColor(CaptainColors.cream)
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.card))
                            .overlay(RoundedRectangle(cornerRadius: 14).stroke(CaptainColors.cardBorder, lineWidth: 1))
                        }
                    }

                    // Verification & Vehicle Gate Card (Screens 17, 18)
                    CaptainDarkCard {
                        HStack {
                            HStack(spacing: 8) {
                                Image(systemName: "checkmark.shield.fill")
                                    .foregroundColor(CaptainColors.cream)
                                Text(language.tr("بوابة التوثيق والمركبة", "Verification & Vehicle Gate"))
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .foregroundColor(CaptainColors.textPrimary)
                            }
                            Spacer()
                            Text(language.tr("\(profile.activeVehicle?.seatCount ?? 4) مقاعد", "\(profile.activeVehicle?.seatCount ?? 4) seats"))
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(CaptainColors.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(CaptainColors.card))
                        }

                        // Tier Progress Strip
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                HStack(spacing: 8) {
                                    ZStack {
                                        Circle().fill(CaptainColors.surfaceElevated).frame(width: 32, height: 32)
                                        Text("\(store.tierStatus.tier.rankNumber)")
                                            .font(YabaTypography.labelLargeBold)
                                            .foregroundColor(CaptainColors.cream)
                                    }
                                    Text(language.tr("المرتبة: \(store.tierStatus.tier.effectiveTierNameAr)", "Tier: \(store.tierStatus.tier.effectiveTierNameAr)"))
                                        .font(YabaTypography.titleSmallBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                }
                                Spacer()
                                Text(language.tr("التزام \(Int(store.tierStatus.tier.commitmentPct))%", "Commitment \(Int(store.tierStatus.tier.commitmentPct))%"))
                                    .font(YabaTypography.labelMediumBold)
                                    .foregroundColor(CaptainColors.greenBright)
                            }

                            ProgressView(value: Double(store.tierStatus.tier.progress.tripsDone), total: Double(max(1, store.tierStatus.tier.progress.tripsTarget)))
                                .tint(CaptainColors.cream)

                            Text(
                                language.tr(
                                    "أنجزت \(store.tierStatus.tier.progress.tripsDone) من \(store.tierStatus.tier.progress.tripsTarget) رحلة",
                                    "Completed \(store.tierStatus.tier.progress.tripsDone) of \(store.tierStatus.tier.progress.tripsTarget) trips"
                                )
                            )
                            .font(YabaTypography.labelSmall)
                            .foregroundColor(CaptainColors.textMuted)
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.card))

                        // Approved Classes Chips
                        Text(language.tr("الفئات المعتمدة لمركبتك", "Approved classes for your vehicle"))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(CaptainColors.textMuted)

                        let approvedCodes = Set(store.radarClasses.classes.map(\.code))
                        let allClasses: [(code: String, altCode: String?, ar: String, en: String)] = [
                            ("economy", "eco", "أوفر", "Economy"),
                            ("taxi", nil, "تكسي", "Taxi"),
                            ("comfort", nil, "مريح", "Comfort"),
                            ("family", nil, "عائلي", "Family")
                        ]
                        HStack(spacing: 8) {
                            ForEach(allClasses, id: \.code) { item in
                                let active = approvedCodes.contains(item.code) || item.altCode.map { approvedCodes.contains($0) } == true
                                Text(language.tr(item.ar, item.en))
                                    .font(YabaTypography.labelMediumBold)
                                    .foregroundColor(active ? CaptainColors.textPrimary : CaptainColors.textMuted.opacity(0.45))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(active ? CaptainColors.card : CaptainColors.bgDeep))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? CaptainColors.cream.opacity(0.6) : CaptainColors.cardBorder.opacity(0.4), lineWidth: 1))
                            }
                        }

                        // Iraqi Documents Status Rows (Screen 18)
                        HStack {
                            Text(language.tr("حالة الوثائق العراقية", "Iraqi Documents Status"))
                                .font(YabaTypography.labelLargeBold)
                                .foregroundColor(CaptainColors.textMuted)
                            Spacer()
                            Button(language.tr("تحديث / رفع", "Manage / Upload")) {
                                store.setOnboardingStep(3)
                                store.showOnboardingWizardSheet = true
                            }
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(CaptainColors.cream)
                        }

                        ForEach(CaptainDocumentRequirement.baghdadSchema.filter(\.showInPortalSummary)) { req in
                            let rec = store.documentsByType[req.docType]
                            let status = store.documentStageByType[req.docType] ?? rec?.status ?? .notUploaded
                            Button {
                                store.setOnboardingStep(3)
                                store.showOnboardingWizardSheet = true
                            } label: {
                                HStack {
                                    Text(language.tr(req.titleAr, req.titleEn, req.titleKu))
                                        .font(YabaTypography.bodyMediumBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                    Spacer()
                                    Text(documentStatusLabel(status))
                                        .font(YabaTypography.labelMediumBold)
                                        .foregroundColor(documentStatusColor(status))
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }

                    // Captain Services 2x4 Grid + Lost Items Full Card (Screens 18, 19)
                    Text(language.tr("خدمات الكابتن", "Captain Services"))
                        .font(YabaTypography.titleMediumExtraBold)
                        .foregroundColor(CaptainColors.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    let allTiles: [(dest: CaptainHubDestination, icon: String, color: Color, ar: String, en: String, sub: String)] = [
                        (.earnings, "chart.bar.fill", CaptainColors.greenBright, "الأرباح والإحصائيات", "Earnings & Stats", language.tr("الملخص والتقويم المالي", "Summary & Calendar")),
                        (.tripHistory, "clock.arrow.circlepath", CaptainColors.cream, "سجل الرحلات", "Trip History", language.tr("تصفية وبحث كامل", "Filtered & full log")),
                        (.notifications, "bell.fill", CaptainColors.amberGold, "سجل الإشعارات", "Notifications", language.tr("كل التنبيهات والرسائل", "All alerts & updates")),
                        (.wallet, "wallet.pass.fill", CaptainColors.cream, "المحفظة", "Wallet", BaghdadPeriodClock.formatIqd(profile.walletBalanceIqd, language: language)),
                        (.subscriptions, "creditcard.fill", CaptainColors.cream, "الاشتراك", "Subscription", profile.subscriptionPlanNameAr),
                        (.vehicleAndProfile, "car.fill", CaptainColors.cream, "المركبة وملفي", "Vehicle & Info", vehicle?.plateNumber ?? "—"),
                        (.violations, "hammer.fill", CaptainColors.amberGold, "المخالفات", "Violations", language.tr("الانضباط والاعتراض", "Compliance & appeals")),
                        (.support, "headphones", CaptainColors.greenBright, "الدعم الفني", "Support", language.tr("التذاكر والردود المباشرة", "Tickets & replies"))
                    ].filter { tile in
                        tile.dest != .wallet || store.uiFeatures.walletEnabled
                    }
                    let serviceRows: [[(dest: CaptainHubDestination, icon: String, color: Color, ar: String, en: String, sub: String)]] = stride(from: 0, to: allTiles.count, by: 2).map {
                        Array(allTiles[$0..<min($0 + 2, allTiles.count)])
                    }

                    ForEach(0..<serviceRows.count, id: \.self) { rowIndex in
                        HStack(spacing: 10) {
                            ForEach(serviceRows[rowIndex], id: \.dest) { tile in
                                Button {
                                    CaptainSoundManager.shared.playInteractiveTap()
                                    store.activeDestination = tile.dest
                                } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        ZStack {
                                            Circle()
                                                .fill(tile.color.opacity(0.16))
                                                .frame(width: 40, height: 40)
                                            Image(systemName: tile.icon)
                                                .foregroundColor(tile.color)
                                        }
                                        Text(language.tr(tile.ar, tile.en))
                                            .font(YabaTypography.titleSmallExtraBold)
                                            .foregroundColor(CaptainColors.textPrimary)
                                            .lineLimit(1)
                                        Text(tile.sub)
                                            .font(YabaTypography.labelSmall)
                                            .foregroundColor(CaptainColors.textMuted)
                                            .lineLimit(1)
                                    }
                                    .padding(14)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(RoundedRectangle(cornerRadius: 18).fill(CaptainColors.surface))
                                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(CaptainColors.cardBorder, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    // Full-width Lost Items Card (Screen 19)
                    Button {
                        Task { await store.loadLostItems() }
                        showLostItemsSheet = true
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 6) {
                                ZStack {
                                    Circle().fill(CaptainColors.cream.opacity(0.14)).frame(width: 40, height: 40)
                                    Image(systemName: "archivebox.fill").foregroundColor(CaptainColors.cream)
                                }
                                Text(language.tr("المفقودات", "Lost & Found"))
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .foregroundColor(CaptainColors.textPrimary)
                                Text(language.tr("لكيت غرض بالسيارة", "Found an item in the car"))
                                    .font(YabaTypography.labelSmall)
                                    .foregroundColor(CaptainColors.textMuted)
                            }
                            Spacer()
                            Image(systemName: language.isRTL ? "chevron.left" : "chevron.right")
                                .foregroundColor(CaptainColors.textMuted)
                        }
                        .padding(16)
                        .background(RoundedRectangle(cornerRadius: 18).fill(CaptainColors.surface))
                        .overlay(RoundedRectangle(cornerRadius: 18).stroke(CaptainColors.cardBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    // Location Privacy Footer (Screen 19)
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "mappin.circle.fill")
                            .foregroundColor(CaptainColors.cream)
                        Text(
                            language.tr(
                                "تتم مشاركة موقع الكابتن فقط أثناء تفعيل حالة الاتصال (Online) وتتوقف فوراً عند إيقاف الاتصال أو تسجيل الخروج.",
                                "Captain location is shared only while Online and stops immediately when offline or signed out."
                            )
                        )
                        .font(YabaTypography.labelSmall)
                        .foregroundColor(CaptainColors.textMuted)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.surface))
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .background(CaptainColors.bgDeep.ignoresSafeArea())
        .task {
            await store.loadDocuments()
        }
        .sheet(isPresented: $store.showOnboardingWizardSheet) {
            CaptainDocumentsUploadSheet()
                .environmentObject(store)
        }
        .sheet(isPresented: $showLostItemsSheet) {
            CaptainLostItemsSheet()
                .environmentObject(store)
        }
    }

    @ViewBuilder
    private var onboardingApplicationSummaryCard: some View {
        let requiredDocs = CaptainDocumentContract.types.filter(\.isRequired)
        let registeredCount = requiredDocs.filter { store.documentStatus(for: $0.docType).isRegistered }.count
        let rejectedCount = requiredDocs.filter { store.documentStatus(for: $0.docType) == .rejected }.count
        let waitingCount = requiredDocs.filter { store.documentStatus(for: $0.docType) == .pendingReview }.count
        let resolvedStatus = (store.profileStatus?.approvalStatus ?? store.savedCaptainProfileDraft?.applicationStatus ?? "incomplete")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let alreadySubmitted = ["submitted", "under_review", "approved", "suspended"].contains(resolvedStatus)

        if !(resolvedStatus == "approved" && waitingCount == 0 && rejectedCount == 0) {
            CaptainDarkCard(
                background: CaptainColors.surface,
                borderColor: rejectedCount > 0 ? CaptainColors.redDanger : CaptainColors.cream.opacity(0.45),
                cornerRadius: 18,
                padding: 14
            ) {
                HStack {
                    HStack(spacing: 8) {
                        Image(systemName: rejectedCount > 0 ? "exclamationmark.triangle.fill" : "checklist")
                            .foregroundColor(rejectedCount > 0 ? CaptainColors.redSoftInk : CaptainColors.amberGold)
                        Text(
                            rejectedCount > 0
                                ? language.tr("مستندات تحتاج إعادة رفع (\(rejectedCount))", "Rejected documents (\(rejectedCount))")
                                : (alreadySubmitted
                                    ? language.tr("طلب الانضمام قيد المتابعة", "Captain Application Status")
                                    : language.tr("إكمال طلب انضمام الكابتن (4 خطوات)", "Complete Captain Onboarding (4 Steps)"))
                        )
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(CaptainColors.textPrimary)
                    }
                    Spacer()
                    Text("\(registeredCount) / \(requiredDocs.count)")
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(registeredCount == requiredDocs.count ? CaptainColors.greenBright : CaptainColors.amberGold)
                        .yabaTabularNumerals()
                }

                Text(
                    language.tr(
                        "المستندات المسجلة: \(registeredCount) من \(requiredDocs.count)",
                        "Registered documents: \(registeredCount) of \(requiredDocs.count)"
                    )
                    + (waitingCount > 0 ? language.tr(" · بانتظار المراجعة: \(waitingCount)", " · pending: \(waitingCount)") : "")
                    + (rejectedCount > 0 ? language.tr(" · مرفوضة: \(rejectedCount)", " · rejected: \(rejectedCount)") : "")
                )
                .font(YabaTypography.bodySmall)
                .foregroundColor(rejectedCount > 0 ? CaptainColors.redSoftInk : CaptainColors.textMuted)

                Button {
                    if rejectedCount > 0 {
                        store.setOnboardingStep(3)
                    } else if store.savedCaptainProfileDraft == nil {
                        store.setOnboardingStep(1)
                    } else if store.savedCaptainVehicleDraft == nil {
                        store.setOnboardingStep(2)
                    } else if registeredCount < requiredDocs.count {
                        store.setOnboardingStep(3)
                    } else {
                        store.setOnboardingStep(4)
                    }
                    store.showOnboardingWizardSheet = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: rejectedCount > 0 ? "arrow.up.doc.fill" : "slider.horizontal.3")
                        Text(
                            rejectedCount > 0
                                ? language.tr("تحديث المستندات المرفوضة الآن", "Update Rejected Documents")
                                : (resolvedStatus == "requires_correction" || resolvedStatus == "rejected"
                                    ? language.tr("تعديل طلب الانضمام", "Update Application")
                                    : language.tr("فتح معالج التسجيل ورفع الوثائق", "Open 4-Step Onboarding Wizard"))
                        )
                        .font(YabaTypography.labelLargeBold)
                    }
                    .foregroundColor(CaptainColors.creamDarkInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.cream))
                }
            }
        }
    }

    private func documentStatusLabel(_ status: CaptainDocumentUploadStatus) -> String {
        switch status {
        case .approved: return language.tr("معتمدة ✓", "Approved ✓")
        case .pendingReview: return language.tr("قيد المراجعة", "Pending Review")
        case .validating, .uploadingStorage, .registeringDatabase, .verifying:
            return language.tr("جارٍ الرفع…", "Uploading…")
        case .rejected: return language.tr("مرفوضة", "Rejected")
        case .failed: return language.tr("فشل الرفع", "Failed")
        case .notUploaded: return language.tr("بانتظار الرفع", "Pending upload")
        }
    }

    private func documentStatusColor(_ status: CaptainDocumentUploadStatus) -> Color {
        switch status {
        case .approved: return CaptainColors.greenBright
        case .pendingReview: return CaptainColors.cream
        case .validating, .uploadingStorage, .registeringDatabase, .verifying: return CaptainColors.amberGold
        case .rejected, .failed: return CaptainColors.redSoftInk
        case .notUploaded: return CaptainColors.amberGold
        }
    }
}

struct CaptainDocumentsUploadSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    CaptainOnboardingWizardView()
                        .environmentObject(store)
                }
                .padding(16)
            }
            .background(CaptainColors.bgDeep.ignoresSafeArea())
            .navigationTitle(language.tr("طلب انضمام الكابتن والوثائق", "Captain Onboarding & Docs"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("إغلاق", "Close")) { dismiss() }
                        .foregroundColor(CaptainColors.cream)
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        Task { await store.loadDocuments() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .foregroundColor(CaptainColors.cream)
                    }
                }
            }
        }
        .task {
            await store.loadDocuments()
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}
