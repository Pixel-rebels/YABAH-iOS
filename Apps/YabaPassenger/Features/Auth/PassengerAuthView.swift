import Combine
import SwiftUI
import UIKit
import YabaCore

/// 1:1 SwiftUI parity with `YabaAuthFlowScreen` (`AuthFlowScreens.kt`) + `AlternateDeviceLostItemDialog`.
struct PassengerAuthView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    @State private var phoneInput: String = ""
    @State private var fullNameInput: String = ""
    @State private var isSignUpMode: Bool = false
    @State private var acceptedTerms: Bool = true
    @State private var showTermsSheet: Bool = false
    @State private var showPhoneConfirmAlert: Bool = false
    @State private var awaitingOtp: Bool = false
    @State private var otpLength: Int = 6
    @State private var otpCode: String = ""
    @State private var isOtpFieldFocused: Bool = false
    @State private var resendAvailableAt: Date = Date()
    @State private var timerNow: Date = Date()
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?
    @State private var showLostItemSheet: Bool = false
    @State private var capabilities: AuthCapabilities?

    private let otpTimer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var isPhoneValid: Bool {
        GeoMath.normalizeIraqiPhone(phoneInput) != nil
    }

    private var cleanOtpCode: String {
        Self.normalizeAsciiDigits(otpCode, maxLength: otpLength)
    }

    private var resendSecondsRemaining: Int {
        max(0, Int(ceil(resendAvailableAt.timeIntervalSince(timerNow))))
    }

    var body: some View {
        let isArabic = language.isRTL

        ZStack {
            LinearGradient(
                colors: [YabaColors.sandBeigeLight, YabaColors.sandBeige, YabaColors.warmIvoryBg],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            if !awaitingOtp {
                welcomeLoginView(isArabic: isArabic)
            } else {
                otpVerificationView(isArabic: isArabic)
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
        .onReceive(otpTimer) { tick in
            if awaitingOtp {
                timerNow = tick
            }
        }
        .task {
            if capabilities == nil {
                capabilities = try? await sessionStore.apiClient.fetchAuthCapabilities()
            }
        }
        .sheet(isPresented: $showLostItemSheet) {
            AlternateDeviceLostItemSheet()
                .environmentObject(sessionStore)
        }
        .sheet(isPresented: $showTermsSheet) {
            PrivacyAndTermsSheet()
        }
        .alert(isArabic ? "هل هذا رقمك؟" : "Is this your number?", isPresented: $showPhoneConfirmAlert) {
            Button(isArabic ? "لا، تعديل" : "No, edit", role: .cancel) {}
            Button(isArabic ? "نعم، موافق" : "Yes, confirm") {
                Task { await proceedAfterPhoneConfirmed(isArabic: isArabic) }
            }
        } message: {
            let intl = formattedInternationalPhone()
            let local = formattedLocalPhone()
            Text(
                isArabic
                    ? "يرجى التأكد من صحة رقم موبايلك قبل المتابعة:\n\(intl)\n(\(local))"
                    : "Please verify your mobile number before continuing:\n\(intl)\n(\(local))"
            )
        }
    }

    // MARK: - WelcomeLoginView (`AuthFlowScreens.kt`)

    @ViewBuilder
    private func welcomeLoginView(isArabic: Bool) -> some View {
        ScrollView {
            VStack(spacing: YabaMetrics.Spacing.lg) {
                HStack {
                    Spacer()
                    Button(isArabic ? "EN" : "عربي") {
                        sessionStore.setLanguage(isArabic ? .english : .arabic)
                    }
                    .font(YabaTypography.labelLargeExtraBold)
                    .foregroundColor(palette.accentText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(palette.accentBg))
                }

                // Official #03 Baghdad Green Vector Wordmark (`160x74dp`)
                YabaBrandWordmark(
                    lightOnDark: false,
                    isEnglish: language == .english,
                    width: 160,
                    height: 74
                )

                // Car Illustration Card (142pt height, 24pt radius)
                YabaCarIllustrationCard()

                Text(isArabic ? "وين وجهتك اليوم؟" : "Where to today?")
                    .font(YabaTypography.headlineMediumExtraBold)
                    .foregroundColor(palette.onSurface)
                    .multilineTextAlignment(.center)

                Text(
                    isArabic
                        ? "مشاوير سريعة وآمنة في كل العراق بتسعيرة واضحة"
                        : "Fast, safe rides across Iraq with transparent fares"
                )
                .font(YabaTypography.bodyMedium)
                .foregroundColor(palette.onSurfaceVariant)
                .multilineTextAlignment(.center)

                // Auth Form Card (24pt radius)
                VStack(alignment: .leading, spacing: YabaMetrics.Spacing.md) {
                    YabaTextField(
                        title: isArabic ? "رقم الموبايل" : "Mobile number",
                        placeholder: "770 123 4567",
                        text: $phoneInput,
                        keyboardType: .phonePad,
                        textContentType: .telephoneNumber,
                        systemImage: "phone.fill",
                        prefixBadge: "+964 🇮🇶",
                        cornerRadius: YabaMetrics.Radius.button,
                        errorMessage: (!phoneInput.isEmpty && !isPhoneValid)
                            ? (isArabic ? "أدخل رقم موبايل عراقي صحيح (مثال: 07701234567)" : "Enter a valid Iraqi mobile number")
                            : nil
                    )

                    if isSignUpMode {
                        YabaTextField(
                            title: isArabic ? "الاسم الكامل" : "Full name",
                            placeholder: isArabic ? "مثال: علي حسين" : "e.g. Ali Hussein",
                            text: $fullNameInput,
                            textContentType: .name,
                            systemImage: "person.fill",
                            cornerRadius: YabaMetrics.Radius.button
                        )
                    }

                    // Terms & Privacy Consent Row matching `WelcomeLoginView`
                    HStack(spacing: 8) {
                        Button {
                            acceptedTerms.toggle()
                        } label: {
                            Image(systemName: acceptedTerms ? "checkmark.square.fill" : "square")
                                .font(.system(size: 19, weight: .bold))
                                .foregroundColor(acceptedTerms ? YabaColors.baghdadGreen : palette.onSurfaceVariant)
                        }
                        .buttonStyle(.plain)

                        Text(isArabic ? "بالمتابعة أنت توافق على " : "By continuing you agree to ")
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)

                        Button {
                            showTermsSheet = true
                        } label: {
                            Text(isArabic ? "الشروط والخصوصية" : "Terms & Privacy")
                                .font(YabaTypography.bodySmallBold)
                                .underline()
                                .foregroundColor(YabaColors.baghdadGreen)
                        }
                        .buttonStyle(.plain)

                        Spacer(minLength: 0)
                    }

                    if let errorMessage, !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                    }

                    YabaPrimaryButton(
                        isArabic ? "استمرار" : "Continue",
                        isLoading: isLoading,
                        height: YabaMetrics.Height.primaryButton
                    ) {
                        Task { await handleContinue(isArabic: isArabic) }
                    }

                    Button {
                        errorMessage = nil
                        isSignUpMode.toggle()
                    } label: {
                        Text(
                            isSignUpMode
                                ? (isArabic ? "لدي حساب بالفعل" : "Already have an account")
                                : (isArabic ? "إنشاء حساب" : "Create account")
                        )
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(YabaColors.pureWhite)
                        .frame(maxWidth: .infinity)
                        .frame(height: YabaMetrics.Height.secondaryButton)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                .fill(YabaColors.darkCharcoal)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading)
                }
                .padding(YabaMetrics.Spacing.sheetHorizontal)
                .background(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.authCard, style: .continuous)
                        .fill(palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.authCard, style: .continuous)
                        .stroke(palette.outline, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(palette.isDark ? 0.25 : 0.06), radius: 10, y: 4)

                if sessionStore.config.environment == .dev {
                    Button {
                        showLostItemSheet = true
                    } label: {
                        Text(
                            isArabic
                                ? "فقدت غرضك؟ بلّغ من جهاز آخر"
                                : "Lost an item? Report from another device"
                        )
                        .font(YabaTypography.labelLarge)
                        .foregroundColor(palette.accentText)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(.horizontal, YabaMetrics.Spacing.authHorizontal)
            .padding(.vertical, YabaMetrics.Spacing.xl)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - OtpVerificationView (`AuthFlowScreens.kt`)

    @ViewBuilder
    private func otpVerificationView(isArabic: Bool) -> some View {
        let displayPhone = GeoMath.normalizeIraqiPhone(phoneInput) ?? "+964 \(phoneInput)"

        ScrollView {
            VStack(alignment: .leading, spacing: YabaMetrics.Spacing.lg) {
                HStack(spacing: YabaMetrics.Spacing.sm) {
                    Button {
                        errorMessage = nil
                        awaitingOtp = false
                        otpCode = ""
                        isOtpFieldFocused = false
                    } label: {
                        Image(systemName: "arrow.forward")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(palette.onSurface)
                            .frame(width: YabaMetrics.Size.floatingBackButton, height: YabaMetrics.Size.floatingBackButton)
                            .background(Circle().fill(palette.surface))
                            .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                    }
                    .disabled(isLoading)
                    .accessibilityLabel(isArabic ? "رجوع" : "Back")

                    Text(isArabic ? "رمز التحقق" : "Verification Code")
                        .font(YabaTypography.titleLargeExtraBold)
                        .foregroundColor(palette.onSurface)
                }

                VStack(spacing: YabaMetrics.Spacing.lg) {
                    Circle()
                        .fill(palette.accentBg)
                        .frame(width: YabaMetrics.Size.shieldBadge, height: YabaMetrics.Size.shieldBadge)
                        .overlay(
                            Image(systemName: "shield.fill")
                                .font(.system(size: 26))
                                .foregroundColor(palette.primary)
                        )

                    Text(
                        isArabic
                            ? "أدخل الرمز المرسل إلى \(displayPhone)"
                            : "Enter the code sent to \(displayPhone)"
                    )
                    .font(YabaTypography.titleSmall)
                    .foregroundColor(palette.onSurface)
                    .multilineTextAlignment(.center)

                    Text(
                        isArabic
                            ? "قد يصلك رمز التحقق عبر واتساب أو برسالة نصية (SMS)"
                            : "You may receive the code via WhatsApp or SMS"
                    )
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
                    .multilineTextAlignment(.center)

                    // OTP digit boxes (fixed LTR, real digits with zero placeholder dots)
                    let chars = Array(cleanOtpCode)
                    let boxSize: CGFloat = otpLength > 4 ? 46 : YabaMetrics.Size.otpBox

                    ZStack {
                        HStack(spacing: otpLength > 4 ? 8 : YabaMetrics.Spacing.md) {
                            ForEach(0..<otpLength, id: \.self) { index in
                                let digit = index < chars.count ? String(chars[index]) : ""
                                let isFilled = !digit.isEmpty
                                let isCurrentTarget = isOtpFieldFocused && index == min(chars.count, max(0, otpLength - 1)) && chars.count < otpLength

                                ZStack {
                                    if isFilled {
                                        Text(digit)
                                            .font(YabaTypography.headlineSmallExtraBold)
                                            .foregroundColor(palette.onSurface)
                                            .yabaTabularNumerals()
                                    } else if isCurrentTarget {
                                        RoundedRectangle(cornerRadius: 1)
                                            .fill(palette.primary)
                                            .frame(width: 2, height: 22)
                                    }
                                }
                                .frame(width: boxSize, height: YabaMetrics.Size.otpBox)
                                .background(
                                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                        .fill(isFilled ? palette.accentBg : palette.surfaceVariant)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                        .stroke(
                                            (isFilled || isCurrentTarget) ? palette.primary : palette.outline,
                                            lineWidth: (isFilled || isCurrentTarget) ? 2 : 1
                                        )
                                )
                            }
                        }

                        OtpBackingTextField(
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
                        .frame(height: YabaMetrics.Size.otpBox)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        isOtpFieldFocused = true
                    }
                    .environment(\.layoutDirection, .leftToRight)

                    // Switch between 4-digit (AWS SNS/WhatsApp OTP) and 6-digit (Supabase SMS) cleanly
                    Button {
                        errorMessage = nil
                        otpLength = (otpLength == 4) ? 6 : 4
                        otpCode = Self.normalizeAsciiDigits(otpCode, maxLength: otpLength)
                        isOtpFieldFocused = true
                    } label: {
                        Text(
                            otpLength == 4
                                ? (isArabic ? "لدي رمز من 6 أرقام" : "Use 6-digit code")
                                : (isArabic ? "لدي رمز من 4 أرقام" : "Use 4-digit code")
                        )
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(palette.onSurfaceVariant)
                    }

                    if let errorMessage, !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                    }

                    YabaPrimaryButton(
                        isArabic ? "تأكيد الدخول" : "Verify & sign in",
                        isLoading: isLoading,
                        isEnabled: !isLoading && cleanOtpCode.count == otpLength
                    ) {
                        Task { await handleVerifyOtp(isArabic: isArabic) }
                    }

                    let remaining = resendSecondsRemaining
                    Button {
                        Task { await handleResendOtp(isArabic: isArabic) }
                    } label: {
                        Text(
                            remaining > 0
                                ? (isArabic ? "إعادة الإرسال بعد \(remaining) ثانية" : "Resend in \(remaining)s")
                                : (isArabic ? "إعادة إرسال الرمز" : "Resend code")
                        )
                        .font(YabaTypography.labelLarge)
                        .foregroundColor(remaining == 0 ? palette.accentText : palette.onSurfaceVariant)
                        .yabaTabularNumerals()
                        .frame(maxWidth: .infinity)
                        .frame(height: YabaMetrics.Height.resendButton)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                                .stroke(palette.primary.opacity(0.4), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading || remaining > 0)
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
        }
        .onAppear {
            isOtpFieldFocused = true
        }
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

    private func handleContinue(isArabic: Bool) async {
        errorMessage = nil
        guard isPhoneValid else {
            errorMessage = isArabic
                ? "أدخل رقم موبايل عراقي صحيح (10 أرقام تبدأ بـ 7، مثال: 7701234567)"
                : "Enter a valid Iraqi mobile number"
            return
        }
        let trimmedName = fullNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if isSignUpMode && trimmedName.count < 2 {
            errorMessage = isArabic
                ? "أدخل اسماً صحيحاً بحروف عربية أو إنكليزية أو كردية فقط (حرفان على الأقل)"
                : "Enter your full name to create an account"
            return
        }
        guard acceptedTerms else {
            errorMessage = isArabic
                ? "يرجى الموافقة على الشروط وسياسة الخصوصية للمتابعة"
                : "Please accept the Terms & Privacy Policy to continue"
            return
        }

        showPhoneConfirmAlert = true
    }

    private func proceedAfterPhoneConfirmed(isArabic: Bool) async {
        let trimmedName = fullNameInput.trimmingCharacters(in: .whitespacesAndNewlines)
        isLoading = true
        defer { isLoading = false }

        do {
            let ban = try? await sessionStore.apiClient.checkPhoneBanStatus(rawPhone: phoneInput)
            if ban?.isBanned == true {
                errorMessage = ban?.reasonAr ?? (isArabic ? "تم حظر رقمك من الدخول إلى يابه." : "Your number is suspended.")
                return
            }

            let caps: AuthCapabilities
            if let existing = capabilities {
                caps = existing
            } else {
                caps = (try? await sessionStore.apiClient.fetchAuthCapabilities())
                    ?? AuthCapabilities(phoneOtpEnabled: true, emailPasswordEnabled: false, quickPhoneSignupEnabled: false)
                capabilities = caps
            }

            if !caps.phoneOtpEnabled && caps.quickPhoneSignupEnabled {
                let effectiveName = trimmedName.count >= 2 ? trimmedName : "مسافر تكسي يابا"
                let session = try await sessionStore.apiClient.signInWithDevAuth(
                    rawPhone: phoneInput,
                    fullName: effectiveName
                )
                showPhoneConfirmAlert = false
                showTermsSheet = false
                await sessionStore.finalizeAuthenticatedSession(session)
                return
            }

            _ = try await sessionStore.apiClient.requestPhoneOTP(rawPhone: phoneInput)
            otpCode = ""
            let now = Date()
            timerNow = now
            resendAvailableAt = now.addingTimeInterval(60)
            awaitingOtp = true
            isOtpFieldFocused = true
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(isArabic: isArabic)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: isArabic)
        }
    }

    private func handleVerifyOtp(isArabic: Bool) async {
        guard !isLoading else { return }
        errorMessage = nil
        let codeToVerify = cleanOtpCode
        guard codeToVerify.count == otpLength else {
            errorMessage = isArabic
                ? "أدخل رمز التحقق المكوّن من \(otpLength) أرقام"
                : "Enter the \(otpLength)-digit verification code"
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
            if isSignUpMode && trimmedName.count >= 2 && session.fullName.isEmpty {
                try? await sessionStore.apiClient.updateProfileName(fullName: trimmedName)
                if let updated = await sessionStore.apiClient.currentSession() {
                    session = updated
                }
            }
            showPhoneConfirmAlert = false
            showTermsSheet = false
            isOtpFieldFocused = false
            await sessionStore.finalizeAuthenticatedSession(session)
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(isArabic: isArabic)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: isArabic)
        }
    }

    private func handleResendOtp(isArabic: Bool) async {
        guard !isLoading else { return }
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            _ = try await sessionStore.apiClient.requestPhoneOTP(rawPhone: phoneInput)
            otpCode = ""
            let now = Date()
            timerNow = now
            resendAvailableAt = now.addingTimeInterval(60)
            isOtpFieldFocused = true
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(isArabic: isArabic)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: isArabic)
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

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Canvas { context, size in
                let haloRadius = min(size.width, size.height) * 0.44
                let haloCenter = CGPoint(x: size.width * 0.5, y: size.height * 0.48)
                let haloRect = CGRect(
                    x: haloCenter.x - haloRadius,
                    y: haloCenter.y - haloRadius,
                    width: haloRadius * 2,
                    height: haloRadius * 2
                )
                context.fill(Path(ellipseIn: haloRect), with: .color(YabaColors.turquoise.opacity(0.14)))

                var road = Path()
                road.move(to: CGPoint(x: size.width * 0.12, y: size.height * 0.78))
                road.addLine(to: CGPoint(x: size.width * 0.88, y: size.height * 0.78))
                context.stroke(road, with: .color(YabaColors.turquoise.opacity(0.35)), lineWidth: 3)

                let bodyW = size.width * 0.44
                let bodyH = size.height * 0.24
                let left = (size.width - bodyW) / 2
                let top = size.height * 0.52
                let bodyRect = CGRect(x: left, y: top, width: bodyW, height: bodyH)
                context.fill(Path(roundedRect: bodyRect, cornerRadius: 12), with: .color(YabaColors.turquoise))

                var roof = Path()
                roof.move(to: CGPoint(x: left + bodyW * 0.18, y: top))
                roof.addLine(to: CGPoint(x: left + bodyW * 0.32, y: top - bodyH * 0.72))
                roof.addLine(to: CGPoint(x: left + bodyW * 0.72, y: top - bodyH * 0.72))
                roof.addLine(to: CGPoint(x: left + bodyW * 0.86, y: top))
                roof.closeSubpath()
                context.fill(roof, with: .color(YabaColors.darkCharcoal))

                let wheelR: CGFloat = 9
                let leftWheel = CGRect(x: left + bodyW * 0.24 - wheelR, y: top + bodyH - wheelR, width: wheelR * 2, height: wheelR * 2)
                let rightWheel = CGRect(x: left + bodyW * 0.76 - wheelR, y: top + bodyH - wheelR, width: wheelR * 2, height: wheelR * 2)
                context.fill(Path(ellipseIn: leftWheel), with: .color(YabaColors.darkCharcoal))
                context.fill(Path(ellipseIn: rightWheel), with: .color(YabaColors.darkCharcoal))
            }

            Circle()
                .fill(palette.surface)
                .frame(width: 36, height: 36)
                .overlay(
                    Image(systemName: "car.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(YabaColors.turquoise)
                )
                .shadow(color: Color.black.opacity(0.08), radius: 4, y: 2)
                .padding(12)

            VStack {
                Spacer()
                Text("بغداد والعراق • مشاوير سريعة وآمنة")
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(YabaColors.baghdadGreenDeep)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(YabaColors.pureWhite.opacity(0.88)))
                    .padding(.bottom, 10)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: YabaMetrics.Height.carIllustration)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.illustration, style: .continuous)
                .fill(LinearGradient(colors: [YabaColors.sandBeigeLight, YabaColors.sandBeige], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.illustration, style: .continuous)
                .stroke(YabaColors.baghdadGreen.opacity(0.22), lineWidth: 1)
        )
    }
}

// MARK: - Alternate-Device Lost Item Sheet (`AlternateDeviceLostItemDialog` in `AuthAndProfileScreens.kt`)

private struct AlternateDeviceLostItemSheet: View {
    @Environment(\.yabaPalette) private var palette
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
                            Text("تم استلام بلاغك بنجاح ✓")
                                .font(YabaTypography.titleMediumExtraBold)
                                .foregroundColor(YabaColors.successGreen)

                            Text(response.messageAr)
                                .font(YabaTypography.bodyMedium)
                                .foregroundColor(palette.onSurface)

                            if !response.reportId.isEmpty {
                                Text("رقم المرجع: \(response.reportId)")
                                    .font(YabaTypography.labelLargeBold)
                                    .foregroundColor(palette.accentText)
                                    .yabaTabularNumerals()
                            }

                            YabaPrimaryButton("تم") {
                                dismiss()
                            }
                        }
                        .padding(16)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                .fill(YabaColors.successSurface)
                        )
                    } else {
                        Text("حتى لو شريحة تلفونك داخل الهاتف الضائع، أرسل هذا البلاغ وسيتواصل معك دعم يابه على الرقم البديل بعد التحقق.")
                            .font(YabaTypography.bodyMedium)
                            .foregroundColor(palette.onSurfaceVariant)

                        YabaTextField(
                            title: "رقم حسابك في يابه (الرقم الضائع)",
                            placeholder: "077X XXX XXXX",
                            text: $accountPhone,
                            keyboardType: .phonePad,
                            prefixBadge: "+964"
                        )

                        YabaTextField(
                            title: "رقم بديل للتواصل معك عليه",
                            placeholder: "078X XXX XXXX",
                            text: $contactPhone,
                            keyboardType: .phonePad,
                            prefixBadge: "+964"
                        )

                        YabaTextField(
                            title: "وصف الهاتف أو الغرض المفقود",
                            placeholder: "مثلاً: آيفون ١٥ أسود بكفر أزرق",
                            text: $itemDescription
                        )

                        YabaTextField(
                            title: "الاسم المسجل بالحساب (للتحقق)",
                            placeholder: "الاسم الكامل",
                            text: $accountNameHint
                        )

                        YabaTextField(
                            title: "منطقة الانطلاق أو النزول التقريبية",
                            placeholder: "مثلاً: المنصور - الكرادة",
                            text: $approxPickupOrDropoff
                        )

                        YabaTextField(
                            title: "وقت / تاريخ الرحلة التقريبي",
                            placeholder: "مثلاً: اليوم الساعة ٤ عصراً",
                            text: $approxTripDate
                        )

                        if let errorMessage {
                            Text(errorMessage)
                                .font(YabaTypography.bodySmallBold)
                                .foregroundColor(YabaColors.dangerRed)
                        }

                        YabaPrimaryButton("إرسال البلاغ", isLoading: isSubmitting) {
                            Task { await submit() }
                        }
                    }
                }
                .padding(YabaMetrics.Spacing.xl)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("بلاغ غرض أو هاتف مفقود من جهاز ثاني")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func submit() async {
        errorMessage = nil
        guard let normAccount = GeoMath.normalizeIraqiPhone(accountPhone) else {
            errorMessage = "يرجى إدخال رقم الهاتف المرتبط بحسابك بشكل صحيح (رقم عراقي)."
            return
        }
        guard let normAlt = GeoMath.normalizeIraqiPhone(contactPhone) else {
            errorMessage = "يرجى إدخال رقم هاتف بديل صحيح للتواصل معك عليه."
            return
        }
        let desc = itemDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        guard desc.count >= 3 else {
            errorMessage = "يرجى وصف الغرض المفقود (مثلاً: هاتف آيفون أسود أو محفظة)."
            return
        }
        let name = accountNameHint.trimmingCharacters(in: .whitespacesAndNewlines)
        let loc = approxPickupOrDropoff.trimmingCharacters(in: .whitespacesAndNewlines)
        let dt = approxTripDate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty || !loc.isEmpty || !dt.isEmpty else {
            errorMessage = "يرجى إدخال معلومة تحقق واحدة على الأقل (اسم الحساب أو موقع/تاريخ الرحلة التقريبي)."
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
            errorMessage = apiError.localizedMessage(isArabic: true)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: true)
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
            guard textField.isFirstResponder else { return }
            let end = textField.endOfDocument
            if let range = textField.textRange(from: end, to: end),
               textField.selectedTextRange != range {
                textField.selectedTextRange = range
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
            textField.text = normalized
            let end = textField.endOfDocument
            textField.selectedTextRange = textField.textRange(from: end, to: end)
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

    override func closestPosition(to point: CGPoint) -> UITextPosition? {
        endOfDocument
    }

    override func caretRect(for position: UITextPosition) -> CGRect { .zero }
    override func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [] }
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        action == #selector(UIResponderStandardEditActions.paste(_:))
    }
}
