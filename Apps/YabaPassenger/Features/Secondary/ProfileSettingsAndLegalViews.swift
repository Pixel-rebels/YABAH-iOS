import AudioToolbox
import PhotosUI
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
    @State private var showPhoneChangeSheet = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var avatarPreviewImage: UIImage?
    @State private var avatarUploadMessage: String?
    @State private var showDeleteDialog = false
    @State private var showLogoutConfirmation = false

    @State private var selectedAvatarItem: PhotosPickerItem?
    @State private var isAvatarBusy = false
    @State private var avatarStatusMessage: String?
    @State private var avatarStatusIsError = false

    var body: some View {
        let session = sessionStore.currentSession

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Account Hero Card
                    let safeName = (session?.fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
                        ? (session?.fullName ?? "")
                        : language.tr("مستخدم يابة", "YABA Passenger")
                    let safePhone = (session?.phoneE164.isEmpty == false)
                        ? (session?.phoneE164 ?? "")
                        : language.tr("بدون رقم هاتف", "No phone number")
                    let avatarInitial = String((session?.fullName.trimmingCharacters(in: .whitespacesAndNewlines).first).map(String.init) ?? (language.isRTL ? "م" : "Y"))

                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            PhotosPicker(selection: $selectedAvatarItem, matching: .images) {
                                ZStack(alignment: .bottomTrailing) {
                                    Group {
                                        if let urlStr = sessionStore.passengerAvatarUrl,
                                           let url = URL(string: urlStr) {
                                            AsyncImage(url: url) { phase in
                                                switch phase {
                                                case .success(let img):
                                                    img.resizable().scaledToFill()
                                                default:
                                                    Circle()
                                                        .fill(palette.accentBg)
                                                        .overlay(
                                                            Text(avatarInitial)
                                                                .font(YabaTypography.titleLargeExtraBold)
                                                                .foregroundColor(YabaColors.turquoiseDeep)
                                                        )
                                                }
                                            }
                                        } else {
                                            Circle()
                                                .fill(palette.accentBg)
                                                .overlay(
                                                    Text(avatarInitial)
                                                        .font(YabaTypography.titleLargeExtraBold)
                                                        .foregroundColor(YabaColors.turquoiseDeep)
                                                )
                                        }
                                    }
                                    .frame(width: 58, height: 58)
                                    .clipShape(Circle())
                                    .overlay(Circle().stroke(palette.accentBorder.opacity(0.45), lineWidth: 1.5))
                                    .overlay {
                                        if isAvatarBusy {
                                            ZStack {
                                                Circle().fill(Color.black.opacity(0.45))
                                                ProgressView().tint(.white)
                                            }
                                        }
                                    }

                                    Circle()
                                        .fill(YabaColors.baghdadGreen)
                                        .frame(width: 22, height: 22)
                                        .overlay(
                                            Image(systemName: "camera.fill")
                                                .font(.system(size: 10, weight: .bold))
                                                .foregroundColor(.white)
                                        )
                                        .overlay(Circle().stroke(palette.surface, lineWidth: 1.5))
                                }
                            }
                            .disabled(isAvatarBusy)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(safeName)
                                    .font(YabaTypography.titleMediumExtraBold)
                                HStack(spacing: 8) {
                                    Text(safePhone)
                                        .font(YabaTypography.bodySmall)
                                        .foregroundColor(palette.onSurfaceVariant)
                                        .yabaTabularNumerals()
                                        .environment(\.layoutDirection, .leftToRight)
                                    Button {
                                        showPhoneChangeSheet = true
                                    } label: {
                                        Text(language.tr("تغيير الرقم", "Change", "گۆڕینی ژمارە"))
                                            .font(YabaTypography.labelSmallBold)
                                            .foregroundColor(palette.accentText)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Capsule().fill(palette.accentBg))
                                    }
                                    .buttonStyle(.plain)
                                }
                                if let avatarUploadMessage, !avatarUploadMessage.isEmpty {
                                    Text(avatarUploadMessage)
                                        .font(YabaTypography.labelSmall)
                                        .foregroundColor(palette.accentText)
                                }
                            }

                            Spacer()

                            let isActive = (session?.accountStatus ?? "active").lowercased() == "active"
                            Text(isActive ? language.tr("فعال", "Active") : language.tr("موقوف", "Suspended"))
                                .font(YabaTypography.labelSmallExtraBold)
                                .foregroundColor(isActive ? YabaColors.successGreen : YabaColors.dangerRed)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(isActive ? YabaColors.successSurface : YabaColors.dangerSurface))
                        }

                        // Optional Avatar Upload / Change / Remove Row (Cloudflare + Local 18+ Check)
                        HStack(spacing: 8) {
                            PhotosPicker(selection: $selectedAvatarItem, matching: .images) {
                                Text(
                                    sessionStore.passengerAvatarUrl == nil
                                        ? language.tr("إضافة صورة شخصية", "Add profile photo")
                                        : language.tr("تغيير الصورة الشخصية", "Change photo")
                                )
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(palette.accentText)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(RoundedRectangle(cornerRadius: 10).fill(palette.accentBg))
                                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.accentBorder.opacity(0.4), lineWidth: 1))
                            }
                            .disabled(isAvatarBusy)

                            if sessionStore.passengerAvatarUrl != nil {
                                Button {
                                    Task { await removeAvatar() }
                                } label: {
                                    Text(language.tr("حذف الصورة", "Remove"))
                                        .font(YabaTypography.labelMediumBold)
                                        .foregroundColor(YabaColors.dangerRed)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .background(RoundedRectangle(cornerRadius: 10).fill(YabaColors.dangerSurface))
                                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(YabaColors.dangerRed.opacity(0.35), lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                                .disabled(isAvatarBusy)
                            }
                        }

                        if let avatarStatusMessage, !avatarStatusMessage.isEmpty {
                            Text(avatarStatusMessage)
                                .font(YabaTypography.bodySmallBold)
                                .foregroundColor(avatarStatusIsError ? YabaColors.dangerRed : YabaColors.baghdadGreenDeep)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(
                                    RoundedRectangle(cornerRadius: 10)
                                        .fill(avatarStatusIsError ? YabaColors.dangerSurface : YabaColors.successSurface)
                                )
                        }

                        let verified = phoneStatus?.phoneVerified ?? (session?.isPhoneVerified ?? false)
                        HStack(spacing: 8) {
                            Image(systemName: verified ? "checkmark.seal.fill" : "exclamationmark.circle.fill")
                                .foregroundColor(verified ? YabaColors.successGreen : YabaColors.warningAmber)
                            Text(
                                verified
                                    ? language.tr("رقم الهاتف موثق رسمياً", "Phone number verified")
                                    : language.tr(
                                        "رقم الهاتف محفوظ كبيانات تواصل (غير موثق برسالة نصية بعد)",
                                        "Phone saved as contact info (not SMS verified yet)"
                                    )
                            )
                            .font(YabaTypography.bodySmallBold)
                        }

                        HStack {
                            Text(language.tr("نوع الحساب: راكب", "Account type: Passenger"))
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(palette.onSurfaceVariant)
                            Spacer()
                            let statusText = (session?.accountStatus ?? "active").lowercased() == "active"
                                ? language.tr("فعال", "Active")
                                : language.tr("موقوف", "Suspended")
                            Text(
                                language.tr(
                                    "الحالة: \(statusText)",
                                    "Status: \(statusText)",
                                    "دۆخ: \(statusText)"
                                )
                            )
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(palette.accentText)
                        }
                    }
                    .padding(16)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))

                    // Consolidated 2-Tile Quick Action Grid (Notifications · Rules)
                    HStack(spacing: 10) {
                        quickTile(icon: "bell.fill", title: language.tr("الإشعارات", "Notifications")) {
                            dismiss()
                            onOpenNotifications()
                        }
                        quickTile(icon: "book.closed.fill", title: language.tr("القواعد", "Rules")) {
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
                                Text(language.tr("الدعم والمفقودات", "Support & Lost Items"))
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .foregroundColor(palette.onSurface)
                                Text(
                                    language.tr(
                                        "محادثة سريعة للاستفسارات ونسيان الأغراض ←",
                                        "Quick chat for inquiries & lost items →",
                                        "گفتوگۆی خێرا بۆ پرسیار و شتومەکی لەبیرچوو ←"
                                    )
                                )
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

                    // App Appearance / Dual-Theme Card (`تلقائي`, `نهاري`, `ليلي`)
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "paintbrush.pointed.fill")
                                .foregroundColor(palette.accentText)
                            Text(language.tr("مظهر التطبيق", "App appearance", "ڕووکاری ئەپ"))
                                .font(YabaTypography.titleSmallExtraBold)
                        }

                        YabaThemeModePicker()

                        Text(
                            language.tr(
                                "يتكيف كامل التطبيق والخريطة والبطاقات الزجاجية تلقائياً مع الوضع المختار.",
                                "All screens, frosted glass cards, and maps adapt seamlessly to your selected theme.",
                                "هەموو شاشەکان و نەخشە و کارتەکان لەگەڵ ڕووکاری هەڵبژێردراو دەگونجێن."
                            )
                        )
                        .font(YabaTypography.labelSmall)
                        .foregroundColor(palette.onSurfaceVariant)
                    }
                    .padding(14)
                    .yabaGlassCard(cornerRadius: YabaMetrics.Radius.button)

                    // Language Card (`العربية`, `کوردی`, `English`)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(language.tr("لغة التطبيق", "App language"))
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
                                        .background(RoundedRectangle(cornerRadius: 12).fill(active ? YabaColors.baghdadGreen : palette.surfaceVariant))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(14)
                    .yabaGlassCard(cornerRadius: YabaMetrics.Radius.button)

                    // Sounds & Vibration Card
                    VStack(alignment: .leading, spacing: 10) {
                        Text(language.tr("الأصوات والاهتزاز", "Sounds & vibration"))
                            .font(YabaTypography.titleSmallExtraBold)

                        Toggle(isOn: $sessionStore.interactiveSoundsEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(language.tr("الأصوات التفاعلية", "Interactive sounds"))
                                    .font(YabaTypography.bodyMediumBold)
                                Text(language.tr("نغمات هادئة عند تأكيد البحث وقبول الرحلة ووصول الكابتن", "Gentle chimes on search, acceptance, and captain arrival"))
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                            }
                        }
                        .tint(YabaColors.turquoise)
                        .onChange(of: sessionStore.interactiveSoundsEnabled) { enabled in
                            if enabled { AudioServicesPlaySystemSound(1104) }
                        }

                        Divider()

                        Toggle(isOn: $sessionStore.tripNotificationSoundsEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(language.tr("أصوات إشعارات الرحلات", "Trip notification sounds"))
                                    .font(YabaTypography.bodyMediumBold)
                                Text(language.tr("صوت مخصص لتنبيهات حالة الرحلة في الإشعارات", "Custom alert tone for ride status notifications"))
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                            }
                        }
                        .tint(YabaColors.turquoise)
                        .onChange(of: sessionStore.tripNotificationSoundsEnabled) { enabled in
                            if enabled { AudioServicesPlaySystemSound(1007) }
                        }

                        Button(language.tr("إعدادات إشعارات النظام", "System notification settings")) {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.accentText)

                        Divider()

                        Toggle(isOn: $sessionStore.vibrationEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(language.tr("الاهتزاز", "Vibration"))
                                    .font(YabaTypography.bodyMediumBold)
                                Text(language.tr("اهتزاز خفيف عند قبول الرحلة ووصول الكابتن وإنهاء المشوار", "Subtle haptic feedback on ride acceptance, arrival & completion"))
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                            }
                        }
                        .tint(YabaColors.turquoise)

                        Text(language.tr("يحترم التطبيق الوضع الصامت وعدم الإزعاج وإعدادات الصوت في هاتفك.", "The app respects Silent Mode, Do Not Disturb, and system audio settings."))
                            .font(YabaTypography.labelSmall)
                            .foregroundColor(palette.onSurfaceVariant)
                    }
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))

                    // Favorite Captains Card
                    VStack(alignment: .leading, spacing: 10) {
                        Text(language.tr("كباتني المفضلين", "Favorite Captains"))
                            .font(YabaTypography.titleSmallExtraBold)

                        if favoriteCaptains.isEmpty {
                            Text(
                                language.tr(
                                    "لم تقم بإضافة أي كابتن إلى المفضلة بعد (يمكنك إضافتهم عند تقييم الرحلة 5 نجوم).",
                                    "No favorite captains yet (you can add them when rating a ride 5 stars)."
                                )
                            )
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

                    // Legal, Rules & Delete Account Card
                    VStack(spacing: 0) {
                        menuRow(title: language.tr("سياسة الخصوصية والشروط", "Privacy Policy & Terms")) {
                            showPrivacyDialog = true
                        }
                        Divider()
                        menuRow(title: language.tr("قواعد يابة وإرشادات المجتمع", "YABA Rules & Community Guidelines")) {
                            showRulesDialog = true
                        }
                        Divider()
                        menuRow(title: language.tr("حذف حسابي", "Delete my account"), tint: YabaColors.dangerRed) {
                            showDeleteDialog = true
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(palette.outline, lineWidth: 1))

                    Button {
                        showLogoutConfirmation = true
                    } label: {
                        Text(language.tr("تسجيل الخروج", "Sign out"))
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
            .navigationTitle(language.tr("حسابي الشخصي", "My Profile"))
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
                await sessionStore.refreshMyAvatar()
                phoneStatus = try? await sessionStore.apiClient.fetchPhoneVerificationStatus()
                linkPhoneInput = session?.phoneE164 ?? ""
                if let uid = session?.userId {
                    favoriteCaptains = (try? await sessionStore.apiClient.fetchFavoriteCaptains(passengerId: uid)) ?? []
                }
            }
            .onChange(of: selectedAvatarItem) { newItem in
                guard let newItem else { return }
                Task { await uploadPickedAvatar(newItem) }
            }
            .sheet(isPresented: $showPhoneChangeSheet) {
                PhoneChangeOtpSheet(apiClient: sessionStore.apiClient) { _ in
                    Task {
                        phoneStatus = try? await sessionStore.apiClient.fetchPhoneVerificationStatus()
                        await sessionStore.restoreSession()
                    }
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
                language.tr("تأكيد تسجيل الخروج", "Confirm Sign Out"),
                isPresented: $showLogoutConfirmation
            ) {
                Button(language.tr("إلغاء", "Cancel"), role: .cancel) {}
                Button(language.tr("تسجيل الخروج", "Sign out"), role: .destructive) {
                    dismiss()
                    Task { await sessionStore.signOut() }
                }
            } message: {
                Text(language.tr("هل أنت متأكد من رغبتك بتسجيل الخروج من حسابك؟", "Are you sure you want to sign out of your account?"))
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    @ViewBuilder
    private var phoneVerificationCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(language.tr("وثّق رقم هاتفك", "Verify your phone number"))
                .font(YabaTypography.titleSmallExtraBold)
            Text(language.tr("نرسل رمز برسالة SMS. حسابك ورحلاتك ورصيدك يبقون نفسهم.", "We'll send an SMS code. Your account, rides, and balance remain unchanged."))
                .font(YabaTypography.bodySmall)
                .foregroundColor(palette.onSurfaceVariant)

            YabaTextField(title: language.tr("رقم الهاتف", "Phone number"), placeholder: "07701234567", text: $linkPhoneInput, keyboardType: .phonePad, prefixBadge: "+964")

            if awaitingLinkOtp {
                YabaTextField(title: language.tr("رمز التحقق", "Verification code"), placeholder: "••••", text: $linkOtpInput, keyboardType: .numberPad)
            }

            if let linkError {
                Text(linkError)
                    .font(YabaTypography.bodySmallBold)
                    .foregroundColor(YabaColors.dangerRed)
            }

            YabaPrimaryButton(
                awaitingLinkOtp
                    ? (isLinkingBusy ? language.tr("جارٍ التحقق…", "Verifying…") : language.tr("تأكيد", "Confirm"))
                    : (isLinkingBusy ? language.tr("جارٍ الإرسال…", "Sending…") : language.tr("أرسل الرمز", "Send code")),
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
                Image(systemName: language.isRTL ? "chevron.left" : "chevron.right")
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
            linkError = apiError.localizedMessage(for: language)
        } catch {
            linkError = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private static func normalizeAvatarJpeg(from rawData: Data) -> Data? {
        guard let image = UIImage(data: rawData) else { return nil }
        let maxSide: CGFloat = 1200
        let size = image.size
        let ratio = min(1.0, maxSide / max(size.width, size.height))
        let targetSize = CGSize(width: floor(size.width * ratio), height: floor(size.height * ratio))
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: targetSize))
        }
        return resized.jpegData(compressionQuality: 0.88)
    }

    @MainActor
    private func uploadPickedAvatar(_ item: PhotosPickerItem) async {
        defer { selectedAvatarItem = nil }
        isAvatarBusy = true
        avatarStatusMessage = language.tr("جاري رفع وفحص الصورة عبر بوابة الأمان...", "Uploading & scanning photo securely...")
        avatarStatusIsError = false
        defer { isAvatarBusy = false }

        guard let rawData = try? await item.loadTransferable(type: Data.self),
              let jpegData = Self.normalizeAvatarJpeg(from: rawData),
              !jpegData.isEmpty else {
            avatarStatusMessage = language.tr("تعذر قراءة ملف الصورة. اختر صورة JPG أو PNG واضحة.", "Could not read photo. Please select a valid image.")
            avatarStatusIsError = true
            return
        }

        let outcome = await sessionStore.apiClient.uploadMyAvatar(jpegData: jpegData)
        if outcome.ok {
            sessionStore.passengerAvatarPath = outcome.avatarPath
            sessionStore.passengerAvatarUrl = outcome.avatarUrl
            avatarStatusMessage = outcome.messageAr
            avatarStatusIsError = false
        } else {
            avatarStatusMessage = outcome.messageAr
            avatarStatusIsError = true
        }
    }

    @MainActor
    private func removeAvatar() async {
        isAvatarBusy = true
        avatarStatusMessage = nil
        avatarStatusIsError = false
        defer { isAvatarBusy = false }

        let outcome = await sessionStore.apiClient.deleteMyAvatar()
        if outcome.ok {
            sessionStore.passengerAvatarPath = nil
            sessionStore.passengerAvatarUrl = nil
            avatarStatusMessage = outcome.messageAr
            avatarStatusIsError = false
        } else {
            avatarStatusMessage = outcome.messageAr
            avatarStatusIsError = true
        }
    }
}

// MARK: - Privacy, Rules & Delete Account Sheets (`LegalAndAccountDialogs.kt`)

struct PrivacyAndTermsSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    section(
                        language.tr("١. بيانات الموقع والتتبع المباشر", "1. Location & Live Tracking Data"),
                        language.tr(
                            "يستخدم تطبيق يابة موقعك الجغرافي أثناء طلب الرحلة وتتبع الكابتن لتحديد نقطة الانطلاق بدقة وحساب المسار.",
                            "YABA uses your location during ride requests and live tracking to pinpoint pickup and compute routes."
                        )
                    )
                    section(
                        language.tr("٢. بيانات الحساب ومستندات الكباتن", "2. Account Data & Captain Verification"),
                        language.tr(
                            "تُحفظ بياناتك الشخصية وأرقام التواصل في خوادم مؤمنة ومشفرة ولا تُشارك إلا مع الكابتن المعين لرحلتك أثناء سريان الطلب.",
                            "Your personal details and phone numbers are stored on encrypted servers and shared only with your assigned captain during an active ride."
                        )
                    )
                    section(
                        language.tr("٣. الاحتفاظ بالبيانات وحذف الحساب", "3. Data Retention & Account Deletion"),
                        language.tr(
                            "يمكنك طلب حذف حسابك في أي وقت مع فترة سماح لمدة 30 يوماً قبل المسح النهائي.",
                            "You can request account deletion at any time with a 30-day grace period before permanent erasure."
                        )
                    )
                    section(
                        language.tr("٤. سياسة الكابتن النسائي، مطابقة الهوية، والحظر الفوري", "4. Safety, Identity Match & Zero-Tolerance Policy"),
                        language.tr(
                            "يلتزم جميع المستخدمين والكباتن بتطابق الهوية والمركبة، ويتم حظر الحسابات المخالفة فوراً لحماية الجميع.",
                            "All passengers and captains must match verified identity and vehicle records; violators are banned immediately."
                        )
                    )

                    YabaPrimaryButton(language.tr("إغلاق", "Close")) { dismiss() }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("سياسة الخصوصية وشروط الاستخدام", "Privacy Policy & Terms"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaV2BackButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    YabaV2CloseButton { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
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
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    section(
                        language.tr("١. قواعد السلوك والسلامة", "1. Conduct & Safety Rules"),
                        language.tr(
                            "الالتزام بالاحترام المتبادل بين الراكب والكابتن والحفاظ على نظافة وسلامة المركبة.",
                            "Mutual respect between passenger and captain, and keeping the vehicle clean and safe."
                        )
                    )
                    section(
                        language.tr("٢. التسعير والانطلاق والنزول العادل", "2. Fair Pricing, Pickup & Dropoff"),
                        language.tr(
                            "الأجرة المعروضة قبل التأكيد معتمدة وتغطي المسار المحدد، وأي تغيير في الوجهة يُحسب تلقائياً عبر التطبيق.",
                            "The quoted fare before confirmation covers the selected route; any destination change is recalculated in-app."
                        )
                    )
                    section(
                        language.tr("٣. الإلغاء والنزاعات والشكاوى", "3. Cancellations, Disputes & Reports"),
                        language.tr(
                            "الإلغاء المتكرر بعد قبول الكابتن قد يعرّض الحساب لتقييد مؤقت للحفاظ على التزام الكباتن.",
                            "Repeated cancellations after captain acceptance may lead to temporary booking restrictions."
                        )
                    )
                    section(
                        language.tr("٤. اشتراكات الكباتن", "4. Captain Tiers & Subscriptions"),
                        language.tr(
                            "يعمل الكباتن المعتمدون وفق فئات واشتراكات واضحة لضمان جودة الخدمة.",
                            "Verified captains operate under clear service tiers to guarantee consistent ride quality."
                        )
                    )

                    YabaPrimaryButton(language.tr("إغلاق", "Close")) { dismiss() }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("قواعد يابة وإرشادات المجتمع", "YABA Rules & Community Guidelines"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaV2BackButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    YabaV2CloseButton { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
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
    @Environment(\.yabaLanguage) private var language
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
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(
                        language.tr(
                            "عند تأكيد الحذف، سيتوقف حسابك فوراً وتدخل في فترة سماح لمدة 30 يوماً يمكنك خلالها استرجاع الحساب عند إعادة الدخول.",
                            "Once confirmed, your account will pause immediately with a 30-day grace period to restore it on sign-in."
                        )
                    )
                        .font(YabaTypography.bodyMedium)
                        .foregroundColor(palette.onSurfaceVariant)

                    YabaTextField(
                        title: language.tr("اكتب «حذف» للتأكيد", "Type DELETE to confirm"),
                        placeholder: language.tr("حذف", "DELETE"),
                        text: $confirmWord
                    )
                    YabaTextField(
                        title: language.tr("سبب الحذف (اختياري)", "Reason (optional)"),
                        placeholder: language.tr("اكتب السبب...", "Write reason..."),
                        text: $reason
                    )

                    if let errorMessage {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                    }

                    YabaPrimaryButton(
                        language.tr("تأكيد الحذف", "Confirm deletion"),
                        isLoading: isDeleting,
                        isEnabled: canConfirm,
                        backgroundColor: YabaColors.dangerRed
                    ) {
                        Task {
                            guard !isDeleting else { return }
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
                                errorMessage = apiError.localizedMessage(for: language)
                            } catch {
                                errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
                            }
                        }
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("حذف الحساب (فترة سماح 30 يوماً)", "Delete Account (30-day grace)"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaV2BackButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    YabaV2CloseButton { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}
