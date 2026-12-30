import SwiftUI
import UIKit
import YabaCore

// MARK: - 1. Wallet & Transactions Subscreen

struct CaptainWalletView: View {
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    var body: some View {
        let balance = store.financialSummary?.wallet.balanceIqd ?? store.profileStatus?.walletBalanceIqd ?? 0
        VStack(spacing: 0) {
            CaptainTopSubBar(
                title: language.tr("المحفظة والمعاملات", "Wallet & Transactions"),
                subtitle: language.tr("رصيد حقيقي تراكمي لا يُصفّر شهرياً", "Cumulative balance • never resets monthly"),
                onBack: { store.activeDestination = .homeRadar },
                onRefresh: {
                    Task {
                        async let f: () = store.loadFinancialSummary()
                        async let w: () = store.loadWalletTransactions()
                        _ = await (f, w)
                    }
                },
                onOpenMenu: {
                    withAnimation(DesignSystem.Motion.sheetSpring) { store.isDrawerOpen = true }
                }
            )

            ScrollView {
                VStack(spacing: 14) {
                    CaptainDarkCard(borderColor: CaptainColors.cream.opacity(0.55)) {
                        HStack(spacing: 8) {
                            Image(systemName: "wallet.pass.fill").foregroundColor(CaptainColors.cream)
                            Text(language.tr("الرصيد الحالي في المحفظة", "Current Wallet Balance"))
                                .font(YabaTypography.bodyMedium)
                                .foregroundColor(CaptainColors.textMuted)
                        }
                        Text(BaghdadPeriodClock.formatIqd(balance, language: language))
                            .font(YabaTypography.displayLarge)
                            .foregroundColor(CaptainColors.textPrimary)
                            .yabaTabularNumerals()
                        Text(
                            language.tr(
                                "رصيد المحفظة تراكمي ولا يُعاد تصفيره مطلقاً مع بداية الشهر الجديد.",
                                "Your wallet balance is cumulative and never resets at the start of a new month."
                            )
                        )
                        .font(YabaTypography.labelSmall)
                        .foregroundColor(CaptainColors.textMuted)
                    }

                    CaptainDarkCard {
                        Text(language.tr("حركات المحفظة المسجلة", "Wallet Transactions"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.textPrimary)

                        if store.isLoadingWallet {
                            ProgressView().tint(CaptainColors.cream)
                        } else if store.walletTransactions.isEmpty {
                            Text(language.tr("لا توجد حركات محفظة مسجلة بعد.", "No wallet transactions recorded yet."))
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(CaptainColors.textMuted)
                        } else {
                            ForEach(store.walletTransactions) { tx in
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(BaghdadPeriodClock.walletKindLabel(tx.type, language: language))
                                            .font(YabaTypography.bodyMediumBold)
                                            .foregroundColor(CaptainColors.textPrimary)
                                        Text(BaghdadPeriodClock.formatBaghdadIsoDateTime(tx.createdAt))
                                            .font(YabaTypography.labelSmall)
                                            .foregroundColor(CaptainColors.textMuted)
                                    }
                                    Spacer()
                                    Text((tx.amountIqd >= 0 ? "+" : "") + BaghdadPeriodClock.formatIqd(tx.amountIqd, language: language))
                                        .font(YabaTypography.titleSmallExtraBold)
                                        .foregroundColor(tx.amountIqd >= 0 ? CaptainColors.greenBright : CaptainColors.redSoftInk)
                                        .yabaTabularNumerals()
                                }
                                Divider().background(CaptainColors.cardBorder)
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(CaptainColors.bgDeep.ignoresSafeArea())
        .task { await store.loadWalletTransactions() }
    }
}

// MARK: - 2. Challenges & Demand Zones Subscreen

struct CaptainChallengesAndDemandView: View {
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    var body: some View {
        VStack(spacing: 0) {
            CaptainTopSubBar(
                title: language.tr("التحديات ومناطق الطلب", "Challenges & Demand Zones"),
                subtitle: language.tr("المناطق الأعلى طلباً وتقدمك نحو المكافآت", "Top demand areas & tier milestones"),
                onBack: { store.activeDestination = .homeRadar },
                onRefresh: {
                    Task {
                        async let h: () = store.loadDemandHotspots()
                        async let t: () = store.refreshTierStatus()
                        _ = await (h, t)
                    }
                },
                onOpenMenu: {
                    withAnimation(DesignSystem.Motion.sheetSpring) { store.isDrawerOpen = true }
                }
            )

            ScrollView {
                VStack(spacing: 14) {
                    CaptainDarkCard(borderColor: CaptainColors.cream.opacity(0.55)) {
                        Text(language.tr("تحدي الوصول للمرتبة القادمة", "Next Tier Challenge"))
                            .font(YabaTypography.titleMediumExtraBold)
                            .foregroundColor(CaptainColors.cream)
                        Text(store.tierStatus.tier.remainingSummaryAr)
                            .font(YabaTypography.titleSmallBold)
                            .foregroundColor(CaptainColors.textPrimary)
                        ProgressView(
                            value: Double(store.tierStatus.tier.progress.tripsDone),
                            total: Double(max(1, store.tierStatus.tier.progress.tripsTarget))
                        )
                        .tint(CaptainColors.cream)
                    }

                    CaptainDarkCard {
                        Text(language.tr("مناطق الطلب المباشر", "Live Demand Hotspots"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.textPrimary)
                        if store.isLoadingHotspots {
                            ProgressView().tint(CaptainColors.cream)
                        } else if let zones = store.hotspotsSnapshot?.zones, !zones.isEmpty {
                            ForEach(zones) { z in
                                HStack {
                                    Text("#\(z.rank) \(z.zoneNameAr)")
                                        .font(YabaTypography.bodyMediumBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                    Spacer()
                                    Text(language.tr("\(z.waitingRequestsCount) طلب", "\(z.waitingRequestsCount) req"))
                                        .font(YabaTypography.labelLargeBold)
                                        .foregroundColor(CaptainColors.greenBright)
                                }
                                .padding(10)
                                .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.card))
                            }
                        } else {
                            Text(store.hotspotsError ?? language.tr("تعذر تحميل مناطق الطلب حالياً.", "Unable to load hotspots right now."))
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(CaptainColors.textMuted)
                            Button(language.tr("تحديث المناطق", "Refresh Hotspots")) {
                                Task { await store.loadDemandHotspots() }
                            }
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(CaptainColors.cream)
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(CaptainColors.bgDeep.ignoresSafeArea())
        .task { await store.loadDemandHotspots() }
    }
}

// MARK: - 3. Notifications Center Subscreen

struct CaptainNotificationsView: View {
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    var body: some View {
        VStack(spacing: 0) {
            CaptainTopSubBar(
                title: language.tr("سجل الإشعارات", "Notifications"),
                subtitle: language.tr("التنبيهات المباشرة وحالة الحساب", "Live alerts & account updates"),
                onBack: { store.activeDestination = .portalAndDocs },
                onRefresh: { Task { await store.loadNotifications() } },
                onOpenMenu: {
                    withAnimation(DesignSystem.Motion.sheetSpring) { store.isDrawerOpen = true }
                }
            )

            ScrollView {
                VStack(spacing: 12) {
                    if !store.notifications.isEmpty {
                        Button {
                            Task { await store.markAllNotificationsRead() }
                        } label: {
                            Text(language.tr("تحديد الكل كمقروء", "Mark all as read"))
                                .font(YabaTypography.labelLargeBold)
                                .foregroundColor(CaptainColors.cream)
                                .frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }

                    if store.isLoadingNotifications {
                        ProgressView().tint(CaptainColors.cream).padding(24)
                    } else if store.notifications.isEmpty {
                        CaptainDarkCard {
                            Text(language.tr("لا توجد إشعارات جديدة", "No notifications"))
                                .font(YabaTypography.titleSmallBold)
                                .foregroundColor(CaptainColors.textPrimary)
                        }
                    } else {
                        let dedupedNotifs: [CaptainNotificationItem] = {
                            var seen = Set<String>()
                            return store.notifications.filter { seen.insert($0.id).inserted }
                        }()
                        ForEach(dedupedNotifs) { item in
                            let isSupport = item.notificationType.contains("support")
                            let isTrip = item.notificationType.contains("trip") || item.notificationType.contains("ride")
                            CaptainDarkCard(borderColor: item.isRead ? CaptainColors.cardBorder : CaptainColors.cream.opacity(0.6)) {
                                HStack(spacing: 8) {
                                    Image(systemName: isSupport ? "headphones.circle.fill" : (isTrip ? "car.fill" : "bell.fill"))
                                        .foregroundColor(isSupport ? CaptainColors.cream : (isTrip ? CaptainColors.greenBright : YabaColors.historicGold))
                                    Text(item.titleAr)
                                        .font(YabaTypography.titleSmallExtraBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                    Spacer()
                                    if !item.isRead {
                                        Circle().fill(CaptainColors.greenBright).frame(width: 8, height: 8)
                                    }
                                }
                                if !item.bodyAr.isEmpty {
                                    Text(item.bodyAr)
                                        .font(YabaTypography.bodySmall)
                                        .foregroundColor(CaptainColors.textMuted)
                                }
                                Text(BaghdadPeriodClock.formatBaghdadIsoDateTime(item.createdAt))
                                    .font(YabaTypography.labelSmall)
                                    .foregroundColor(CaptainColors.textMuted)
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(CaptainColors.bgDeep.ignoresSafeArea())
        .task { await store.loadNotifications() }
    }
}

// MARK: - 4. Vehicle & Profile Subscreen

struct CaptainVehicleAndProfileView: View {
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    var body: some View {
        let profile = store.profileStatus ?? CaptainProfileStatus()
        let v = profile.activeVehicle

        VStack(spacing: 0) {
            CaptainTopSubBar(
                title: language.tr("المركبة والمعلومات الشخصية", "Vehicle & Personal Info"),
                subtitle: language.tr("بيانات المركبة، الفئات والمستندات", "Vehicle info, classes & documents"),
                onBack: { store.activeDestination = .portalAndDocs },
                onRefresh: {
                    Task {
                        await store.refreshCaptainStatus()
                        await store.loadDocuments()
                    }
                },
                onOpenMenu: {
                    withAnimation(DesignSystem.Motion.sheetSpring) { store.isDrawerOpen = true }
                }
            )

            ScrollView {
                VStack(spacing: 14) {
                    CaptainDarkCard {
                        Text(language.tr("معلومات الكابتن", "Captain Information"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.textPrimary)
                        CaptainAccountingRow(label: language.tr("الاسم", "Name"), value: profile.fullName, isBold: true)
                        CaptainAccountingRow(label: language.tr("رقم الهاتف", "Phone"), value: profile.phone)
                        CaptainAccountingRow(
                            label: language.tr("التصنيف", "Classification"),
                            value: profile.captainClassification == "female"
                                ? language.tr("كابتن نسائي", "Female Captain")
                                : language.tr("كابتن رجالي", "Male Captain"),
                            valueColor: CaptainColors.cream
                        )
                    }

                    CaptainDarkCard {
                        Text(language.tr("المركبة المعتمدة", "Approved Vehicle"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.textPrimary)
                        if let v {
                            CaptainAccountingRow(label: language.tr("الشركة والموديل", "Make & Model"), value: "\(v.make) \(v.model)", isBold: true)
                            CaptainAccountingRow(label: language.tr("سنة الصنع", "Year"), value: v.year > 0 ? "\(v.year)" : "—")
                            CaptainAccountingRow(label: language.tr("رقم اللوحة", "Plate Number"), value: v.plateNumber, valueColor: CaptainColors.cream, isBold: true)
                            CaptainAccountingRow(label: language.tr("الفئة", "Class"), value: v.vehicleClass)
                        } else {
                            Text(language.tr("لا توجد مركبة مفعلة حالياً.", "No active vehicle yet."))
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(CaptainColors.textMuted)
                        }
                    }

                    Button {
                        store.showOnboardingWizardSheet = true
                    } label: {
                        Text(language.tr("إدارة ورفع المستندات والبيانات (4 خطوات)", "Manage Onboarding, Vehicle & Documents"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.creamDarkInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CaptainColors.cream))
                    }
                }
                .padding(16)
            }
        }
        .background(CaptainColors.bgDeep.ignoresSafeArea())
        .sheet(isPresented: $store.showOnboardingWizardSheet) {
            CaptainDocumentsUploadSheet().environmentObject(store)
        }
    }
}

// MARK: - 5. Violations & Enforcement Subscreen

struct CaptainViolationsView: View {
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore
    @State private var appealReason: String = ""

    var body: some View {
        VStack(spacing: 0) {
            CaptainTopSubBar(
                title: language.tr("المخالفات والعقوبات", "Violations & Enforcement"),
                subtitle: language.tr("حالة الانضباط والاعتراضات", "Compliance & appeals"),
                onBack: { store.activeDestination = .portalAndDocs },
                onRefresh: { Task { await store.loadEnforcementAndViolations() } },
                onOpenMenu: {
                    withAnimation(DesignSystem.Motion.sheetSpring) { store.isDrawerOpen = true }
                }
            )

            ScrollView {
                VStack(spacing: 14) {
                    if let rest = store.activeRestriction, rest.isActive {
                        CaptainDarkCard(background: CaptainColors.redBg, borderColor: CaptainColors.redDanger.opacity(0.75)) {
                            HStack(spacing: 10) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .foregroundColor(CaptainColors.redDanger)
                                    .font(.system(size: 24))
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(language.tr("تقييد مؤقت فعّال (المستوى \(rest.levelNumber))", "Active Restriction (Level \(rest.levelNumber))"))
                                        .font(YabaTypography.titleSmallExtraBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                    Text(rest.reasonAr ?? rest.reasonCode ?? language.tr("مخالفة قواعد الرحلات", "Policy violation"))
                                        .font(YabaTypography.bodySmall)
                                        .foregroundColor(CaptainColors.redSoftInk)
                                }
                                Spacer()
                                Text(BaghdadPeriodClock.formatCountdownMMSS(max(0, rest.remainingSeconds)))
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .foregroundColor(CaptainColors.amberGold)
                                    .yabaTabularNumerals()
                            }

                            TextField(
                                language.tr("اكتب سبب الاعتراض أو التوضيح للإدارة...", "Write appeal reason for admin review..."),
                                text: $appealReason
                            )
                            .font(YabaTypography.bodyMedium)
                            .foregroundColor(CaptainColors.textPrimary)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.bgDeep))

                            Button {
                                let text = appealReason
                                appealReason = ""
                                Task {
                                    await store.submitEnforcementAppeal(
                                        restrictionId: rest.id,
                                        tripId: rest.tripId,
                                        reasonText: text
                                    )
                                }
                            } label: {
                                Text(
                                    store.isSubmittingAppeal
                                        ? language.tr("جاري الإرسال...", "Submitting...")
                                        : language.tr("تقديم اعتراض رسمي", "Submit Official Appeal")
                                )
                                .font(YabaTypography.titleSmallExtraBold)
                                .foregroundColor(CaptainColors.creamDarkInk)
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                                .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.cream))
                            }
                            .disabled(store.isSubmittingAppeal || appealReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    } else {
                        CaptainDarkCard(background: CaptainColors.greenTintBg, borderColor: CaptainColors.greenBorder) {
                            HStack(spacing: 10) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(CaptainColors.greenBright)
                                    .font(.system(size: 24))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(language.tr("حسابك خالٍ من أي إيقاف مؤقت", "No active restrictions"))
                                        .font(YabaTypography.titleSmallExtraBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                    Text(language.tr("شكراً لالتزامك بقواعد الرحلات في يابه.", "Thank you for following YABA rules."))
                                        .font(YabaTypography.bodySmall)
                                        .foregroundColor(CaptainColors.textMuted)
                                }
                            }
                        }
                    }

                    if !store.appeals.isEmpty {
                        CaptainDarkCard {
                            Text(language.tr("طلبات الاعتراض (\(store.appeals.count))", "Appeals (\(store.appeals.count))"))
                                .font(YabaTypography.titleSmallExtraBold)
                                .foregroundColor(CaptainColors.textPrimary)
                            ForEach(store.appeals) { appeal in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(appeal.reasonText)
                                            .font(YabaTypography.bodyMediumBold)
                                            .foregroundColor(CaptainColors.textPrimary)
                                        Spacer()
                                        Text(appeal.status)
                                            .font(YabaTypography.labelSmallBold)
                                            .foregroundColor(CaptainColors.amberGold)
                                    }
                                    if let reply = appeal.adminResponseAr, !reply.isEmpty {
                                        Text(reply)
                                            .font(YabaTypography.bodySmall)
                                            .foregroundColor(CaptainColors.greenBright)
                                    }
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.card))
                            }
                        }
                    }

                    CaptainDarkCard {
                        Text(language.tr("سجل المخالفات (\(store.violations.count))", "Violation Log (\(store.violations.count))"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.textPrimary)
                        if store.violations.isEmpty {
                            Text(language.tr("لا توجد مخالفات مسجلة في حسابك.", "No violations recorded."))
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(CaptainColors.textMuted)
                        } else {
                            ForEach(store.violations) { v in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(v.reasonAr ?? v.violationType)
                                        .font(YabaTypography.bodyMediumBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                    Text(BaghdadPeriodClock.formatBaghdadIsoDateTime(v.createdAtIso))
                                        .font(YabaTypography.labelSmall)
                                        .foregroundColor(CaptainColors.textMuted)
                                }
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.card))
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(CaptainColors.bgDeep.ignoresSafeArea())
        .task { await store.loadEnforcementAndViolations() }
    }
}

// MARK: - 6. Technical Support & Tickets Subscreen

struct CaptainSupportView: View {
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    @State private var showNewTicketSheet = false
    @State private var subjectDraft = ""
    @State private var messageDraft = ""
    @State private var replyDraft = ""

    var body: some View {
        VStack(spacing: 0) {
            CaptainTopSubBar(
                title: language.tr("الدعم الفني", "Technical Support"),
                subtitle: language.tr("تواصل مباشر مع فريق دعم كباتن يابه", "Direct support for YABA Captains"),
                onBack: { store.activeDestination = .portalAndDocs },
                onRefresh: { Task { await store.loadSupportTickets() } },
                onOpenMenu: {
                    withAnimation(DesignSystem.Motion.sheetSpring) { store.isDrawerOpen = true }
                }
            )

            ScrollView {
                VStack(spacing: 14) {
                    Button {
                        showNewTicketSheet = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "plus.bubble.fill")
                            Text(language.tr("فتح تذكرة دعم جديدة", "Open New Support Ticket"))
                        }
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(CaptainColors.creamDarkInk)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.cream))
                    }

                    CaptainDarkCard {
                        Text(language.tr("تذاكرك المفتوحة والسابقة", "Your Support Tickets"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.textPrimary)

                        if store.isLoadingSupport {
                            ProgressView().tint(CaptainColors.cream)
                        } else if store.supportTickets.isEmpty {
                            Text(language.tr("لا توجد تذاكر دعم مفتوحة حالياً.", "No support tickets yet."))
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(CaptainColors.textMuted)
                        } else {
                            ForEach(store.supportTickets) { t in
                                Button {
                                    Task { await store.loadSupportMessages(ticket: t) }
                                } label: {
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(t.subject)
                                                .font(YabaTypography.bodyMediumBold)
                                                .foregroundColor(CaptainColors.textPrimary)
                                            Text("\(t.status) • \(YabaDateParser.formatLocalDateTime(t.createdAt))")
                                                .font(YabaTypography.labelSmall)
                                                .foregroundColor(CaptainColors.cream)
                                        }
                                        Spacer()
                                        Text(language.tr("عرض", "Open"))
                                            .font(YabaTypography.labelMediumBold)
                                            .foregroundColor(CaptainColors.cream)
                                    }
                                    .padding(12)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.card))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(16)
            }
        }
        .background(CaptainColors.bgDeep.ignoresSafeArea())
        .task { await store.loadSupportTickets() }
        .sheet(isPresented: $showNewTicketSheet) {
            NavigationStack {
                VStack(spacing: 12) {
                    TextField(language.tr("عنوان المشكلة", "Subject"), text: $subjectDraft)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.bgDeep))
                    TextEditor(text: $messageDraft)
                        .frame(height: 140)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.bgDeep))
                    Button {
                        let subj = subjectDraft
                        let msg = messageDraft
                        showNewTicketSheet = false
                        subjectDraft = ""
                        messageDraft = ""
                        Task { await store.openSupportTicket(category: "other", subject: subj, message: msg) }
                    } label: {
                        Text(language.tr("إرسال التذكرة", "Submit Ticket"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.creamDarkInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.cream))
                    }
                    .disabled(subjectDraft.trimmingCharacters(in: .whitespaces).count < 3 || messageDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                    Spacer()
                }
                .padding(16)
                .background(CaptainColors.surface.ignoresSafeArea())
                .navigationTitle(language.tr("تذكرة دعم جديدة", "New Ticket"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(language.tr("إغلاق", "Close")) { showNewTicketSheet = false }
                    }
                }
            }
            .environment(\.layoutDirection, language.layoutDirection)
        }
        .sheet(isPresented: Binding(
            get: { store.selectedSupportTicket != nil },
            set: { if !$0 { store.selectedSupportTicket = nil } }
        )) {
            if let ticket = store.selectedSupportTicket {
                NavigationStack {
                    VStack {
                        ScrollViewReader { proxy in
                            ScrollView {
                                LazyVStack(spacing: 10) {
                                    ForEach(store.supportMessages) { msg in
                                        let isSupport = msg.isSupportMessage
                                        let mine = !isSupport
                                        let userGreen = Color(hex: 0x0E5F47)
                                        let creamText = Color(hex: 0xF6F3EB)
                                        HStack {
                                            if mine { Spacer(minLength: 40) }
                                            VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
                                                HStack(spacing: 5) {
                                                    if !mine {
                                                        Image(systemName: "headphones.circle.fill")
                                                            .font(.system(size: 12, weight: .bold))
                                                            .foregroundColor(CaptainColors.cream)
                                                    }
                                                    Text(mine
                                                        ? language.tr("أنت", "You")
                                                        : (msg.isAutoReply
                                                            ? language.tr("رد تلقائي من يابه", "YABA Auto-Reply")
                                                            : language.tr("دعم يابه", "YABA Support")))
                                                        .font(YabaTypography.labelSmallBold)
                                                        .foregroundColor(CaptainColors.cream)
                                                }
                                                Text(msg.body)
                                                    .font(YabaTypography.bodyMedium)
                                                    .foregroundColor(mine ? creamText : CaptainColors.textPrimary)
                                                    .padding(12)
                                                    .background(RoundedRectangle(cornerRadius: 14).fill(mine ? userGreen : CaptainColors.card))
                                                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(mine ? Color.clear : CaptainColors.cardBorder, lineWidth: 1))
                                                Text(YabaDateParser.formatLocalDateTime(msg.createdAt))
                                                    .font(.system(size: 10, weight: .medium))
                                                    .foregroundColor(CaptainColors.textMuted)
                                                    .yabaTabularNumerals()
                                            }
                                            if !mine { Spacer(minLength: 40) }
                                        }
                                        .id(msg.id)
                                    }
                                    Color.clear.frame(height: 1).id("cap_support_bottom")
                                }
                                .padding(16)
                            }
                            .onChange(of: store.supportMessages.count) { _ in
                                withAnimation(.easeOut(duration: 0.2)) {
                                    proxy.scrollTo("cap_support_bottom", anchor: .bottom)
                                }
                            }
                            .task(id: ticket.id) {
                                while !Task.isCancelled {
                                    try? await Task.sleep(nanoseconds: 3_500_000_000)
                                    guard !Task.isCancelled else { break }
                                    await store.loadSupportMessages(ticket: ticket)
                                }
                            }
                        }
                        HStack {
                            TextField(language.tr("اكتب ردك هنا...", "Write reply..."), text: $replyDraft)
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.bgDeep))
                            Button {
                                let r = replyDraft
                                replyDraft = ""
                                Task { await store.replySupportTicket(message: r) }
                            } label: {
                                Image(systemName: "paperplane.fill")
                                    .foregroundColor(CaptainColors.creamDarkInk)
                                    .frame(width: 44, height: 44)
                                    .background(Circle().fill(CaptainColors.cream))
                            }
                            .disabled(replyDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        .padding(12)
                        .background(CaptainColors.surface)
                    }
                    .background(CaptainColors.bgDeep.ignoresSafeArea())
                    .navigationTitle(ticket.subject)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(language.tr("إغلاق", "Close")) { store.selectedSupportTicket = nil }
                        }
                    }
                }
                .environment(\.layoutDirection, language.layoutDirection)
            }
        }
    }
}

// MARK: - 7. Lost & Found Items Sheet

struct CaptainLostItemsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore
    @State private var itemDescription = ""
    @State private var tripIdInput = ""

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    CaptainDarkCard {
                        Text(language.tr("الإبلاغ عن غرض مفقود في المركبة", "Report Found Item in Vehicle"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(CaptainColors.textPrimary)
                        TextField(language.tr("رقم الرحلة (اختياري)", "Trip ID (optional)"), text: $tripIdInput)
                            .font(YabaTypography.bodyMedium)
                            .foregroundColor(CaptainColors.textPrimary)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.bgDeep))
                        TextField(language.tr("وصف الغرض (مثلاً: هاتف أو محفظة)", "Item description"), text: $itemDescription)
                            .font(YabaTypography.bodyMedium)
                            .foregroundColor(CaptainColors.textPrimary)
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.bgDeep))
                        Button {
                            let desc = itemDescription
                            let cleanTrip = tripIdInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            itemDescription = ""
                            tripIdInput = ""
                            Task {
                                await store.reportFoundItem(
                                    description: desc,
                                    tripId: cleanTrip.isEmpty ? nil : cleanTrip
                                )
                            }
                        } label: {
                            Text(language.tr("إرسال البلاغ", "Submit Report"))
                                .font(YabaTypography.titleSmallExtraBold)
                                .foregroundColor(CaptainColors.creamDarkInk)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.cream))
                        }
                        .disabled(itemDescription.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    ForEach(store.lostItems) { item in
                        CaptainDarkCard {
                            HStack {
                                Text(item.itemDescription)
                                    .font(YabaTypography.bodyMediumBold)
                                    .foregroundColor(CaptainColors.textPrimary)
                                Spacer()
                                Text(localizedLostStatus(item.status))
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(CaptainColors.cream)
                            }
                            if let code = item.tripShortCode, !code.isEmpty {
                                Text(language.tr("الرحلة: \(code)", "Trip: \(code)"))
                                    .font(YabaTypography.labelSmall)
                                    .foregroundColor(CaptainColors.textMuted)
                            }
                            HStack(spacing: 8) {
                                if item.status.uppercased() != "RETURNED" {
                                    if item.status.uppercased() != "RETURN_ARRANGED" {
                                        Button(language.tr("تحديد موعد التسليم", "Arrange Return")) {
                                            Task { await store.updateLostItemStatus(itemId: item.id, status: "RETURN_ARRANGED") }
                                        }
                                        .font(YabaTypography.labelSmallBold)
                                        .foregroundColor(CaptainColors.amberGold)
                                    }
                                    Button(language.tr("تم التسليم للراكب ✓", "Returned ✓")) {
                                        Task { await store.updateLostItemStatus(itemId: item.id, status: "RETURNED") }
                                    }
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(CaptainColors.greenBright)
                                }
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(CaptainColors.bgDeep.ignoresSafeArea())
            .navigationTitle(language.tr("المفقودات", "Lost & Found"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("إغلاق", "Close")) { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func localizedLostStatus(_ raw: String) -> String {
        switch raw.uppercased() {
        case "FOUND_CONFIRMED": return language.tr("تم العثور", "Found")
        case "RETURN_ARRANGED": return language.tr("تم ترتيب التسليم", "Return Arranged")
        case "RETURNED": return language.tr("تم التسليم ✓", "Returned ✓")
        default: return raw
        }
    }
}
