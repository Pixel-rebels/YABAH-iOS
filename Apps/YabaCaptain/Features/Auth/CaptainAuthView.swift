import SwiftUI
import YabaCore

struct CaptainAuthView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var sessionStore: CaptainSessionStore

    @State private var phoneInput: String = ""
    @State private var otpCode: String = ""
    @State private var awaitingOtp: Bool = false
    @State private var isLoading: Bool = false
    @State private var errorMessage: String?

    var body: some View {
        let isArabic = language.isRTL

        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Image(systemName: "steeringwheel")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(palette.primary)
                            .padding(14)
                            .background(Circle().fill(palette.primaryContainer))

                        Spacer()

                        Button(isArabic ? "EN" : "عربي") {
                            sessionStore.language = isArabic ? .english : .arabic
                        }
                        .font(YabaTypography.labelLarge)
                        .foregroundColor(palette.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(palette.primaryContainer))
                    }

                    Text(isArabic ? "بوابة كابتن يابه" : "YABA Captain Portal")
                        .font(YabaTypography.headlineLarge)
                        .foregroundColor(palette.onSurface)

                    Text(
                        isArabic
                            ? "سجّل دخولك برقم هاتفك لاستقبال طلبات الركاب وإدارة حسابك."
                            : "Sign in with your Iraqi phone number to go online and accept rides."
                    )
                    .font(YabaTypography.bodyLarge)
                    .foregroundColor(palette.onSurfaceVariant)
                }
                .padding(.top, 24)

                VStack(alignment: .leading, spacing: 16) {
                    YabaTextField(
                        title: isArabic ? "رقم الهاتف العراقي" : "Iraqi Phone Number",
                        placeholder: "07701234567",
                        text: $phoneInput,
                        keyboardType: .phonePad,
                        textContentType: .telephoneNumber,
                        systemImage: "phone.fill",
                        errorMessage: awaitingOtp ? nil : errorMessage
                    )
                    .disabled(awaitingOtp)

                    if awaitingOtp {
                        YabaTextField(
                            title: isArabic ? "رمز التحقق (OTP)" : "Verification Code (OTP)",
                            placeholder: "123456",
                            text: $otpCode,
                            keyboardType: .numberPad,
                            textContentType: .oneTimeCode,
                            systemImage: "lock.shield.fill",
                            errorMessage: errorMessage
                        )
                    }

                    YabaPrimaryButton(
                        awaitingOtp
                            ? (isArabic ? "دخول الكابتن" : "Verify & Sign In")
                            : (isArabic ? "إرسال رمز التحقق" : "Send Verification Code"),
                        isLoading: isLoading,
                        backgroundColor: YabaColors.darkCharcoal
                    ) {
                        Task { await handleSubmit() }
                    }

                    if awaitingOtp {
                        Button(isArabic ? "تعديل رقم الهاتف" : "Change phone number") {
                            awaitingOtp = false
                            otpCode = ""
                            errorMessage = nil
                        }
                        .font(YabaTypography.labelLarge)
                        .foregroundColor(palette.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .padding(20)
                .background(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .fill(palette.surface)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 20, style: .continuous)
                        .stroke(palette.outline, lineWidth: 1)
                )
            }
            .padding(20)
        }
        .background(palette.background.ignoresSafeArea())
    }

    private func handleSubmit() async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }

        do {
            if !awaitingOtp {
                _ = try await sessionStore.apiClient.requestPhoneOTP(rawPhone: phoneInput)
                awaitingOtp = true
            } else {
                let session = try await sessionStore.apiClient.verifyPhoneOTP(
                    rawPhone: phoneInput,
                    code: otpCode
                )
                sessionStore.currentSession = session
            }
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(isArabic: language.isRTL)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: language.isRTL)
        }
    }
}
