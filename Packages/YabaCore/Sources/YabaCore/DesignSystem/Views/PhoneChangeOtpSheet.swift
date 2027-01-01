import SwiftUI

/// Shared 2-step 6-digit OTP Phone Change sheet (`YabaPassenger` & `YabaCaptain`).
public struct PhoneChangeOtpSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    private let apiClient: ApiClient
    private let onSuccess: (String) -> Void

    @State private var step: Int = 1
    @State private var newDigits: String = ""
    @State private var otpCode: String = ""
    @State private var pendingPhone: String = ""
    @State private var cooldownSeconds: Int = 0
    @State private var isSubmitting: Bool = false
    @State private var errorMessage: String?

    public init(apiClient: ApiClient, onSuccess: @escaping (String) -> Void) {
        self.apiClient = apiClient
        self.onSuccess = onSuccess
    }

    private var isDigitsValid: Bool {
        newDigits.count == 10 && newDigits.hasPrefix("7")
    }

    private var formattedPhone: String {
        "+964\(newDigits)"
    }

    public var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                if step == 1 {
                    Text(
                        language.tr(
                            "أدخل رقم الهاتف العراقي الجديد لإرسال رمز تحقق مكون من 6 أرقام.",
                            "Enter your new Iraqi phone number to receive a 6-digit verification code.",
                            "ژمارەی مۆبایلی نوێی عێراقی بنووسە بۆ ناردنی کۆدی دڵنیایی 6 ژمارەیی."
                        )
                    )
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)

                    HStack(spacing: 8) {
                        Text("+964")
                            .font(YabaTypography.labelLargeExtraBold)
                            .foregroundColor(palette.accentText)
                            .yabaTabularNumerals()
                        TextField("7XXXXXXXXX", text: $newDigits)
                            .keyboardType(.phonePad)
                            .font(YabaTypography.bodyLarge)
                            .foregroundColor(palette.onSurface)
                            .yabaTabularNumerals()
                            .onChange(of: newDigits) { val in
                                let filtered = String(val.filter(\.isNumber).prefix(10))
                                if filtered != val { newDigits = filtered }
                            }
                        Text("\(newDigits.count)/10")
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(isDigitsValid ? palette.accentText : palette.onSurfaceVariant)
                            .yabaTabularNumerals()
                    }
                    .environment(\.layoutDirection, .leftToRight)
                    .padding(.horizontal, 12)
                    .frame(height: 50)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(palette.surfaceVariant)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(isDigitsValid ? palette.accentText : palette.outline, lineWidth: 1)
                    )

                    if let errorMessage, !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(.red)
                    }

                    Button {
                        Task { await requestOtp() }
                    } label: {
                        HStack {
                            if isSubmitting { ProgressView().tint(.white) }
                            Text(language.tr("إرسال رمز التحقق", "Send Verification Code", "ناردنی کۆدی دڵنیایی"))
                                .font(YabaTypography.labelLargeExtraBold)
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isDigitsValid && !isSubmitting ? Color(hex: 0x0E5F47) : palette.outline)
                        )
                    }
                    .disabled(!isDigitsValid || isSubmitting)
                } else {
                    Text(language.tr("تم إرسال رمز التحقق إلى الرقم:", "Verification code sent to:", "کۆدی دڵنیایی نێردرا بۆ:"))
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(palette.onSurfaceVariant)

                    Text(pendingPhone.isEmpty ? formattedPhone : pendingPhone)
                        .font(YabaTypography.labelLargeExtraBold)
                        .foregroundColor(palette.accentText)
                        .yabaTabularNumerals()
                        .environment(\.layoutDirection, .leftToRight)

                    TextField("------", text: $otpCode)
                        .keyboardType(.numberPad)
                        .font(YabaTypography.titleMediumExtraBold)
                        .foregroundColor(palette.onSurface)
                        .yabaTabularNumerals()
                        .environment(\.layoutDirection, .leftToRight)
                        .onChange(of: otpCode) { val in
                            let filtered = String(val.filter(\.isNumber).prefix(6))
                            if filtered != val { otpCode = filtered }
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 50)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(palette.surfaceVariant)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(palette.outline, lineWidth: 1)
                        )

                    if let errorMessage, !errorMessage.isEmpty {
                        Text(errorMessage)
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(.red)
                    }

                    Button {
                        Task { await verifyOtp() }
                    } label: {
                        HStack {
                            if isSubmitting { ProgressView().tint(.white) }
                            Text(language.tr("تأكيد وتغيير الرقم", "Confirm & Change Number", "دڵنیاکردنەوە و گۆڕینی ژمارە"))
                                .font(YabaTypography.labelLargeExtraBold)
                        }
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(otpCode.count == 6 && !isSubmitting ? Color(hex: 0x0E5F47) : palette.outline)
                        )
                    }
                    .disabled(otpCode.count != 6 || isSubmitting)

                    Button {
                        Task { await requestOtp() }
                    } label: {
                        Text(
                            cooldownSeconds > 0
                                ? language.tr("إعادة الإرسال خلال \(cooldownSeconds)ث", "Resend in \(cooldownSeconds)s", "دووبارە ناردنەوە لە \(cooldownSeconds)چ")
                                : language.tr("إعادة إرسال الرمز", "Resend Code", "دووبارە ناردنەوەی کۆد")
                        )
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(cooldownSeconds == 0 ? palette.accentText : palette.onSurfaceVariant)
                    }
                    .frame(maxWidth: .infinity)
                    .disabled(cooldownSeconds > 0 || isSubmitting)
                }

                Spacer()
            }
            .padding(18)
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("تغيير رقم الهاتف", "Change Phone Number", "گۆڕینی ژمارەی مۆبایل"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        if !isSubmitting { dismiss() }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(palette.onSurface)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(palette.surfaceVariant))
                            .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                    }
                    .disabled(isSubmitting)
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
        .task(id: "\(step):\(cooldownSeconds)") {
            guard step == 2, cooldownSeconds > 0 else { return }
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if cooldownSeconds > 0 { cooldownSeconds -= 1 }
        }
    }

    private func requestOtp() async {
        let target = pendingPhone.isEmpty ? formattedPhone : pendingPhone
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }
        do {
            let cooldown = try await apiClient.requestPhoneChangeOtp(newPhone: target)
            pendingPhone = target
            cooldownSeconds = cooldown
            step = 2
        } catch {
            errorMessage = (error as? ApiError)?.localizedMessage(for: language) ?? error.localizedDescription
        }
    }

    private func verifyOtp() async {
        let target = pendingPhone.isEmpty ? formattedPhone : pendingPhone
        isSubmitting = true
        errorMessage = nil
        defer { isSubmitting = false }
        do {
            let updated = try await apiClient.verifyPhoneChangeOtp(newPhone: target, otpCode: otpCode)
            onSuccess(updated)
            dismiss()
        } catch {
            errorMessage = (error as? ApiError)?.localizedMessage(for: language) ?? error.localizedDescription
        }
    }
}
