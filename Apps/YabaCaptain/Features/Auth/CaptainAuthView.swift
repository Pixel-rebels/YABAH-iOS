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
    @Environment(\.yabaPalette) private var palette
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
    @State private var resendAvailableAt: Date = Date()

    @State private var capabilities: AuthCapabilities?
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?
    @State private var otpShakeOffset: CGFloat = 0

    @State private var isOtpFieldFocused: Bool = false
    @FocusState private var isPhoneFocused: Bool
    @FocusState private var isNameFocused: Bool

    private let otpLength: Int = 6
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
        ZStack {
            palette.background
                .ignoresSafeArea()
                .onTapGesture {
                    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                }

            RadialGradient(
                colors: [
                    palette.primary.opacity(palette.isDark ? 0.14 : 0.08),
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
                    VStack(spacing: 16) {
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
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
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

    // MARK: - Top Utility & Brand Header

    private var headerBar: some View {
        let stepNum = authStep == .phoneEntry ? 1 : (authStep == .signUpOnboarding ? 2 : 3)
        return VStack(spacing: 12) {
            HStack(spacing: 8) {
                YabaThemeQuickPill()

                Spacer()

                HStack(spacing: 4) {
                    captainLanguageChip(.arabic, title: "العربية")
                    captainLanguageChip(.kurdish, title: "کوردی")
                    captainLanguageChip(.english, title: "EN")
                }
                .padding(4)
                .background(Capsule().fill(palette.surface))
                .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
            }

            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .fill(palette.primary.opacity(palette.isDark ? 0.22 : 0.12))
                        .frame(width: 100, height: 100)
                        .blur(radius: 20)

                    YabaBrandWordmark(
                        lightOnDark: palette.isDark,
                        isEnglish: language == .english,
                        width: 146,
                        height: 64,
                        customColor: palette.isDark ? Color(hex: 0xF4F7F5) : YabaColors.baghdadGreen
                    )
                }
                .shadow(color: palette.primary.opacity(palette.isDark ? 0.35 : 0.18), radius: 12, y: 5)

                Text(language.tr("كابتن يابة", "YABA Captain", "کاپتنی یابە"))
                    .font(YabaTypography.headlineMediumExtraBold)
                    .foregroundColor(palette.onSurface)

                Text(language.tr("شريك القيادة الذكي • بغداد والعراق", "Smart Captain Cockpit • Baghdad & Iraq", "شۆفێری زیرەکی یابە • بەغدا و عێراق"))
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(palette.onSurfaceVariant)

                HStack(spacing: 6) {
                    ForEach(1...3, id: \.self) { step in
                        Capsule()
                            .fill(step <= stepNum ? palette.primary : palette.outline)
                            .frame(width: step == stepNum ? 24 : 10, height: 5)
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private func captainLanguageChip(_ lang: YabaAppLanguage, title: String) -> some View {
        let selected = (language == lang)
        Button {
            YabaHaptics.impact(.light)
            withAnimation(.easeInOut(duration: 0.2)) {
                store.language = lang
            }
        } label: {
            Text(title)
                .font(YabaTypography.labelSmallExtraBold)
                .foregroundColor(selected ? YabaColors.pureWhite : palette.onSurfaceVariant)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(selected ? palette.primary : Color.clear))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Phone Entry Card (Pre-Auth Check -> Login / Captain Onboarding)

    private var signInCard: some View {
        YabaV2Card(
            cornerRadius: 24,
            padding: 20,
            backgroundColor: palette.surface,
            borderColor: palette.outline
        ) {
            VStack(alignment: .leading, spacing: 14) {
                Text(language.tr("دخول الكابتن أو التسجيل الجديد", "Captain Sign In or Join", "چوونەژوورەوە یان تۆمارکردنی شۆفێر"))
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(palette.onSurface)

                Text(
                    language.tr(
                        "أدخل رقم الموبايل العراقي فقط، وسنوجّهك تلقائياً إلى تسجيل الدخول أو استمارة انضمام الكابتن.",
                        "Enter your Iraqi mobile number and we will route you to Captain Sign In or Onboarding automatically.",
                        "تەنها ژمارەی مۆبایلی عێراقی بنووسە و خۆکارانە ئاڕاستەت دەکەین."
                    )
                )
                .font(YabaTypography.bodySmall)
                .foregroundColor(palette.onSurfaceVariant)

                if capabilities == nil {
                    HStack(spacing: 8) {
                        ProgressView()
                            .scaleEffect(0.8)
                            .tint(palette.primary)
                        Text(language.tr("جارٍ تجهيز خيارات الدخول…", "Preparing sign-in options…"))
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(palette.onSurfaceVariant)
                    }
                }

                // Iraqi Phone Input (Strict LTR for prefix + digits)
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(language.tr("رقم الموبايل العراقي", "Iraqi Mobile Number", "ژمارەی مۆبایلی عێراقی"))
                            .font(YabaTypography.labelLarge)
                            .foregroundColor(palette.onSurface)
                        Spacer()
                        Text("\(sanitizedPhoneDigits.count)/10")
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(isPhoneValid ? palette.primary : palette.onSurfaceVariant)
                            .yabaTabularNumerals()
                            .environment(\.layoutDirection, .leftToRight)
                    }

                    HStack(spacing: 10) {
                        Text("🇮🇶 +964")
                            .font(YabaTypography.labelLargeExtraBold)
                            .foregroundColor(palette.primary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(palette.accentBg))

                        TextField("7701234567", text: Binding(
                            get: { phoneInput },
                            set: { next in
                                let ascii = Self.normalizeAsciiDigits(next, maxLength: 16)
                                if ascii == "0" {
                                    phoneInput = "0"
                                } else if ascii.hasPrefix("964"), ascii.count > 10 {
                                    phoneInput = String(ascii.dropFirst(3).prefix(10))
                                } else if ascii.hasPrefix("0") {
                                    phoneInput = String(ascii.drop(while: { $0 == "0" }).prefix(10))
                                } else {
                                    phoneInput = String(ascii.prefix(10))
                                }
                            }
                        ))
                        .font(YabaTypography.titleMedium)
                        .yabaTabularNumerals()
                        .foregroundColor(palette.onSurface)
                        .keyboardType(.phonePad)
                        .textContentType(.telephoneNumber)
                        .focused($isPhoneFocused)
                        .disabled(isLoading)

                        if !phoneInput.isEmpty {
                            Button {
                                phoneInput = ""
                                errorMessage = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(palette.onSurfaceVariant)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .padding(.horizontal, 14)
                    .frame(height: 56)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.surfaceVariant))
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(isPhoneFocused ? palette.primary : palette.outline, lineWidth: isPhoneFocused ? 1.5 : 1)
                    )

                    Text(
                        language.tr(
                            "زين، آسيا سيل، أو كورك (10 أرقام تبدأ بـ 7 أو 07، مثال: 7701234567)",
                            "Zain, Asiacell, or Korek (10 digits starting with 7, e.g. 7701234567)",
                            "زین، ئاسیاسێڵ، یان کۆڕەک (١٠ ژمارە)"
                        )
                    )
                    .font(YabaTypography.labelSmall)
                    .foregroundColor(palette.onSurfaceVariant)
                }

                // Terms & Privacy Consent
                HStack(alignment: .center, spacing: 10) {
                    Button {
                        acceptedTerms.toggle()
                        YabaHaptics.impact(.light)
                    } label: {
                        Image(systemName: acceptedTerms ? "checkmark.square.fill" : "square")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(acceptedTerms ? palette.primary : palette.onSurfaceVariant)
                    }
                    .buttonStyle(.plain)

                    Button {
                        showTermsSheet = true
                    } label: {
                        Text(
                            language.tr(
                                "أوافق على شروط الكباتن وسياسة الخصوصية لـ يابة",
                                "I agree to YABA Captain Terms & Privacy Policy",
                                "ڕازیم بە مەرجەکانی شۆفێر و سیاسەتی تایبەتمەندی یابە"
                            )
                        )
                        .font(YabaTypography.labelMedium)
                        .foregroundColor(palette.onSurfaceVariant)
                        .underline()
                        .multilineTextAlignment(.leading)
                    }
                    .buttonStyle(.plain)
                }

                if let errorMessage, !errorMessage.isEmpty {
                    errorBanner(errorMessage)
                }

                Button {
                    Task { await handleContinueTapped() }
                } label: {
                    HStack(spacing: 8) {
                        if isLoading {
                            ProgressView().tint(YabaColors.pureWhite)
                        } else {
                            Text(language.tr("متابعة", "Continue", "بەردەوامبوون"))
                                .font(YabaTypography.titleMediumExtraBold)
                        }
                    }
                    .foregroundColor(YabaColors.pureWhite)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(canSubmitPhoneForm && !isLoading ? palette.primary : palette.primary.opacity(0.42))
                    )
                }
                .buttonStyle(.plain)
                .disabled(!canSubmitPhoneForm || isLoading)
            }
        }
    }

    // MARK: - Captain Sign Up / Onboarding Card (exists == false)

    private var signUpOnboardingCard: some View {
        let displayPhone = normalizedIraqiPhone ?? "+964 \(sanitizedPhoneDigits)"

        return YabaV2Card(
            cornerRadius: 24,
            padding: 20,
            backgroundColor: palette.surface,
            borderColor: palette.outline
        ) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    YabaV2BackButton {
                        changePhoneNumber()
                    }
                    .disabled(isLoading)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(language.tr("إنشاء حساب كابتن جديد", "New Captain Registration", "تۆمارکردنی شۆفێری نوێ"))
                            .font(YabaTypography.titleMediumExtraBold)
                            .foregroundColor(palette.onSurface)
                        Text(displayPhone)
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(palette.primary)
                            .yabaTabularNumerals()
                            .environment(\.layoutDirection, .leftToRight)
                    }
                    Spacer()
                }

                Text(
                    language.tr(
                        "هذا الرقم غير مسجل مسبقاً. أدخل اسمك الكامل ثم أكد رمز OTP لفتح معالج تسجيل الكابتن ورفع المستمسكات (4 خطوات).",
                        "This number is not registered yet. Enter your full legal name and verify OTP to open the 4-step Captain onboarding & document upload wizard.",
                        "ئەم ژمارەیە تۆمار نەکراوە. ناوی تەواوت بنووسە و دوای OTP هەنگاوەکانی تۆمارکردن تەواو بکە."
                    )
                )
                .font(YabaTypography.bodySmall)
                .foregroundColor(palette.onSurfaceVariant)

                // Full Name Field
                VStack(alignment: .leading, spacing: 6) {
                    Text(language.tr("الاسم الكامل كما في الهوية", "Full Legal Name", "ناوی تەواو وەک ناسنامە"))
                        .font(YabaTypography.labelLarge)
                        .foregroundColor(palette.onSurface)

                    TextField(language.tr("مثال: علي حسين محمد", "e.g. Ali Hussein"), text: $fullNameInput)
                        .font(YabaTypography.bodyLarge)
                        .foregroundColor(palette.onSurface)
                        .focused($isNameFocused)
                        .textContentType(.name)
                        .onChange(of: fullNameInput) { next in
                            let cleaned = Self.sanitizePersonNameInput(next)
                            if cleaned != next { fullNameInput = cleaned }
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 52)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.surfaceVariant))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(isNameFocused ? palette.primary : palette.outline, lineWidth: isNameFocused ? 1.5 : 1)
                        )
                        .disabled(isLoading)
                }

                // Optional VIP Referral Code Field (Strict LTR)
                VStack(alignment: .leading, spacing: 6) {
                    Text(language.tr("رمز الدعوة (اختياري)", "Referral Code (Optional)", "کۆدی بانگهێشت (ئارەزوومەندانە)"))
                        .font(YabaTypography.labelLarge)
                        .foregroundColor(palette.onSurface)

                    TextField("YABA-XXXXXX", text: $referralCodeInput)
                        .font(YabaTypography.bodyLarge)
                        .foregroundColor(palette.onSurface)
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                        .environment(\.layoutDirection, .leftToRight)
                        .onChange(of: referralCodeInput) { next in
                            let filtered = String(next.uppercased().filter { $0.isLetter || $0.isNumber || $0 == "-" }.prefix(24))
                            if filtered != next { referralCodeInput = filtered }
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 52)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.surfaceVariant))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(palette.outline, lineWidth: 1))
                        .disabled(isLoading)
                }

                // 4-Step Onboarding Preview Pills
                VStack(alignment: .leading, spacing: 6) {
                    Text(language.tr("خطوات التقديم بعد تأكيد الرقم:", "Onboarding steps after OTP:", "هەنگاوەکان دوای پشتڕاستکردنەوە:"))
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(palette.onSurfaceVariant)
                    HStack(spacing: 6) {
                        onboardingPreviewChip("1", language.tr("البيانات", "Profile"))
                        onboardingPreviewChip("2", language.tr("المركبة", "Vehicle"))
                        onboardingPreviewChip("3", language.tr("المستمسكات", "Docs"))
                        onboardingPreviewChip("4", language.tr("الإرسال", "Submit"))
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.surfaceVariant))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.outline, lineWidth: 1))

                if let errorMessage, !errorMessage.isEmpty {
                    errorBanner(errorMessage)
                }

                Button {
                    Task { await submitSignUpOnboarding() }
                } label: {
                    HStack(spacing: 8) {
                        if isLoading {
                            ProgressView().tint(YabaColors.pureWhite)
                        } else {
                            Text(language.tr("إرسال رمز التحقق والمتابعة", "Send Code & Continue", "ناردنی کۆد و بەردەوامبوون"))
                                .font(YabaTypography.titleMediumExtraBold)
                        }
                    }
                    .foregroundColor(YabaColors.pureWhite)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(fullNameInput.trimmingCharacters(in: .whitespacesAndNewlines).count >= 2 && !isLoading ? palette.primary : palette.primary.opacity(0.42))
                    )
                }
                .buttonStyle(.plain)
                .disabled(fullNameInput.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 || isLoading)

                Button {
                    changePhoneNumber()
                } label: {
                    Text(language.tr("تغيير الرقم", "Change phone number", "گۆڕینی ژمارەی مۆبایل"))
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .disabled(isLoading)
            }
        }
        .onAppear {
            isNameFocused = true
        }
    }

    private func onboardingPreviewChip(_ number: String, _ title: String) -> some View {
        HStack(spacing: 4) {
            Text(number)
                .font(YabaTypography.labelSmallBold)
                .foregroundColor(YabaColors.pureWhite)
                .frame(width: 18, height: 18)
                .background(Circle().fill(palette.primary))
            Text(title)
                .font(YabaTypography.labelSmall)
                .foregroundColor(palette.onSurface)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - OTP Verification Card

    private var otpCard: some View {
        YabaV2Card(
            cornerRadius: 24,
            padding: 20,
            backgroundColor: palette.surface,
            borderColor: palette.outline
        ) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 10) {
                    YabaV2BackButton {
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
                    }
                    .disabled(isLoading)

                    Text(language.tr("تأكيد رمز التحقق", "Verify Code", "سەلماندنی کۆدی دڵنیایی"))
                        .font(YabaTypography.titleMediumExtraBold)
                        .foregroundColor(palette.onSurface)
                    Spacer()
                    Text(normalizedIraqiPhone ?? phoneInput)
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(palette.primary)
                        .yabaTabularNumerals()
                        .environment(\.layoutDirection, .leftToRight)
                }

                Text(
                    language.tr(
                        "أدخل الرمز المرسل إلى رقم هاتفك العراقي للمتابعة إلى لوحة الكابتن.",
                        "Enter the verification code sent to your Iraqi mobile number.",
                        "کۆدی نێردراو بۆ ژمارەکەت بنووسە."
                    )
                )
                .font(YabaTypography.bodySmall)
                .foregroundColor(palette.onSurfaceVariant)

                // Strict LTR 6-Box OTP Input with Shake + Haptics + Auto-Submit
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
                                        .foregroundColor(palette.onSurface)
                                        .yabaTabularNumerals()
                                } else if isCurrentTarget {
                                    RoundedRectangle(cornerRadius: 1)
                                        .fill(palette.primary)
                                        .frame(width: 2, height: 22)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 56)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(isFilled ? palette.accentBg : palette.surfaceVariant)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(
                                        (isFilled || isCurrentTarget) ? palette.primary : palette.outline,
                                        lineWidth: (isFilled || isCurrentTarget) ? 1.8 : 1
                                    )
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
                .offset(x: otpShakeOffset)
                .contentShape(Rectangle())
                .onTapGesture {
                    if !isLoading {
                        isOtpFieldFocused = true
                    }
                }
                .onChange(of: cleanOtpCode) { nextCode in
                    if !nextCode.isEmpty {
                        YabaHaptics.impact(.light)
                    }
                    if nextCode.count == otpLength && !isLoading {
                        Task { await verifyOtp() }
                    }
                }
                .environment(\.layoutDirection, .leftToRight)

                CaptainOtpResendBar(
                    resendAvailableAt: resendAvailableAt,
                    isLoading: isLoading
                ) {
                    Task { await requestOtp(createUser: detectedNextStep == .signup) }
                }

                if let errorMessage, !errorMessage.isEmpty {
                    errorBanner(errorMessage)
                }

                Button {
                    Task { await verifyOtp() }
                } label: {
                    HStack(spacing: 8) {
                        if isLoading {
                            ProgressView().tint(YabaColors.pureWhite)
                        } else {
                            Text(language.tr("تأكيد الدخول", "Verify & Sign In", "دڵنیاکردن و چوونەژوورەوە"))
                                .font(YabaTypography.titleMediumExtraBold)
                        }
                    }
                    .foregroundColor(YabaColors.pureWhite)
                    .frame(maxWidth: .infinity)
                    .frame(height: 54)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(isOtpComplete && !isLoading ? palette.primary : palette.primary.opacity(0.42))
                    )
                }
                .buttonStyle(.plain)
                .disabled(!isOtpComplete || isLoading)

                Button {
                    changePhoneNumber()
                } label: {
                    Text(language.tr("تغيير الرقم", "Change phone number", "گۆڕینی ژمارەی مۆبایل"))
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .disabled(isLoading)
            }
        }
    }

    // MARK: - Confirmation Dialog Overlay

    private var phoneConfirmOverlay: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            YabaV2Card(
                cornerRadius: 24,
                padding: 20,
                backgroundColor: palette.surface,
                borderColor: palette.outline
            ) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(language.tr("تأكيد رقم الموبايل", "Confirm Mobile Number"))
                            .font(YabaTypography.titleMediumExtraBold)
                            .foregroundColor(palette.onSurface)
                        Spacer()
                        YabaV2CloseButton {
                            showPhoneConfirmAlert = false
                        }
                    }

                    Text(
                        language.tr(
                            "سيتم المتابعة بالرقم التالي:",
                            "Proceed with the following number:"
                        )
                    )
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)

                    Text(GeoMath.normalizeIraqiPhone(phoneInput) ?? "+964\(sanitizedPhoneDigits)")
                        .font(YabaTypography.headlineSmall)
                        .yabaTabularNumerals()
                        .foregroundColor(palette.primary)
                        .environment(\.layoutDirection, .leftToRight)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.surfaceVariant))

                    HStack(spacing: 10) {
                        Button {
                            showPhoneConfirmAlert = false
                        } label: {
                            Text(language.tr("تعديل", "Edit"))
                                .font(YabaTypography.labelLargeBold)
                                .foregroundColor(palette.onSurface)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.surfaceVariant))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.outline, lineWidth: 1))
                        }

                        Button {
                            showPhoneConfirmAlert = false
                            Task { await performAuthContinue() }
                        } label: {
                            Text(language.tr("نعم، متابعة", "Yes, Continue"))
                                .font(YabaTypography.labelLargeBold)
                                .foregroundColor(YabaColors.pureWhite)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.primary))
                        }
                    }
                }
            }
            .padding(24)
            .frame(maxWidth: 420)
        }
    }

    // MARK: - Helpers & Auth Logic

    private var canSubmitPhoneForm: Bool {
        acceptedTerms && isPhoneValid
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(YabaColors.dangerRed)
            Text(message)
                .font(YabaTypography.bodySmallBold)
                .foregroundColor(palette.isDark ? Color(hex: 0xFCA5A5) : YabaColors.dangerRed)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(palette.isDark ? Color(hex: 0x3B1518) : Color(hex: 0xFEE2E2)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(YabaColors.dangerRed.opacity(0.45), lineWidth: 1))
    }

    private func triggerOtpShake() {
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        withAnimation(.default) { otpShakeOffset = -10 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            withAnimation(.default) { otpShakeOffset = 10 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            withAnimation(.default) { otpShakeOffset = -6 }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) {
            withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { otpShakeOffset = 0 }
        }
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
            errorMessage = ban.reasonAr ?? language.tr("هذا الرقم محظور من استخدام تطبيق يابة.", "This phone number is banned from YABA.")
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
                errorMessage = ban.reasonAr ?? language.tr("هذا الرقم محظور من استخدام تطبيق يابة.", "This phone number is banned from YABA.")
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
                errorMessage = ban.reasonAr ?? language.tr("هذا الرقم محظور من استخدام تطبيق يابة.", "This phone number is banned from YABA.")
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
                    fullName: nameToSend.isEmpty ? "كابتن يابة" : nameToSend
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
                errorMessage = ban.reasonAr ?? language.tr("هذا الرقم محظور من استخدام تطبيق يابة.", "This phone number is banned from YABA.")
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
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            await store.activateAuthenticatedSession(session)
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
            triggerOtpShake()
        } catch {
            errorMessage = language.tr(
                "تعذر التحقق من الرمز حالياً. تأكد من الاتصال بالإنترنت وحاول مجدداً.",
                "Could not verify the code right now. Check your connection and try again.",
                "نەتوانرا کۆدەکە بپشکنرێت. پەیوەندی ئینتەرنێت بپشکنە و دووبارە هەوڵبدەرەوە."
            )
            triggerOtpShake()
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
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    let onFinish: () -> Void

    @State private var currentPage: Int = 0

    private var slides: [(icon: String, titleAr: String, titleEn: String, bodyAr: String, bodyEn: String)] {
        [
            (
                "steeringwheel",
                "مرحباً بك في كابتن يابة",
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
                    lightOnDark: palette.isDark,
                    isEnglish: language == .english,
                    width: 110,
                    height: 44,
                    customColor: palette.isDark ? Color(hex: 0xF4F7F5) : YabaColors.baghdadGreen
                )
                Spacer()
                YabaThemeQuickPill()
                Button(action: onFinish) {
                    Text(language.tr("تخطي · لدي حساب", "Skip · Sign In"))
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.onSurface)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(palette.surface))
                        .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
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
                                .fill(palette.accentBg)
                                .frame(width: 124, height: 124)
                            Circle()
                                .stroke(palette.primary.opacity(0.38), lineWidth: 1.5)
                                .frame(width: 124, height: 124)
                            Image(systemName: slide.icon)
                                .font(.system(size: 48, weight: .bold))
                                .foregroundColor(palette.primary)
                        }

                        Text(language.tr(slide.titleAr, slide.titleEn))
                            .font(YabaTypography.headlineMedium)
                            .foregroundColor(palette.onSurface)
                            .multilineTextAlignment(.center)

                        Text(language.tr(slide.bodyAr, slide.bodyEn))
                            .font(YabaTypography.bodyLarge)
                            .foregroundColor(palette.onSurfaceVariant)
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
                .foregroundColor(YabaColors.pureWhite)
                .frame(maxWidth: .infinity)
                .frame(height: 54)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(palette.primary))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)
            .padding(.bottom, 26)
        }
    }
}

// MARK: - Privacy & Terms Sheet

private struct CaptainTermsAndPrivacySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text(language.tr("شروط انضمام الكابتن وسياسة الخصوصية", "Captain Terms & Privacy Policy"))
                        .font(YabaTypography.headlineSmall)
                        .foregroundColor(palette.onSurface)

                    Text(
                        language.tr(
                            """
                            1. تطابق الهوية والمركبة: يتعهد الكابتن بأن تكون الصورة الشخصية وبيانات الهوية وإجازة السوق وسنوية المركبة ولوحة السيارة مطابقة 100% للواقع عند استلام كل رحلة.
                            2. الموقع الجغرافي: يتم إرسال موقع الكابتن المباشر فقط أثناء تفعيل حالة الاتصال (متصل) ويتوقف تلقائياً عند إيقاف الاتصال أو تسجيل الخروج.
                            3. حماية الوثائق: تُحفظ جميع المستندات المرفوعة في مخزن خاص ومشفّر للمراجعة الإدارية من قِبل فريق يابة حصراً.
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
                    .foregroundColor(palette.onSurfaceVariant)
                    .lineSpacing(6)
                }
                .padding(20)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("الشروط والخصوصية", "Terms & Privacy"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    YabaV2CloseButton { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }
}

// MARK: - Isolated Resend Countdown Bar (Never Rebuilds OTP Input / FocusState)

private struct CaptainOtpResendBar: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    let resendAvailableAt: Date
    let isLoading: Bool
    let onResend: () -> Void

    @State private var remainingSeconds: Int = 0

    var body: some View {
        let countdownText = String(format: "00:%02d", remainingSeconds)
        Group {
            if remainingSeconds > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "clock.fill")
                        .font(.system(size: 13, weight: .bold))
                    Text(language.tr("إعادة الإرسال بعد", "Resend in", "دووبارە ناردنەوە پاش"))
                    Text(countdownText)
                        .yabaTabularNumerals()
                        .environment(\.layoutDirection, .leftToRight)
                }
                .font(YabaTypography.labelLargeBold)
                .foregroundColor(palette.onSurfaceVariant)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.surfaceVariant))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.outline, lineWidth: 1))
            } else {
                Button(action: onResend) {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 13, weight: .bold))
                        Text(language.tr("إعادة إرسال الرمز", "Resend code", "دووبارە ناردنی کۆد"))
                    }
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(palette.primary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(palette.accentBg))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(palette.primary.opacity(0.45), lineWidth: 1))
                }
                .buttonStyle(.plain)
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
