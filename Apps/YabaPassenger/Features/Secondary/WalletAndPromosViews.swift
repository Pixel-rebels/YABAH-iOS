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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // Gradient Wallet Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Text(language.tr("محفظة تكسي يابا", "Taxi Yaba Wallet"))
                                .font(YabaTypography.titleMediumExtraBold)
                                .foregroundColor(YabaColors.pureWhite)
                            Spacer()
                            if summary?.wallet.isFrozen == true {
                                Text(language.tr("مجمّدة", "Frozen"))
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(YabaColors.pureWhite)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(YabaColors.dangerRed))
                            }
                        }

                        Text(language.currency(summary?.wallet.balanceIqd ?? walletBalanceIqd))
                            .font(YabaTypography.displayLarge)
                            .yabaTabularNumerals()
                            .foregroundColor(YabaColors.pureWhite)

                        Button {
                            showTopupSheet = true
                        } label: {
                            Label(language.tr("شحن الرصيد +", "Top up wallet +"), systemImage: "plus.circle.fill")
                                .font(YabaTypography.labelLargeExtraBold)
                                .foregroundColor(YabaColors.baghdadGreenDeep)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(YabaColors.sandBeigeLight))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.card, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [YabaColors.baghdadGreenLight, YabaColors.baghdadGreenDeep],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: YabaMetrics.Radius.card, style: .continuous)
                            .stroke(YabaColors.sandBeige.opacity(0.32), lineWidth: 1)
                    )

                    Text(language.tr("اختر وسيلة الدفع المفضلة", "Choose preferred payment method"))
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(palette.onSurface)

                    ForEach(TripPaymentMethod.allCases) { method in
                        let active = selectedPayment == method
                        Button {
                            selectedPayment = method
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: method == .cash ? "banknote.fill" : "wallet.pass.fill")
                                    .foregroundColor(active ? YabaColors.pureWhite : palette.accentText)
                                    .frame(width: 36, height: 36)
                                    .background(Circle().fill(active ? YabaColors.turquoise : palette.accentBg))

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(method.title(for: language))
                                        .font(YabaTypography.titleSmallExtraBold)
                                        .foregroundColor(palette.onSurface)
                                    Text(method.subtitle(walletBalanceIqd: summary?.wallet.balanceIqd ?? walletBalanceIqd, for: language))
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
                        Text(language.tr("طلبات الشحن الأخيرة", "Recent top-up requests"))
                            .font(YabaTypography.titleSmallExtraBold)
                        ForEach(requests) { req in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(language.currency(req.amountIqd)) · \(req.transferMethod)")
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
                        Text(language.tr("حركات المحفظة", "Wallet transactions"))
                            .font(YabaTypography.titleSmallExtraBold)
                        ForEach(transactions) { tx in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(tx.note ?? tx.kind)
                                        .font(YabaTypography.bodyMediumBold)
                                    Text(YabaDateParser.formatLocalDateTime(tx.createdAt))
                                        .font(YabaTypography.labelSmall)
                                        .foregroundColor(palette.onSurfaceVariant)
                                }
                                Spacer()
                                let sign = tx.amountIqd > 0 ? "+" : ""
                                Text("\(sign)\(language.currency(tx.amountIqd))")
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

                    YabaPrimaryButton(language.tr("حفظ وسيلة الدفع", "Save payment method")) {
                        dismiss()
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("المحفظة وطرق الدفع", "Wallet & Payment"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(palette.onSurface)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(palette.surfaceVariant))
                            .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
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
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }
}

private struct TopupRequestSheet: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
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

    private var methods: [(id: String, title: String)] {
        [
            ("zaincash", language.tr("زين كاش", "ZainCash")),
            ("qi_card", language.tr("كي كارد / ماستر", "QiCard / Mastercard")),
            ("asiahawala", language.tr("آسيا حوالة", "AsiaHawala")),
            ("bank_transfer", language.tr("تحويل مصرفي", "Bank transfer"))
        ]
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        ForEach([5000, 10000, 25000], id: \.self) { amt in
                            Button {
                                amountText = "\(amt)"
                            } label: {
                                Text(language.currency(amt))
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

                    YabaTextField(title: language.tr("المبلغ (د.ع)", "Amount (IQD)"), placeholder: "10000", text: $amountText, keyboardType: .numberPad)

                    Text(language.tr("طريقة التحويل", "Transfer method"))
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

                    YabaTextField(
                        title: language.tr("رقم الحوالة / المرجع", "Transfer / Reference number"),
                        placeholder: language.tr("أدخل رقم المرجع أو آخر 4 أرقام", "Enter reference or last 4 digits"),
                        text: $senderRef
                    )

                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        HStack {
                            Image(systemName: receiptData == nil ? "photo.badge.plus" : "checkmark.circle.fill")
                                .foregroundColor(receiptData == nil ? palette.accentText : palette.success)
                            Text(
                                receiptData == nil
                                    ? language.tr("رفع صورة إيصال التحويل", "Upload transfer receipt")
                                    : language.tr("تم اختيار صورة الإيصال ✓", "Receipt image selected ✓")
                            )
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

                    YabaPrimaryButton(language.tr("إرسال طلب الشحن للمراجعة", "Submit top-up for review"), isLoading: isSubmitting) {
                        Task { await submit() }
                    }
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("شحن محفظة يابا", "Top up Yaba Wallet"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(palette.onSurface)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(palette.surfaceVariant))
                            .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .onChange(of: selectedPhoto) { item in
                Task {
                    receiptData = try? await item?.loadTransferable(type: Data.self)
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func submit() async {
        guard !isSubmitting else { return }
        errorMessage = nil
        guard let amount = Int(amountText.filter(\.isNumber)), amount >= 1000 else {
            errorMessage = language.tr("يرجى إدخال مبلغ صحيح (1,000 د.ع على الأقل).", "Please enter a valid amount (at least 1,000 IQD).")
            return
        }
        guard let data = receiptData else {
            errorMessage = language.tr("يرجى اختيار صورة إيصال التحويل أولاً.", "Please select a transfer receipt image first.")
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
            errorMessage = apiError.localizedMessage(for: language)
        } catch {
            errorMessage = ApiError.networkUnavailable.localizedMessage(for: language)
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
    var vipStatus: UserVipStatus? = nil

    @State private var codeInput: String = ""
    @State private var isValidating = false
    @State private var statusError: String?
    @State private var copiedReferralCode = false
    @State private var serverPromos: [ActivePromoItem] = []
    @State private var isLoadingPromos = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        YabaTextField(
                            title: "",
                            placeholder: language.tr("أدخل كود الخصم", "Enter promo code"),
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
                                Text(language.tr("تطبيق", "Apply"))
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

                    // VIP 1-10 & Captain Recruitment Card
                    if let vip = vipStatus {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text(language.tr("مستواك الدائم VIP \(vip.currentLevel)", "Your Permanent VIP \(vip.currentLevel)"))
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .foregroundColor(YabaColors.baghdadGreenDeep)
                                Spacer()
                                Text("\(vip.currentXp) / \(vip.nextLevelRequiredXp) XP")
                                    .font(YabaTypography.labelSmallBold)
                                    .yabaTabularNumerals()
                                    .foregroundColor(YabaColors.baghdadGreen)
                            }
                            ProgressView(value: vip.xpProgressRatio)
                                .tint(YabaColors.baghdadGreen)
                            if vip.isFrozen {
                                Text(language.tr("خصمك الدائم متجمد مؤقتاً — أكمل رحلة واحدة لإعادة تفعيله فوراً", "Permanent VIP discount temporarily paused — complete 1 trip to reactivate."))
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(YabaColors.dangerRed)
                            }
                            Button {
                                UIPasteboard.general.string = vip.referralCode
                                copiedReferralCode = true
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "gift.fill")
                                        .foregroundColor(YabaColors.historicGold)
                                    Text(copiedReferralCode
                                         ? language.tr("تم نسخ كود الدعوة (\(vip.referralCode)) ✓", "Copied (\(vip.referralCode)) ✓")
                                         : language.tr("اربح رحلات مجانية من خلال دعوة سائق", "Earn free rides by inviting a driver"))
                                        .font(YabaTypography.labelLargeExtraBold)
                                        .foregroundColor(YabaColors.pureWhite)
                                    Spacer()
                                    Text("+2,500 XP")
                                        .font(YabaTypography.labelSmallExtraBold)
                                        .foregroundColor(YabaColors.baghdadGreenDeep)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(YabaColors.sandBeige))
                                }
                                .padding(12)
                                .background(RoundedRectangle(cornerRadius: 12).fill(YabaColors.baghdadGreen))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).fill(YabaColors.mintSoft))
                        .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.button).stroke(YabaColors.baghdadGreen.opacity(0.28), lineWidth: 1))
                    }

                    Text(language.tr("العروض المتاحة", "Available offers"))
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(palette.onSurface)

                    if isLoadingPromos {
                        ProgressView()
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    } else if serverPromos.isEmpty {
                        Text(language.tr("لا توجد عروض نشطة حالياً — يمكنك إدخال كود خصم يدوياً أعلاه.", "No active server promos right now — enter a promo code above."))
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)
                    } else {
                        ForEach(serverPromos) { coupon in
                            let isActive = activePromoCode.caseInsensitiveCompare(coupon.code) == .orderedSame
                            let valueLabel = coupon.discountType == "percent"
                                ? "\(coupon.discountValue)%"
                                : BaghdadPeriodClock.formatIqd(coupon.discountValue, language: language)
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text(coupon.code)
                                        .font(YabaTypography.titleMediumExtraBold)
                                        .foregroundColor(palette.accentText)
                                    Spacer()
                                    Text(valueLabel)
                                        .font(YabaTypography.labelLargeExtraBold)
                                        .foregroundColor(YabaColors.successGreen)
                                }
                                Text(coupon.descriptionAr ?? coupon.titleAr)
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurfaceVariant)

                                Button {
                                    codeInput = coupon.code
                                    Task { await applyCode(coupon.code) }
                                } label: {
                                    Text(
                                        isActive
                                            ? language.tr("مفعّل حالياً ✓", "Active ✓")
                                            : language.tr("استخدام هذا الرمز", "Use this code")
                                    )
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
                }
                .padding(YabaMetrics.Spacing.lg)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("الخصومات والبروموكود", "Promos & Discounts"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    YabaBackButton { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(palette.onSurface)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(palette.surfaceVariant))
                            .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .onAppear {
                codeInput = activePromoCode
            }
            .task {
                isLoadingPromos = true
                serverPromos = await sessionStore.apiClient.fetchActivePromos()
                isLoadingPromos = false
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
                statusError = result.reasonAr.map { language.tr($0, $0) }
                    ?? language.tr("كود الخصم غير صالح أو منتهي الصلاحية.", "Promo code is invalid or expired.")
            }
        } catch let apiError as ApiError {
            statusError = apiError.localizedMessage(for: language)
        } catch {
            statusError = ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }
}
