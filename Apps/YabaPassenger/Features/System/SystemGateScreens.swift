import SwiftUI
import YabaCore

// MARK: - 1. Splash Screen (`YabahSplashLoadingScreen` in `AuthAndProfileScreens.kt` vc23)

struct YabaSplashLoadingView: View {
    @Environment(\.yabaLanguage) private var language
    @Environment(\.yabaPalette) private var palette
    @State private var breatheScale: CGFloat = 1.01
    @State private var glideProgress: CGFloat = 0

    var body: some View {
        let isDark = palette.isDark
        ZStack {
            LinearGradient(
                colors: isDark
                    ? [YabaColors.darkCanvasDeep, YabaColors.splashDeepBg, YabaColors.deepNavySurface]
                    : [YabaColors.sandBeigeLight, YabaColors.sandBeige, YabaColors.warmIvoryBg],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            if let splashImg = YabaBundleResources.splashCompassImage() {
                Image(uiImage: splashImg)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(breatheScale)
                    .opacity(isDark ? 0.55 : 0.16)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            // Adaptive scrim keeping emblem & Arabic typography razor-sharp in both Dark & Light modes
            LinearGradient(
                colors: isDark
                    ? [
                        YabaColors.splashTopScrim.opacity(0.72),
                        YabaColors.splashDeepBg.opacity(0.32),
                        Color(hex: 0x051A14).opacity(0.88)
                    ]
                    : [
                        YabaColors.sandBeigeLight.opacity(0.72),
                        YabaColors.warmIvoryBg.opacity(0.45),
                        YabaColors.sandBeige.opacity(0.82)
                    ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            // Soft radial ambient glow (single clean glow — zero repeating patterns)
            GeometryReader { geo in
                RadialGradient(
                    colors: [
                        (isDark ? YabaColors.historicGold : YabaColors.baghdadGreen).opacity(isDark ? 0.22 : 0.13),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 4,
                    endRadius: 220
                )
                .frame(width: 360, height: 360)
                .position(x: geo.size.width * 0.50, y: geo.size.height * 0.44)
            }
            .ignoresSafeArea()

            VStack(spacing: YabaMetrics.Spacing.lg) {
                Spacer(minLength: 40)

                // Sculpted Frosted Glass Emblem Card honoring official YABA Passenger brand mark
                VStack(spacing: 12) {
                    YabaBrandWordmark(
                        lightOnDark: isDark,
                        isEnglish: language == .english,
                        width: 210,
                        height: 108,
                        customColor: isDark ? YabaColors.sandBeigeLight : nil
                    )

                    HStack(spacing: 10) {
                        Circle().fill(YabaColors.historicGold).frame(width: 5, height: 5)
                        Text(language.tr("يابه تاكسي • العراق", "YABA TAXI • IRAQ", "یابە تاکسی • عێراق"))
                            .font(YabaTypography.labelMediumExtraBold)
                            .tracking(language == .english ? 3 : 0.5)
                            .foregroundColor(isDark ? YabaColors.sandBeige : YabaColors.baghdadGreenDeep)
                        Circle().fill(YabaColors.historicGold).frame(width: 5, height: 5)
                    }
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 26)
                .yabaGlassCard(cornerRadius: 28, tintOpacity: isDark ? 0.72 : 0.78, prominent: true)

                VStack(spacing: 8) {
                    Text(
                        language.tr(
                            "رحلتك في كل العراق... أقرب وأسرع",
                            "Your ride across Iraq, closer & faster",
                            "گەشتەکەت لە هەموو عێراق... نزیکتر و خێراتر"
                        )
                    )
                    .font(YabaTypography.headlineSmall)
                    .foregroundColor(isDark ? YabaColors.pureWhite : YabaColors.iraqiCharcoal)
                    .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)

                Spacer()

                VStack(spacing: 14) {
                    Text(
                        language.tr(
                            "خرائط ذكية • ازدحام مباشر • تسعير واضح",
                            "Smart maps • Live traffic • Transparent fares",
                            "نەخشەی زیرەک • هاتوچۆی زیندوو • نرخی ڕوون"
                        )
                    )
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(isDark ? YabaColors.sandBeigeLight : YabaColors.baghdadGreenDeep)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .yabaGlassCard(cornerRadius: 99, tintOpacity: isDark ? 0.65 : 0.80)

                    // Sliding gold/emerald glide bar (`144pt x 4pt`)
                    GeometryReader { _ in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill((isDark ? YabaColors.sandBeige : YabaColors.baghdadGreen).opacity(0.20))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: isDark
                                            ? [YabaColors.historicGold, YabaColors.sandBeigeLight]
                                            : [YabaColors.baghdadGreen, YabaColors.historicGold],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: 64)
                                .offset(x: glideProgress * 80)
                        }
                    }
                    .frame(width: 144, height: 4)
                }
                .padding(.bottom, 42)
            }
            .padding(.horizontal, 24)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 4.4).repeatForever(autoreverses: true)) {
                breatheScale = 1.07
            }
            withAnimation(.easeInOut(duration: 1.25).repeatForever(autoreverses: true)) {
                glideProgress = 1.0
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}

// MARK: - 2. Service Unavailable (`YabahServiceUnavailableScreen`)

struct YabaServiceUnavailableView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    let reasonAr: String
    let hasSavedSession: Bool
    let onRetry: () -> Void
    let onSignInDifferentAccount: (() -> Void)?

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()

            VStack(spacing: YabaMetrics.Spacing.lg) {
                Circle()
                    .fill(palette.errorSurface)
                    .frame(width: 72, height: 72)
                    .overlay(
                        Image(systemName: "wifi.slash")
                            .font(.system(size: 30, weight: .bold))
                            .foregroundColor(YabaColors.dangerRed)
                    )

                Text(
                    hasSavedSession
                        ? language.tr("تعذّر الاتصال بالإنترنت", "Connection failed")
                        : language.tr("الخدمة غير متاحة مؤقتاً", "Service temporarily unavailable")
                )
                    .font(YabaTypography.headlineSmallExtraBold)
                    .foregroundColor(palette.onSurface)
                    .multilineTextAlignment(.center)

                Text(
                    reasonAr.isEmpty
                        ? language.tr("يرجى التحقق من اتصالك بالإنترنت والمحاولة مجدداً.", "Please check your internet connection and try again.")
                        : (language == .kurdish ? YabaLocalization.kurdish(forArabic: reasonAr, fallbackEnglish: reasonAr) : reasonAr)
                )
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)
                    .multilineTextAlignment(.center)

                YabaPrimaryButton(language.tr("إعادة المحاولة", "Retry"), action: onRetry)

                if let onSignInDifferentAccount {
                    Button(action: onSignInDifferentAccount) {
                        Text(language.tr("تسجيل الدخول", "Sign in"))
                            .font(YabaTypography.titleSmall)
                            .foregroundColor(palette.accentText)
                            .frame(maxWidth: .infinity)
                            .frame(height: YabaMetrics.Height.resendButton)
                            .background(
                                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                    .stroke(palette.outline, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.sheet, style: .continuous)
                    .fill(palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.sheet, style: .continuous)
                    .stroke(palette.outline, lineWidth: 1)
            )
            .padding(24)
            .frame(maxWidth: 460)
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}

// MARK: - 3. Account Banned (`YabahAccountBannedScreen`)

struct YabaAccountBannedView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    let phone: String
    let reasonAr: String
    let onReturnToSignIn: () -> Void

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()

            VStack(spacing: YabaMetrics.Spacing.lg) {
                Circle()
                    .fill(YabaColors.dangerSurface)
                    .frame(width: 72, height: 72)
                    .overlay(
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(YabaColors.dangerRed)
                    )

                Text(language.tr("تم حظر رقمك من الدخول إلى يابه", "Your number has been banned"))
                    .font(YabaTypography.headlineSmallExtraBold)
                    .foregroundColor(palette.onSurface)
                    .multilineTextAlignment(.center)

                Text(language.tr("لا يمكنك الدخول أو استخدام التطبيق لأن إدارة يابه قامت بحظر رقم هاتفك.", "You cannot sign in or use the app because your phone number has been suspended by YABA."))
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)
                    .multilineTextAlignment(.center)

                if !phone.isEmpty {
                    Text(phone)
                        .font(YabaTypography.labelLargeExtraBold)
                        .yabaTabularNumerals()
                        .foregroundColor(palette.onSurface)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(palette.surfaceVariant))
                        .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                        .environment(\.layoutDirection, .leftToRight)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(language.tr("سبب الحظر:", "Ban reason:"))
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(YabaColors.dangerRed)

                    Text(
                        reasonAr.isEmpty
                            ? language.tr("مخالفة سياسات وشروط استخدام تطبيق يابه.", "Violation of YABA terms and policies.")
                            : (language == .kurdish ? YabaLocalization.kurdish(forArabic: reasonAr, fallbackEnglish: reasonAr) : reasonAr)
                    )
                        .font(YabaTypography.bodyMedium)
                        .foregroundColor(palette.onSurface)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                        .fill(YabaColors.dangerSurface.opacity(0.65))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                        .stroke(YabaColors.dangerRed.opacity(0.35), lineWidth: 1)
                )

                YabaPrimaryButton(language.tr("العودة لتسجيل الدخول برقم آخر", "Sign in with another number"), action: onReturnToSignIn)
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.sheet, style: .continuous)
                    .fill(palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.sheet, style: .continuous)
                    .stroke(palette.outline, lineWidth: 1)
            )
            .padding(24)
            .frame(maxWidth: 480)
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}

// MARK: - 4. Pending Deletion (`YabahPendingDeletionScreen` in `LegalAndAccountDialogs.kt`)

struct YabaPendingDeletionView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    let fullName: String
    let remainingDays: Int
    let scheduledFor: String?
    let isRestoring: Bool
    let onRestoreAccount: () -> Void
    let onKeepDeletedAndSignOut: () -> Void

    var body: some View {
        ZStack {
            palette.background.ignoresSafeArea()

            VStack(spacing: YabaMetrics.Spacing.lg) {
                Circle()
                    .fill(YabaColors.softGoldSurface)
                    .frame(width: 72, height: 72)
                    .overlay(
                        Image(systemName: "arrow.uturn.backward.circle.fill")
                            .font(.system(size: 34, weight: .bold))
                            .foregroundColor(YabaColors.softGoldDark)
                    )

                Text(language.tr("حسابك مجدول للحذف", "Account scheduled for deletion"))
                    .font(YabaTypography.headlineSmallExtraBold)
                    .foregroundColor(palette.onSurface)

                if !fullName.isEmpty {
                    Text(fullName)
                        .font(YabaTypography.titleMedium)
                        .foregroundColor(palette.accentText)
                }

                VStack(spacing: 4) {
                    Text(
                        language.tr(
                            "متبقي \(remainingDays) يوماً قبل الحذف النهائي",
                            "\(remainingDays) days remaining before permanent deletion",
                            "\(remainingDays) ڕۆژ ماوە پێش سڕینەوەی یەکجاری"
                        )
                    )
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(YabaColors.lightWarnFg)

                    if let scheduledFor, !scheduledFor.isEmpty {
                        Text(
                            language.tr(
                                "تاريخ الحذف النهائي: \(String(scheduledFor.prefix(10)))",
                                "Permanent deletion date: \(String(scheduledFor.prefix(10)))",
                                "بەرواری سڕینەوەی یەکجاری: \(String(scheduledFor.prefix(10)))"
                            )
                        )
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(YabaColors.lightWarnFg.opacity(0.9))
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                        .fill(YabaColors.softGoldSurface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                        .stroke(YabaColors.softGold, lineWidth: 1)
                )

                Text(
                    language.tr(
                        "حسابك متوقف حالياً ولا يمكن طلب الرحلات أو استقبال الإشعارات. يمكنك استرجاع حسابك بالكامل الآن والعودة لاستخدام يابه فوراً، أو إبقاءه محذوفاً وتسجيل الخروج.",
                        "Your account is currently paused and cannot request rides or receive notifications. You can restore it immediately or sign out."
                    )
                )
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)
                    .multilineTextAlignment(.center)

                YabaPrimaryButton(language.tr("استرجاع حسابي الآن", "Restore my account now"), isLoading: isRestoring, action: onRestoreAccount)

                Button(action: onKeepDeletedAndSignOut) {
                    Text(language.tr("إبقاء الحساب محذوفاً وتسجيل الخروج", "Keep deleted and sign out"))
                        .font(YabaTypography.titleSmall)
                        .foregroundColor(YabaColors.dangerRed)
                        .frame(maxWidth: .infinity)
                        .frame(height: YabaMetrics.Height.resendButton)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                .stroke(YabaColors.dangerRed.opacity(0.45), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .disabled(isRestoring)
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.sheet, style: .continuous)
                    .fill(palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.sheet, style: .continuous)
                    .stroke(palette.outline, lineWidth: 1)
            )
            .padding(24)
            .frame(maxWidth: 480)
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}

// MARK: - 5. Complete Profile Name Dialog (`CompleteProfileNameDialog`)

struct YabaCompleteProfileNameSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @State private var nameInput: String = ""
    @State private var isSaving: Bool = false
    @State private var errorText: String?

    let onSave: (String) async -> String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: YabaMetrics.Spacing.lg) {
                Text(language.tr("أكمل اسمك الكامل", "Complete your full name"))
                    .font(YabaTypography.headlineSmallExtraBold)
                    .foregroundColor(palette.onSurface)

                Text(language.tr("نحتاج اسمك ليظهر للكابتن عند قبول المشوار.", "We need your name so it appears to the captain when your ride is accepted."))
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)

                YabaTextField(
                    title: language.tr("الاسم الكامل", "Full name"),
                    placeholder: language.tr("مثال: علي حسين", "e.g. Ali Hussein"),
                    text: $nameInput,
                    textContentType: .name,
                    systemImage: "person.fill",
                    errorMessage: errorText
                )

                YabaPrimaryButton(
                    language.tr("حفظ", "Save"),
                    isLoading: isSaving,
                    isEnabled: nameInput.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2
                ) {
                    Task {
                        errorText = nil
                        isSaving = true
                        if let err = await onSave(nameInput.trimmingCharacters(in: .whitespacesAndNewlines)) {
                            errorText = err
                        }
                        isSaving = false
                    }
                }

                Spacer()
            }
            .padding(YabaMetrics.Spacing.xl)
            .background(palette.background.ignoresSafeArea())
        }
        .interactiveDismissDisabled(true)
        .environment(\.layoutDirection, language.layoutDirection)
    }
}

// MARK: - 6. Maintenance & Force Update Overlays (`AppMaintenanceOverlay.kt` & `SmartUpdateOverlay.kt`)

struct YabaMaintenanceBlockingView: View {
    @Environment(\.yabaLanguage) private var language
    let status: AppMaintenanceStatus
    let onRefresh: () -> Void

    @State private var appearedAt = Date()
    @State private var didAutoRefreshAtZero = false

    private func resolvedRemainingSeconds(now: Date) -> Int? {
        if let endIso = status.endsAtIso,
           let endDate = YabaDateParser.parseISO8601(endIso) {
            return max(0, Int(ceil(endDate.timeIntervalSince(now))))
        }
        if status.remainingSeconds > 0 {
            let elapsed = Int(now.timeIntervalSince(appearedAt))
            return max(0, status.remainingSeconds - elapsed)
        }
        return nil
    }

    private func formatDuration(_ totalSeconds: Int) -> String {
        let hrs = totalSeconds / 3600
        let mins = (totalSeconds % 3600) / 60
        let secs = totalSeconds % 60
        if hrs > 0 {
            return String(format: "%02d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [YabaColors.maintGreenTop, YabaColors.baghdadGreen, YabaColors.maintGreenDeep],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    // `YabahMaintenanceLogo` (white wordmark + gold-dotted YABA subtitle)
                    VStack(spacing: 6) {
                        YabaBrandWordmark(
                            lightOnDark: true,
                            isEnglish: language == .english,
                            width: 156,
                            height: 76
                        )

                        if language != .english {
                            HStack(spacing: 8) {
                                Circle().fill(YabaColors.maintGold).frame(width: 5, height: 5)
                                Text("YABA")
                                    .font(YabaTypography.labelLargeExtraBold)
                                    .tracking(5)
                                    .foregroundColor(YabaColors.maintSand)
                                Circle().fill(YabaColors.maintGold).frame(width: 5, height: 5)
                            }
                        }
                    }

                    // Gold-bordered status pill above Cream card (`AppMaintenanceOverlay.kt`)
                    HStack(spacing: 7) {
                        Circle()
                            .fill(YabaColors.maintGold)
                            .frame(width: 7, height: 7)
                        Text(
                            status.updateRequired
                                ? language.tr("تحديث مطلوب لتطبيق يابه", "YABA App Update Required")
                                : language.tr("صيانة تطبيق يابه جارية حالياً", "YABA App Maintenance in Progress")
                        )
                        .font(YabaTypography.labelMediumExtraBold)
                        .foregroundColor(YabaColors.maintSand)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(YabaColors.pureWhite.opacity(0.10)))
                    .overlay(Capsule().stroke(YabaColors.maintGold.opacity(0.65), lineWidth: 1))

                    // Solid `MaintCream` (`#FAF8F4` 97%) 22pt card with `1.5pt MaintGold` border
                    VStack(spacing: 16) {
                        Circle()
                            .fill(YabaColors.sandBeigeLight)
                            .frame(width: 64, height: 64)
                            .overlay(
                                Circle().stroke(YabaColors.maintGold.opacity(0.48), lineWidth: 1)
                            )
                            .overlay(
                                Image(systemName: status.updateRequired ? "arrow.down.app.fill" : "wrench.and.screwdriver.fill")
                                    .font(.system(size: 28, weight: .bold))
                                    .foregroundColor(YabaColors.baghdadGreen)
                            )

                        Text(
                            status.updateRequired
                                ? language.tr("تحديث مطلوب للتطبيق", "App update required")
                                : language.tr("نعمل على تحديث وتحسين يابه", "Updating and improving YABA")
                        )
                        .font(YabaTypography.headlineSmallExtraBold)
                        .foregroundColor(YabaColors.iraqiCharcoal)
                        .multilineTextAlignment(.center)

                        Text(
                            !status.messageAr.isEmpty
                                ? (language == .kurdish ? YabaLocalization.kurdish(forArabic: status.messageAr, fallbackEnglish: status.messageAr) : status.messageAr)
                                : (status.updateRequired
                                    ? language.tr("يتوفر إصدار أحدث من تطبيق يابه. يرجى التحديث للمتابعة.", "A newer version of YABA is available. Please update to continue.")
                                    : language.tr("نقوم الآن بأعمال صيانة سريعة لنقدم لك تجربة أفضل.", "We are performing quick maintenance to give you a better experience."))
                        )
                        .font(YabaTypography.bodyMedium)
                        .foregroundColor(YabaColors.mutedSlate)
                        .multilineTextAlignment(.center)

                        TimelineView(.periodic(from: .now, by: 1.0)) { context in
                            if let rem = resolvedRemainingSeconds(now: context.date) {
                                VStack(spacing: 4) {
                                    Text(language.tr("الوقت المتبقي المتوقع", "Estimated time remaining"))
                                        .font(YabaTypography.labelSmallBold)
                                        .foregroundColor(YabaColors.mutedSlate)
                                    Text(formatDuration(rem))
                                        .font(YabaTypography.headlineSmallExtraBold)
                                        .yabaTabularNumerals()
                                        .foregroundColor(YabaColors.baghdadGreen)
                                        .environment(\.layoutDirection, .leftToRight)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .padding(.horizontal, 14)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(YabaColors.mintSoft)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(YabaColors.baghdadGreen.opacity(0.24), lineWidth: 1)
                                )
                                .onChange(of: rem) { nextRem in
                                    if nextRem == 0 && !didAutoRefreshAtZero {
                                        didAutoRefreshAtZero = true
                                        onRefresh()
                                    }
                                }
                            }
                        }

                        if let baghdadTime = status.baghdadEndTimeAr, !baghdadTime.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "clock.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(YabaColors.baghdadGreen)
                                Text(
                                    language.tr(
                                        "العودة المتوقعة: \(baghdadTime)",
                                        "Expected return: \(baghdadTime)",
                                        "گەڕانەوەی چاوەڕوانکراو: \(baghdadTime)"
                                    )
                                )
                                .font(YabaTypography.labelLargeExtraBold)
                                .foregroundColor(YabaColors.baghdadGreenDeep)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(YabaColors.sandBeigeLight))
                            .overlay(Capsule().stroke(YabaColors.maintGold.opacity(0.45), lineWidth: 1))
                        }

                        if status.updateRequired,
                           let url = URL(string: (status.updateUrl?.isEmpty == false ? status.updateUrl : nil) ?? "https://apps.apple.com/app/yaba-taxi") {
                            Link(destination: url) {
                                Text(language.tr("تحديث التطبيق الآن", "Update app now"))
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .foregroundColor(YabaColors.pureWhite)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 52)
                                    .background(
                                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                                            .fill(YabaColors.baghdadGreen)
                                    )
                            }
                        }

                        Button(action: {
                            didAutoRefreshAtZero = false
                            appearedAt = Date()
                            onRefresh()
                        }) {
                            HStack(spacing: 6) {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 14, weight: .bold))
                                Text(language.tr("إعادة التحقق", "Check again"))
                                    .font(YabaTypography.titleSmallExtraBold)
                            }
                            .foregroundColor(status.updateRequired ? YabaColors.baghdadGreen : YabaColors.pureWhite)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(status.updateRequired ? YabaColors.sandBeigeSoft : YabaColors.baghdadGreen)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(YabaColors.baghdadGreen.opacity(status.updateRequired ? 0.35 : 0.0), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(22)
                    .background(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(YabaColors.maintCream.opacity(0.97))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(YabaColors.maintGold, lineWidth: 1.5)
                    )
                    .shadow(color: Color.black.opacity(0.24), radius: 16, y: 8)
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 32)
                .frame(maxWidth: 460)
                .frame(maxWidth: .infinity)
            }
        }
        .onAppear {
            appearedAt = Date()
            didAutoRefreshAtZero = false
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}

struct YabaInTripMaintenanceBanner: View {
    @Environment(\.yabaLanguage) private var language
    let status: AppMaintenanceStatus
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(
                status.updateRequired
                    ? language.tr("تحديث", "Update")
                    : language.tr("صيانة", "Maint.")
            )
            .font(YabaTypography.labelSmallExtraBold)
            .foregroundColor(YabaColors.maintGreenDeep)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(YabaColors.maintSand))

            Text(
                !status.messageAr.isEmpty
                    ? (language == .kurdish ? YabaLocalization.kurdish(forArabic: status.messageAr, fallbackEnglish: status.messageAr) : status.messageAr)
                    : language.tr(
                        "رحلتك الحالية مستمرة بأمان — سيُطبّق التحديث بعد انتهاء المشوار.",
                        "Your active trip continues safely — maintenance applies after your ride."
                    )
            )
            .font(YabaTypography.labelMediumBold)
            .foregroundColor(YabaColors.pureWhite)
            .lineLimit(2)
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(YabaColors.maintSand)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 40)
        .background(
            Capsule()
                .fill(YabaColors.smartUpdateForest.opacity(0.96))
        )
        .overlay(
            Capsule()
                .stroke(YabaColors.maintSand, lineWidth: 1.2)
        )
        .shadow(color: Color.black.opacity(0.22), radius: 8, y: 3)
    }
}
