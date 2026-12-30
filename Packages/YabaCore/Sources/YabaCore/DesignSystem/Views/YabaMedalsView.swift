import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Unified, Admin-controlled YABA Medals & Achievements screen for BOTH
/// `YabaPassenger` (`role: "passenger"`) and `YabaCaptain` (`role: "captain"`).
public struct YabaMedalsView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    private let apiClient: ApiClient
    private let role: String
    private let onBack: (() -> Void)?
    private let onOpenMenu: (() -> Void)?

    @State private var dashboard: YabaMedalsDashboard?
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var filterMode: Int = 0 // 0=All, 1=Unlocked, 2=Locked
    @State private var selectedMedal: YabaMedalProgressItem?

    // Referral ("راعي الديوان") state
    @State private var referralExpanded = false
    @State private var friendCodeInput = ""
    @State private var isClaimingReferral = false
    @State private var referralMessage: String?
    @State private var referralIsError = false
    @State private var copiedOwnCode = false

    private let brandGreen = Color(hex: 0x0E5F47)
    private let creamInk = Color(hex: 0xF6F3EB)

    public init(
        apiClient: ApiClient,
        role: String,
        onBack: (() -> Void)? = nil,
        onOpenMenu: (() -> Void)? = nil
    ) {
        self.apiClient = apiClient
        self.role = role.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "captain" ? "captain" : "passenger"
        self.onBack = onBack
        self.onOpenMenu = onOpenMenu
    }

    private var filteredMedals: [YabaMedalProgressItem] {
        let all = dashboard?.medals ?? []
        switch filterMode {
        case 1: return all.filter(\.isUnlocked)
        case 2: return all.filter { !$0.isUnlocked }
        default: return all
        }
    }

    public var body: some View {
        let isDark = (colorScheme == .dark)
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    if let dash = dashboard {
                        if dash.systemSettings?.featureEnabled == false {
                            disabledByAdminCard(isDark: isDark)
                        } else {
                            if let ann = language.isRTL ? dash.systemSettings?.announcementAr : (dash.systemSettings?.announcementEn ?? dash.systemSettings?.announcementAr),
                               !ann.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                announcementBanner(text: ann)
                            }
                            heroSummaryCard(dash, isDark: isDark)
                            if role == "passenger" {
                                referralCard(dash, isDark: isDark)
                            } else if let future = dash.futurePackagePerks {
                                captainFuturePerksCard(future, isDark: isDark)
                            }
                            filterChipsRow(dash, isDark: isDark)
                            if filteredMedals.isEmpty {
                                emptyFilterCard(isDark: isDark)
                            } else {
                                LazyVStack(spacing: 12) {
                                    ForEach(filteredMedals) { medal in
                                        MedalGalleryCard(
                                            medal: medal,
                                            isDark: isDark,
                                            language: language,
                                            onTap: {
                                                let soundOn = (dash.systemSettings?.soundsEnabled ?? true) && (medal.soundEnabled ?? true)
                                                YabaMedalSoundController.shared.playChime(for: medal.assetSlug, enabled: soundOn)
                                                selectedMedal = medal
                                            }
                                        )
                                    }
                                }
                            }
                        }
                    } else if isLoading {
                        loadingSkeletonView(isDark: isDark)
                    } else {
                        errorRetryCard(isDark: isDark)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 28)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("ميداليات وأوسمة يابه", "YABA Medals"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        if let onBack {
                            onBack()
                        } else {
                            dismiss()
                        }
                    } label: {
                        Image(systemName: language.isRTL ? "chevron.right" : "chevron.left")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(palette.onSurface)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 12) {
                        Button {
                            Task { await loadDashboard() }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundColor(palette.onSurface)
                        }
                        if let onOpenMenu {
                            Button(action: onOpenMenu) {
                                Image(systemName: "line.3.horizontal")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(palette.onSurface)
                            }
                        }
                    }
                }
            }
            .sheet(item: $selectedMedal) { medal in
                MedalInteractivePreviewSheet(
                    medal: medal,
                    animationsEnabled: (dashboard?.systemSettings?.animationsEnabled ?? true) && (medal.animationEnabled ?? true),
                    soundsEnabled: (dashboard?.systemSettings?.soundsEnabled ?? true) && (medal.soundEnabled ?? true),
                    language: language
                )
            }
            .refreshable {
                await loadDashboard()
            }
            .task {
                await loadDashboard()
            }
        }
    }

    // MARK: - Subviews

    private func heroSummaryCard(_ dash: YabaMedalsDashboard, isDark: Bool) -> some View {
        let ratio = dash.totalTiers > 0 ? min(1.0, max(0.0, Double(dash.totalTiersUnlocked) / Double(dash.totalTiers))) : 0.0
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Circle()
                    .fill(brandGreen.opacity(isDark ? 0.25 : 0.10))
                    .frame(width: 44, height: 44)
                    .overlay(
                        Image(systemName: "medal.fill")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(isDark ? YabaColors.sandBeige : brandGreen)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text(language.tr("سجل إنجازاتك في يابه", "Your YABA Achievements"))
                        .font(YabaTypography.titleMediumExtraBold)
                        .foregroundColor(palette.onSurface)
                    Text(
                        language.tr(
                            "الأوسمة المكتسبة: \(dash.unlockedMedalsCount) من \(dash.totalMedals) • المراحل: \(dash.totalTiersUnlocked) من \(dash.totalTiers)",
                            "Medals earned: \(dash.unlockedMedalsCount) of \(dash.totalMedals) • Stages: \(dash.totalTiersUnlocked) of \(dash.totalTiers)"
                        )
                    )
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
                    .yabaTabularNumerals()
                }
                Spacer(minLength: 0)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(isDark ? Color.white.opacity(0.10) : Color(hex: 0xECEAE2))
                        .frame(height: 7)
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [brandGreen, Color(hex: 0x2FA37C)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(8, geo.size.width * ratio), height: 7)
                }
            }
            .frame(height: 7)

            perkPillsGrid(dash, isDark: isDark)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(palette.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(palette.outline, lineWidth: 1)
        )
    }

    private func perkPillsGrid(_ dash: YabaMedalsDashboard, isDark: Bool) -> some View {
        let ap = dash.activePerks
        let pills: [(String, Bool)] = {
            if role == "passenger" {
                let disc = ap?.generalDiscountPct ?? 0
                let ext = ap?.externalDiscountPct ?? 0
                let waitMin = ap?.freeWaitingMinutes ?? 3
                let nightWait = ap?.nightFreeWaitingMinutes ?? waitMin
                let peak = ap?.peakPriceLocksPerMonth ?? 0
                let waivers = ap?.cancelWaiversPerMonth ?? 0
                var list: [(String, Bool)] = [
                    (disc > 0 ? language.tr("خصم دائم \(Self.fmtPct(disc))%", "Discount \(Self.fmtPct(disc))%") : language.tr("خصم الرحلات: 0%", "Trip discount: 0%"), disc > 0),
                    (language.tr("انتظار مجاني \(waitMin) د", "Free wait \(waitMin)m"), waitMin > 3),
                ]
                if ext > 0 {
                    list.append((language.tr("خصم خارجي \(Self.fmtPct(ext))%", "Intercity \(Self.fmtPct(ext))%"), true))
                }
                if nightWait > waitMin {
                    list.append((language.tr("انتظار ليلي \(nightWait) د", "Night wait \(nightWait)m"), true))
                }
                if peak > 0 {
                    list.append((language.tr("تثبيت الذروة \(peak)/شهر", "Peak lock \(peak)/mo"), true))
                }
                if waivers > 0 {
                    list.append((language.tr("إعفاء إلغاء \(waivers)/شهر", "Cancel waiver \(waivers)/mo"), true))
                }
                return list
            } else {
                let prio = ap?.priorityHeadstartSeconds ?? 0
                let extPrio = ap?.externalPrioritySeconds ?? 0
                let nightPrio = ap?.nightPrioritySeconds ?? 0
                let destUses = ap?.destinationExtraDailyUses ?? 0
                var list: [(String, Bool)] = [
                    (prio > 0 ? language.tr("أولوية رادار +\(prio) ث", "Radar priority +\(prio)s") : language.tr("أولوية الرادار: قياسي", "Radar priority: Standard"), prio > 0),
                    (destUses > 0 ? language.tr("عودة للمنزل +\(destUses)/يوم", "Home mode +\(destUses)/day") : language.tr("عمولة الرحلات: 0%", "0% Trip Commission"), true),
                ]
                if extPrio > 0 {
                    list.append((language.tr("أولوية خطوط +\(extPrio) ث", "Intercity +\(extPrio)s"), true))
                }
                if nightPrio > 0 {
                    list.append((language.tr("أولوية ليل +\(nightPrio) ث", "Night +\(nightPrio)s"), true))
                }
                return list
            }
        }()

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(pills.enumerated()), id: \.offset) { _, item in
                    Text(item.0)
                        .font(YabaTypography.labelSmallBold)
                        .yabaTabularNumerals()
                        .foregroundColor(
                            item.1
                                ? (isDark ? Color(hex: 0x6EE7B7) : brandGreen)
                                : palette.onSurfaceVariant
                        )
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(
                                item.1
                                    ? brandGreen.opacity(isDark ? 0.25 : 0.10)
                                    : (isDark ? Color.white.opacity(0.06) : Color(hex: 0xF3F1EA))
                            )
                        )
                        .overlay(
                            Capsule().stroke(
                                item.1 ? brandGreen.opacity(0.35) : palette.outline,
                                lineWidth: 0.8
                            )
                        )
                }
            }
        }
    }

    private func referralCard(_ dash: YabaMedalsDashboard, isDark: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.22)) {
                    referralExpanded.toggle()
                }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "gift.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(isDark ? YabaColors.sandBeige : brandGreen)
                    Text(language.tr("كود الدعوة لوسام راعي الديوان", "Diwan Patron Referral Code"))
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(palette.onSurface)
                    Spacer()
                    Image(systemName: referralExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(palette.onSurfaceVariant)
                }
            }
            .buttonStyle(.plain)

            if referralExpanded {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(language.tr("كود الدعوة الخاص بك", "Your Invite Code"))
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(palette.onSurfaceVariant)
                            Text(dash.referralCode.isEmpty ? "YABA" : dash.referralCode)
                                .font(YabaTypography.titleMediumExtraBold)
                                .yabaTabularNumerals()
                                .environment(\.layoutDirection, .leftToRight)
                                .foregroundColor(isDark ? YabaColors.sandBeige : brandGreen)
                        }
                        Spacer()
                        Button {
                            #if canImport(UIKit)
                            UIPasteboard.general.string = dash.referralCode
                            #endif
                            YabaMedalSoundController.shared.triggerImpact(.light)
                            copiedOwnCode = true
                            Task {
                                try? await Task.sleep(nanoseconds: 2_000_000_000)
                                copiedOwnCode = false
                            }
                        } label: {
                            Label(
                                copiedOwnCode ? language.tr("تم النسخ", "Copied") : language.tr("نسخ", "Copy"),
                                systemImage: copiedOwnCode ? "checkmark" : "doc.on.doc"
                            )
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(creamInk)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(brandGreen))
                        }
                        .buttonStyle(.plain)

                        ShareLink(
                            item: language.tr(
                                "انضم إلى تطبيق يابه واستخدم كود الدعوة الخاص بي: \(dash.referralCode)",
                                "Join YABA Taxi using my referral code: \(dash.referralCode)"
                            )
                        ) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(palette.onSurface)
                                .frame(width: 34, height: 34)
                                .background(Circle().fill(isDark ? Color.white.opacity(0.08) : Color(hex: 0xEFECE4)))
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isDark ? Color.white.opacity(0.05) : Color(hex: 0xF7F4EC))
                    )

                    HStack(spacing: 8) {
                        TextField(
                            language.tr("أدخل كود دعوة من صديق", "Enter friend's referral code"),
                            text: $friendCodeInput
                        )
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled(true)
                        .environment(\.layoutDirection, .leftToRight)
                        .font(YabaTypography.bodyMediumBold)
                        .foregroundColor(palette.onSurface)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(isDark ? Color.white.opacity(0.07) : Color(hex: 0xF8F6F0))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(palette.outline, lineWidth: 1)
                        )

                        Button {
                            Task { await submitReferralCode() }
                        } label: {
                            Group {
                                if isClaimingReferral {
                                    ProgressView().tint(creamInk)
                                } else {
                                    Text(language.tr("تطبيق", "Apply"))
                                        .font(YabaTypography.labelLargeExtraBold)
                                        .foregroundColor(creamInk)
                                }
                            }
                            .frame(minWidth: 74, minHeight: 42)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(brandGreen))
                        }
                        .buttonStyle(.plain)
                        .disabled(isClaimingReferral || friendCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).count < 5)
                    }

                    if let referralMessage {
                        Text(referralMessage)
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(referralIsError ? YabaColors.dangerRed : (isDark ? Color(hex: 0x6EE7B7) : brandGreen))
                    }
                }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(palette.outline, lineWidth: 1))
    }

    private func captainFuturePerksCard(_ future: YabaFuturePackagePerks, isDark: Bool) -> some View {
        let discount = future.bankedSubscriptionDiscountPct ?? 0
        let days = future.bankedBonusRenewalDays ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundColor(YabaColors.historicGold)
                Text(language.tr("مزايا الباقات المدخرة للكابتن", "Banked Captain Subscription Perks"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(palette.onSurface)
            }
            if let label = future.statusLabelAr, !label.isEmpty {
                Text(label)
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
            }
            HStack(spacing: 12) {
                Text(language.tr("خصم باقة محفوظ: \(Self.fmtPct(discount))%", "Banked discount: \(Self.fmtPct(discount))%"))
                    .font(YabaTypography.labelMediumBold)
                    .yabaTabularNumerals()
                    .foregroundColor(isDark ? YabaColors.sandBeige : brandGreen)
                Text("•")
                    .foregroundColor(palette.onSurfaceVariant)
                Text(language.tr("أيام مجانية: \(days)", "Bonus days: \(days)"))
                    .font(YabaTypography.labelMediumBold)
                    .yabaTabularNumerals()
                    .foregroundColor(isDark ? YabaColors.sandBeige : brandGreen)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(palette.outline, lineWidth: 1))
    }

    private func filterChipsRow(_ dash: YabaMedalsDashboard, isDark: Bool) -> some View {
        let unlocked = dash.medals.filter(\.isUnlocked).count
        let locked = max(0, dash.medals.count - unlocked)
        let chips = [
            (0, language.tr("الكل (\(dash.medals.count))", "All (\(dash.medals.count))")),
            (1, language.tr("المكتسبة (\(unlocked))", "Earned (\(unlocked))")),
            (2, language.tr("المقفلة (\(locked))", "Locked (\(locked))")),
        ]
        return HStack(spacing: 8) {
            ForEach(chips, id: \.0) { idx, title in
                let selected = (filterMode == idx)
                Button {
                    filterMode = idx
                } label: {
                    Text(title)
                        .font(YabaTypography.labelLargeBold)
                        .yabaTabularNumerals()
                        .foregroundColor(selected ? creamInk : palette.onSurface)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(
                            Capsule().fill(selected ? brandGreen : palette.surface)
                        )
                        .overlay(
                            Capsule().stroke(selected ? brandGreen : palette.outline, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private func announcementBanner(text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "megaphone.fill")
                .foregroundColor(YabaColors.historicGold)
            Text(text)
                .font(YabaTypography.bodySmall)
                .foregroundColor(palette.onSurface)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(YabaColors.warningSurface))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(YabaColors.historicGold.opacity(0.4), lineWidth: 1))
    }

    private func disabledByAdminCard(isDark: Bool) -> some View {
        VStack(spacing: 10) {
            Image(systemName: "pause.circle.fill")
                .font(.system(size: 34))
                .foregroundColor(YabaColors.historicGold)
            Text(language.tr("قسم الميداليات متوقف مؤقتاً من الإدارة", "Medals are temporarily paused by administration"))
                .font(YabaTypography.titleSmallExtraBold)
                .foregroundColor(palette.onSurface)
                .multilineTextAlignment(.center)
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(palette.outline, lineWidth: 1))
    }

    private func emptyFilterCard(isDark: Bool) -> some View {
        Text(
            filterMode == 1
                ? language.tr("لم تكتسب أي وسام بعد — أكمل رحلاتك الأولى لفتح أول وسام.", "No earned medals yet — complete your first trips to unlock one.")
                : language.tr("أحسنت! جميع الأوسمة مكتسبة في حسابك.", "Great job! All medals are unlocked on your account.")
        )
        .font(YabaTypography.bodyMedium)
        .foregroundColor(palette.onSurfaceVariant)
        .multilineTextAlignment(.center)
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(palette.outline, lineWidth: 1))
    }

    private func loadingSkeletonView(isDark: Bool) -> some View {
        VStack(spacing: 12) {
            ForEach(0..<4, id: \.self) { _ in
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(isDark ? Color.white.opacity(0.06) : Color(hex: 0xECE8DC))
                    .frame(height: 118)
            }
        }
    }

    private func errorRetryCard(isDark: Bool) -> some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 28))
                .foregroundColor(YabaColors.dangerRed)
            Text(errorMessage ?? language.tr("تعذر تحميل بيانات الميداليات حالياً. يرجى التحديث والمحاولة مجدداً.", "Unable to load medals right now. Please refresh and try again."))
                .font(YabaTypography.bodyMediumBold)
                .foregroundColor(isDark ? Color(hex: 0xFCA5A5) : Color(hex: 0xB91C1C))
                .multilineTextAlignment(.center)

            Button {
                Task { await loadDashboard() }
            } label: {
                Text(language.tr("إعادة المحاولة", "Retry"))
                    .font(YabaTypography.labelLargeExtraBold)
                    .foregroundColor(creamInk)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 11)
                    .background(Capsule().fill(brandGreen))
            }
            .buttonStyle(.plain)
        }
        .padding(22)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(YabaColors.dangerSurface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(YabaColors.dangerRed.opacity(0.35), lineWidth: 1))
    }

    // MARK: - Actions

    private func loadDashboard() async {
        isLoading = true
        errorMessage = nil
        do {
            let config = try? await apiClient.fetchMedalsConfig(role: role)
            if let config, !config.featureEnabled {
                dashboard = YabaMedalsDashboard(
                    ok: true,
                    role: role,
                    platform: "ios",
                    referralCode: "",
                    vipLevel: nil,
                    vipXp: nil,
                    totalMedals: 0,
                    unlockedMedalsCount: 0,
                    totalTiers: 0,
                    totalTiersUnlocked: 0,
                    systemSettings: config,
                    activePerks: nil,
                    futurePackagePerks: nil,
                    medals: []
                )
                isLoading = false
                return
            }
            dashboard = try await apiClient.fetchMedals(role: role)
        } catch {
            errorMessage = language.tr(
                "تعذر تحميل بيانات الميداليات حالياً. يرجى التحديث والمحاولة مجدداً.",
                "Unable to load medals right now. Please refresh and try again."
            )
        }
        isLoading = false
    }

    private func submitReferralCode() async {
        let code = friendCodeInput.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard code.count >= 5 else { return }
        isClaimingReferral = true
        referralMessage = nil
        do {
            let res = try await apiClient.claimMedalReferral(code: code, role: role)
            if let updated = res.medalsData {
                dashboard = updated
            }
            referralIsError = !res.ok
            referralMessage = res.messageAr ?? (res.ok
                ? language.tr("تم تطبيق كود الدعوة بنجاح.", "Referral code applied.")
                : language.tr("تعذر تطبيق كود الدعوة.", "Could not apply referral code."))
            if res.ok {
                friendCodeInput = ""
            }
        } catch {
            referralIsError = true
            referralMessage = language.tr("تعذر التحقق من كود الدعوة حالياً.", "Could not verify referral code right now.")
        }
        isClaimingReferral = false
    }

    private static func fmtPct(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.1f", v)
    }
}

// MARK: - Medal Artwork Emblem View (Bundled WebP + Metallic Crest Frame + SF Symbol Fallback)

private struct YabaMedalEmblemView: View {
    let assetSlug: String
    let tier: Int
    let isUnlocked: Bool
    let imageUrl: String?
    let primaryGlowHex: String?
    let secondaryGlowHex: String?
    let size: CGFloat

    var body: some View {
        let sig = YabaMedalsAssetCatalog.signature(for: assetSlug)
        let primary = YabaMedalsAssetCatalog.color(fromHex: primaryGlowHex, fallback: Color(hex: 0x0E5F47))
        let secondary = YabaMedalsAssetCatalog.color(fromHex: secondaryGlowHex, fallback: Color(hex: 0xE7D7B1))
        let frameAccent: Color = {
            switch tier {
            case 1: return Color(hex: 0xC27B3B) // Bronze
            case 2: return Color(hex: 0x94A3B8) // Silver
            case 3: return Color(hex: 0xD4A024) // Gold
            case 4: return Color(hex: 0x38BDF8) // Royal Diamond
            default: return Color(hex: 0x64748B)
            }
        }()

        ZStack {
            if isUnlocked {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [primary.opacity(0.32), secondary.opacity(0.10), .clear],
                            center: .center,
                            startRadius: 4,
                            endRadius: size * 0.65
                        )
                    )
                    .frame(width: size * 1.18, height: size * 1.18)
            }

            Circle()
                .fill(isUnlocked ? frameAccent.opacity(0.16) : Color.gray.opacity(0.12))
                .frame(width: size, height: size)
                .overlay(
                    Circle().stroke(
                        LinearGradient(
                            colors: isUnlocked ? [frameAccent, secondary] : [Color.gray.opacity(0.35), Color.gray.opacity(0.15)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 2
                    )
                )

            emblemImage(sig: sig)
                .frame(width: size * 0.78, height: size * 0.78)
                .clipShape(Circle())
                .saturation(isUnlocked ? 1.0 : 0.15)
                .opacity(isUnlocked ? 1.0 : 0.55)
        }
        .frame(width: size * 1.12, height: size * 1.12)
    }

    @ViewBuilder
    private func emblemImage(sig: YabaMedalsAssetCatalog.Signature) -> some View {
        #if canImport(UIKit)
        if let local = YabaMedalsAssetCatalog.loadWebPImage(slugOrCode: assetSlug, tier: max(1, tier)) {
            Image(uiImage: local)
                .resizable()
                .scaledToFit()
        } else if let raw = imageUrl, let url = URL(string: raw) {
            AsyncImage(url: url) { phase in
                if let img = phase.image {
                    img.resizable().scaledToFit()
                } else {
                    Image(systemName: sig.sfSymbol)
                        .font(.system(size: size * 0.34, weight: .bold))
                        .foregroundColor(YabaMedalsAssetCatalog.color(fromHex: sig.primaryHex, fallback: .accentColor))
                }
            }
        } else {
            Image(systemName: sig.sfSymbol)
                .font(.system(size: size * 0.34, weight: .bold))
                .foregroundColor(YabaMedalsAssetCatalog.color(fromHex: sig.primaryHex, fallback: .accentColor))
        }
        #else
        Image(systemName: sig.sfSymbol)
            .font(.system(size: size * 0.34, weight: .bold))
        #endif
    }
}

// MARK: - Medal Gallery Card

private struct MedalGalleryCard: View {
    @Environment(\.yabaPalette) private var palette
    let medal: YabaMedalProgressItem
    let isDark: Bool
    let language: YabaAppLanguage
    let onTap: () -> Void

    var body: some View {
        let title = language.isRTL ? medal.nameAr : (medal.nameEn ?? medal.nameAr)
        let subtitle = language.isRTL ? medal.subtitleAr : (medal.subtitleEn ?? medal.subtitleAr)
        let ratio = min(1.0, max(0.0, medal.progressPct / 100.0))

        Button(action: onTap) {
            HStack(spacing: 14) {
                YabaMedalEmblemView(
                    assetSlug: medal.assetSlug,
                    tier: medal.unlockedTier,
                    isUnlocked: medal.isUnlocked,
                    imageUrl: medal.imageUrl,
                    primaryGlowHex: medal.glowPrimaryHex,
                    secondaryGlowHex: medal.glowSecondaryHex,
                    size: 64
                )

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(palette.onSurface)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        Text(medal.isUnlocked ? medal.currentTierBadgeAr : language.tr("مقفل", "Locked"))
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(medal.isUnlocked ? Color(hex: 0x0E5F47) : palette.onSurfaceVariant)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule().fill(
                                    medal.isUnlocked
                                        ? Color(hex: 0x0E5F47).opacity(isDark ? 0.25 : 0.12)
                                        : (isDark ? Color.white.opacity(0.07) : Color(hex: 0xEFECE4))
                                )
                            )
                    }

                    Text(subtitle)
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(palette.onSurfaceVariant)
                        .lineLimit(1)

                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(isDark ? Color.white.opacity(0.10) : Color(hex: 0xECEAE2))
                                .frame(height: 5)
                            Capsule()
                                .fill(Color(hex: 0x0E5F47))
                                .frame(width: max(4, geo.size.width * ratio), height: 5)
                        }
                    }
                    .frame(height: 5)

                    HStack {
                        Text(
                            medal.isMaxed
                                ? language.tr("مكتمل جميع المراحل", "All stages completed")
                                : language.tr("التقدم: \(medal.currentValue) / \(medal.nextThreshold)", "Progress: \(medal.currentValue) / \(medal.nextThreshold)")
                        )
                        .font(YabaTypography.labelSmall)
                        .yabaTabularNumerals()
                        .foregroundColor(palette.onSurfaceVariant)
                        Spacer()
                        Text(language.tr("التفاصيل", "Details"))
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(isDark ? YabaColors.sandBeige : Color(hex: 0x0E5F47))
                    }
                }
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(palette.outline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Interactive Medal Preview Sheet (All 4 Tiers + Sound + Haptics)

private struct MedalInteractivePreviewSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    let medal: YabaMedalProgressItem
    let animationsEnabled: Bool
    let soundsEnabled: Bool
    let language: YabaAppLanguage

    @State private var previewTier: Int
    @State private var pulse = false

    init(medal: YabaMedalProgressItem, animationsEnabled: Bool, soundsEnabled: Bool, language: YabaAppLanguage) {
        self.medal = medal
        self.animationsEnabled = animationsEnabled
        self.soundsEnabled = soundsEnabled
        self.language = language
        self._previewTier = State(initialValue: max(1, medal.unlockedTier))
    }

    var body: some View {
        let isDark = (colorScheme == .dark)
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    YabaMedalEmblemView(
                        assetSlug: medal.assetSlug,
                        tier: previewTier,
                        isUnlocked: medal.unlockedTier >= previewTier,
                        imageUrl: medal.imageUrl,
                        primaryGlowHex: medal.glowPrimaryHex,
                        secondaryGlowHex: medal.glowSecondaryHex,
                        size: 124
                    )
                    .scaleEffect(animationsEnabled && pulse ? 1.04 : 1.0)
                    .animation(animationsEnabled ? .easeInOut(duration: 1.6).repeatForever(autoreverses: true) : .default, value: pulse)
                    .onTapGesture {
                        YabaMedalSoundController.shared.playChime(for: medal.assetSlug, enabled: soundsEnabled)
                    }

                    Text(language.isRTL ? medal.nameAr : (medal.nameEn ?? medal.nameAr))
                        .font(YabaTypography.headlineSmall)
                        .foregroundColor(palette.onSurface)

                    Text(language.isRTL ? medal.howItWorksAr : (medal.howItWorksEn ?? medal.howItWorksAr))
                        .font(YabaTypography.bodyMedium)
                        .foregroundColor(palette.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 8)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(
                                medal.isMaxed
                                    ? language.tr("مكتمل 100% — أعلى مستوى", "100% Completed — Max Tier")
                                    : language.tr("التقدم نحو المرحلة التالية", "Progress to Next Tier")
                            )
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(palette.onSurface)
                            Spacer()
                            Text("\(medal.currentValue) / \(medal.nextThreshold)")
                                .font(YabaTypography.labelMediumBold)
                                .yabaTabularNumerals()
                                .foregroundColor(isDark ? YabaColors.sandBeige : Color(hex: 0x0E5F47))
                        }
                        ProgressView(value: min(1.0, max(0.0, medal.progressPct / 100.0)))
                            .tint(Color(hex: 0x0E5F47))
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.outline, lineWidth: 1))

                    if soundsEnabled {
                        Button {
                            YabaMedalSoundController.shared.playChime(for: medal.assetSlug, enabled: true)
                        } label: {
                            Label(language.tr("تشغيل صوت الوسام", "Play Medal Chime"), systemImage: "speaker.wave.2.fill")
                                .font(YabaTypography.labelLargeBold)
                                .foregroundColor(Color(hex: 0xF6F3EB))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(Capsule().fill(Color(hex: 0x0E5F47)))
                        }
                        .buttonStyle(.plain)
                    }

                    // 4-Tier Stage Breakdown
                    VStack(spacing: 10) {
                        ForEach(medal.tiers) { tier in
                            let earned = medal.unlockedTier >= tier.tier
                            let selected = (previewTier == tier.tier)
                            Button {
                                previewTier = tier.tier
                                YabaMedalSoundController.shared.triggerImpact(.light)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: earned ? "checkmark.seal.fill" : "lock.fill")
                                        .foregroundColor(earned ? Color(hex: 0x0E5F47) : palette.onSurfaceVariant)
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack {
                                            Text("\(tier.tierBadgeAr) — \(tier.titleAr)")
                                                .font(YabaTypography.titleSmallExtraBold)
                                                .foregroundColor(palette.onSurface)
                                            Spacer()
                                            Text("\(tier.threshold)")
                                                .font(YabaTypography.labelMediumBold)
                                                .yabaTabularNumerals()
                                                .foregroundColor(palette.onSurfaceVariant)
                                        }
                                        Text(tier.conditionAr)
                                            .font(YabaTypography.bodySmall)
                                            .foregroundColor(palette.onSurfaceVariant)
                                        Text(tier.rewardAr)
                                            .font(YabaTypography.labelMediumBold)
                                            .foregroundColor(isDark ? YabaColors.sandBeige : Color(hex: 0x0E5F47))
                                    }
                                }
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(selected ? Color(hex: 0x0E5F47).opacity(isDark ? 0.20 : 0.08) : palette.surface)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(selected ? Color(hex: 0x0E5F47) : palette.outline, lineWidth: selected ? 1.4 : 0.8)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(18)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(medal.currentTierBadgeAr)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(language.tr("إغلاق", "Close")) { dismiss() }
                }
            }
            .onAppear {
                if animationsEnabled { pulse = true }
            }
        }
    }
}
