import Combine
import SwiftUI
import UIKit
import YabaCore

private enum PassengerAuthStep: Equatable {
    case phoneEntry
    case signUpDetails
    case otpVerification
}

/// 1:1 SwiftUI parity with `YabaAuthFlowScreen` (`AuthFlowScreens.kt`) + pre-auth phone check.
struct PassengerAuthView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    @State private var phoneInput: String = ""
    @State private var fullNameInput: String = ""
    @State private var referralCodeInput: String = ""
    @State private var authStep: PassengerAuthStep = .phoneEntry
    @State private var detectedNextStep: PhoneNextStep = .login
    @State private var acceptedTerms: Bool = true
    @State private var showTermsSheet: Bool = false
    @State private var showPhoneConfirmAlert: Bool = false
    @State private var otpCode: String = ""
    @State private var isOtpFieldFocused: Bool = false
    @State private var resendAvailableAt: Date = Date()
    @State private var timerNow: Date = Date()
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?
    @State private var showLostItemSheet: Bool = false
    @State private var capabilities: AuthCapabilities?
    @State private var isLoadingCapabilities: Bool = true
    @State private var otpShakeOffset: CGFloat = 0
    @FocusState private var isPhoneFieldFocused: Bool
    @FocusState private var isNameFieldFocused: Bool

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

    private var cleanOtpCode: String {
        Self.normalizeAsciiDigits(otpCode, maxLength: 6)
    }

    private var resendSecondsRemaining: Int {
        max(0, Int(ceil(resendAvailableAt.timeIntervalSince(timerNow))))
    }

    var body: some View {
        let isRTL = language.isRTL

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
                startRadius: 10,
                endRadius: 340
            )
            .ignoresSafeArea()

            switch authStep {
            case .phoneEntry:
                welcomeLoginView(isRTL: isRTL)
            case .signUpDetails:
                signUpOnboardingView(isRTL: isRTL)
            case .otpVerification:
                otpVerificationView(isRTL: isRTL)
            }

            if showPhoneConfirmAlert {
                phoneConfirmDialogOverlay()
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
        .task(id: authStep) {
            guard authStep == .otpVerification else { return }
            timerNow = Date()
            while authStep == .otpVerification && !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if Task.isCancelled || authStep != .otpVerification { break }
                timerNow = Date()
            }
        }
        .task {
            if capabilities == nil {
                isLoadingCapabilities = true
                capabilities = try? await sessionStore.apiClient.fetchAuthCapabilities()
                isLoadingCapabilities = false
            }
        }
        .sheet(isPresented: $showLostItemSheet) {
            AlternateDeviceLostItemSheet()
                .environmentObject(sessionStore)
        }
        .sheet(isPresented: $showTermsSheet) {
            PrivacyAndTermsSheet()
        }
    }

    // MARK: - WelcomeLoginView (`AuthFlowScreens.kt`)

    private var sanitizedPhoneDigits: String {
        let digits = Self.normalizeAsciiDigits(phoneInput, maxLength: 16)
        if digits == "0" {
            return ""
        }
        if digits.hasPrefix("964"), digits.count > 10 {
            return String(digits.dropFirst(3).prefix(10))
        }
        if digits.hasPrefix("0") {
            return String(digits.drop(while: { $0 == "0" }).prefix(10))
        }
        return String(digits.prefix(10))
    }

    private static func sanitizePersonNameInput(_ raw: String) -> String {
        var out = ""
        out.reserveCapacity(min(raw.count, 60))
        var prevSpace = false
        for scalar in raw.unicodeScalars {
            if CharacterSet.letters.contains(scalar) || (0x0600...0x06FF).contains(scalar.value) || (0x0750...0x077F).contains(scalar.value) {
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

    @ViewBuilder
    private func welcomeLoginView(isRTL: Bool) -> some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 16) {
                // Top Utility Bar: Theme Toggle Pill + Trilingual Switcher (العربية / کوردی / EN)
                authTopUtilityBar

                // V2 Brand Hero with Subtle Emerald Glow + Title «تكسي يابة» + Step Progress
                VStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(palette.primary.opacity(palette.isDark ? 0.22 : 0.12))
                            .frame(width: 112, height: 112)
                            .blur(radius: 22)

                        YabaBrandWordmark(
                            lightOnDark: palette.isDark,
                            isEnglish: language == .english,
                            width: 160,
                            height: 74,
                            customColor: palette.isDark ? Color(hex: 0xF4F7F5) : YabaColors.baghdadGreen
                        )
                    }
                    .shadow(color: palette.primary.opacity(palette.isDark ? 0.35 : 0.18), radius: 14, y: 6)

                    Text(language.tr("تكسي يابة", "YABA Taxi", "تاکسی یابە"))
                        .font(YabaTypography.headlineMediumExtraBold)
                        .foregroundColor(palette.onSurface)

                    Text(
                        language.tr(
                            "تنقّل في كل العراق بكل ثقة وأناقة",
                            "Move across all of Iraq with confidence",
                            "بە متمانە و شێوازێکی سەردەمیانە لە هەموو عێراق بگەڕێ"
                        )
                    )
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
                    .multilineTextAlignment(.center)

                    authStepIndicator(activeStep: 1)
                }
                .padding(.top, 4)

                // Elevated V2 Auth Card (#111915 Dark / #FFFFFF Light, 24pt radius, 1pt border)
                YabaV2Card(
                    cornerRadius: 24,
                    padding: 20,
                    backgroundColor: palette.surface,
                    borderColor: palette.outline
                ) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Text(language.tr("تسجيل الدخول أو حساب جديد", "Sign in or create account", "چوونەژوورەوە یان هەژماری نوێ"))
                                .font(YabaTypography.titleMediumExtraBold)
                                .foregroundColor(palette.onSurface)
                            Spacer()
                            if capabilities == nil && isLoadingCapabilities {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .tint(palette.primary)
                            }
                        }

                        iraqiPhoneOutlinedField(isRTL: isRTL)

                        // Terms & Privacy Consent Row
                        HStack(spacing: 8) {
                            Button {
                                acceptedTerms.toggle()
                                YabaHaptics.impact(.light)
                            } label: {
                                Image(systemName: acceptedTerms ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 19, weight: .bold))
                                    .foregroundColor(acceptedTerms ? palette.primary : palette.onSurfaceVariant)
                            }
                            .buttonStyle(.plain)

                            HStack(spacing: 0) {
                                Text(language.tr("بالمتابعة أنت توافق على ", "By continuing you agree to ", "بە بەردەوامبوون ڕازیت بە "))
                                    .font(YabaTypography.labelSmall)
                                    .foregroundColor(palette.onSurfaceVariant)

                                Button {
                                    showTermsSheet = true
                                } label: {
                                    Text(language.tr("الشروط والخصوصية", "Terms & Privacy", "مەرجەکان و نهێنی"))
                                        .font(YabaTypography.labelSmallBold)
                                        .underline()
                                        .foregroundColor(palette.primary)
                                }
                                .buttonStyle(.plain)
                            }

                            Spacer(minLength: 0)
                        }

                        if let errorMessage, !errorMessage.isEmpty {
                            v2ErrorBanner(errorMessage)
                        }

                        v2PrimaryButton(
                            title: language.tr("متابعة", "Continue", "بەردەوامبوون"),
                            isLoading: isLoading,
                            isEnabled: isPhoneValid && acceptedTerms
                        ) {
                            Task { await handleContinue() }
                        }
                    }
                }

                // Alternate Device Lost Item Link
                Button {
                    showLostItemSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "briefcase.fill")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(palette.primary)
                        Text(
                            language.tr(
                                "فقدت غرضك؟ بلّغ من جهاز آخر",
                                "Lost an item? Report from another device",
                                "شتێکت ون کردووە؟ لە ئامێرێکی ترەوە ئاگادار بکەرەوە"
                            )
                        )
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(palette.primary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(palette.surface))
                    .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .safeAreaInset(edge: .top) {
            Color.clear.frame(height: 4)
        }
    }

    @ViewBuilder
    private func iraqiPhoneOutlinedField(isRTL: Bool) -> some View {
        let digitsCount = sanitizedPhoneDigits.count
        let trimmedRaw = phoneInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let startsWithNonSeven = !sanitizedPhoneDigits.isEmpty && !sanitizedPhoneDigits.hasPrefix("7")
        let showInvalid = startsWithNonSeven || (!isPhoneFieldFocused && !trimmedRaw.isEmpty && trimmedRaw != "0" && !isPhoneValid)
        let borderColor: Color = showInvalid
            ? palette.error
            : (isPhoneFieldFocused ? palette.accentBorder : palette.outline)

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Image(systemName: "phone.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(palette.accentText)

                // Always-visible `+964 🇮🇶` adaptive prefix pill
                Text("+964 🇮🇶")
                    .font(YabaTypography.labelLargeExtraBold)
                    .foregroundColor(palette.accentText)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(palette.accentBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(palette.outline, lineWidth: 1)
                    )
                    .environment(\.layoutDirection, .leftToRight)

                ZStack(alignment: .leading) {
                    if phoneInput.isEmpty {
                        Text("7701234567")
                            .font(YabaTypography.bodyLargeMedium)
                            .foregroundColor(palette.onSurfaceVariant.opacity(0.72))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .allowsHitTesting(false)
                    }

                    TextField(
                        "",
                        text: Binding(
                            get: { phoneInput },
                            set: { incoming in
                                let ascii = Self.normalizeAsciiDigits(incoming, maxLength: 16)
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
                        )
                    )
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
                    .focused($isPhoneFieldFocused)
                    .font(YabaTypography.bodyLargeMedium)
                    .yabaTabularNumerals()
                    .foregroundColor(palette.onSurface)
                    .multilineTextAlignment(.leading)
                }
                .environment(\.layoutDirection, .leftToRight)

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
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(palette.surfaceVariant)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(borderColor, lineWidth: isPhoneFieldFocused || showInvalid ? 1.5 : 1)
            )
            .contentShape(Rectangle())
            .onTapGesture {
                isPhoneFieldFocused = true
            }

            HStack {
                Text(
                    showInvalid
                        ? language.tr("أدخل 10 أرقام تبدأ بـ 7 (يُحذف الصفر تلقائياً)", "10 digits starting with 7")
                        : language.tr("مثال: 7701234567 (الصفر يُحذف تلقائياً)", "e.g. 7701234567 (leading 0 optional)")
                )
                .font(YabaTypography.labelSmall)
                .foregroundColor(showInvalid ? YabaColors.dangerRed : palette.onSurfaceVariant)

                Spacer(minLength: 8)

                Text("\(digitsCount)/10")
                    .font(YabaTypography.labelSmallBold)
                    .yabaTabularNumerals()
                    .foregroundColor(isPhoneValid ? YabaColors.baghdadGreen : palette.onSurfaceVariant)
            }
            .padding(.horizontal, 4)
        }
    }

    @ViewBuilder
    private func phoneConfirmDialogOverlay() -> some View {
        ZStack {
            Color.black.opacity(0.45)
                .ignoresSafeArea()
                .onTapGesture {
                    showPhoneConfirmAlert = false
                }

            VStack(spacing: 16) {
                HStack {
                    Spacer()
                    YabaV2CloseButton {
                        showPhoneConfirmAlert = false
                    }
                }

                Circle()
                    .fill(palette.accentBg)
                    .frame(width: 52, height: 52)
                    .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                    .overlay(
                        Image(systemName: "phone.fill")
                            .font(.system(size: 22, weight: .bold))
                            .foregroundColor(palette.accentText)
                    )

                Text(language.tr("هل هذا رقمك؟", "Is this your number?", "ئەمە ژمارەکەتە؟"))
                    .font(YabaTypography.headlineMediumExtraBold)
                    .foregroundColor(palette.onSurface)
                    .multilineTextAlignment(.center)

                Text(
                    language.tr(
                        "يرجى التأكد من صحة رقم موبايلك قبل إرسال رمز التحقق:",
                        "Please verify your mobile number before we send the verification code:",
                        "تکایە پێش ناردنی کۆدی دڵنیاکردنەوە، ژمارەکەت بپشکنە:"
                    )
                )
                .font(YabaTypography.bodyMedium)
                .foregroundColor(palette.onSurfaceVariant)
                .multilineTextAlignment(.center)

                VStack(spacing: 4) {
                    Text(formattedInternationalPhone())
                        .font(YabaTypography.titleLargeExtraBold)
                        .foregroundColor(YabaColors.baghdadGreen)
                        .yabaTabularNumerals()
                    Text(formattedLocalPhone())
                        .font(YabaTypography.bodySmallBold)
                        .foregroundColor(palette.onSurfaceVariant)
                        .yabaTabularNumerals()
                }
                .environment(\.layoutDirection, .leftToRight)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(palette.surfaceVariant)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(YabaColors.baghdadGreen.opacity(0.25), lineWidth: 1)
                )

                HStack(spacing: 10) {
                    Button {
                        showPhoneConfirmAlert = false
                        isPhoneFieldFocused = true
                    } label: {
                        Text(language.tr("لا، تعديل", "No, edit"))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(palette.onSurface)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(palette.surfaceVariant)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(palette.outline, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        showPhoneConfirmAlert = false
                        Task { await proceedAfterPhoneConfirmed() }
                    } label: {
                        Text(language.tr("نعم، موافق", "Yes, confirm"))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(YabaColors.pureWhite)
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(YabaColors.baghdadGreen)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(22)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(palette.outline, lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.18), radius: 18, y: 8)
            .padding(.horizontal, 24)
            .frame(maxWidth: 420)
        }
    }

    // MARK: - SignUpOnboardingView (`exists == false`)

    @ViewBuilder
    private func signUpOnboardingView(isRTL: Bool) -> some View {
        let displayPhone = normalizedIraqiPhone ?? "+964 \(phoneInput)"

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: YabaMetrics.Spacing.lg) {
                HStack(spacing: YabaMetrics.Spacing.sm) {
                    YabaV2BackButton {
                        changePhoneNumber()
                    }
                    .disabled(isLoading)

                    Text(language.tr("إنشاء حساب جديد", "Create New Account", "دروستکردنی هەژماری نوێ"))
                        .font(YabaTypography.titleLargeExtraBold)
                        .foregroundColor(palette.onSurface)
                }

                VStack(alignment: .leading, spacing: YabaMetrics.Spacing.md) {
                    HStack(spacing: 10) {
                        Image(systemName: "person.badge.plus")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(palette.accentText)
                            .frame(width: 42, height: 42)
                            .background(Circle().fill(palette.accentBg))

                        VStack(alignment: .leading, spacing: 2) {
                            Text(language.tr("رقم غير مسجل مسبقاً", "New Iraqi Mobile Number"))
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(palette.onSurface)
                            Text(displayPhone)
                                .font(YabaTypography.labelLargeExtraBold)
                                .foregroundColor(palette.accentText)
                                .yabaTabularNumerals()
                                .environment(\.layoutDirection, .leftToRight)
                        }

                        Spacer(minLength: 8)

                        Button {
                            changePhoneNumber()
                        } label: {
                            Text(language.tr("تغيير الرقم", "Change"))
                                .font(YabaTypography.labelMediumExtraBold)
                                .foregroundColor(palette.accentText)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7)
                                .background(Capsule().fill(palette.accentBg))
                        }
                        .buttonStyle(.plain)
                        .disabled(isLoading)
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                            .fill(palette.subtleBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                            .stroke(palette.outline, lineWidth: 1)
                    )

                    Text(
                        language.tr(
                            "أدخل اسمك الكامل ثم سنرسل رمز التحقق (OTP) لتأكيد الرقم وتفعيل حسابك.",
                            "Enter your full name and we will send an OTP code to verify your number and activate your account."
                        )
                    )
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(language.tr("الاسم الكامل", "Full name"))
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(palette.onSurface)

                        HStack(spacing: 10) {
                            Image(systemName: "person.fill")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundColor(YabaColors.historicGold)

                            TextField(
                                language.tr("مثال: علي حسين", "e.g. Ali Hussein"),
                                text: Binding(
                                    get: { fullNameInput },
                                    set: { fullNameInput = Self.sanitizePersonNameInput($0) }
                                )
                            )
                            .focused($isNameFieldFocused)
                            .textContentType(.name)
                            .font(YabaTypography.bodyLargeMedium)
                            .foregroundColor(palette.onSurface)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 54)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                .fill(palette.subtleBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                .stroke(isNameFieldFocused ? YabaColors.baghdadGreen : palette.outline, lineWidth: isNameFieldFocused ? 1.5 : 1)
                        )

                        Text(language.tr("حروف عربية أو إنكليزية أو كردية فقط", "Arabic, English, or Kurdish letters only"))
                            .font(YabaTypography.labelSmall)
                            .foregroundColor(palette.onSurfaceVariant)
                            .padding(.horizontal, 4)
                    }

                    // Optional Referral Code Field (VIP Recruitment)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(language.tr("رمز الدعوة (اختياري)", "Referral code (optional)"))
                            .font(YabaTypography.labelMediumBold)
                            .foregroundColor(palette.onSurface)

                        HStack(spacing: 10) {
                            Image(systemName: "gift.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(YabaColors.historicGold)

                            TextField(
                                "YABA-XXXXXX",
                                text: Binding(
                                    get: { referralCodeInput },
                                    set: { next in
                                        referralCodeInput = String(next.uppercased().filter { $0.isLetter || $0.isNumber || $0 == "-" }.prefix(24))
                                    }
                                )
                            )
                            .autocapitalization(.allCharacters)
                            .disableAutocorrection(true)
                            .font(YabaTypography.bodyLargeMedium)
                            .foregroundColor(palette.onSurface)
                        }
                        .padding(.horizontal, 14)
                        .frame(height: 50)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                .fill(palette.subtleBg)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                .stroke(palette.outline, lineWidth: 1)
                        )
                    }

                    if let errorMessage, !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(YabaColors.dangerSurface)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(YabaColors.dangerRed.opacity(0.35), lineWidth: 1)
                            )
                    }

                    YabaPrimaryButton(
                        language.tr("متابعة لإرسال رمز التحقق", "Continue to verification code"),
                        isLoading: isLoading,
                        height: YabaMetrics.Height.primaryButton
                    ) {
                        Task { await submitSignUpDetails() }
                    }

                    Button {
                        changePhoneNumber()
                    } label: {
                        Text(language.tr("تغيير الرقم", "Change phone number"))
                            .font(YabaTypography.labelLargeExtraBold)
                            .foregroundColor(YabaColors.baghdadGreen)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading)
                }
                .padding(YabaMetrics.Spacing.xl)
                .background(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.authCard, style: .continuous)
                        .fill(palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.authCard, style: .continuous)
                        .stroke(palette.outline, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(palette.isDark ? 0.25 : 0.06), radius: 10, y: 4)
            }
            .padding(.horizontal, YabaMetrics.Spacing.authHorizontal)
            .padding(.vertical, YabaMetrics.Spacing.xl)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            isNameFieldFocused = true
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 24, coordinateSpace: .local)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let isSwipeBack = isRTL ? (dx < -70) : (dx > 70)
                    if isSwipeBack && abs(dy) < 45 && !isLoading {
                        changePhoneNumber()
                    }
                }
        )
    }

    // MARK: - OtpVerificationView (`AuthFlowScreens.kt`)

    @ViewBuilder
    private func otpVerificationView(isRTL: Bool) -> some View {
        let displayPhone = normalizedIraqiPhone ?? "+964 \(phoneInput)"
        let fixedBoxCount = 6

        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: YabaMetrics.Spacing.lg) {
                HStack(spacing: YabaMetrics.Spacing.sm) {
                    YabaV2BackButton {
                        goBackFromOtp()
                    }
                    .disabled(isLoading)

                    Text(language.tr("رمز التحقق", "Verification Code", "کۆدی دڵنیاکردنەوە"))
                        .font(YabaTypography.titleLargeExtraBold)
                        .foregroundColor(palette.onSurface)
                }

                VStack(spacing: YabaMetrics.Spacing.lg) {
                    Circle()
                        .fill(palette.accentBg)
                        .frame(width: YabaMetrics.Size.shieldBadge, height: YabaMetrics.Size.shieldBadge)
                        .overlay(
                            Circle().stroke(palette.accentBorder.opacity(0.32), lineWidth: 1)
                        )
                        .overlay(
                            Image(systemName: "shield.fill")
                                .font(.system(size: 26, weight: .bold))
                                .foregroundColor(palette.accentText)
                        )

                    Text(
                        language.tr(
                            "أدخل الرمز المرسل إلى \(displayPhone)",
                            "Enter the code sent to \(displayPhone)",
                            "ئەو کۆدە بنووسە کە نێردراوە بۆ \(displayPhone)"
                        )
                    )
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(palette.onSurface)
                    .multilineTextAlignment(.center)

                    Text(
                        language.tr(
                            "قد يصلك رمز التحقق عبر واتساب أو برسالة نصية (SMS)",
                            "You may receive the code via WhatsApp or SMS"
                        )
                    )
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
                    .multilineTextAlignment(.center)

                    // 6 fixed-LTR OTP digit boxes (`maxWidth: 316`, `spacing: 8`, `height: 54`, `radius: 14`)
                    let chars = Array(cleanOtpCode)

                    ZStack {
                        HStack(spacing: 8) {
                            ForEach(0..<fixedBoxCount, id: \.self) { index in
                                let digit = index < chars.count ? String(chars[index]) : ""
                                let isFilled = !digit.isEmpty
                                let isCurrentTarget = isOtpFieldFocused && index == min(chars.count, fixedBoxCount - 1) && chars.count < fixedBoxCount

                                ZStack {
                                    if isFilled {
                                        Text(digit)
                                            .font(YabaTypography.headlineSmallExtraBold)
                                            .foregroundColor(palette.onSurface)
                                            .yabaTabularNumerals()
                                    } else if isCurrentTarget {
                                        RoundedRectangle(cornerRadius: 1)
                                            .fill(palette.accentText)
                                            .frame(width: 2, height: 22)
                                    }
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: YabaMetrics.Size.otpBox)
                                .background(
                                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.otpBox, style: .continuous)
                                        .fill(isFilled ? palette.accentBg : palette.subtleBg)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.otpBox, style: .continuous)
                                        .stroke(
                                            (isFilled || isCurrentTarget) ? palette.accentBorder : palette.outline,
                                            lineWidth: (isFilled || isCurrentTarget) ? 1.8 : 1
                                        )
                                )
                                .shadow(
                                    color: isCurrentTarget ? palette.accentBorder.opacity(0.25) : Color.clear,
                                    radius: 6,
                                    y: 2
                                )
                            }
                        }
                        .frame(maxWidth: 316)

                        OtpBackingTextField(
                            text: Binding(
                                get: { cleanOtpCode },
                                set: { next in
                                    let normalized = Self.normalizeAsciiDigits(next, maxLength: fixedBoxCount)
                                    if otpCode != normalized {
                                        otpCode = normalized
                                    }
                                    if errorMessage != nil {
                                        errorMessage = nil
                                    }
                                }
                            ),
                            isFocused: $isOtpFieldFocused,
                            maxLength: fixedBoxCount,
                            isDisabled: isLoading
                        )
                        .frame(maxWidth: 316)
                        .frame(height: YabaMetrics.Size.otpBox)
                    }
                    .offset(x: otpShakeOffset)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        isOtpFieldFocused = true
                    }
                    .onChange(of: cleanOtpCode) { nextCode in
                        if !nextCode.isEmpty {
                            YabaHaptics.impact(.light)
                        }
                        if nextCode.count == 6 && !isLoading {
                            Task { await handleVerifyOtp() }
                        }
                    }
                    .environment(\.layoutDirection, .leftToRight)

                    if let errorMessage, !errorMessage.isEmpty {
                        v2ErrorBanner(errorMessage)
                    }

                    v2PrimaryButton(
                        title: language.tr("تأكيد الدخول", "Verify & sign in", "دڵنیاکردن و چوونەژوورەوە"),
                        isLoading: isLoading,
                        isEnabled: !isLoading && cleanOtpCode.count == 6
                    ) {
                        Task { await handleVerifyOtp() }
                    }

                    let remaining = resendSecondsRemaining
                    let countdownText = String(format: "00:%02d", remaining)
                    Button {
                        Task { await handleResendOtp() }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: remaining > 0 ? "clock.fill" : "arrow.clockwise")
                                .font(.system(size: 13, weight: .bold))
                            if remaining > 0 {
                                Text(language.tr("إعادة الإرسال بعد", "Resend in", "دووبارە ناردنەوە دوای"))
                                Text(countdownText)
                                    .yabaTabularNumerals()
                                    .environment(\.layoutDirection, .leftToRight)
                            } else {
                                Text(language.tr("إعادة إرسال الرمز", "Resend code", "دووبارە ناردنەوەی کۆد"))
                            }
                        }
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(remaining == 0 ? palette.primary : palette.onSurfaceVariant)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(remaining == 0 ? palette.accentBg : palette.surfaceVariant)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(
                                    remaining == 0 ? palette.primary.opacity(0.45) : palette.outline,
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading || remaining > 0)

                    Button {
                        changePhoneNumber()
                    } label: {
                        Text(language.tr("تغيير الرقم", "Change phone number"))
                            .font(YabaTypography.labelLargeExtraBold)
                            .foregroundColor(palette.accentText)
                            .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading)
                }
                .padding(YabaMetrics.Spacing.xl)
                .background(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(palette.outline, lineWidth: 1)
                )
            }
            .padding(.horizontal, YabaMetrics.Spacing.authHorizontal)
            .padding(.vertical, YabaMetrics.Spacing.xl)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .onAppear {
            isOtpFieldFocused = true
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 24, coordinateSpace: .local)
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let isSwipeBack = isRTL ? (dx < -70) : (dx > 70)
                    if isSwipeBack && abs(dy) < 45 && !isLoading {
                        goBackFromOtp()
                    }
                }
        )
    }

    // MARK: - Actions

    private static func normalizeAsciiDigits(_ raw: String, maxLength: Int) -> String {
        var result = ""
        result.reserveCapacity(min(raw.count, maxLength))
        for scalar in raw.unicodeScalars {
            switch scalar.value {
            case 0x0030...0x0039:
                if let ch = UnicodeScalar(scalar.value) {
                    result.append(Character(ch))
                }
            case 0x0660...0x0669:
                if let ch = UnicodeScalar(scalar.value - 0x0660 + 0x0030) {
                    result.append(Character(ch))
                }
            case 0x06F0...0x06F9:
                if let ch = UnicodeScalar(scalar.value - 0x06F0 + 0x0030) {
                    result.append(Character(ch))
                }
            default:
                continue
            }
            if result.count >= maxLength { break }
        }
        return result
    }

    private func changePhoneNumber() {
        errorMessage = nil
        otpCode = ""
        isOtpFieldFocused = false
        isNameFieldFocused = false
        authStep = .phoneEntry
        isPhoneFieldFocused = true
    }

    private func goBackFromOtp() {
        errorMessage = nil
        otpCode = ""
        isOtpFieldFocused = false
        if detectedNextStep == .signup {
            authStep = .signUpDetails
            isNameFieldFocused = true
        } else {
            authStep = .phoneEntry
            isPhoneFieldFocused = true
        }
    }

    private func handleContinue() async {
        guard !isLoading else { return }
        errorMessage = nil
        guard isPhoneValid else {
            errorMessage = language.tr(
                "أدخل رقم موبايل عراقي صحيح (10 أرقام تبدأ بـ 7، مثال: 7701234567)",
                "Enter a valid Iraqi mobile number"
            )
            return
        }
        guard acceptedTerms else {
            errorMessage = language.tr(
                "يرجى الموافقة على الشروط وسياسة الخصوصية للمتابعة",
                "Please accept the Terms & Privacy Policy to continue"
            )
            return
        }
        guard let normalized = normalizedIraqiPhone else {
            errorMessage = ApiError.invalidPhoneNumber.localizedMessage(for: language)
            return
        }
        isLoading = true
        let ban = try? await sessionStore.apiClient.checkPhoneBanStatus(rawPhone: normalized)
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
        let fetched = try await sessionStore.apiClient.fetchAuthCapabilities()
        capabilities = fetched
        return fetched
    }

    private func proceedAfterPhoneConfirmed() async {
        guard !isLoading else { return }
        errorMessage = nil
        guard let normalized = normalizedIraqiPhone else {
            errorMessage = ApiError.invalidPhoneNumber.localizedMessage(for: language)
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            if let ban = try? await sessionStore.apiClient.checkPhoneBanStatus(rawPhone: normalized), ban.isBanned {
                errorMessage = ban.reasonAr ?? language.tr("هذا الرقم محظور من استخدام تطبيق يابة.", "This phone number is banned from YABA.")
                return
            }
            let caps = try await resolveVerifiedCapabilities()

            if !caps.phoneOtpEnabled {
                #if DEBUG
                if caps.quickPhoneSignupEnabled {
                    let phoneStatus = try await sessionStore.apiClient.checkPhoneStatus(phone: normalized)
                    detectedNextStep = phoneStatus.nextStep
                    if phoneStatus.nextStep == .signup {
                        authStep = .signUpDetails
                        isNameFieldFocused = true
                        return
                    }
                    let session = try await sessionStore.apiClient.signInWithDevAuth(
                        rawPhone: normalized,
                        fullName: language.tr("مسافر تكسي يابا", "YABA Passenger")
                    )
                    showPhoneConfirmAlert = false
                    showTermsSheet = false
                    await sessionStore.finalizeAuthenticatedSession(session)
                    return
                }
                #endif
                errorMessage = language.tr(
                    "خدمة التحقق عبر رمز OTP غير متاحة حالياً. يرجى المحاولة لاحقاً.",
                    "OTP verification is currently unavailable. Please try again later."
                )
                return
            }

            let phoneStatus = try await sessionStore.apiClient.checkPhoneStatus(phone: normalized)
            detectedNextStep = phoneStatus.nextStep

            if phoneStatus.nextStep == .login || phoneStatus.usedEndpointFallback {
                _ = try await sessionStore.apiClient.requestPhoneOTP(
                    rawPhone: normalized,
                    createUser: phoneStatus.usedEndpointFallback
                )
                otpCode = ""
                let now = Date()
                timerNow = now
                resendAvailableAt = now.addingTimeInterval(60)
                authStep = .otpVerification
                isOtpFieldFocused = true
            } else {
                authStep = .signUpDetails
                isNameFieldFocused = true
            }
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private func submitSignUpDetails() async {
        guard !isLoading else { return }
        errorMessage = nil
        guard let normalized = normalizedIraqiPhone else {
            errorMessage = ApiError.invalidPhoneNumber.localizedMessage(for: language)
            return
        }
        let trimmedName = fullNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedName.count >= 2 else {
            errorMessage = language.tr(
                "أدخل اسماً صحيحاً بحروف عربية أو إنكليزية أو كردية فقط (حرفان على الأقل)",
                "Enter your full name to create an account"
            )
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            if let ban = try? await sessionStore.apiClient.checkPhoneBanStatus(rawPhone: normalized), ban.isBanned {
                errorMessage = ban.reasonAr ?? language.tr("هذا الرقم محظور من استخدام تطبيق يابة.", "This phone number is banned from YABA.")
                return
            }
            let caps = try await resolveVerifiedCapabilities()

            if !caps.phoneOtpEnabled {
                #if DEBUG
                if caps.quickPhoneSignupEnabled {
                    let session = try await sessionStore.apiClient.signInWithDevAuth(
                        rawPhone: normalized,
                        fullName: trimmedName
                    )
                    showPhoneConfirmAlert = false
                    showTermsSheet = false
                    await sessionStore.finalizeAuthenticatedSession(session)
                    return
                }
                #endif
                errorMessage = language.tr(
                    "خدمة التحقق عبر رمز OTP غير متاحة حالياً. يرجى المحاولة لاحقاً.",
                    "OTP verification is currently unavailable. Please try again later."
                )
                return
            }

            _ = try await sessionStore.apiClient.requestPhoneOTP(rawPhone: normalized, createUser: true)
            otpCode = ""
            let now = Date()
            timerNow = now
            resendAvailableAt = now.addingTimeInterval(60)
            authStep = .otpVerification
            isOtpFieldFocused = true
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private func handleVerifyOtp() async {
        guard !isLoading else { return }
        errorMessage = nil
        let codeToVerify = cleanOtpCode
        guard codeToVerify.count == 6 else {
            errorMessage = language.tr(
                "أدخل رمز التحقق المكوّن من 6 أرقام",
                "Enter the 6-digit verification code",
                "کۆدی پشتڕاستکردنەوەی ٦ ژمارەیی بنووسە"
            )
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            var session = try await sessionStore.apiClient.verifyPhoneOTP(
                rawPhone: phoneInput,
                code: codeToVerify
            )
            let trimmedName = fullNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedRef = referralCodeInput.trimmingCharacters(in: .whitespacesAndNewlines)
            if detectedNextStep == .signup && trimmedName.count >= 2 && session.fullName.isEmpty {
                try? await sessionStore.apiClient.updateProfileName(fullName: trimmedName)
                if let updated = await sessionStore.apiClient.currentSession() {
                    session = updated
                }
            }
            if detectedNextStep == .signup && trimmedRef.count >= 5 {
                _ = try? await sessionStore.apiClient.claimVipReferral(code: trimmedRef)
            }
            showPhoneConfirmAlert = false
            showTermsSheet = false
            isOtpFieldFocused = false
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            await sessionStore.finalizeAuthenticatedSession(session)
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
            triggerOtpShake()
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
            triggerOtpShake()
        }
    }

    // MARK: - V2 Auth Subcomponents

    private var authTopUtilityBar: some View {
        HStack(spacing: 8) {
            YabaThemeQuickPill()

            Spacer()

            HStack(spacing: 4) {
                languageChip(.arabic, title: "العربية")
                languageChip(.kurdish, title: "کوردی")
                languageChip(.english, title: "EN")
            }
            .padding(4)
            .background(Capsule().fill(palette.surface))
            .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
        }
    }

    @ViewBuilder
    private func languageChip(_ lang: YabaAppLanguage, title: String) -> some View {
        let selected = (language == lang)
        Button {
            YabaHaptics.impact(.light)
            withAnimation(.easeInOut(duration: 0.2)) {
                sessionStore.setLanguage(lang)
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

    @ViewBuilder
    private func authStepIndicator(activeStep: Int) -> some View {
        HStack(spacing: 6) {
            ForEach(1...3, id: \.self) { step in
                Capsule()
                    .fill(step <= activeStep ? palette.primary : palette.outline)
                    .frame(width: step == activeStep ? 24 : 10, height: 5)
            }
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private func v2ErrorBanner(_ message: String) -> some View {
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
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.isDark ? Color(hex: 0x3B1518) : Color(hex: 0xFEE2E2))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(YabaColors.dangerRed.opacity(0.45), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func v2PrimaryButton(
        title: String,
        isLoading: Bool,
        isEnabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .tint(YabaColors.pureWhite)
                } else {
                    Text(title)
                        .font(YabaTypography.titleMediumExtraBold)
                }
            }
            .foregroundColor(YabaColors.pureWhite)
            .frame(maxWidth: .infinity)
            .frame(height: 54)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isEnabled && !isLoading ? palette.primary : palette.primary.opacity(0.42))
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isLoading)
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

    private func handleResendOtp() async {
        guard !isLoading else { return }
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            _ = try await sessionStore.apiClient.requestPhoneOTP(
                rawPhone: phoneInput,
                createUser: detectedNextStep == .signup
            )
            otpCode = ""
            let now = Date()
            timerNow = now
            resendAvailableAt = now.addingTimeInterval(60)
            isOtpFieldFocused = true
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    private func formattedInternationalPhone() -> String {
        guard let e164 = GeoMath.normalizeIraqiPhone(phoneInput) else { return "+964 \(phoneInput)" }
        let digits = String(e164.dropFirst(4)) // 7XXXXXXXXX
        guard digits.count == 10 else { return e164 }
        return "+964 \(digits.prefix(3)) \(digits.dropFirst(3).prefix(3)) \(digits.dropFirst(6))"
    }

    private func formattedLocalPhone() -> String {
        guard let e164 = GeoMath.normalizeIraqiPhone(phoneInput) else { return phoneInput }
        let digits = String(e164.dropFirst(4))
        guard digits.count == 10 else { return "0\(digits)" }
        return "0\(digits.prefix(3)) \(digits.dropFirst(3).prefix(3)) \(digits.dropFirst(6))"
    }
}

// MARK: - Stylized Car Illustration Card (`YabaCarIllustrationCard` in `AuthFlowScreens.kt`)

private struct YabaCarIllustrationCard: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language

    var body: some View {
        ZStack {
            Canvas { context, size in
                let center = CGPoint(x: size.width * 0.5, y: size.height * 0.44)
                let minDim = min(size.width, size.height)

                // Concentric Baghdad Green radial circles matching AuthFlowScreens.kt
                let outerRadius = minDim * 0.56
                let outerRect = CGRect(
                    x: center.x - outerRadius,
                    y: center.y - outerRadius,
                    width: outerRadius * 2,
                    height: outerRadius * 2
                )
                context.fill(Path(ellipseIn: outerRect), with: .color(YabaColors.baghdadGreen.opacity(0.07)))

                let innerRadius = minDim * 0.38
                let innerRect = CGRect(
                    x: center.x - innerRadius,
                    y: center.y - innerRadius,
                    width: innerRadius * 2,
                    height: innerRadius * 2
                )
                context.stroke(
                    Path(ellipseIn: innerRect),
                    with: .color(YabaColors.baghdadGreen.opacity(0.14)),
                    lineWidth: 1.5
                )

                // Smooth bezier Baghdad route arc behind centerpiece medallion
                let startPt = CGPoint(x: size.width * 0.14, y: size.height * 0.58)
                let endPt = CGPoint(x: size.width * 0.86, y: size.height * 0.34)
                var routePath = Path()
                routePath.move(to: startPt)
                routePath.addCurve(
                    to: endPt,
                    control1: CGPoint(x: size.width * 0.36, y: size.height * 0.16),
                    control2: CGPoint(x: size.width * 0.64, y: size.height * 0.72)
                )
                context.stroke(
                    routePath,
                    with: .color(YabaColors.baghdadGreen.opacity(0.16)),
                    style: StrokeStyle(lineWidth: 8, lineCap: .round)
                )
                context.stroke(
                    routePath,
                    with: .color(YabaColors.baghdadGreen.opacity(0.72)),
                    style: StrokeStyle(lineWidth: 2.8, lineCap: .round)
                )

                // Ringed start pin (Baghdad Green) & end pin (Historic Gold)
                let startRing = CGRect(x: startPt.x - 6.5, y: startPt.y - 6.5, width: 13, height: 13)
                let startCore = CGRect(x: startPt.x - 4.2, y: startPt.y - 4.2, width: 8.4, height: 8.4)
                context.fill(Path(ellipseIn: startRing), with: .color(YabaColors.pureWhite))
                context.fill(Path(ellipseIn: startCore), with: .color(YabaColors.baghdadGreen))

                let endRing = CGRect(x: endPt.x - 6.5, y: endPt.y - 6.5, width: 13, height: 13)
                let endCore = CGRect(x: endPt.x - 4.2, y: endPt.y - 4.2, width: 8.4, height: 8.4)
                context.fill(Path(ellipseIn: endRing), with: .color(YabaColors.pureWhite))
                context.fill(Path(ellipseIn: endCore), with: .color(YabaColors.historicGold))
            }

            VStack(spacing: 8) {
                if let heroCar = YabaBundleResources.tierShowcaseCarImage(for: "comfort") {
                    Image(uiImage: heroCar)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 158, height: 78)
                        .shadow(color: Color.black.opacity(palette.isDark ? 0.45 : 0.22), radius: 8, x: 0, y: 5)
                } else {
                    Circle()
                        .fill(YabaColors.baghdadGreen)
                        .frame(width: 64, height: 64)
                        .overlay(Circle().stroke(YabaColors.pureWhite, lineWidth: 3))
                        .overlay(
                            Image(systemName: "car.side.fill")
                                .font(.system(size: 28, weight: .bold))
                                .foregroundColor(YabaColors.sandBeigeLight)
                        )
                        .shadow(color: Color.black.opacity(0.18), radius: 6, y: 3)
                }

                Text(language.tr("بغداد والعراق • مشاوير سريعة وآمنة", "Baghdad & Iraq • Fast & safe rides"))
                    .font(YabaTypography.labelSmallExtraBold)
                    .foregroundColor(palette.isDark ? YabaColors.sandBeigeLight : YabaColors.baghdadGreenDeep)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        Capsule()
                            .fill(palette.isDark ? YabaColors.deepNavySurface.opacity(0.88) : YabaColors.pureWhite.opacity(0.94))
                    )
                    .overlay(Capsule().stroke(palette.outline, lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.08), radius: 4, y: 2)
            }
            .padding(.horizontal, 16)
        }
        .frame(maxWidth: .infinity)
        .frame(height: YabaMetrics.Height.carIllustration)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.illustration, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: palette.isDark
                            ? [YabaColors.navyElevated.opacity(0.90), YabaColors.deepNavySurface.opacity(0.95)]
                            : [YabaColors.sandBeigeLight, YabaColors.sandBeige],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.illustration, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [palette.glassTopHighlight, palette.outline],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: Color.black.opacity(palette.isDark ? 0.35 : 0.08), radius: 14, y: 6)
    }
}

// MARK: - Alternate-Device Lost Item Sheet (`AlternateDeviceLostItemDialog` in `AuthAndProfileScreens.kt`)

private struct AlternateDeviceLostItemSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    @State private var accountPhone = ""
    @State private var contactPhone = ""
    @State private var itemDescription = ""
    @State private var accountNameHint = ""
    @State private var approxPickupOrDropoff = ""
    @State private var approxTripDate = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @State private var submittedResponse: LostItemRecoveryResponse?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: YabaMetrics.Spacing.md) {
                    if let response = submittedResponse {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(language.tr("تم استلام بلاغك بنجاح ✓", "Report received successfully ✓"))
                                .font(YabaTypography.titleMediumExtraBold)
                                .foregroundColor(YabaColors.successGreen)

                            Text(response.messageAr)
                                .font(YabaTypography.bodyMedium)
                                .foregroundColor(palette.onSurface)

                            if !response.reportId.isEmpty {
                                Text(
                                    language.tr(
                                        "رقم المرجع: \(response.reportId)",
                                        "Reference ID: \(response.reportId)",
                                        "ژمارەی سەرچاوە: \(response.reportId)"
                                    )
                                )
                                    .font(YabaTypography.labelLargeBold)
                                    .foregroundColor(palette.accentText)
                                    .yabaTabularNumerals()
                            }

                            YabaPrimaryButton(language.tr("تم", "Done")) {
                                dismiss()
                            }
                        }
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                .fill(YabaColors.successSurface)
                        )
                    } else {
                        Text(
                            language.tr(
                                "حتى لو شريحة تلفونك داخل الهاتف الضائع، أرسل هذا البلاغ وسيتواصل معك دعم يابة على الرقم البديل بعد التحقق.",
                                "Even if your SIM card is inside the lost phone, send this report and YABA Support will contact you on the alternate number after verification."
                            )
                        )
                            .font(YabaTypography.bodyMedium)
                            .foregroundColor(palette.onSurfaceVariant)

                        YabaTextField(
                            title: language.tr("رقم حسابك في يابة (الرقم الضائع)", "Your YABA account number (lost phone)"),
                            placeholder: "077X XXX XXXX",
                            text: $accountPhone,
                            keyboardType: .phonePad,
                            prefixBadge: "+964"
                        )

                        YabaTextField(
                            title: language.tr("رقم بديل للتواصل معك عليه", "Alternate contact number"),
                            placeholder: "078X XXX XXXX",
                            text: $contactPhone,
                            keyboardType: .phonePad,
                            prefixBadge: "+964"
                        )

                        YabaTextField(
                            title: language.tr("وصف الهاتف أو الغرض المفقود", "Phone or lost item description"),
                            placeholder: language.tr("مثلاً: آيفون ١٥ أسود بكفر أزرق", "e.g. Black iPhone 15 with blue case"),
                            text: $itemDescription
                        )

                        YabaTextField(
                            title: language.tr("الاسم المسجل بالحساب (للتحقق)", "Registered account name (for verification)"),
                            placeholder: language.tr("الاسم الكامل", "Full name"),
                            text: $accountNameHint
                        )

                        YabaTextField(
                            title: language.tr("منطقة الانطلاق أو النزول التقريبية", "Approximate pickup or dropoff area"),
                            placeholder: language.tr("مثلاً: المنصور - الكرادة", "e.g. Mansour - Karrada"),
                            text: $approxPickupOrDropoff
                        )

                        YabaTextField(
                            title: language.tr("وقت / تاريخ الرحلة التقريبي", "Approximate trip date & time"),
                            placeholder: language.tr("مثلاً: اليوم الساعة ٤ عصراً", "e.g. Today around 4 PM"),
                            text: $approxTripDate
                        )

                        if let errorMessage {
                            Text(errorMessage)
                                .font(YabaTypography.bodySmallBold)
                                .foregroundColor(YabaColors.dangerRed)
                        }

                        YabaPrimaryButton(language.tr("إرسال البلاغ", "Submit report"), isLoading: isSubmitting) {
                            Task { await submit() }
                        }
                    }
                }
                .padding(YabaMetrics.Spacing.xl)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("بلاغ غرض أو هاتف مفقود من جهاز ثاني", "Lost phone / item report"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func submit() async {
        errorMessage = nil
        guard let normAccount = GeoMath.normalizeIraqiPhone(accountPhone) else {
            errorMessage = language.tr(
                "يرجى إدخال رقم الهاتف المرتبط بحسابك بشكل صحيح (رقم عراقي).",
                "Please enter a valid Iraqi mobile number for your account."
            )
            return
        }
        guard let normAlt = GeoMath.normalizeIraqiPhone(contactPhone) else {
            errorMessage = language.tr(
                "يرجى إدخال رقم هاتف بديل صحيح للتواصل معك عليه.",
                "Please enter a valid alternate contact number."
            )
            return
        }
        let desc = itemDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        guard desc.count >= 3 else {
            errorMessage = language.tr(
                "يرجى وصف الغرض المفقود (مثلاً: هاتف آيفون أسود أو محفظة).",
                "Please describe the lost item (e.g. black iPhone or wallet)."
            )
            return
        }
        let name = accountNameHint.trimmingCharacters(in: .whitespacesAndNewlines)
        let loc = approxPickupOrDropoff.trimmingCharacters(in: .whitespacesAndNewlines)
        let dt = approxTripDate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty || !loc.isEmpty || !dt.isEmpty else {
            errorMessage = language.tr(
                "يرجى إدخال معلومة تحقق واحدة على الأقل (اسم الحساب أو موقع/تاريخ الرحلة التقريبي).",
                "Please enter at least one verification detail (account name or approximate trip location/time)."
            )
            return
        }

        isSubmitting = true
        defer { isSubmitting = false }

        let req = LostItemRecoveryRequest(
            accountPhone: normAccount,
            contactPhone: normAlt,
            itemDescription: desc,
            verificationInfo: LostItemRecoveryRequest.VerificationInfo(
                approxPickupOrDropoff: loc.isEmpty ? nil : loc,
                approxTripDate: dt.isEmpty ? nil : dt,
                accountNameHint: name.isEmpty ? nil : name
            )
        )
        do {
            submittedResponse = try await sessionStore.apiClient.submitLostItemRecovery(req)
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }
}

// MARK: - Crash-Proof Single-Field UIKit Backing Input for OTP Boxes

private struct OtpBackingTextField: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let maxLength: Int
    let isDisabled: Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> OtpNoMenuTextField {
        let tf = OtpNoMenuTextField(frame: .zero)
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

    func updateUIView(_ uiView: OtpNoMenuTextField, context: Context) {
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
        var parent: OtpBackingTextField
        var pendingText: String?
        private var isAdjustingSelection = false

        init(_ parent: OtpBackingTextField) {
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
            // Respect cursor position for cursor-aware insertion and backspace editing.
        }

        func textField(
            _ textField: UITextField,
            shouldChangeCharactersIn range: NSRange,
            replacementString string: String
        ) -> Bool {
            let current = textField.text ?? ""
            let candidate: String
            var targetCursorOffset: Int?
            if string.isEmpty && range.length == 0 && !current.isEmpty {
                candidate = String(current.dropLast())
                targetCursorOffset = candidate.count
            } else if let swiftRange = Range(range, in: current) {
                let asciiReplacement = Self.asciiDigits(string, maxLength: parent.maxLength)
                candidate = current.replacingCharacters(in: swiftRange, with: asciiReplacement)
                let prefixLen = current.distance(from: current.startIndex, to: swiftRange.lowerBound)
                targetCursorOffset = prefixLen + asciiReplacement.count
            } else {
                return false
            }
            let normalized = Self.asciiDigits(candidate, maxLength: parent.maxLength)
            isAdjustingSelection = true
            textField.text = normalized
            let clampedOffset = min(normalized.count, max(0, targetCursorOffset ?? normalized.count))
            if let cursorPos = textField.position(from: textField.beginningOfDocument, offset: clampedOffset),
               let newRange = textField.textRange(from: cursorPos, to: cursorPos) {
                textField.selectedTextRange = newRange
            }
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

private final class OtpNoMenuTextField: UITextField {
    var onMoveToWindow: (() -> Void)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            onMoveToWindow?()
        }
    }

    override func caretRect(for position: UITextPosition) -> CGRect { .zero }
    override func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [] }
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        action == #selector(UIResponderStandardEditActions.paste(_:))
    }
}
