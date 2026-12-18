import SwiftUI
import YabaCore

// MARK: - 1. Splash Screen (`YabahSplashLoadingScreen` in `AuthAndProfileScreens.kt` vc23)

struct YabaSplashLoadingView: View {
    @Environment(\.yabaLanguage) private var language
    @State private var breatheScale: CGFloat = 1.01
    @State private var glideProgress: CGFloat = 0

    var body: some View {
        let isArabic = language.isRTL

        ZStack {
            YabaColors.splashDeepBg.ignoresSafeArea()

            if let splashImg = YabaBundleResources.splashCompassImage() {
                Image(uiImage: splashImg)
                    .resizable()
                    .scaledToFill()
                    .scaleEffect(breatheScale)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            // Scrim matching `PassengerSplashJourneyCanvas`
            LinearGradient(
                colors: [
                    YabaColors.splashTopScrim.opacity(0.68),
                    YabaColors.splashDeepBg.opacity(0.28),
                    Color.clear,
                    Color(hex: 0x051A14).opacity(0.86)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            // Radial gold compass gleam
            GeometryReader { geo in
                RadialGradient(
                    colors: [YabaColors.historicGold.opacity(0.22), Color.clear],
                    center: .center,
                    startRadius: 4,
                    endRadius: 210
                )
                .frame(width: 340, height: 340)
                .position(x: geo.size.width * 0.50, y: geo.size.height * 0.72)
            }
            .ignoresSafeArea()

            VStack(spacing: YabaMetrics.Spacing.lg) {
                Spacer(minLength: 32)

                // `YabaBaghdadiLogo(darkBackground = true, compact = false)`
                VStack(spacing: 8) {
                    YabaBrandWordmark(
                        lightOnDark: true,
                        isEnglish: language == .english,
                        width: 224,
                        height: 118
                    )

                    if language != .english {
                        HStack(spacing: 10) {
                            Circle().fill(YabaColors.historicGold).frame(width: 5, height: 5)
                            Text("YABA")
                                .font(YabaTypography.titleMediumExtraBold)
                                .tracking(6)
                                .foregroundColor(YabaColors.sandBeige)
                            Circle().fill(YabaColors.historicGold).frame(width: 5, height: 5)
                        }
                    }
                }

                VStack(spacing: 8) {
                    Text(
                        language == .kurdish
                            ? "گەشتەکەت لە هەموو عێراق... نزیکتر و خێراتر"
                            : (isArabic ? "رحلتك في كل العراق... أقرب وأسرع" : "Your ride across Iraq, closer & faster")
                    )
                    .font(YabaTypography.headlineSmall)
                    .foregroundColor(YabaColors.pureWhite)
                    .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 24)

                Spacer()

                VStack(spacing: 12) {
                    Text(
                        isArabic
                            ? "خرائط ذكية • ازدحام مباشر • تسعير واضح"
                            : "Smart maps • Live traffic • Transparent fares"
                    )
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(YabaColors.sandBeigeLight)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(YabaColors.pureWhite.opacity(0.11)))
                    .overlay(Capsule().stroke(YabaColors.sandBeige.opacity(0.28), lineWidth: 1))

                    // Sliding gold glide bar (`136.dp x 4.dp`)
                    GeometryReader { _ in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(YabaColors.sandBeige.opacity(0.22))
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [YabaColors.historicGold, YabaColors.sandBeigeLight],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: 60)
                                .offset(x: glideProgress * 76)
                        }
                    }
                    .frame(width: 136, height: 4)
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

                Text(hasSavedSession ? "تعذّر الاتصال بالإنترنت" : "الخدمة غير متاحة مؤقتاً")
                    .font(YabaTypography.headlineSmallExtraBold)
                    .foregroundColor(palette.onSurface)
                    .multilineTextAlignment(.center)

                Text(reasonAr.isEmpty ? "يرجى التحقق من اتصالك بالإنترنت والمحاولة مجدداً." : reasonAr)
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)
                    .multilineTextAlignment(.center)

                YabaPrimaryButton("إعادة المحاولة", action: onRetry)

                if let onSignInDifferentAccount {
                    Button(action: onSignInDifferentAccount) {
                        Text("تسجيل الدخول")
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
        .environment(\.layoutDirection, .rightToLeft)
    }
}

// MARK: - 3. Account Banned (`YabahAccountBannedScreen`)

struct YabaAccountBannedView: View {
    @Environment(\.yabaPalette) private var palette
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

                Text("تم حظر رقمك من الدخول إلى يابه")
                    .font(YabaTypography.headlineSmallExtraBold)
                    .foregroundColor(palette.onSurface)
                    .multilineTextAlignment(.center)

                Text("لا يمكنك الدخول أو استخدام التطبيق لأن إدارة يابه قامت بحظر رقم هاتفك.")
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
                    Text("سبب الحظر:")
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(YabaColors.dangerRed)

                    Text(reasonAr.isEmpty ? "مخالفة سياسات وشروط استخدام تطبيق يابه." : reasonAr)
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

                YabaPrimaryButton("العودة لتسجيل الدخول برقم آخر", action: onReturnToSignIn)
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
        .environment(\.layoutDirection, .rightToLeft)
    }
}

// MARK: - 4. Pending Deletion (`YabahPendingDeletionScreen` in `LegalAndAccountDialogs.kt`)

struct YabaPendingDeletionView: View {
    @Environment(\.yabaPalette) private var palette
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

                Text("حسابك مجدول للحذف")
                    .font(YabaTypography.headlineSmallExtraBold)
                    .foregroundColor(palette.onSurface)

                if !fullName.isEmpty {
                    Text(fullName)
                        .font(YabaTypography.titleMedium)
                        .foregroundColor(palette.accentText)
                }

                VStack(spacing: 4) {
                    Text("متبقي \(remainingDays) يوماً قبل الحذف النهائي")
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(YabaColors.lightWarnFg)

                    if let scheduledFor, !scheduledFor.isEmpty {
                        Text("تاريخ الحذف النهائي: \(String(scheduledFor.prefix(10)))")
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

                Text("حسابك متوقف حالياً ولا يمكن طلب الرحلات أو استقبال الإشعارات. يمكنك استرجاع حسابك بالكامل الآن والعودة لاستخدام يابه فوراً، أو إبقاءه محذوفاً وتسجيل الخروج.")
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)
                    .multilineTextAlignment(.center)

                YabaPrimaryButton("استرجاع حسابي الآن", isLoading: isRestoring, action: onRestoreAccount)

                Button(action: onKeepDeletedAndSignOut) {
                    Text("إبقاء الحساب محذوفاً وتسجيل الخروج")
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
        .environment(\.layoutDirection, .rightToLeft)
    }
}

// MARK: - 5. Complete Profile Name Dialog (`CompleteProfileNameDialog`)

struct YabaCompleteProfileNameSheet: View {
    @Environment(\.yabaPalette) private var palette
    @State private var nameInput: String = ""
    @State private var isSaving: Bool = false
    @State private var errorText: String?

    let onSave: (String) async -> String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: YabaMetrics.Spacing.lg) {
                Text("أكمل اسمك الكامل")
                    .font(YabaTypography.headlineSmallExtraBold)
                    .foregroundColor(palette.onSurface)

                Text("نحتاج اسمك ليظهر للكابتن عند قبول المشوار.")
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)

                YabaTextField(
                    title: "الاسم الكامل",
                    placeholder: "مثال: علي حسين",
                    text: $nameInput,
                    textContentType: .name,
                    systemImage: "person.fill",
                    errorMessage: errorText
                )

                YabaPrimaryButton(
                    "حفظ",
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
        .environment(\.layoutDirection, .rightToLeft)
    }
}

// MARK: - 6. Maintenance & Force Update Overlays (`AppMaintenanceOverlay.kt` & `SmartUpdateOverlay.kt`)

struct YabaMaintenanceBlockingView: View {
    let status: AppMaintenanceStatus
    let onRefresh: () -> Void

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [YabaColors.maintGreenTop, YabaColors.baghdadGreenDeep, YabaColors.maintGreenDeep],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: YabaMetrics.Spacing.lg) {
                YabaBrandWordmark(lightOnDark: true, width: 136, height: 68)

                Circle()
                    .fill(YabaColors.maintGold.opacity(0.22))
                    .frame(width: 72, height: 72)
                    .overlay(
                        Image(systemName: "wrench.and.screwdriver.fill")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(YabaColors.maintSand)
                    )

                Text(status.updateRequired ? "تحديث مطلوب للتطبيق" : "نعمل على تحديث وتحسين يابه")
                    .font(YabaTypography.headlineSmallExtraBold)
                    .foregroundColor(YabaColors.pureWhite)
                    .multilineTextAlignment(.center)

                Text(
                    !status.messageAr.isEmpty
                        ? status.messageAr
                        : (status.updateRequired
                            ? "يتوفر إصدار أحدث من تطبيق يابه. يرجى التحديث للمتابعة."
                            : "نقوم الآن بأعمال صيانة سريعة لنقدم لك تجربة أفضل.")
                )
                .font(YabaTypography.bodyLarge)
                .foregroundColor(YabaColors.maintCream.opacity(0.92))
                .multilineTextAlignment(.center)

                if let baghdadTime = status.baghdadEndTimeAr, !baghdadTime.isEmpty {
                    Text("العودة المتوقعة: \(baghdadTime)")
                        .font(YabaTypography.labelLargeExtraBold)
                        .foregroundColor(YabaColors.maintSand)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(YabaColors.pureWhite.opacity(0.12)))
                }

                if status.updateRequired, let rawUrl = status.updateUrl, let url = URL(string: rawUrl) {
                    Link(destination: url) {
                        Text("تحديث التطبيق الآن")
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(YabaColors.maintGreenDeep)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(YabaColors.maintSand))
                    }
                }

                Button(action: onRefresh) {
                    Text("إعادة التحقق")
                        .font(YabaTypography.titleSmall)
                        .foregroundColor(YabaColors.maintSand)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(YabaColors.maintSand.opacity(0.5), lineWidth: 1)
                        )
                }
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(YabaColors.pureWhite.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(YabaColors.maintSand.opacity(0.3), lineWidth: 1)
            )
            .padding(22)
            .frame(maxWidth: 480)
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}

struct YabaInTripMaintenanceBanner: View {
    let status: AppMaintenanceStatus
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "info.circle.fill")
                .foregroundColor(YabaColors.maintSand)

            Text(
                !status.messageAr.isEmpty
                    ? status.messageAr
                    : "تجرى صيانة مجدولة حالياً — رحلتك الحالية مستمرة بشكل طبيعي."
            )
            .font(YabaTypography.labelMediumBold)
            .foregroundColor(YabaColors.pureWhite)
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(YabaColors.maintSand)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                .fill(YabaColors.baghdadGreenDeep)
        )
        .overlay(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                .stroke(YabaColors.maintGold, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.18), radius: 8, y: 3)
    }
}
