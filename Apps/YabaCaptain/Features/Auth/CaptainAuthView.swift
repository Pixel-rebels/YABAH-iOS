import Combine
import SwiftUI
import YabaCore

struct CaptainAuthView: View {
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    @State private var phoneInput: String = ""
    @State private var fullNameInput: String = ""
    @State private var otpDigits: [String] = Array(repeating: "", count: 6)
    @State private var isFourDigitOtp: Bool = false
    @State private var awaitingOtp: Bool = false
    @State private var resendSecondsRemaining: Int = 0
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?

    @FocusState private var focusedOtpIndex: Int?

    private var otpLength: Int { isFourDigitOtp ? 4 : 6 }
    private var assembledOtp: String { otpDigits.prefix(otpLength).joined() }
    private var isOtpComplete: Bool {
        otpDigits.prefix(otpLength).allSatisfy { $0.count == 1 && $0.allSatisfy(\.isNumber) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(CaptainColors.cream.opacity(0.14))
                                .frame(width: 48, height: 48)
                            Image(systemName: "steeringwheel")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(CaptainColors.cream)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(language.tr("بوابة كابتن يابه", "YABA Captain Portal"))
                                .font(YabaTypography.titleLargeExtraBold)
                                .foregroundColor(CaptainColors.textPrimary)
                            Text(language.tr("شريك القيادة في بغداد والعراق", "Driving Partner · Baghdad & Iraq"))
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(CaptainColors.cream)
                        }
                    }

                    Spacer()

                    Menu {
                        ForEach(YabaAppLanguage.allCases, id: \.self) { lang in
                            Button(lang.displayName) {
                                store.language = lang
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "globe")
                            Text(language.displayName)
                        }
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(CaptainColors.cream)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(CaptainColors.surfaceElevated))
                        .overlay(Capsule().stroke(CaptainColors.cardBorder, lineWidth: 1))
                    }
                }
                .padding(.top, 18)

                CaptainDarkCard(cornerRadius: 22, padding: 20) {
                    Text(
                        awaitingOtp
                            ? language.tr("تأكيد رمز التحقق", "Verify Code")
                            : language.tr("تسجيل دخول الكابتن", "Captain Sign In")
                    )
                    .font(YabaTypography.headlineSmall)
                    .foregroundColor(CaptainColors.textPrimary)

                    Text(
                        awaitingOtp
                            ? language.tr("أدخل الرمز المرسل إلى رقم هاتفك العراقي", "Enter the code sent to your Iraqi phone number")
                            : language.tr("سجّل برقمك العراقي للوصول إلى الرادار والأرباح وبوابة الوثائق.", "Sign in with your Iraqi phone number to access Radar, Earnings & Documents.")
                    )
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(CaptainColors.textMuted)

                    // Phone Input (Strict LTR for digits)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(language.tr("رقم الموبايل العراقي", "Iraqi Mobile Number"))
                            .font(YabaTypography.labelLarge)
                            .foregroundColor(CaptainColors.textSecondary)

                        HStack(spacing: 10) {
                            Text("+964")
                                .font(YabaTypography.titleSmallBold)
                                .foregroundColor(CaptainColors.cream)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.card))

                            TextField("07701234567", text: $phoneInput)
                                .font(YabaTypography.titleMedium)
                                .foregroundColor(CaptainColors.textPrimary)
                                .keyboardType(.phonePad)
                                .textContentType(.telephoneNumber)
                                .environment(\.layoutDirection, .leftToRight)
                                .multilineTextAlignment(.leading)
                                .disabled(awaitingOtp || isLoading)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CaptainColors.bgDeep))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1))
                    }

                    if !awaitingOtp {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(language.tr("الاسم الكامل (عند التسجيل لأول مرة)", "Full Name (for first-time captains)"))
                                .font(YabaTypography.labelMedium)
                                .foregroundColor(CaptainColors.textMuted)
                            TextField(language.tr("مثال: علي حسين", "e.g. Ali Hussein"), text: $fullNameInput)
                                .font(YabaTypography.bodyLarge)
                                .foregroundColor(CaptainColors.textPrimary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CaptainColors.bgDeep))
                                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1))
                                .disabled(isLoading)
                        }
                    }

                    if awaitingOtp {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 8) {
                                ForEach(0..<otpLength, id: \.self) { idx in
                                    TextField("", text: otpDigitBinding(for: idx))
                                        .font(YabaTypography.font(size: 20, weight: .bold))
                                        .foregroundColor(CaptainColors.textPrimary)
                                        .multilineTextAlignment(.center)
                                        .keyboardType(.numberPad)
                                        .textContentType(.oneTimeCode)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 54)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(CaptainColors.bgDeep)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(
                                                    focusedOtpIndex == idx ? CaptainColors.cream : CaptainColors.cardBorder,
                                                    lineWidth: focusedOtpIndex == idx ? 1.8 : 1
                                                )
                                        )
                                        .focused($focusedOtpIndex, equals: idx)
                                }
                            }
                            .environment(\.layoutDirection, .leftToRight)

                            HStack {
                                Button {
                                    isFourDigitOtp.toggle()
                                    resetOtpBoxes()
                                } label: {
                                    Text(
                                        isFourDigitOtp
                                            ? language.tr("لدي رمز من 6 أرقام", "I have a 6-digit code")
                                            : language.tr("لدي رمز من 4 أرقام", "I have a 4-digit code")
                                    )
                                    .font(YabaTypography.labelMediumBold)
                                    .foregroundColor(CaptainColors.cream)
                                }

                                Spacer()

                                if resendSecondsRemaining > 0 {
                                    Text(
                                        language.tr(
                                            "إعادة الإرسال بعد \(resendSecondsRemaining) ثانية",
                                            "Resend in \(resendSecondsRemaining)s"
                                        )
                                    )
                                    .font(YabaTypography.labelMedium)
                                    .foregroundColor(CaptainColors.textMuted)
                                    .yabaTabularNumerals()
                                } else {
                                    Button {
                                        Task { await requestOtp() }
                                    } label: {
                                        Text(language.tr("إعادة إرسال الرمز", "Resend code"))
                                            .font(YabaTypography.labelMediumBold)
                                            .foregroundColor(CaptainColors.greenBright)
                                    }
                                    .disabled(isLoading)
                                }
                            }
                        }
                    }

                    if let errorMessage, !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(CaptainColors.redSoftInk)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.redBg))
                    }

                    Button {
                        Task {
                            if awaitingOtp {
                                await verifyOtp()
                            } else {
                                await requestOtp()
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if isLoading {
                                ProgressView()
                                    .tint(CaptainColors.creamDarkInk)
                            } else {
                                Text(
                                    awaitingOtp
                                        ? language.tr("تأكيد الدخول", "Verify & Sign In")
                                        : language.tr("إرسال رمز التحقق", "Send Verification Code")
                                )
                                .font(YabaTypography.titleMediumExtraBold)
                            }
                        }
                        .foregroundColor(CaptainColors.creamDarkInk)
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(
                                    (!awaitingOtp || isOtpComplete) && !isLoading
                                        ? CaptainColors.cream
                                        : CaptainColors.cream.opacity(0.45)
                                )
                        )
                    }
                    .disabled(isLoading || (awaitingOtp && !isOtpComplete))

                    if awaitingOtp {
                        Button {
                            awaitingOtp = false
                            resetOtpBoxes()
                            errorMessage = nil
                        } label: {
                            Text(language.tr("تعديل رقم الهاتف", "Change phone number"))
                                .font(YabaTypography.labelLarge)
                                .foregroundColor(CaptainColors.textMuted)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                        }
                    }
                }
            }
            .padding(20)
        }
        .background(CaptainColors.bgDeep.ignoresSafeArea())
        .task(id: awaitingOtp ? resendSecondsRemaining : -1) {
            guard awaitingOtp, resendSecondsRemaining > 0 else { return }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if !Task.isCancelled && resendSecondsRemaining > 0 {
                resendSecondsRemaining -= 1
            }
        }
    }

    private func otpDigitBinding(for index: Int) -> Binding<String> {
        Binding(
            get: {
                guard index >= 0 && index < otpDigits.count else { return "" }
                return otpDigits[index]
            },
            set: { newValue in
                guard index >= 0 && index < otpLength else { return }
                let filtered = newValue.filter(\.isNumber)
                if filtered.isEmpty {
                    otpDigits[index] = ""
                    if index > 0 {
                        focusedOtpIndex = index - 1
                    }
                    return
                }
                if filtered.count > 1 {
                    let chars = Array(filtered.prefix(otpLength - index))
                    for (offset, ch) in chars.enumerated() where (index + offset) < otpLength {
                        otpDigits[index + offset] = String(ch)
                    }
                    let next = min(otpLength - 1, index + chars.count)
                    focusedOtpIndex = isOtpComplete ? nil : next
                } else {
                    otpDigits[index] = String(filtered.prefix(1))
                    if index + 1 < otpLength {
                        focusedOtpIndex = index + 1
                    } else {
                        focusedOtpIndex = nil
                    }
                }
            }
        )
    }

    private func resetOtpBoxes() {
        otpDigits = Array(repeating: "", count: 6)
        focusedOtpIndex = 0
    }

    private func requestOtp() async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            let ban = try? await store.apiClient.checkPhoneBanStatus(rawPhone: phoneInput)
            if ban?.isBanned == true {
                errorMessage = ban?.banReasonAr ?? language.tr("تم حظر رقمك من الدخول إلى يابه.", "Your phone number is banned.")
                return
            }
            _ = try await store.apiClient.requestPhoneOTP(rawPhone: phoneInput)
            awaitingOtp = true
            resendSecondsRemaining = 60
            resetOtpBoxes()
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(isArabic: language.isRTL)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: language.isRTL)
        }
    }

    private func verifyOtp() async {
        guard isOtpComplete else { return }
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            let session = try await store.apiClient.verifyPhoneOTP(
                rawPhone: phoneInput,
                code: assembledOtp
            )
            if !fullNameInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && session.fullName.isEmpty {
                try? await store.apiClient.updateProfileName(fullName: fullNameInput)
            }
            await store.activateAuthenticatedSession(session)
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(isArabic: language.isRTL)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: language.isRTL)
        }
    }
}
