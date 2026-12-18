import PhotosUI
import SwiftUI
import YabaCore

/// 1:1 Wallet, Payment Selection & Receipt Top-Up (`WalletAndPromos.kt` + `taxi-wallet`).
struct WalletAndPaymentsSheetView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    @Binding var selectedPayment: TripPaymentMethod
    @Binding var walletBalanceIqd: Int

    @State private var summary: PassengerWalletSummary?
    @State private var isLoading = true
    @State private var showTopupSheet = false
    @State private var errorMessage: String?

    var body: some View {
        let isArabic = language.isRTL

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Gradient Wallet Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(isArabic ? "محفظة تكسي يابا" : "Taxi Yaba Wallet")
                                .font(YabaTypography.titleMediumExtraBold)
                                .foregroundColor(YabaColors.pureWhite)
                            Spacer()
                            if summary?.wallet.isFrozen == true {
                                Text(isArabic ? "مجمّدة" : "Frozen")
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(YabaColors.pureWhite)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(YabaColors.dangerRed))
                            }
                        }

                        Text("\(summary?.wallet.balanceIqd ?? walletBalanceIqd) د.ع")
                            .font(YabaTypography.displayLarge)
                            .yabaTabularNumerals()
                            .foregroundColor(YabaColors.pureWhite)

                        Button {
                            showTopupSheet = true
                        } label: {
                            Label(isArabic ? "شحن الرصيد +" : "Top up wallet +", systemImage: "plus.circle.fill")
                                .font(YabaTypography.labelLargeExtraBold)
                                .foregroundColor(YabaColors.turquoiseDeep)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(YabaColors.pureWhite))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.card, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [YabaColors.turquoiseBright, YabaColors.turquoiseDeep],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )

                    Text(isArabic ? "اختر وسيلة الدفع المفضلة" : "Choose preferred payment method")
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(palette.onSurface)

                    ForEach(TripPaymentMethod.allCases) { method in
                        let active = selectedPayment == method
                        Button {
                            selectedPayment = method
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: method == .cash ? "banknote.fill" : "wallet.pass.fill")
                                    .foregroundColor(active ? YabaColors.pureWhite : YabaColors.turquoiseDeep)
                                    .frame(width: 36, height: 36)
                                    .background(Circle().fill(active ? YabaColors.turquoise : palette.accentBg))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(method.title(isArabic: isArabic))
                                        .font(YabaTypography.titleSmallExtraBold)
                                        .foregroundColor(palette.onSurface)
                                    Text(method.subtitle(walletBalanceIqd: summary?.wallet.balanceIqd ?? walletBalanceIqd, isArabic: isArabic))
                                        .font(YabaTypography.bodySmall)
                                        .foregroundColor(palette.onSurfaceVariant)
                                        .yabaTabularNumerals()
                                }

                                Spacer()

                                Image(systemName: active ? "checkmark.circle.fill" : "circle")
                                    .foregroundColor(active ? YabaColors.turquoise : palette.outline)
                            }
                            .padding(12)
                            .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(active ? palette.accentBg : palette.surface))
                            .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(active ? YabaColors.turquoise : palette.outline, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }

                    if isLoading {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                    } else if let requests = summary?.topupRequests, !requests.isEmpty {
                        Text(isArabic ? "طلبات الشحن الأخيرة" : "Recent top-up requests")
                            .font(YabaTypography.titleSmallExtraBold)
                        ForEach(requests) { req in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(req.amountIqd) د.ع · \(req.transferMethod)")
                                        .font(YabaTypography.labelLargeBold)
                                        .yabaTabularNumerals()
                                    if let reason = req.rejectionReason, !reason.isEmpty {
                                        Text(reason)
                                            .font(YabaTypography.bodySmall)
                                            .foregroundColor(YabaColors.dangerRed)
                                    }
                                }
                                Spacer()
                                Text(req.status)
                                    .font(YabaTypography.labelSmallBold)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(palette.surfaceVariant))
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 12).fill(palette.surface))
                        }
                    }

                    if let transactions = summary?.transactions, !transactions.isEmpty {
                        Text(isArabic ? "حركات المحفظة" : "Wallet transactions")
                            .font(YabaTypography.titleSmallExtraBold)
                        ForEach(transactions) { tx in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tx.note ?? tx.kind)
                                        .font(YabaTypography.bodyMediumBold)
                                    Text(String(tx.createdAt.prefix(16)).replacingOccurrences(of: "T", with: " "))
                                        .font(YabaTypography.labelSmall)
                                        .foregroundColor(palette.onSurfaceVariant)
                                }
                                Spacer()
                                Text("\(tx.amountIqd > 0 ? "+" : "")\(tx.amountIqd) د.ع")
                                    .font(YabaTypography.labelLargeExtraBold)
                                    .yabaTabularNumerals()
                                    .foregroundColor(tx.amountIqd >= 0 ? YabaColors.successGreen : YabaColors.dangerRed)
                            }
                            .padding(10)
                            .background(RoundedRectangle(cornerRadius: 12).fill(palette.surface))
                        }
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                    }

                    YabaPrimaryButton(isArabic ? "حفظ وسيلة الدفع" : "Save payment method") {
                        dismiss()
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(isArabic ? "المحفظة وطرق الدفع" : "Wallet & Payment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isArabic ? "إغلاق" : "Close") { dismiss() }
                }
            }
            .task {
                await refreshWallet()
            }
            .sheet(isPresented: $showTopupSheet) {
                TopupRequestSheet {
                    Task { await refreshWallet() }
                }
                .environmentObject(sessionStore)
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func refreshWallet() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let loaded = try await sessionStore.apiClient.fetchWalletSummary()
            summary = loaded
            walletBalanceIqd = loaded.wallet.balanceIqd
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(isArabic: language.isRTL)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: language.isRTL)
        }
    }
}

private struct TopupRequestSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    let onSubmitted: () -> Void

    @State private var amountText: String = "10000"
    @State private var method: String = "zaincash"
    @State private var senderRef: String = ""
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var receiptData: Data?
    @State private var isSubmitting = false
    @State private var errorMessage: String?

    private let methods: [(id: String, title: String)] = [
        ("zaincash", "زين كاش"),
        ("qi_card", "كي كارد / ماستر"),
        ("asiahawala", "آسيا حوالة"),
        ("bank_transfer", "تحويل مصرفي")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        ForEach([5000, 10000, 25000], id: \.self) { amt in
                            Button {
                                amountText = "\(amt)"
                            } label: {
                                Text("\(amt) د.ع")
                                    .font(YabaTypography.labelMediumBold)
                                    .yabaTabularNumerals()
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(amountText == "\(amt)" ? YabaColors.turquoise : palette.surface))
                                    .foregroundColor(amountText == "\(amt)" ? YabaColors.pureWhite : palette.onSurface)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    YabaTextField(title: "المبلغ (د.ع)", placeholder: "10000", text: $amountText, keyboardType: .numberPad)

                    Text("طريقة التحويل")
                        .font(YabaTypography.labelMediumBold)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], spacing: 8) {
                        ForEach(methods, id: \.id) { m in
                            let active = method == m.id
                            Button {
                                method = m.id
                            } label: {
                                Text(m.title)
                                    .font(YabaTypography.labelMediumBold)
                                    .foregroundColor(active ? YabaColors.pureWhite : palette.onSurface)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(active ? YabaColors.turquoise : palette.surface))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    YabaTextField(title: "رقم الحوالة / المرجع", placeholder: "أدخل رقم المرجع أو آخر 4 أرقام", text: $senderRef)

                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        HStack {
                            Image(systemName: receiptData == nil ? "photo.badge.plus" : "checkmark.circle.fill")
                                .foregroundColor(receiptData == nil ? YabaColors.turquoiseDeep : YabaColors.successGreen)
                            Text(receiptData == nil ? "رفع صورة إيصال التحويل" : "تم اختيار صورة الإيصال ✓")
                                .font(YabaTypography.titleSmallBold)
                                .foregroundColor(palette.onSurface)
                            Spacer()
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 14).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(YabaColors.turquoise, lineWidth: 1))
                    }

                    if let errorMessage {
                        Text(errorMessage)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                    }

                    YabaPrimaryButton("إرسال طلب الشحن للمراجعة", isLoading: isSubmitting) {
                        Task { await submit() }
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle("شحن محفظة يابا")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("إلغاء") { dismiss() }
                }
            }
            .onChange(of: selectedPhoto) { item in
                Task {
                    receiptData = try? await item?.loadTransferable(type: Data.self)
                }
            }
        }
        .environment(\.layoutDirection, .rightToLeft)
    }

    private func submit() async {
        errorMessage = nil
        guard let amount = Int(amountText.filter(\.isNumber)), amount >= 1000 else {
            errorMessage = "يرجى إدخال مبلغ صحيح (1,000 د.ع على الأقل)."
            return
        }
        guard let data = receiptData else {
            errorMessage = "يرجى اختيار صورة إيصال التحويل أولاً."
            return
        }
        isSubmitting = true
        defer { isSubmitting = false }
        do {
            _ = try await sessionStore.apiClient.requestWalletTopup(
                amountIqd: amount,
                transferMethod: method,
                senderReference: senderRef.trimmingCharacters(in: .whitespacesAndNewlines),
                receiptImageData: data
            )
            onSubmitted()
            dismiss()
        } catch let apiError as ApiError {
            errorMessage = apiError.localizedMessage(isArabic: true)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(isArabic: true)
        }
    }
}

/// 1:1 Promo Codes Sheet (`PromoCodesSheet` in `WalletAndPromos.kt` + server `preview_promo`).
struct PromoCodesSheetView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var sessionStore: PassengerSessionStore

    @Binding var activePromoCode: String
    @Binding var promoDiscountIqd: Int
    let baseFareIqd: Int
    let cityId: Int

    @State private var codeInput: String = ""
    @State private var isValidating = false
    @State private var statusError: String?

    var body: some View {
        let isArabic = language.isRTL

        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        YabaTextField(
                            title: "",
                            placeholder: isArabic ? "أدخل كود الخصم" : "Enter promo code",
                            text: $codeInput,
                            cornerRadius: YabaMetrics.Radius.input
                        )

                        Button {
                            Task { await applyCode(codeInput) }
                        } label: {
                            if isValidating {
                                ProgressView()
                                    .frame(width: 72, height: YabaMetrics.Height.textField)
                            } else {
                                Text(isArabic ? "تطبيق" : "Apply")
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .foregroundColor(YabaColors.pureWhite)
                                    .frame(width: 76, height: YabaMetrics.Height.textField)
                                    .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.input).fill(YabaColors.turquoise))
                            }
                        }
                        .disabled(isValidating || codeInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }

                    if let statusError {
                        Text(statusError)
                            .font(YabaTypography.bodySmallBold)
                            .foregroundColor(YabaColors.dangerRed)
                    }

                    Text(isArabic ? "العروض المتاحة" : "Available offers")
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(palette.onSurface)

                    ForEach(YabaPromoCoupon.baghdadDefaults) { coupon in
                        let isActive = activePromoCode.caseInsensitiveCompare(coupon.code) == .orderedSame
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(coupon.code)
                                    .font(YabaTypography.titleMediumExtraBold)
                                    .foregroundColor(palette.accentText)
                                Spacer()
                                Text(isArabic ? coupon.titleAr : coupon.titleEn)
                                    .font(YabaTypography.labelLargeExtraBold)
                                    .foregroundColor(YabaColors.successGreen)
                            }
                            Text(isArabic ? coupon.subtitleAr : coupon.subtitleEn)
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(palette.onSurfaceVariant)

                            Button {
                                codeInput = coupon.code
                                Task { await applyCode(coupon.code) }
                            } label: {
                                Text(isActive ? (isArabic ? "مفعّل حالياً ✓" : "Active ✓") : (isArabic ? "استخدام هذا الرمز" : "Use this code"))
                                    .font(YabaTypography.labelLargeExtraBold)
                                    .foregroundColor(isActive ? YabaColors.pureWhite : palette.accentText)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 40)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(isActive ? YabaColors.turquoise : palette.accentBg))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(palette.surface))
                        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(isActive ? YabaColors.turquoise : palette.outline, lineWidth: 1))
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(isArabic ? "الخصومات والبروموكود" : "Promos & Discounts")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isArabic ? "إغلاق" : "Close") { dismiss() }
                }
            }
            .onAppear {
                codeInput = activePromoCode
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func applyCode(_ raw: String) async {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !trimmed.isEmpty else { return }
        statusError = nil
        isValidating = true
        defer { isValidating = false }

        let amountToValidate = max(3500, baseFareIqd)
        do {
            let result = try await sessionStore.apiClient.previewPromo(
                code: trimmed,
                amountIqd: amountToValidate,
                cityId: cityId
            )
            if result.valid && result.discountIqd > 0 {
                activePromoCode = result.code.isEmpty ? trimmed : result.code
                promoDiscountIqd = result.discountIqd
                dismiss()
            } else {
                statusError = result.reasonAr ?? "كود الخصم غير صالح أو منتهي الصلاحية."
            }
        } catch let apiError as ApiError {
            statusError = apiError.localizedMessage(isArabic: language.isRTL)
        } catch {
            statusError = ApiError.networkUnavailable.localizedMessage(isArabic: language.isRTL)
        }
    }
}
