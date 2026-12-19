import SwiftUI
import UIKit
import YabaCore

/// 1:1 SwiftUI parity with `YabahUserProfileScreen` (`AuthAndProfileScreens.kt`) & `LegalAndAccountDialogs.kt`.
struct ProfileSettingsAndLegalView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let onOpenSupport: () -> Void
    let onOpenNotifications: () -> Void

    @State private var phoneStatus: PhoneVerificationStatus?
    @State private var favoriteCaptains: [FavoriteCaptainItem] = []
    @State private var linkPhoneInput = ""
    @State private var linkOtpInput = ""
    @State private var awaitingLinkOtp = false
    @State private var isLinkingBusy = false
    @State private var linkError: String?

    @State private var showPrivacyDialog = false
    @State private var showRulesDialog = false
    @State private var showDeleteDialog = false
    @State private var showLogoutConfirmation = false

    var body: some View {
        let session = sessionStore.currentSession
        let isArabic = language.isRTL

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Account Hero Card
                    let safeName = (session?.fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                        ? (session?.fullName ?? "")
                        : "مستخدم يابه"
                    let safePhone = (session?.phoneE164.isEmpty == false)
                        ? (session?.phoneE164 ?? "")
                        : "بدون رقم هاتف"
                    let avatarInitial = String((session?.fullName.trimmingCharacters(in: .whitespacesAndNewlines).first).map(String.init) ?? "م")

                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            Circle()
                                .fill(palette.accentBg)
                                .frame(width: 54, height: 54)
                                .overlay(
                                    Text(avatarInitial)
                                        .font(YabaTypography.titleLargeExtraBold)
                                        .foregroundColor(YabaColors.turquoiseDeep)
                                )

                            VStack(alignment: .leading, spacing: 3) {
                                Text(safeName)
                                    .font(YabaTypography.titleMediumExtraBold)
                                Text(safePhone)
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                                    .yabaTabularNumerals()
                            }

                            Spacer()

                            let isActive = (session?.accountStatus ?? "active").lowercased() == "active"
                            Text(isActive ? "فعال" : "موقوف")
                                .font(YabaTypography.labelSmallExtraBold)
                                .foregroundColor(isActive ? YabaColors.successGreen : YabaColors.dangerRed)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(isActive ? YabaColors.successSurface : YabaColors.dangerSurface))
                        }

                        let verified = phoneStatus?.phoneVerified ?? (session?.isPhoneVerified ?? false)
                        HStack(spacing: 8) {
                            Image(systemName: verified ? "checkmark.seal.fill" : "exclamationmark.circle.fill")
                                .foregroundColor(verified ? YabaColors.successGreen : YabaColors.warningAmber)
                            Text(
                                verified
                                    ? "رقم الهاتف موثق رسمياً"
                                    : "رقم الهاتف محفوظ كبيانات تواصل (غير موثق برسالة نصية بعد)"
                            )
                            .font(YabaTypography.bodySmallBold)
                        }

                        HStack {
                            Text("نوع الحساب: راكب")
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(palette.onSurfaceVariant)
                            Spacer()
                            Text("الحالة: \((session?.accountStatus ?? "active").lowercased() == "active" ? "فعال" : "موقوف")")
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(palette.accentText)
                        }
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))

                    // 3-Tile Quick Action Grid
                    HStack(spacing: 10) {
                        quickTile(icon: "headphones", title: "الدعم") {
                            dismiss()
                            onOpenSupport()
                        }
                        quickTile(icon: "bell.fill", title: "الإشعارات") {
                            dismiss()
                            onOpenNotifications()
                        }
                        quickTile(icon: "book.closed.fill", title: "القواعد") {
                            showRulesDialog = true
                        }
                    }

                    // Conditional Phone Verification Card
                    if phoneStatus?.phoneVerified == false {
                        phoneVerificationCard
                    }

                    // Support Banner Card
                    Button {
                        dismiss()
                        onOpenSupport()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 3) {
                                Text("الدعم والمفقودات")
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .foregroundColor(palette.onSurface)
                                Text("محادثة سريعة للاستفسارات ونسيان الأغراض ←")
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.accentText)
                            }
                            Spacer()
                            Image(systemName: "bubble.left.and.bubble.right.fill")
                                .foregroundColor(YabaColors.turquoiseDeep)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.accentBg))
                        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(YabaColors.turquoise.opacity(0.35), lineWidth: 1))
                    }
                    .buttonStyle(.plain)

                    // Language Card (`العربية`, `کوردی`, `English`)
                    VStack(alignment: .leading, spacing: 10) {
                        Text("لغة التطبيق")
                            .font(YabaTypography.titleSmallExtraBold)

                        HStack(spacing: 8) {
                            ForEach(YabaAppLanguage.allCases, id: \.self) { lang in
                                let active = sessionStore.language == lang
                                Button {
                                    sessionStore.setLanguage(lang)
                                } label: {
                                    Text(lang.displayName)
                                        .font(YabaTypography.labelLargeBold)
                                        .foregroundColor(active ? YabaColors.pureWhite : palette.onSurface)
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 9)
                                        .background(RoundedRectangle(cornerRadius: 12).fill(active ? YabaColors.turquoise : palette.surfaceVariant))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))

                    // Sounds & Vibration Card
                    VStack(alignment: .leading, spacing: 10) {
                        Text("الأصوات والاهتزاز")
                            .font(YabaTypography.titleSmallExtraBold)

                        Toggle(isOn: $sessionStore.interactiveSoundsEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("الأصوات التفاعلية")
                                    .font(YabaTypography.bodyMediumBold)
                                Text("نغمات هادئة عند تأكيد البحث وقبول الرحلة ووصول الكابتن")
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                            }
                        }
                        .tint(YabaColors.turquoise)

                        Divider()

                        Toggle(isOn: $sessionStore.tripNotificationSoundsEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("أصوات إشعارات الرحلات")
                                    .font(YabaTypography.bodyMediumBold)
                                Text("صوت مخصص لتنبيهات حالة الرحلة في الإشعارات")
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                            }
                        }
                        .tint(YabaColors.turquoise)

                        Button("إعدادات إشعارات النظام") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.accentText)

                        Divider()

                        Toggle(isOn: $sessionStore.vibrationEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("الاهتزاز")
                                    .font(YabaTypography.bodyMediumBold)
                                Text("اهتزاز خفيف عند قبول الرحلة ووصول الكابتن وإنهاء المشوار")
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                            }
                        }
                        .tint(YabaColors.turquoise)

                        Text("يحترم التطبيق الوضع الصامت وعدم الإزعاج وإعدادات الصوت في هاتفك.")
                            .font(YabaTypography.labelSmall)
                            .foregroundColor(palette.onSurfaceVariant)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))

                    // Favorite Captains Card (DEV `YabahUserProfileScreen` vc23)
                    if sessionStore.config.environment == .dev {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(isArabic ? "كباتني المفضلين" : "Favorite Captains")
                                .font(YabaTypography.titleSmallExtraBold)

                            if favoriteCaptains.isEmpty {
                                Text(isArabic ? "لم تقم بإضافة أي كابتن إلى المفضلة بعد (يمكنك إضافتهم عند تقييم الرحلة 5 نجوم)." : "No favorite captains yet.")
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                            } else {
                                ForEach(favoriteCaptains) { cap in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(cap.captainName)
                                                .font(YabaTypography.titleSmallBold)
                                            if let model = cap.vehicleModel {
                                                Text("\(model) • \(cap.plateNumber ?? "")")
                                                    .font(YabaTypography.labelSmall)
                                                    .foregroundColor(palette.onSurfaceVariant)
                                            }
                                        }
                                        Spacer()
                                        Button {
                                            Task {
                                                if let uid = session?.userId {
                                                    try? await sessionStore.apiClient.removeFavoriteCaptain(passengerId: uid, captainId: cap.captainId)
                                                    favoriteCaptains.removeAll { $0.captainId == cap.captainId }
                                                }
                                            }
                                        } label: {
                                            Image(systemName: "trash")
                                                .foregroundColor(YabaColors.dangerRed)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(10)
                                    .background(RoundedRectangle(cornerRadius: 12).fill(palette.surfaceVariant))
                                }
                            }
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))
                    }

                    // Legal, Rules & Delete Account Card
                    VStack(spacing: 0) {
                        menuRow(title: "سياسة الخصوصية والشروط") {
                            showPrivacyDialog = true
                        }
                        Divider()
                        menuRow(title: "قواعد يابه وإرشادات المجتمع") {
                            showRulesDialog = true
                        }
                        Divider()
                        menuRow(title: "الدعم والتذاكر") {
                            dismiss()
                            onOpenSupport()
                        }
                        Divider()
                        menuRow(title: "حذف حسابي", tint: YabaColors.dangerRed) {
                            showDeleteDialog = true
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))

                    Button {
                        showLogoutConfirmation = true
                    } label: {
                        Text(isArabic ? "تسجيل الخروج" : "Sign out")
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(YabaColors.dangerRed)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(YabaColors.dangerRed.opacity(0.6), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("حسابي الشخصي")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
            .task {
                phoneStatus = try? await sessionStore.apiClient.fetchPhoneVerificationStatus()
                linkPhoneInput = session?.phoneE164 ?? ""
                if let uid = session?.userId, sessionStore.config.environment == .dev {
                    favoriteCaptains = (try? await sessionStore.apiClient.fetchFavoriteCaptains(passengerId: uid)) ?? []
                }
            }
            .sheet(isPresented: $showPrivacyDialog) {
                PrivacyAndTermsSheet()
            }
            .sheet(isPresented: $showRulesDialog) {
                CommunityRulesSheet()
            }
            .sheet(isPresented: $showDeleteDialog) {
                DeleteAccountSheet {
                    dismiss()
                }
                .environmentObject(sessionStore)
            }
            .alert(
                isArabic ? "تأكيد تسجيل الخروج" : "Confirm Sign Out",
                isPresented: $showLogoutConfirmation
            ) {
                Button(isArabic ? "إلغاء" : "Cancel", role: .cancel) {}
                Button(isArabic ? "تسجيل الخروج" : "Sign Out", role: .destructive) {
                    dismiss()
                    Task { await sessionStore.signOut() }
                }
            } message: {
                Text(isArabic ? "هل أنت متأكد من رغبتك بتسجيل الخروج من حسابك؟" : "Are you sure you want to sign out of your account?")
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    @ViewBuilder
    private var phoneVerificationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("وثّق رقم هاتفك")
                .font(YabaTypography.titleSmallExtraBold)
            Text("نرسل رمز برسالة SMS. حسابك ورحلاتك ورصيدك يبقون نفسهم.")
                .font(YabaTypography.bodySmall)
                .foregroundColor(palette.onSurfaceVariant)

            YabaTextField(title: "رقم الهاتف", placeholder: "07701234567", text: $linkPhoneInput, keyboardType: .phonePad, prefixBadge: "+964")

            if awaitingLinkOtp {
                YabaTextField(title: "رمز التحقق", placeholder: "••••", text: $linkOtpInput, keyboardType: .numberPad)
            }

            if let linkError {
                Text(linkError)
                    .font(YabaTypography.bodySmallBold)
                    .foregroundColor(YabaColors.dangerRed)
            }

            YabaPrimaryButton(
                awaitingLinkOtp ? (isLinkingBusy ? "جارٍ التحقق…" : "تأكيد") : (isLinkingBusy ? "جارٍ الإرسال…" : "أرسل الرمز"),
                isLoading: isLinkingBusy
            ) {
                Task { await handlePhoneLink() }
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(YabaColors.warningAmber, lineWidth: 1))
    }

    @ViewBuilder
    private func quickTile(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(YabaColors.turquoiseDeep)
                Text(title)
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(palette.onSurface)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(palette.outline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func menuRow(title: String, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title)
                    .font(YabaTypography.titleSmallBold)
                    .foregroundColor(tint ?? palette.onSurface)
                Spacer()
                Image(systemName: "chevron.left")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(palette.onSurfaceVariant)
            }
            .padding(14)
        }
        .buttonStyle(.plain)
    }

    private func handlePhoneLink() async {
        linkError = nil
        isLinkingBusy = true
        defer { isLinkingBusy = false }
        do {
            if !awaitingLinkOtp {
                _ = try await sessionStore.apiClient.startPhoneLink(rawPhone: linkPhoneInput)
                awaitingLinkOtp = true
            } else {
                let updated = try await sessionStore.apiClient.verifyPhoneLink(rawPhone: linkPhoneInput, code: linkOtpInput)
                await sessionStore.finalizeAuthenticatedSession(updated)
                phoneStatus = try? await sessionStore.apiClient.fetchPhoneVerificationStatus()
                awaitingLinkOtp = false
            }
        } catch let apiError as ApiError {
            linkError = apiError.localizedMessage(isArabic: true)
        } catch {
            linkError = ApiError.networkUnavailable.localizedMessage(isArabic: true)
        }
    }
}

// MARK: - Privacy, Rules & Delete Account Sheets (`LegalAndAccountDialogs.kt`)

struct PrivacyAndTermsSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    section("١. بيانات الموقع والتتبع المباشر", "يستخدم تطبيق يابه موقعك الجغرافي أثناء طلب الرحلة وتتبع الكابتن لتحديد نقطة الانطلاق بدقة وحساب المسار.")
                    section("٢. بيانات الحساب ومستندات الكباتن", "تُحفظ بياناتك الشخصية وأرقام التواصل في خوادم مؤمنة ومشفرة ولا تُشارك إلا مع الكابتن المعين لرحلتك أثناء سريان الطلب.")
                    section("٣. الاحتفاظ بالبيانات وحذف الحساب", "يمكنك طلب حذف حسابك في أي وقت مع فترة سماح لمدة 30 يوماً قبل المسح النهائي.")
                    section("٤. سياسة الكابتن النسائي، مطابقة الهوية، والحظر الفوري", "يلتزم جميع المستخدمين والكباتن بتطابق الهوية والمركبة، ويتم حظر الحسابات المخالفة فوراً لحماية الجميع.")

                    YabaPrimaryButton("إغلاق") { dismiss() }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("سياسة الخصوصية وشروط الاستخدام")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    @ViewBuilder
    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(YabaTypography.titleSmallExtraBold)
            Text(body).font(YabaTypography.bodyMedium).foregroundColor(palette.onSurfaceVariant)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(palette.surface))
    }
}

private struct CommunityRulesSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    section("١. قواعد السلوك والسلامة", "الالتزام بالاحترام المتبادل بين الراكب والكابتن والحفاظ على نظافة وسلامة المركبة.")
                    section("٢. التسعير والانطلاق والنزول العادل", "الأجرة المعروضة قبل التأكيد معتمدة وتغطي المسار المحدد، وأي تغيير في الوجهة يُحسب تلقائياً عبر التطبيق.")
                    section("٣. الإلغاء والنزاعات والشكاوى", "الإلغاء المتكرر بعد قبول الكابتن قد يعرّض الحساب لتقييد مؤقت للحفاظ على التزام الكباتن.")
                    section("٤. اشتراكات الكباتن", "يعمل الكباتن المعتمدون وفق فئات واشتراكات واضحة لضمان جودة الخدمة.")

                    YabaPrimaryButton("إغلاق") { dismiss() }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("قواعد يابه وإرشادات المجتمع")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    @ViewBuilder
    private func section(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(YabaTypography.titleSmallExtraBold)
            Text(body).font(YabaTypography.bodyMedium).foregroundColor(palette.onSurfaceVariant)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(palette.surface))
    }
}

private struct DeleteAccountSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let onDeleted: () -> Void
    @State private var confirmWord = ""
    @State private var reason = ""
    @State private var isDeleting = false
    @State private var errorMessage: String?

    private var canConfirm: Bool {
        let trimmed = confirmWord.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed == "حذف" || trimmed.uppercased() == "DELETE" || trimmed == "سڕینەوە"
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("عند تأكيد الحذف، سيتوقف حسابك فوراً وتدخل في فترة سماح لمدة 30 يوماً يمكنك خلالها استرجاع الحساب عند إعادة الدخول.")
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)

                YabaTextField(title: "اكتب «حذف» للتأكيد", placeholder: "حذف", text: $confirmWord)
                YabaTextField(title: "سبب الحذف (اختياري)", placeholder: "اكتب السبب...", text: $reason)

                if let errorMessage {
                    Text(errorMessage)
                        .font(YabaTypography.bodySmallBold)
                        .foregroundColor(YabaColors.dangerRed)
                }

                YabaPrimaryButton(
                    "تأكيد الحذف",
                    isLoading: isDeleting,
                    isEnabled: canConfirm,
                    backgroundColor: YabaColors.dangerRed
                ) {
                    Task {
                        isDeleting = true
                        defer { isDeleting = false }
                        do {
                            try await sessionStore.apiClient.requestAccountDeletion(
                                reason: reason.trimmingCharacters(in: .whitespacesAndNewlines)
                            )
                            await sessionStore.signOut()
                            onDeleted()
                            dismiss()
                        } catch let apiError as ApiError {
                            errorMessage = apiError.localizedMessage(isArabic: true)
                        } catch {
                            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: true)
                        }
                    }
                }
                Spacer()
            }
            .padding(YabaMetrics.Spacing.lg)
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("حذف الحساب (فترة سماح 30 يوماً)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
}
