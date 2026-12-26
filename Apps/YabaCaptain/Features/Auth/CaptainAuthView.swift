import SwiftUI
import UIKit
import YabaCore

private enum CaptainAuthStep: Equatable {
    case phoneEntry
    case signUpOnboarding
    case otpVerification
}

/// Android-parity Welcome Intro + Pre-Auth Phone Check + Onboarding / OTP screen (`AuthAndProfileScreens.kt`)
/// styled in the official YABA Captain adaptive palette (`CaptainColors`), IBM Plex Sans Arabic typography, and full RTL.
struct CaptainAuthView: View {
    @Environment(\.yabaLanguage) private var language
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var store: CaptainStore

    @State private var phoneInput: String = ""
    @State private var fullNameInput: String = ""
    @State private var referralCodeInput: String = ""
    @State private var authStep: CaptainAuthStep = .phoneEntry
    @State private var detectedNextStep: PhoneNextStep = .login
    @State private var acceptedTerms: Bool = true
    @State private var showTermsSheet: Bool = false
    @State private var showPhoneConfirmAlert: Bool = false

    @State private var otpCode: String = ""
    @State private var isFourDigitOtp: Bool = false
    @State private var resendAvailableAt: Date = Date()

    @State private var capabilities: AuthCapabilities?
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?

    @State private var isOtpFieldFocused: Bool = false
    @FocusState private var isPhoneFocused: Bool
    @FocusState private var isNameFocused: Bool

    private var otpLength: Int { isFourDigitOtp ? 4 : 6 }
    private var cleanOtpCode: String {
        Self.normalizeAsciiDigits(otpCode, maxLength: otpLength)
    }
    private var isOtpComplete: Bool {
        cleanOtpCode.count == otpLength
    }

    private var sanitizedPhoneDigits: String {
        let digits = Self.normalizeAsciiDigits(phoneInput, maxLength: 16)
        if digits == "0" { return "" }
        if digits.hasPrefix("964"), digits.count > 10 {
            return String(digits.dropFirst(3).prefix(10))
        }
        if digits.hasPrefix("0") {
            return String(digits.drop(while: { $0 == "0" }).prefix(10))
        }
        return String(digits.prefix(10))
    }

    private var normalizedIraqiPhone: String? {
        guard let normalized = GeoMath.normalizeIraqiPhone(phoneInput),
              GeoMath.isValidNormalizedIraqiPhone(normalized) else {
            return nil
        }
        return normalized
    }

    private var isPhoneValid: Bool {
        normalizedIraqiPhone != nil
    }

    var body: some View {
        let isDark = (colorScheme == .dark)
        ZStack {
            LinearGradient(
                colors: [CaptainColors.bgDeep, CaptainColors.surface, CaptainColors.bgDeep],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            RadialGradient(
                colors: [
                    CaptainColors.cream.opacity(isDark ? 0.08 : 0.05),
                    Color.clear
                ],
                center: .top,
                startRadius: 12,
                endRadius: 340
            )
            .ignoresSafeArea()

            if !store.seenWelcomeIntro {
                CaptainWelcomeIntroView(
                    onFinish: {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            store.seenWelcomeIntro = true
                        }
                    }
                )
            } else {
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 18) {
                        headerBar

                        switch authStep {
                        case .phoneEntry:
                            signInCard
                        case .signUpOnboarding:
                            signUpOnboardingCard
                        case .otpVerification:
                            otpCard
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 28)
                }
            }

            if showPhoneConfirmAlert {
                phoneConfirmOverlay
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
        .task {
            if capabilities == nil {
                let client = store.apiClient
                capabilities = try? await withAuthTimeout(seconds: 12) {
                    try await client.fetchAuthCapabilities()
                }
            }
        }
        .sheet(isPresented: $showTermsSheet) {
            CaptainTermsAndPrivacySheet()
                .environmentObject(store)
        }
    }

    // MARK: - Top Header

    private var headerBar: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                YabaBrandWordmark(
                    lightOnDark: true,
                    isEnglish: language == .english,
                    width: 112,
                    height: 46,
                    customColor: CaptainColors.brandWordmarkTint
                )
                Text(language.tr("شريك القيادة الذكي • بغداد والعراق", "Smart Captain Cockpit • Baghdad & Iraq", "شۆفێری زیرەکی یابە • بەغدا و عێراق"))
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(CaptainColors.textMuted)
            }

            Spacer()

            YabaThemeQuickPill(
                foreground: CaptainColors.textPrimary,
                background: CaptainColors.surfaceElevated,
                border: CaptainColors.cardBorder
            )

            Menu {
                ForEach(YabaAppLanguage.allCases, id: \.self) { lang in
                    Button(lang.displayName) {
                        store.language = lang
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "globe")
                    Text(language.displayName)
                }
                .font(YabaTypography.labelMediumBold)
                .foregroundColor(CaptainColors.textPrimary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: Capsule())
                .background(Capsule().fill(CaptainColors.surfaceElevated.opacity(0.88)))
                .overlay(Capsule().stroke(CaptainColors.cardBorder, lineWidth: 1))
            }
        }
    }

    // MARK: - Phone Entry Card (Pre-Auth Check -> Login / Captain Onboarding)

    private var signInCard: some View {
        let isDark = (colorScheme == .dark)
        return VStack(alignment: .leading, spacing: 14) {
            Text(language.tr("دخول الكابتن أو التسجيل الجديد", "Captain Sign In or Join", "چوونەژوورەوە یان تۆمارکردنی شۆفێر"))
                .font(YabaTypography.headlineSmall)
                .foregroundColor(CaptainColors.textPrimary)

            Text(
                language.tr(
                    "أدخل رقم الموبايل العراقي فقط، وسنوجّهك تلقائياً إلى تسجيل الدخول أو استمارة انضمام الكابتن.",
                    "Enter your Iraqi mobile number and we will route you to Captain Sign In or Onboarding automatically.",
                    "تەنها ژمارەی مۆبایلی عێراقی بنووسە و خۆکارانە ئاڕاستەت دەکەین."
                )
            )
            .font(YabaTypography.bodyMedium)
            .foregroundColor(CaptainColors.textMuted)

            if capabilities == nil {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.8)
                        .tint(CaptainColors.cream)
                    Text(language.tr("جارٍ تجهيز خيارات الدخول…", "Preparing sign-in options…"))
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(CaptainColors.textMuted)
                }
            }

            // Iraqi Phone Input (Strict LTR for digits)
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(language.tr("رقم الموبايل العراقي", "Iraqi Mobile Number", "ژمارەی مۆبایلی عێراقی"))
                        .font(YabaTypography.labelLarge)
                        .foregroundColor(CaptainColors.textSecondary)
                    Spacer()
                    Text("\(sanitizedPhoneDigits.count)/10")
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(isPhoneValid ? CaptainColors.greenBright : CaptainColors.textMuted)
                        .yabaTabularNumerals()
                }

                HStack(spacing: 10) {
                    Text("+964")
                        .font(YabaTypography.titleSmallBold)
                        .foregroundColor(CaptainColors.creamDarkInk)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CaptainColors.cream))

                    TextField("7701234567", text: $phoneInput)
                        .font(YabaTypography.titleMedium)
                        .foregroundColor(CaptainColors.textPrimary)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                        .focused($isPhoneFocused)
                        .onChange(of: phoneInput) { next in
                            let ascii = Self.normalizeAsciiDigits(next, maxLength: 16)
                            if ascii != next {
                                phoneInput = ascii
                            }
                        }
                        .disabled(isLoading)
                }
                .environment(\.layoutDirection, .leftToRight)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CaptainColors.card))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(
                            isPhoneFocused ? CaptainColors.cream : CaptainColors.cardBorder,
                            lineWidth: isPhoneFocused ? 1.6 : 1.1
                        )
                )

                Text(
                    language.tr(
                        "زين، آسيا سيل، أو كورك (10 أرقام تبدأ بـ 7 أو 07، مثال: 7701234567)",
                        "Zain, Asiacell, or Korek (10 digits starting with 7, e.g. 7701234567)",
                        "زین، ئاسیاسێڵ، یان کۆڕەک (١٠ ژمارە)"
                    )
                )
                .font(YabaTypography.labelSmall)
                .foregroundColor(CaptainColors.textMuted)
            }

            // Terms & Privacy Consent
            HStack(alignment: .center, spacing: 10) {
                Button {
                    acceptedTerms.toggle()
                } label: {
                    Image(systemName: acceptedTerms ? "checkmark.square.fill" : "square")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(acceptedTerms ? CaptainColors.greenBright : CaptainColors.cream)
                }
                .buttonStyle(.plain)

                Button {
                    showTermsSheet = true
                } label: {
                    Text(
                        language.tr(
                            "أوافق على شروط الكباتن وسياسة الخصوصية لـ يابه",
                            "I agree to YABA Captain Terms & Privacy Policy",
                            "ڕازیم بە مەرجەکانی شۆفێر و سیاسەتی تایبەتمەندی یابە"
                        )
                    )
                    .font(YabaTypography.labelMedium)
                    .foregroundColor(CaptainColors.textSecondary)
                    .underline()
                    .multilineTextAlignment(.leading)
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 2)

            if let errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
            }

            // Primary Action CTA
            Button {
                Task { await handleContinueTapped() }
            } label: {
                HStack(spacing: 8) {
                    if isLoading {
                        ProgressView().tint(CaptainColors.creamDarkInk)
                    } else {
                        Text(language.tr("متابعة", "Continue", "بەردەوامبوون"))
                            .font(YabaTypography.titleMediumExtraBold)
                    }
                }
                .foregroundColor(CaptainColors.creamDarkInk)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(canSubmitPhoneForm && !isLoading ? CaptainColors.cream : CaptainColors.cream.opacity(0.42))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(CaptainColors.glassTopHighlight, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(isDark ? 0.34 : 0.12), radius: 12, y: 5)
            }
            .disabled(!canSubmitPhoneForm || isLoading)
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(CaptainColors.surface.opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [CaptainColors.glassTopHighlight, CaptainColors.cardBorder],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.1
                )
        )
        .shadow(color: Color.black.opacity(isDark ? 0.42 : 0.08), radius: 22, y: 10)
    }

    // MARK: - Captain Sign Up / Onboarding Card (exists == false)

    private var signUpOnboardingCard: some View {
        let displayPhone = normalizedIraqiPhone ?? "+964 \(sanitizedPhoneDigits)"
        let isDark = (colorScheme == .dark)

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.tr("إنشاء حساب كابتن جديد", "New Captain Registration", "تۆمارکردنی شۆفێری نوێ"))
                        .font(YabaTypography.headlineSmall)
                        .foregroundColor(CaptainColors.textPrimary)
                    Text(displayPhone)
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(CaptainColors.amberGold)
                        .environment(\.layoutDirection, .leftToRight)
                }
                Spacer()
                Button {
                    changePhoneNumber()
                } label: {
                    Text(language.tr("تغيير الرقم", "Change number", "گۆڕینی ژمارە"))
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(CaptainColors.creamDarkInk)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(CaptainColors.cream))
                }
                .disabled(isLoading)
            }

            Text(
                language.tr(
                    "هذا الرقم غير مسجل مسبقاً. أدخل اسمك الكامل ثم أكد رمز OTP لفتح معالج تسجيل الكابتن ورفع المستمسكات (4 خطوات).",
                    "This number is not registered yet. Enter your full legal name and verify OTP to open the 4-step Captain onboarding & document upload wizard.",
                    "ئەم ژمارەیە تۆمار نەکراوە. ناوی تەواوت بنووسە و دوای OTP هەنگاوەکانی تۆمارکردن تەواو بکە."
                )
            )
            .font(YabaTypography.bodySmall)
            .foregroundColor(CaptainColors.textMuted)

            // Full Name Field
            VStack(alignment: .leading, spacing: 6) {
                Text(language.tr("الاسم الكامل كما في الهوية", "Full Legal Name", "ناوی تەواو وەک ناسنامە"))
                    .font(YabaTypography.labelLarge)
                    .foregroundColor(CaptainColors.textSecondary)

                TextField(language.tr("مثال: علي حسين محمد", "e.g. Ali Hussein"), text: $fullNameInput)
                    .font(YabaTypography.bodyLarge)
                    .foregroundColor(CaptainColors.textPrimary)
                    .focused($isNameFocused)
                    .textContentType(.name)
                    .onChange(of: fullNameInput) { next in
                        let cleaned = Self.sanitizePersonNameInput(next)
                        if cleaned != next { fullNameInput = cleaned }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CaptainColors.card))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(isNameFocused ? CaptainColors.cream : CaptainColors.cardBorder, lineWidth: 1.2)
                    )
                    .disabled(isLoading)
            }

            // Optional VIP Referral Code Field (Captain Recruitment Reward)
            VStack(alignment: .leading, spacing: 6) {
                Text(language.tr("رمز الدعوة (اختياري)", "Referral Code (Optional)", "کۆدی بانگهێشت (ئارەزوومەندانە)"))
                    .font(YabaTypography.labelLarge)
                    .foregroundColor(CaptainColors.textSecondary)

                TextField("YABA-XXXXXX", text: $referralCodeInput)
                    .font(YabaTypography.bodyLarge)
                    .foregroundColor(CaptainColors.textPrimary)
                    .autocapitalization(.allCharacters)
                    .disableAutocorrection(true)
                    .onChange(of: referralCodeInput) { next in
                        let filtered = String(next.uppercased().filter { $0.isLetter || $0.isNumber || $0 == "-" }.prefix(24))
                        if filtered != next { referralCodeInput = filtered }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CaptainColors.card))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1.2))
                    .disabled(isLoading)
            }

            // 4-Step Onboarding Preview Pills
            VStack(alignment: .leading, spacing: 6) {
                Text(language.tr("خطوات التقديم بعد تأكيد الرقم:", "Onboarding steps after OTP:", "هەنگاوەکان دوای پشتڕاستکردنەوە:"))
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(CaptainColors.textMuted)
                HStack(spacing: 6) {
                    onboardingPreviewChip("1", language.tr("البيانات", "Profile"))
                    onboardingPreviewChip("2", language.tr("المركبة", "Vehicle"))
                    onboardingPreviewChip("3", language.tr("المستمسكات", "Docs"))
                    onboardingPreviewChip("4", language.tr("الإرسال", "Submit"))
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.surfaceElevated.opacity(0.88)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1))

            if let errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
            }

            Button {
                Task { await submitSignUpOnboarding() }
            } label: {
                HStack(spacing: 8) {
                    if isLoading {
                        ProgressView().tint(CaptainColors.creamDarkInk)
                    } else {
                        Text(language.tr("إرسال رمز التحقق والمتابعة", "Send Code & Continue", "ناردنی کۆد و بەردەوامبوون"))
                            .font(YabaTypography.titleMediumExtraBold)
                    }
                }
                .foregroundColor(CaptainColors.creamDarkInk)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(fullNameInput.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 && !isLoading ? CaptainColors.cream : CaptainColors.cream.opacity(0.42))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(CaptainColors.glassTopHighlight, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(isDark ? 0.34 : 0.12), radius: 12, y: 5)
            }
            .disabled(fullNameInput.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 || isLoading)

            Button {
                changePhoneNumber()
            } label: {
                Text(language.tr("تغيير الرقم", "Change phone number", "گۆڕینی ژمارەی مۆبایل"))
                    .font(YabaTypography.labelLarge)
                    .foregroundColor(CaptainColors.cream)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .disabled(isLoading)
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(CaptainColors.surface.opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [CaptainColors.glassTopHighlight, CaptainColors.cardBorder],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.1
                )
        )
        .shadow(color: Color.black.opacity(isDark ? 0.42 : 0.08), radius: 22, y: 10)
        .onAppear {
            isNameFocused = true
        }
    }

    private func onboardingPreviewChip(_ number: String, _ title: String) -> some View {
        HStack(spacing: 4) {
            Text(number)
                .font(YabaTypography.labelSmallBold)
                .foregroundColor(CaptainColors.creamDarkInk)
                .frame(width: 18, height: 18)
                .background(Circle().fill(CaptainColors.cream))
            Text(title)
                .font(YabaTypography.labelSmall)
                .foregroundColor(CaptainColors.textSecondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - OTP Verification Card

    private var otpCard: some View {
        let isDark = (colorScheme == .dark)
        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Button {
                    errorMessage = nil
                    otpCode = ""
                    isOtpFieldFocused = false
                    if detectedNextStep == .signup {
                        authStep = .signUpOnboarding
                        isNameFocused = true
                    } else {
                        authStep = .phoneEntry
                        isPhoneFocused = true
                    }
                } label: {
                    Image(systemName: language.isRTL ? "arrow.right" : "arrow.left")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(CaptainColors.textPrimary)
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(CaptainColors.surfaceElevated))
                        .overlay(Circle().stroke(CaptainColors.cardBorder, lineWidth: 1))
                }
                .disabled(isLoading)

                Text(language.tr("تأكيد رمز التحقق", "Verify Code", "سەلماندنی کۆدی دڵنیایی"))
                    .font(YabaTypography.headlineSmall)
                    .foregroundColor(CaptainColors.textPrimary)
                Spacer()
                Text(normalizedIraqiPhone ?? phoneInput)
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(CaptainColors.amberGold)
                    .environment(\.layoutDirection, .leftToRight)
            }

            Text(
                language.tr(
                    "أدخل الرمز المرسل إلى رقم هاتفك العراقي للمتابعة إلى لوحة الكابتن.",
                    "Enter the verification code sent to your Iraqi mobile number.",
                    "کۆدی نێردراو بۆ ژمارەکەت بنووسە."
                )
            )
            .font(YabaTypography.bodyMedium)
            .foregroundColor(CaptainColors.textMuted)

            // Crash/Freeze-proof single backing field + visual LTR digit boxes (isolated from resend timer ticks)
            let chars = Array(cleanOtpCode)
            ZStack {
                HStack(spacing: 8) {
                    ForEach(0..<otpLength, id: \.self) { idx in
                        let digit = idx < chars.count ? String(chars[idx]) : ""
                        let isFilled = !digit.isEmpty
                        let isCurrentTarget = isOtpFieldFocused && idx == min(chars.count, otpLength - 1) && chars.count < otpLength

                        ZStack {
                            if isFilled {
                                Text(digit)
                                    .font(YabaTypography.font(size: 22, weight: .bold))
                                    .foregroundColor(CaptainColors.textPrimary)
                                    .yabaTabularNumerals()
                            } else if isCurrentTarget {
                                RoundedRectangle(cornerRadius: 1)
                                    .fill(CaptainColors.cream)
                                    .frame(width: 2, height: 22)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(CaptainColors.card)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(
                                    (isFilled || isCurrentTarget) ? CaptainColors.cream : CaptainColors.cardBorder,
                                    lineWidth: (isFilled || isCurrentTarget) ? 2.0 : 1.2
                                )
                        )
                        .shadow(
                            color: isCurrentTarget ? CaptainColors.cream.opacity(isDark ? 0.18 : 0.10) : Color.clear,
                            radius: 8,
                            y: 2
                        )
                    }
                }

                CaptainOtpBackingTextField(
                    text: Binding(
                        get: { cleanOtpCode },
                        set: { next in
                            let normalized = Self.normalizeAsciiDigits(next, maxLength: otpLength)
                            if otpCode != normalized {
                                otpCode = normalized
                            }
                            if errorMessage != nil {
                                errorMessage = nil
                            }
                        }
                    ),
                    isFocused: $isOtpFieldFocused,
                    maxLength: otpLength,
                    isDisabled: isLoading
                )
                .frame(maxWidth: .infinity)
                .frame(height: 56)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if !isLoading {
                    isOtpFieldFocused = true
                }
            }
            .environment(\.layoutDirection, .leftToRight)

            HStack {
                Button {
                    isFourDigitOtp.toggle()
                    otpCode = ""
                    errorMessage = nil
                    DispatchQueue.main.async {
                        isOtpFieldFocused = true
                    }
                } label: {
                    Text(
                        isFourDigitOtp
                            ? language.tr("لدي رمز من 6 أرقام", "I have a 6-digit code", "کۆدەکەم ٦ ژمارەیە")
                            : language.tr("لدي رمز من 4 أرقام", "I have a 4-digit code", "کۆدەکەم ٤ ژمارەیە")
                    )
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(CaptainColors.cream)
                }
                .disabled(isLoading)

                Spacer()

                CaptainOtpResendBar(
                    resendAvailableAt: resendAvailableAt,
                    isLoading: isLoading
                ) {
                    Task { await requestOtp(createUser: detectedNextStep == .signup) }
                }
            }

            if let errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
            }

            Button {
                Task { await verifyOtp() }
            } label: {
                HStack(spacing: 8) {
                    if isLoading {
                        ProgressView().tint(CaptainColors.creamDarkInk)
                    } else {
                        Text(language.tr("تأكيد الدخول", "Verify & Sign In", "دڵنیاکردن و چوونەژوورەوە"))
                            .font(YabaTypography.titleMediumExtraBold)
                    }
                }
                .foregroundColor(CaptainColors.creamDarkInk)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(isOtpComplete && !isLoading ? CaptainColors.cream : CaptainColors.cream.opacity(0.42))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(CaptainColors.glassTopHighlight, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(isDark ? 0.34 : 0.12), radius: 12, y: 5)
            }
            .disabled(!isOtpComplete || isLoading)

            Button {
                changePhoneNumber()
            } label: {
                Text(language.tr("تغيير الرقم", "Change phone number", "گۆڕینی ژمارەی مۆبایل"))
                    .font(YabaTypography.labelLarge)
                    .foregroundColor(CaptainColors.cream)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .disabled(isLoading)
        }
        .padding(20)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(CaptainColors.surface.opacity(0.92))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [CaptainColors.glassTopHighlight, CaptainColors.cardBorder],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.1
                )
        )
        .shadow(color: Color.black.opacity(isDark ? 0.42 : 0.08), radius: 22, y: 10)
    }

    // MARK: - Confirmation Dialog Overlay

    private var phoneConfirmOverlay: some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                Text(language.tr("تأكيد رقم الموبايل", "Confirm Mobile Number"))
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(CaptainColors.textPrimary)

                Text(
                    language.tr(
                        "سيتم المتابعة بالرقم التالي:",
                        "Proceed with the following number:"
                    )
                )
                .font(YabaTypography.bodyMedium)
                .foregroundColor(CaptainColors.textSecondary)

                Text(GeoMath.normalizeIraqiPhone(phoneInput) ?? "+964\(sanitizedPhoneDigits)")
                    .font(YabaTypography.headlineSmall)
                    .foregroundColor(CaptainColors.amberGold)
                    .environment(\.layoutDirection, .leftToRight)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.card))

                HStack(spacing: 10) {
                    Button {
                        showPhoneConfirmAlert = false
                    } label: {
                        Text(language.tr("تعديل", "Edit"))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(CaptainColors.textPrimary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1.2))
                    }

                    Button {
                        showPhoneConfirmAlert = false
                        Task { await performAuthContinue() }
                    } label: {
                        Text(language.tr("نعم، متابعة", "Yes, Continue"))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(CaptainColors.creamDarkInk)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.cream))
                    }
                }
            }
            .padding(20)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(CaptainColors.surface.opacity(0.95)))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1.2))
            .shadow(color: Color.black.opacity(0.35), radius: 24, y: 12)
            .padding(24)
        }
    }

    // MARK: - Helpers & Auth Logic

    private var canSubmitPhoneForm: Bool {
        acceptedTerms && isPhoneValid
    }

    private func errorBanner(_ message: String) -> some View {
        Text(message)
            .font(YabaTypography.bodySmallBold)
            .foregroundColor(CaptainColors.redSoftInk)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.redBg))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CaptainColors.redDanger.opacity(0.55), lineWidth: 1))
    }

    private func changePhoneNumber() {
        errorMessage = nil
        otpCode = ""
        isOtpFieldFocused = false
        isNameFocused = false
        authStep = .phoneEntry
        DispatchQueue.main.async {
            isPhoneFocused = true
        }
    }

    private func enterOtpVerificationStep() {
        isPhoneFocused = false
        isNameFocused = false
        otpCode = ""
        resendAvailableAt = Date().addingTimeInterval(60)
        authStep = .otpVerification
        DispatchQueue.main.async {
            isOtpFieldFocused = true
        }
    }

    private func handleContinueTapped() async {
        guard !isLoading else { return }
        errorMessage = nil
        guard acceptedTerms else {
            errorMessage = language.tr("يرجى الموافقة على الشروط وسياسة الخصوصية للمتابعة.", "Please accept Terms & Privacy Policy to continue.")
            return
        }
        guard isPhoneValid, let normalized = normalizedIraqiPhone else {
            errorMessage = ApiError.invalidPhoneNumber.localizedMessage(for: language)
            return
        }
        isLoading = true
        let ban = try? await store.apiClient.checkPhoneBanStatus(rawPhone: normalized)
        isLoading = false
        if let ban, ban.isBanned {
            errorMessage = ban.reasonAr ?? language.tr("هذا الرقم محظور من استخدام تطبيق يابه.", "This phone number is banned from YABA.")
            return
        }
        showPhoneConfirmAlert = true
    }

    private func resolveVerifiedCapabilities() async throws -> AuthCapabilities {
        if let existing = capabilities {
            return existing
        }
        let client = store.apiClient
        let fetched = try await withAuthTimeout(seconds: 15) {
            try await client.fetchAuthCapabilities()
        }
        capabilities = fetched
        return fetched
    }

    private func performAuthContinue() async {
        guard !isLoading else { return }
        errorMessage = nil
        guard let normalized = normalizedIraqiPhone else {
            errorMessage = ApiError.invalidPhoneNumber.localizedMessage(for: language)
            return
        }

        isLoading = true
        defer { isLoading = false }
        let client = store.apiClient

        do {
            if let ban = try? await client.checkPhoneBanStatus(rawPhone: normalized), ban.isBanned {
                errorMessage = ban.reasonAr ?? language.tr("هذا الرقم محظور من استخدام تطبيق يابه.", "This phone number is banned from YABA.")
                return
            }
            let caps = try await resolveVerifiedCapabilities()

            if !caps.phoneOtpEnabled {
                #if DEBUG
                if caps.quickPhoneSignupEnabled {
                    let phoneStatus = try await withAuthTimeout(seconds: 15) {
                        try await client.checkPhoneStatus(phone: normalized)
                    }
                    detectedNextStep = phoneStatus.isNewCaptainForCaptainApp ? .signup : .login
                    if !phoneStatus.exists || phoneStatus.nextStep == .signup {
                        isPhoneFocused = false
                        authStep = .signUpOnboarding
                        DispatchQueue.main.async { isNameFocused = true }
                        return
                    }
                    await performQuickSignIn(normalizedPhone: normalized, isNewCaptain: phoneStatus.captainExists == false)
                    return
                }
                #endif
                errorMessage = language.tr(
                    "خدمة التحقق عبر رمز OTP غير متاحة حالياً. يرجى المحاولة لاحقاً.",
                    "OTP verification is currently unavailable. Please try again later."
                )
                return
            }

            let phoneStatus = try await withAuthTimeout(seconds: 15) {
                try await client.checkPhoneStatus(phone: normalized)
            }
            detectedNextStep = phoneStatus.isNewCaptainForCaptainApp ? .signup : .login

            if phoneStatus.usedEndpointFallback {
                _ = try await withAuthTimeout(seconds: 15) {
                    try await client.requestPhoneOTP(rawPhone: normalized, createUser: true)
                }
                enterOtpVerificationStep()
            } else if phoneStatus.exists && phoneStatus.captainExists == false {
                // Passenger-only phone without a captain record: verify OTP then route into 4-step Captain onboarding.
                _ = try await withAuthTimeout(seconds: 15) {
                    try await client.requestPhoneOTP(rawPhone: normalized, createUser: false)
                }
                enterOtpVerificationStep()
            } else if phoneStatus.nextStep == .login {
                _ = try await withAuthTimeout(seconds: 15) {
                    try await client.requestPhoneOTP(rawPhone: normalized, createUser: false)
                }
                enterOtpVerificationStep()
            } else {
                isPhoneFocused = false
                authStep = .signUpOnboarding
                DispatchQueue.main.async { isNameFocused = true }
            }
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = language.tr(
                "تعذر التحقق من رقم الهاتف حالياً. يرجى المحاولة مجدداً.",
                "Could not verify phone number right now. Please try again.",
                "نەتوانرا ژمارەی مۆبایل بپشکنرێت. تکایە دووبارە هەوڵبدەرەوە."
            )
        }
    }

    private func submitSignUpOnboarding() async {
        guard !isLoading else { return }
        errorMessage = nil
        guard let normalized = normalizedIraqiPhone else {
            errorMessage = ApiError.invalidPhoneNumber.localizedMessage(for: language)
            return
        }
        let trimmedName = fullNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedName.count >= 2 else {
            errorMessage = language.tr("يرجى إدخال اسمك الكامل لإنشاء حساب الكابتن.", "Please enter your full name to create a captain account.")
            return
        }

        isLoading = true
        defer { isLoading = false }
        let client = store.apiClient

        do {
            if let ban = try? await client.checkPhoneBanStatus(rawPhone: normalized), ban.isBanned {
                errorMessage = ban.reasonAr ?? language.tr("هذا الرقم محظور من استخدام تطبيق يابه.", "This phone number is banned from YABA.")
                return
            }
            let caps = try await resolveVerifiedCapabilities()

            if !caps.phoneOtpEnabled {
                #if DEBUG
                if caps.quickPhoneSignupEnabled {
                    await performQuickSignIn(normalizedPhone: normalized, isNewCaptain: true)
                    return
                }
                #endif
                errorMessage = language.tr(
                    "خدمة التحقق عبر رمز OTP غير متاحة حالياً. يرجى المحاولة لاحقاً.",
                    "OTP verification is currently unavailable. Please try again later."
                )
                return
            }

            _ = try await withAuthTimeout(seconds: 15) {
                try await client.requestPhoneOTP(rawPhone: normalized, createUser: true)
            }
            enterOtpVerificationStep()
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    #if DEBUG
    private func performQuickSignIn(normalizedPhone: String, isNewCaptain: Bool) async {
        do {
            let nameToSend = fullNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
            let client = store.apiClient
            let session = try await withAuthTimeout(seconds: 15) {
                try await client.signInWithDevAuth(
                    rawPhone: normalizedPhone,
                    fullName: nameToSend.isEmpty ? "كابتن يابه" : nameToSend
                )
            }
            if isNewCaptain {
                store.prepareNewCaptainOnboarding(fullName: nameToSend)
            }
            await store.activateAuthenticatedSession(session)
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }
    #endif

    private func requestOtp(createUser: Bool) async {
        guard !isLoading else { return }
        errorMessage = nil
        guard let normalized = normalizedIraqiPhone else {
            errorMessage = ApiError.invalidPhoneNumber.localizedMessage(for: language)
            return
        }
        isLoading = true
        defer { isLoading = false }
        let client = store.apiClient

        do {
            if let ban = try? await client.checkPhoneBanStatus(rawPhone: normalized), ban.isBanned {
                errorMessage = ban.reasonAr ?? language.tr("هذا الرقم محظور من استخدام تطبيق يابه.", "This phone number is banned from YABA.")
                return
            }
            let caps = try await resolveVerifiedCapabilities()
            guard caps.phoneOtpEnabled else {
                errorMessage = language.tr(
                    "خدمة التحقق عبر رمز OTP غير متاحة حالياً. يرجى المحاولة لاحقاً.",
                    "OTP verification is currently unavailable. Please try again later."
                )
                return
            }
            _ = try await withAuthTimeout(seconds: 15) {
                try await client.requestPhoneOTP(rawPhone: normalized, createUser: createUser)
            }
            enterOtpVerificationStep()
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private func verifyOtp() async {
        guard !isLoading, isOtpComplete else { return }
        guard let normalized = normalizedIraqiPhone else {
            errorMessage = ApiError.invalidPhoneNumber.localizedMessage(for: language)
            return
        }
        let codeToVerify = cleanOtpCode
        errorMessage = nil
        isOtpFieldFocused = false
        isLoading = true
        defer { isLoading = false }
        let client = store.apiClient

        do {
            var session = try await withAuthTimeout(seconds: 15) {
                try await client.verifyPhoneOTP(
                    rawPhone: normalized,
                    code: codeToVerify
                )
            }
            let trimmedName = fullNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedRef = referralCodeInput.trimmingCharacters(in: .whitespacesAndNewlines)
            if detectedNextStep == .signup {
                if trimmedName.count >= 2 && session.fullName.isEmpty {
                    try? await withAuthTimeout(seconds: 10) {
                        try await client.updateProfileName(fullName: trimmedName)
                    }
                    if let updated = await client.currentSession() {
                        session = updated
                    }
                }
                if trimmedRef.count >= 5 {
                    _ = try? await withAuthTimeout(seconds: 8) {
                        try await client.claimVipReferral(code: trimmedRef)
                    }
                }
                let resolvedName = trimmedName.isEmpty ? session.fullName : trimmedName
                store.prepareNewCaptainOnboarding(fullName: resolvedName)
            }
            await store.activateAuthenticatedSession(session)
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = language.tr(
                "تعذر التحقق من الرمز حالياً. تأكد من الاتصال بالإنترنت وحاول مجدداً.",
                "Could not verify the code right now. Check your connection and try again.",
                "نەتوانرا کۆدەکە بپشکنرێت. پەیوەندی ئینتەرنێت بپشکنە و دووبارە هەوڵبدەرەوە."
            )
        }
    }

    private func withAuthTimeout<T: Sendable>(
        seconds: TimeInterval = 15,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask {
                try await operation()
            }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(max(1, seconds) * 1_000_000_000))
                throw ApiError.networkUnavailable
            }
            guard let result = try await group.next() else {
                throw ApiError.networkUnavailable
            }
            group.cancelAll()
            return result
        }
    }

    private static func normalizeAsciiDigits(_ raw: String, maxLength: Int) -> String {
        var out = ""
        out.reserveCapacity(min(raw.count, maxLength))
        for scalar in raw.unicodeScalars {
            let v = scalar.value
            if (0x30...0x39).contains(v) {
                out.unicodeScalars.append(scalar)
            } else if (0x0660...0x0669).contains(v), let ascii = UnicodeScalar(v - 0x0660 + 0x30) {
                out.unicodeScalars.append(ascii)
            } else if (0x06F0...0x06F9).contains(v), let ascii = UnicodeScalar(v - 0x06F0 + 0x30) {
                out.unicodeScalars.append(ascii)
            }
            if out.count >= maxLength { break }
        }
        return out
    }

    private static func sanitizePersonNameInput(_ raw: String) -> String {
        var out = ""
        out.reserveCapacity(min(raw.count, 60))
        var prevSpace = false
        for scalar in raw.unicodeScalars {
            if CharacterSet.letters.contains(scalar)
                || (0x0600...0x06FF).contains(scalar.value)
                || (0x0750...0x077F).contains(scalar.value) {
                out.unicodeScalars.append(scalar)
                prevSpace = false
            } else if CharacterSet.whitespaces.contains(scalar), !out.isEmpty, !prevSpace {
                out.append(" ")
                prevSpace = true
            }
            if out.count >= 60 { break }
        }
        return out
    }
}

// MARK: - 3-Slide Android-Parity Welcome Intro Screen (`YabahWelcomeIntroScreen`)

private struct CaptainWelcomeIntroView: View {
    @Environment(\.yabaLanguage) private var language
    let onFinish: () -> Void

    @State private var currentPage: Int = 0

    private var slides: [(icon: String, titleAr: String, titleEn: String, bodyAr: String, bodyEn: String)] {
        [
            (
                "steeringwheel",
                "مرحباً بك في كابتن يابه",
                "Welcome to YABA Captain",
                "اربح أكثر مع رادار طلبات ذكي وتسعيرة شفافة في بغداد ومحافظات العراق.",
                "Earn more with a smart trip radar and transparent pricing across Baghdad & Iraq."
            ),
            (
                "doc.text.fill",
                "تسجيل منظم في 4 خطوات",
                "Structured 4-Step Onboarding",
                "أكمل بياناتك ومعلومات المركبة وارفع المستمسكات الرسمية بالكاميرا أو المعرض بسهولة.",
                "Complete your profile, vehicle info & official documents via camera or gallery smoothly."
            ),
            (
                "checkmark.shield.fill",
                "عمولات عادلة وأرباح يومية",
                "Fair Earnings & Daily Tracking",
                "تابع دخلك اليومي ومحفظتك المباشرة والتزامك بدون أي تعقيد.",
                "Track your daily earnings, wallet balance, and commitments effortlessly."
            )
        ]
    }

    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 10) {
                YabaBrandWordmark(
                    lightOnDark: true,
                    isEnglish: language == .english,
                    width: 110,
                    height: 44,
                    customColor: CaptainColors.brandWordmarkTint
                )
                Spacer()
                YabaThemeQuickPill(
                    foreground: CaptainColors.textPrimary,
                    background: CaptainColors.surfaceElevated,
                    border: CaptainColors.cardBorder
                )
                Button(action: onFinish) {
                    Text(language.tr("تخطي · لدي حساب", "Skip · Sign In"))
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(CaptainColors.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(.ultraThinMaterial, in: Capsule())
                        .background(Capsule().fill(CaptainColors.surfaceElevated.opacity(0.88)))
                        .overlay(Capsule().stroke(CaptainColors.cardBorder, lineWidth: 1))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)

            TabView(selection: $currentPage) {
                ForEach(Array(slides.enumerated()), id: \.offset) { idx, slide in
                    VStack(spacing: 20) {
                        Spacer()
                        ZStack {
                            Circle()
                                .fill(CaptainColors.cream.opacity(0.11))
                                .frame(width: 124, height: 124)
                            Circle()
                                .stroke(CaptainColors.cream.opacity(0.38), lineWidth: 1.5)
                                .frame(width: 124, height: 124)
                            Image(systemName: slide.icon)
                                .font(.system(size: 48, weight: .bold))
                                .foregroundColor(CaptainColors.cream)
                        }

                        Text(language.tr(slide.titleAr, slide.titleEn))
                            .font(YabaTypography.headlineMedium)
                            .foregroundColor(CaptainColors.textPrimary)
                            .multilineTextAlignment(.center)

                        Text(language.tr(slide.bodyAr, slide.bodyEn))
                            .font(YabaTypography.bodyLarge)
                            .foregroundColor(CaptainColors.textSecondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)
                        Spacer()
                    }
                    .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .always))

            Button {
                if currentPage + 1 < slides.count {
                    withAnimation { currentPage += 1 }
                } else {
                    onFinish()
                }
            } label: {
                Text(
                    currentPage + 1 < slides.count
                        ? language.tr("التالي", "Next")
                        : language.tr("ابدأ التسجيل الآن", "Get Started")
                )
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(CaptainColors.creamDarkInk)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(CaptainColors.cream))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(CaptainColors.glassTopHighlight, lineWidth: 1))
                .shadow(color: Color.black.opacity(0.24), radius: 12, y: 5)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 26)
        }
    }
}

// MARK: - Privacy & Terms Sheet

private struct CaptainTermsAndPrivacySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.yabaLanguage) private var language

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(language.tr("شروط انضمام الكابتن وسياسة الخصوصية", "Captain Terms & Privacy Policy"))
                        .font(YabaTypography.headlineSmall)
                        .foregroundColor(CaptainColors.textPrimary)

                    Text(
                        language.tr(
                            """
                            1. تطابق الهوية والمركبة: يتعهد الكابتن بأن تكون الصورة الشخصية وبيانات الهوية وإجازة السوق وسنوية المركبة ولوحة السيارة مطابقة 100% للواقع عند استلام كل رحلة.
                            2. الموقع الجغرافي: يتم إرسال موقع الكابتن المباشر فقط أثناء تفعيل حالة الاتصال (متصل) ويتوقف تلقائياً عند إيقاف الاتصال أو تسجيل الخروج.
                            3. حماية الوثائق: تُحفظ جميع المستندات المرفوعة في مخزن خاص ومشفّر للمراجعة الإدارية من قِبل فريق يابه حصراً.
                            4. التصنيف: يُحدد تصنيف الكابتن (رجالي / نسائي) حصراً بعد تدقيق المستمسكات من الإدارة.
                            """,
                            """
                            1. Identity & Vehicle Accuracy: Your personal photo, national ID, driver licence, registration, and plate number must match 100% on every trip.
                            2. Location Usage: Location is shared only while Online and stops immediately when Offline or signed out.
                            3. Document Security: All uploaded files are stored privately and used strictly for YABA verification review.
                            4. Classification: Captain classification is assigned exclusively by YABA admins after verification.
                            """
                        )
                    )
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(CaptainColors.textSecondary)
                    .lineSpacing(6)
                }
                .padding(20)
            }
            .background(CaptainColors.bgDeep.ignoresSafeArea())
            .navigationTitle(language.tr("الشروط والخصوصية", "Terms & Privacy"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("إغلاق", "Close")) { dismiss() }
                        .foregroundColor(CaptainColors.cream)
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}

// MARK: - Isolated Resend Countdown Bar (Never Rebuilds OTP Input / FocusState)

private struct CaptainOtpResendBar: View {
    @Environment(\.yabaLanguage) private var language
    let resendAvailableAt: Date
    let isLoading: Bool
    let onResend: () -> Void

    @State private var remainingSeconds: Int = 0

    var body: some View {
        Group {
            if remainingSeconds > 0 {
                Text(
                    language.tr(
                        "إعادة الإرسال بعد \(remainingSeconds) ثانية",
                        "Resend in \(remainingSeconds)s",
                        "دووبارە ناردنەوە پاش \(remainingSeconds) چرکە"
                    )
                )
                .font(YabaTypography.labelMedium)
                .foregroundColor(CaptainColors.textMuted)
                .yabaTabularNumerals()
            } else {
                Button(action: onResend) {
                    Text(language.tr("إعادة إرسال الرمز", "Resend code", "دووبارە ناردنی کۆد"))
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(CaptainColors.greenBright)
                }
                .disabled(isLoading)
            }
        }
        .task(id: resendAvailableAt) {
            updateRemaining()
            while remainingSeconds > 0 && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled { break }
                updateRemaining()
            }
        }
    }

    private func updateRemaining() {
        remainingSeconds = max(0, Int(ceil(resendAvailableAt.timeIntervalSinceNow)))
    }
}

// MARK: - Crash-Proof Single-Field UIKit Backing Input for Captain OTP

private struct CaptainOtpBackingTextField: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let maxLength: Int
    let isDisabled: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> CaptainOtpNoMenuTextField {
        let tf = CaptainOtpNoMenuTextField(frame: .zero)
        tf.delegate = context.coordinator
        tf.keyboardType = .numberPad
        tf.textContentType = .oneTimeCode
        tf.autocorrectionType = .no
        tf.spellCheckingType = .no
        tf.smartDashesType = .no
        tf.smartQuotesType = .no
        tf.isSecureTextEntry = false
        tf.textAlignment = .center
        tf.semanticContentAttribute = .forceLeftToRight
        tf.textColor = .clear
        tf.tintColor = .clear
        tf.backgroundColor = .clear
        tf.onMoveToWindow = { [weak tf, weak coordinator = context.coordinator] in
            guard let tf, let coordinator else { return }
            if coordinator.parent.isFocused && !coordinator.parent.isDisabled && !tf.isFirstResponder {
                DispatchQueue.main.async {
                    if !tf.isFirstResponder && tf.window != nil {
                        tf.becomeFirstResponder()
                    }
                }
            }
        }
        tf.addTarget(context.coordinator, action: #selector(Coordinator.editingDidBegin), for: .editingDidBegin)
        tf.addTarget(context.coordinator, action: #selector(Coordinator.editingDidEnd), for: .editingDidEnd)
        tf.addTarget(context.coordinator, action: #selector(Coordinator.editingChanged(_:)), for: .editingChanged)
        return tf
    }

    func updateUIView(_ uiView: CaptainOtpNoMenuTextField, context: Context) {
        context.coordinator.parent = self
        uiView.isEnabled = !isDisabled

        let normalized = Coordinator.asciiDigits(text, maxLength: maxLength)
        if let pending = context.coordinator.pendingText {
            if normalized == pending {
                context.coordinator.pendingText = nil
            }
        } else if uiView.text != normalized {
            uiView.text = normalized
        }

        if isFocused && !isDisabled {
            if !uiView.isFirstResponder && uiView.window != nil {
                DispatchQueue.main.async {
                    if !uiView.isFirstResponder && uiView.window != nil {
                        uiView.becomeFirstResponder()
                    }
                }
            }
        } else if uiView.isFirstResponder {
            DispatchQueue.main.async {
                if uiView.isFirstResponder {
                    uiView.resignFirstResponder()
                }
            }
        }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: CaptainOtpBackingTextField
        var pendingText: String?
        private var isAdjustingSelection = false

        init(_ parent: CaptainOtpBackingTextField) {
            self.parent = parent
        }

        static func asciiDigits(_ raw: String, maxLength: Int) -> String {
            var out = ""
            out.reserveCapacity(min(raw.count, maxLength))
            for scalar in raw.unicodeScalars {
                switch scalar.value {
                case 0x0030...0x0039:
                    if let ch = UnicodeScalar(scalar.value) { out.append(Character(ch)) }
                case 0x0660...0x0669:
                    if let ch = UnicodeScalar(scalar.value - 0x0660 + 0x0030) { out.append(Character(ch)) }
                case 0x06F0...0x06F9:
                    if let ch = UnicodeScalar(scalar.value - 0x06F0 + 0x0030) { out.append(Character(ch)) }
                default:
                    continue
                }
                if out.count >= maxLength { break }
            }
            return out
        }

        @objc func editingDidBegin() {
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.parent.isFocused else { return }
                self.parent.isFocused = true
            }
        }

        @objc func editingDidEnd() {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.parent.isFocused else { return }
                self.parent.isFocused = false
            }
        }

        @objc func editingChanged(_ sender: UITextField) {
            let normalized = Self.asciiDigits(sender.text ?? "", maxLength: parent.maxLength)
            if sender.text != normalized {
                sender.text = normalized
            }
            if parent.text != normalized {
                pendingText = normalized
                DispatchQueue.main.async { [weak self] in
                    self?.parent.text = normalized
                }
            }
        }

        func textFieldDidChangeSelection(_ textField: UITextField) {
            guard !isAdjustingSelection, textField.window != nil, textField.isFirstResponder else { return }
            let end = textField.endOfDocument
            if let range = textField.textRange(from: end, to: end),
               textField.selectedTextRange != range {
                isAdjustingSelection = true
                textField.selectedTextRange = range
                isAdjustingSelection = false
            }
        }

        func textField(
            _ textField: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String
        ) -> Bool {
            let current = textField.text ?? ""
            let candidate: String
            if string.isEmpty && range.length == 0 && !current.isEmpty {
                candidate = String(current.dropLast())
            } else if string.isEmpty && !current.isEmpty {
                candidate = String(current.dropLast())
            } else if let swiftRange = Range(range, in: current) {
                candidate = current.replacingCharacters(in: swiftRange, with: string)
            } else {
                return false
            }
            let normalized = Self.asciiDigits(candidate, maxLength: parent.maxLength)
            isAdjustingSelection = true
            textField.text = normalized
            let end = textField.endOfDocument
            textField.selectedTextRange = textField.textRange(from: end, to: end)
            isAdjustingSelection = false
            if parent.text != normalized {
                pendingText = normalized
                DispatchQueue.main.async { [weak self] in
                    self?.parent.text = normalized
                }
            }
            return false
        }
    }
}

private final class CaptainOtpNoMenuTextField: UITextField {
    var onMoveToWindow: (() -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            onMoveToWindow?()
        }
    }

    override func closestPosition(to point: CGPoint) -> UITextPosition? {
        endOfDocument
    }

    override func caretRect(for position: UITextPosition) -> CGRect { .zero }
    override func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [] }
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        action == #selector(UIResponderStandardEditActions.paste(_:))
    }
}
