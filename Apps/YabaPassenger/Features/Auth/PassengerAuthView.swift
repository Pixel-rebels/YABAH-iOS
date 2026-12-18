import SwiftUI
import YabaCore

/// 1:1 SwiftUI parity with `YabaAuthFlowScreen` (`AuthFlowScreens.kt`).
struct PassengerAuthView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    @State private var phoneInput: String = ""
    @State private var fullNameInput: String = ""
    @State private var isSignUpMode: Bool = false
    @State private var awaitingOtp: Bool = false
    @State private var otpDigits: [String] = ["", "", "", ""]
    @State private var resendCountdown: Int = 60
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?
    @State private var showLostItemSheet: Bool = false

    @FocusState private var focusedOtpIndex: Int?

    private var isPhoneValid: Bool {
        GeoMath.normalizeIraqiPhone(phoneInput) != null
    }

    private var combinedOtpCode: String {
        otpDigits.joined()
    }

    var body: some View {
        let isArabic = language.isRTL

        ZStack {
            LinearGradient(
                colors: [palette.surface, palette.background],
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
        .sheet(isPresented: $showLostItemSheet) {
            AlternateDeviceLostItemSheet()
                .environmentObject(sessionStore)
        }
    }

    // MARK: - WelcomeLoginView (mirrors `AuthFlowScreens.kt`)

    @ViewBuilder
    private func welcomeLoginView(isArabic: Bool) -> some View {
        ScrollView {
            VStack(spacing: YabaMetrics.Spacing.lg) {
                HStack {
                    Spacer()
                    Button(isArabic ? "EN" : "عربي") {
                        sessionStore.language = isArabic ? .english : .arabic
                    }
                    .font(YabaTypography.labelLarge)
                    .fontWeight(.heavy)
                    .foregroundColor(palette.accentText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(palette.accentBg))
                }

                // Brand Pill (`تكسي يابا`)
                Text(isArabic ? "تكسي يابا" : "Taxi Yaba")
                    .font(YabaTypography.titleMedium)
                    .fontWeight(.heavy)
                    .foregroundColor(YabaColors.pureWhite)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(YabaColors.turquoise))
                    .shadow(color: YabaColors.turquoise.opacity(0.28), radius: 8, y: 4)

                // Car Illustration Card (150pt height, 26pt radius)
                YabaCarIllustrationCard()

                Text(isArabic ? "وين وجهتك اليوم؟" : "Where to today?")
                    .font(YabaTypography.headlineMedium)
                    .fontWeight(.heavy)
                    .foregroundColor(palette.onSurface)
                    .multilineTextAlignment(.center)

                Text(
                    isArabic
                        ? "مشاوير سريعة وآمنة داخل بغداد بتسعيرة واضحة"
                        : "Fast, safe Baghdad rides with clear pricing"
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

                    if let errorMessage, !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmall)
                            .fontWeight(.bold)
                            .foregroundColor(YabaColors.dangerRed)
                    }

                    YabaPrimaryButton(
                        isArabic ? "استمرار" : "Continue",
                        isLoading: isLoading,
                        height: YabaMetrics.Height.primaryButton
                    ) {
                        Task { await handleRequestOtpOrDevAuth(isArabic: isArabic) }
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
                        .font(YabaTypography.titleSmall)
                        .fontWeight(.heavy)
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

                Button {
                    showLostItemSheet = true
                } label: {
                    Text(
                        isArabic
                            ? "فقدت غرضك؟ بلّغ من جهاز آخر"
                            : "Lost an item? Report from another device"
                    )
                    .font(YabaTypography.labelLarge)
                    .fontWeight(.bold)
                    .foregroundColor(palette.accentText)
                }
                .padding(.top, 4)
            }
            .padding(.horizontal, YabaMetrics.Spacing.authHorizontal)
            .padding(.vertical, YabaMetrics.Spacing.xl)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - OtpVerification4DigitView (mirrors `AuthFlowScreens.kt`)

    @ViewBuilder
    private func otpVerificationView(isArabic: Bool) -> some View {
        let displayPhone = GeoMath.normalizeIraqiPhone(phoneInput) ?? "+964 \(phoneInput)"

        ScrollView {
            VStack(alignment: .leading, spacing: YabaMetrics.Spacing.lg) {
                HStack(spacing: YabaMetrics.Spacing.sm) {
                    Button {
                        errorMessage = nil
                        awaitingOtp = false
                        otpDigits = ["", "", "", ""]
                    } label: {
                        Image(systemName: isArabic ? "arrow.forward" : "arrow.backward")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(palette.onSurface)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(palette.surface))
                            .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                    }
                    .disabled(isLoading)

                    Text(isArabic ? "رمز التحقق" : "Verification Code")
                        .font(YabaTypography.titleLarge)
                        .fontWeight(.heavy)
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
                            : "Enter the 4-digit code sent to \(displayPhone)"
                    )
                    .font(YabaTypography.titleSmall)
                    .fontWeight(.bold)
                    .foregroundColor(palette.onSurface)
                    .multilineTextAlignment(.center)

                    // 4 OTP Boxes (always LTR for digits)
                    HStack(spacing: YabaMetrics.Spacing.md) {
                        ForEach(0..<4, id: \.self) { index in
                            let value = otpDigits[index]
                            let isFilled = !value.isEmpty

                            ZStack {
                                if value.isEmpty {
                                    Text("•")
                                        .font(YabaTypography.headlineSmall)
                                        .foregroundColor(palette.onSurfaceVariant)
                                }

                                TextField("", text: Binding(
                                    get: { otpDigits[index] },
                                    set: { raw in
                                        handleOtpChange(raw, at: index)
                                    }
                                ))
                                .keyboardType(.numberPad)
                                .textContentType(.oneTimeCode)
                                .multilineTextAlignment(.center)
                                .font(YabaTypography.headlineSmall)
                                .fontWeight(.heavy)
                                .foregroundColor(palette.onSurface)
                                .focused($focusedOtpIndex, equals: index)
                                .yabaTabularNumerals()
                            }
                            .frame(width: YabaMetrics.Size.otpBox, height: YabaMetrics.Size.otpBox)
                            .background(
                                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                    .fill(isFilled ? palette.accentBg : palette.surfaceVariant)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                                    .stroke(
                                        isFilled ? palette.primary : palette.outline,
                                        lineWidth: isFilled ? 2 : 1
                                    )
                            )
                        }
                    }
                    .environment(\.layoutDirection, .leftToRight)

                    if let errorMessage, !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmall)
                            .fontWeight(.bold)
                            .foregroundColor(YabaColors.dangerRed)
                    }

                    YabaPrimaryButton(
                        isArabic ? "تأكيد الدخول" : "Verify & sign in",
                        isLoading: isLoading,
                        isEnabled: combinedOtpCode.count == 4
                    ) {
                        Task { await handleVerifyOtp(isArabic: isArabic) }
                    }

                    Button {
                        Task { await handleResendOtp(isArabic: isArabic) }
                    } label: {
                        Text(
                            resendCountdown > 0
                                ? (isArabic ? "إعادة الإرسال بعد \(resendCountdown) ثانية" : "Resend in \(resendCountdown)s")
                                : (isArabic ? "إعادة إرسال الرمز" : "Resend code")
                        )
                        .font(YabaTypography.labelLarge)
                        .fontWeight(.bold)
                        .foregroundColor(resendCountdown == 0 ? palette.accentText : palette.onSurfaceVariant)
                        .frame(maxWidth: .infinity)
                        .frame(height: YabaMetrics.Height.resendButton)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.input, style: .continuous)
                                .stroke(palette.primary.opacity(0.4), lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(isLoading || resendCountdown > 0)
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
            focusedOtpIndex = 0
        }
        .task(id: awaitingOtp) {
            guard awaitingOtp else { return }
            while awaitingOtp && resendCountdown > 0 {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                if resendCountdown > 0 { resendCountdown -= 1 }
            }
        }
    }

    // MARK: - Actions

    private func handleOtpChange(_ raw: String, at index: Int) {
        let clean = raw.filter(\.isNumber)
        if clean.count >= 4 {
            let chars = Array(clean.prefix(4))
            for i in 0..<4 {
                otpDigits[i] = String(chars[i])
            }
            focusedOtpIndex = 3
        } else if let last = clean.last {
            otpDigits[index] = String(last)
            if index < 3 {
                focusedOtpIndex = index + 1
            }
        } else {
            otpDigits[index] = ""
            if index > 0 {
                focusedOtpIndex = index - 1
            }
        }
    }

    private func handleRequestOtpOrDevAuth(isArabic: Bool) async {
        errorMessage = nil
        guard isPhoneValid else {
            errorMessage = isArabic
                ? "أدخل رقم موبايل عراقي صحيح (مثال: 07701234567)"
                : "Enter a valid Iraqi mobile number"
            return
        }
        if isSignUpMode && fullNameInput.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 {
            errorMessage = isArabic
                ? "أدخل اسمك الكامل لإتمام إنشاء الحساب"
                : "Enter your full name to create an account"
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let ban = try? await sessionStore.apiClient.checkPhoneBanStatus(rawPhone: phoneInput)
            if ban?.isBanned == true {
                errorMessage = ban?.reasonAr ?? (isArabic ? "تم حظر رقمك من الدخول إلى يابه." : "Your number is suspended.")
                return
            }

            _ = try await sessionStore.apiClient.requestPhoneOTP(rawPhone: phoneInput)
            resendCountdown = 60
            awaitingOtp = true
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(isArabic: isArabic)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: isArabic)
        }
    }

    private func handleVerifyOtp(isArabic: Bool) async {
        errorMessage = nil
        guard combinedOtpCode.count == 4 else {
            errorMessage = isArabic
                ? "أدخل رمز التحقق المكوّن من 4 أرقام"
                : "Enter the 4-digit verification code"
            return
        }

        isLoading = true
        defer { isLoading = false }

        do {
            let session = try await sessionStore.apiClient.verifyPhoneOTP(
                rawPhone: phoneInput,
                code: combinedOtpCode
            )
            sessionStore.currentSession = session
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(isArabic: isArabic)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: isArabic)
        }
    }

    private func handleResendOtp(isArabic: Bool) async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            _ = try await sessionStore.apiClient.requestPhoneOTP(rawPhone: phoneInput)
            resendCountdown = 60
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(isArabic: isArabic)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: isArabic)
        }
    }
}

// MARK: - Stylized Car Illustration Card (`YabaCarIllustrationCard` in `AuthFlowScreens.kt`)

private struct YabaCarIllustrationCard: View {
    @Environment(\.yabaPalette) private var palette

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Canvas { context, size in
                // Soft turquoise ambient halo
                let haloRadius = min(size.width, size.height) * 0.44
                let haloCenter = CGPoint(x: size.width * 0.5, y: size.height * 0.48)
                let haloRect = CGRect(
                    x: haloCenter.x - haloRadius,
                    y: haloCenter.y - haloRadius,
                    width: haloRadius * 2,
                    height: haloRadius * 2
                )
                context.fill(Path(ellipseIn: haloRect), with: .color(YabaColors.turquoise.opacity(0.14)))

                // Road line
                var road = Path()
                road.move(to: CGPoint(x: size.width * 0.12, y: size.height * 0.78))
                road.addLine(to: CGPoint(x: size.width * 0.88, y: size.height * 0.78))
                context.stroke(road, with: .color(YabaColors.turquoise.opacity(0.35)), lineWidth: 3)

                // Sedan body
                let bodyW = size.width * 0.44
                let bodyH = size.height * 0.24
                let left = (size.width - bodyW) / 2
                let top = size.height * 0.52
                let bodyRect = CGRect(x: left, y: top, width: bodyW, height: bodyH)
                context.fill(
                    Path(roundedRect: bodyRect, cornerRadius: 12),
                    with: .color(YabaColors.turquoise)
                )

                // Cabin roof
                var roof = Path()
                roof.move(to: CGPoint(x: left + bodyW * 0.18, y: top))
                roof.addLine(to: CGPoint(x: left + bodyW * 0.32, y: top - bodyH * 0.72))
                roof.addLine(to: CGPoint(x: left + bodyW * 0.72, y: top - bodyH * 0.72))
                roof.addLine(to: CGPoint(x: left + bodyW * 0.86, y: top))
                roof.closeSubpath()
                context.fill(roof, with: .color(YabaColors.darkCharcoal))

                // Wheels
                let wheelR: CGFloat = 9
                let leftWheel = CGRect(
                    x: left + bodyW * 0.24 - wheelR,
                    y: top + bodyH - wheelR,
                    width: wheelR * 2,
                    height: wheelR * 2
                )
                let rightWheel = CGRect(
                    x: left + bodyW * 0.76 - wheelR,
                    y: top + bodyH - wheelR,
                    width: wheelR * 2,
                    height: wheelR * 2
                )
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
        }
        .frame(maxWidth: .infinity)
        .frame(height: YabaMetrics.Height.carIllustration)
        .background(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.illustration, style: .continuous)
                .fill(palette.accentBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: YabaMetrics.Radius.illustration, style: .continuous)
                .stroke(YabaColors.turquoise.opacity(0.25), lineWidth: 1)
        )
    }
}

// MARK: - Alternate-Device Lost Item Sheet (`taxi-lost-item-recovery`)

private struct AlternateDeviceLostItemSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    @State private var accountPhone = ""
    @State private var contactPhone = ""
    @State private var itemDescription = ""
    @State private var isSubmitting = false
    @State private var resultMessage: String?

    var body: some View {
        let isArabic = language.isRTL

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: YabaMetrics.Spacing.md) {
                    Text(
                        isArabic
                            ? "أدخل رقم حسابك، رقم تواصل بديل، ووصف الغرض المفقود ليتواصل معك فريق دعم يابه."
                            : "Enter your account phone, an alternate contact number, and a description of the lost item."
                    )
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(palette.onSurfaceVariant)

                    YabaTextField(
                        title: isArabic ? "رقم هاتف الحساب" : "Account phone",
                        placeholder: "07701234567",
                        text: $accountPhone,
                        keyboardType: .phonePad,
                        prefixBadge: "+964"
                    )

                    YabaTextField(
                        title: isArabic ? "رقم تواصل بديل" : "Alternate contact phone",
                        placeholder: "07801234567",
                        text: $contactPhone,
                        keyboardType: .phonePad,
                        prefixBadge: "+964"
                    )

                    YabaTextField(
                        title: isArabic ? "وصف الغرض المفقود" : "Item description",
                        placeholder: isArabic ? "مثال: حقيبة سوداء صغيرة" : "e.g. Small black bag",
                        text: $itemDescription
                    )

                    if let resultMessage {
                        Text(resultMessage)
                            .font(YabaTypography.bodySmall)
                            .fontWeight(.bold)
                            .foregroundColor(palette.accentText)
                    }

                    YabaPrimaryButton(
                        isArabic ? "إرسال البلاغ" : "Submit report",
                        isLoading: isSubmitting,
                        isEnabled: !accountPhone.isEmpty && !contactPhone.isEmpty && !itemDescription.isEmpty
                    ) {
                        Task { await submit(isArabic: isArabic) }
                    }
                }
                .padding(YabaMetrics.Spacing.xl)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(isArabic ? "الإبلاغ عن مفقودات" : "Lost item report")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isArabic ? "إغلاق" : "Close") { dismiss() }
                }
            }
        }
    }

    private func submit(isArabic: Bool) async {
        isSubmitting = true
        defer { isSubmitting = false }
        let req = LostItemRecoveryRequest(
            accountPhone: GeoMath.normalizeIraqiPhone(accountPhone) ?? accountPhone,
            contactPhone: GeoMath.normalizeIraqiPhone(contactPhone) ?? contactPhone,
            itemDescription: itemDescription
        )
        do {
            let res = try await sessionStore.apiClient.submitLostItemRecovery(req)
            resultMessage = res.messageAr
        } catch let apiError as ApiError {
            resultMessage = apiError.localizedMessage(isArabic: isArabic)
        } catch {
            resultMessage = ApiError.networkUnavailable.localizedMessage(isArabic: isArabic)
        }
    }
}
