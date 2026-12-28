import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import YabaCore

struct CaptainSubscriptionView: View {
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    @State private var photoPickerItem: PhotosPickerItem?
    @State private var showPdfImporter = false

    var body: some View {
        let transferNumber = store.extractTransferNumber()
        let selectedPlan = store.subscriptionPlans.first(where: { $0.id == store.selectedPlanId })
            ?? store.subscriptionPlans.first
        let fallbackPrice = selectedPlan?.priceIqd ?? 0

        VStack(spacing: 0) {
            CaptainTopSubBar(
                title: language.tr("اشتراك الكابتن", "Captain Subscription"),
                onBack: { store.activeDestination = .homeRadar },
                onOpenMenu: {
                    withAnimation(DesignSystem.Motion.sheetSpring) { store.isDrawerOpen = true }
                },
                hasUnreadBadge: store.unreadNotificationCount > 0
            )

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundColor(CaptainColors.greenBright)
                        Text(language.tr("نموذج الاشتراك الشهري · 0% عمولة على الرحلات", "Monthly Subscription · 0% Commission Model"))
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(CaptainColors.textPrimary)
                        Spacer()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.greenTintBg))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.greenBright.opacity(0.35), lineWidth: 1))

                    // Active Expiry Pill (Screens 20 & 21)
                    if let expires = store.profileStatus?.subscriptionExpiresAtAr, expires != "-" {
                        HStack {
                            Spacer()
                            Text(language.tr("اشتراكك فعّال حتى \(expires.replacingOccurrences(of: "-", with: "/"))", "Subscription active until \(expires)"))
                                .font(YabaTypography.titleSmallBold)
                                .foregroundColor(CaptainColors.textPrimary)
                                .yabaTabularNumerals()
                            Spacer()
                        }
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.surface))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(CaptainColors.cardBorder, lineWidth: 1))
                    }

                    // Captain VIP Subscription Perk Banner (Discount / Bonus Days / 100% Free with 5 Invites)
                    let vip = store.vipStatus
                    if vip.currentLevel >= 1 {
                        let baseSubPrice = fallbackPrice
                        let effectiveDiscountPct = (vip.currentLevel == 10 && vip.monthlyCaptainInvites >= 5) ? 100 : vip.captainSubDiscountPct
                        let discountedSubPrice = max(0, baseSubPrice - (baseSubPrice * effectiveDiscountPct) / 100)
                        CaptainDarkCard(borderColor: vip.currentLevel >= 8 ? Color(hex: 0xD4AF37) : CaptainColors.cream.opacity(0.45)) {
                            HStack {
                                HStack(spacing: 8) {
                                    Image(systemName: vip.currentLevel >= 8 ? "crown.fill" : "star.circle.fill")
                                        .foregroundColor(vip.currentLevel >= 8 ? Color(hex: 0xD4AF37) : CaptainColors.cream)
                                    Text(language.tr("مكافأة VIP \(vip.currentLevel) للاشتراك", "VIP \(vip.currentLevel) Subscription Perk"))
                                        .font(YabaTypography.titleSmallExtraBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                }
                                Spacer()
                                if effectiveDiscountPct > 0 && baseSubPrice > 0 {
                                    Text("-\(effectiveDiscountPct)%")
                                        .font(YabaTypography.labelMediumExtraBold)
                                        .foregroundColor(CaptainColors.greenBright)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(CaptainColors.greenTintBg))
                                } else if vip.captainBonusDays > 0 {
                                    Text(language.tr("+\(vip.captainBonusDays) أيام مجانية", "+\(vip.captainBonusDays) bonus days"))
                                        .font(YabaTypography.labelMediumExtraBold)
                                        .foregroundColor(CaptainColors.greenBright)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(CaptainColors.greenTintBg))
                                }
                            }
                            Text(language.tr(vip.perksAr.isEmpty ? "استمر بجمع نقاط الخبرة لفتح خصومات الباقة الشهرية." : vip.perksAr, vip.perksEn))
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(CaptainColors.textMuted)
                            if effectiveDiscountPct > 0 && baseSubPrice > 0 {
                                HStack(spacing: 8) {
                                    Text(language.tr("المبلغ بعد الخصم الدائم:", "After VIP discount:"))
                                        .font(YabaTypography.labelMediumBold)
                                        .foregroundColor(CaptainColors.textSecondary)
                                    Text(BaghdadPeriodClock.formatIqd(baseSubPrice, language: language))
                                        .font(YabaTypography.labelMedium)
                                        .strikethrough()
                                        .foregroundColor(CaptainColors.textMuted)
                                    Text(effectiveDiscountPct >= 100
                                         ? language.tr("مجاني 100%", "100% Free")
                                         : BaghdadPeriodClock.formatIqd(discountedSubPrice, language: language))
                                        .font(YabaTypography.titleSmallExtraBold)
                                        .foregroundColor(CaptainColors.greenBright)
                                        .yabaTabularNumerals()
                                }
                            }
                        }
                    }

                    // Step 1: Choose Plan (Screens 20 & 21)
                    stepHeader(number: "1", title: language.tr("اختر الباقة", "Choose Plan"))

                    if store.isLoadingPlans {
                        HStack {
                            Spacer()
                            ProgressView()
                                .tint(CaptainColors.cream)
                                .scaleEffect(1.2)
                            Spacer()
                        }
                        .padding(.vertical, 20)
                    } else if let err = store.plansError, store.subscriptionPlans.isEmpty {
                        CaptainDarkCard {
                            Text(err).font(YabaTypography.bodyMedium).foregroundColor(CaptainColors.redSoftInk)
                            Button(language.tr("إعادة المحاولة", "Retry")) {
                                Task { await store.loadSubscriptionData() }
                            }
                            .font(YabaTypography.labelLargeBold)
                            .foregroundColor(CaptainColors.cream)
                        }
                    } else {
                        let plansToShow = store.subscriptionPlans
                        ForEach(plansToShow) { plan in
                            let isSelected = (store.selectedPlanId == plan.id)
                            Button {
                                CaptainSoundManager.shared.playInteractiveTap()
                                store.selectedPlanId = plan.id
                            } label: {
                                HStack(spacing: 14) {
                                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 22))
                                        .foregroundColor(isSelected ? CaptainColors.cream : CaptainColors.textMuted)

                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(language.tr(plan.nameAr, plan.nameEn))
                                            .font(YabaTypography.titleMediumExtraBold)
                                            .foregroundColor(CaptainColors.textPrimary)
                                        Text(BaghdadPeriodClock.daysCountText(plan.durationDays, language: language))
                                            .font(YabaTypography.bodyMedium)
                                            .foregroundColor(CaptainColors.textMuted)
                                    }

                                    Spacer()

                                    Rectangle()
                                        .fill(CaptainColors.cardBorder)
                                        .frame(width: 2, height: 52)

                                    Text(BaghdadPeriodClock.formatIqd(plan.priceIqd, language: language))
                                        .font(YabaTypography.titleLargeExtraBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                        .yabaTabularNumerals()
                                }
                                .padding(16)
                                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(CaptainColors.surface))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .stroke(isSelected ? CaptainColors.cream : CaptainColors.cardBorder, lineWidth: isSelected ? 1.8 : 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    // Step 2: Transfer to Number (Screens 20, 21, 22)
                    stepHeader(number: "2", title: language.tr("حوّل إلى رقم الحوالة", "Transfer to Account Number"))
                    transferNumberCard(transferNumber: transferNumber, fallbackPrice: fallbackPrice)

                    // Step 3: Upload Receipt & Submit (Screen 22)
                    stepHeader(number: "3", title: language.tr("ارفع الوصل وأرسل", "Upload Receipt & Send"))

                    if let pending = store.latestSubscriptionRequest, pending.status == "pending" {
                        CaptainDarkCard(background: CaptainColors.amberBg, borderColor: CaptainColors.amberGold.opacity(0.6)) {
                            Text(language.tr("طلب الاشتراك بانتظار موافقة الإدارة", "Subscription request waiting for admin review"))
                                .font(YabaTypography.titleSmallExtraBold)
                                .foregroundColor(CaptainColors.amberGold)
                            Text("\(pending.planNameAr) • \(BaghdadPeriodClock.formatIqd(pending.amountIqd, language: language))")
                                .font(YabaTypography.bodyMedium)
                                .foregroundColor(CaptainColors.textPrimary)
                        }
                    }

                    CaptainDarkCard {
                        HStack(spacing: 10) {
                            PhotosPicker(selection: $photoPickerItem, matching: .images) {
                                HStack(spacing: 6) {
                                    Image(systemName: "photo.fill")
                                    Text(language.tr("صورة الوصل", "Receipt photo"))
                                }
                                .font(YabaTypography.titleSmallExtraBold)
                                .foregroundColor(CaptainColors.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.bgDeep))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cardBorder, lineWidth: 1))
                            }

                            Button {
                                showPdfImporter = true
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "doc.text.fill")
                                    Text(language.tr("ملف PDF", "PDF file"))
                                }
                                .font(YabaTypography.titleSmallExtraBold)
                                .foregroundColor(CaptainColors.textPrimary)
                                .frame(maxWidth: .infinity)
                                .frame(height: 46)
                                .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.bgDeep))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cardBorder, lineWidth: 1))
                            }
                        }

                        if let chosen = store.selectedReceiptFileName {
                            HStack(spacing: 6) {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundColor(CaptainColors.greenBright)
                                Text(language.tr("الوصل المختار: \(chosen)", "Selected receipt: \(chosen)"))
                                    .font(YabaTypography.bodySmallBold)
                                    .foregroundColor(CaptainColors.greenBright)
                            }
                        }

                        TextField(
                            language.tr("رقم العملية (اختياري)", "Transaction reference (optional)"),
                            text: $store.transferReferenceInput
                        )
                        .font(YabaTypography.bodyLarge)
                        .foregroundColor(CaptainColors.textPrimary)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.bgDeep))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(CaptainColors.cardBorder, lineWidth: 1))

                        let planLabel = selectedPlan.map { language.tr($0.nameAr, $0.nameEn) }
                            ?? language.tr("الاشتراك الشهري لكابتن يابه", "Captain Monthly Subscription")
                        let netPrice = effectiveSubPrice(base: fallbackPrice)
                        let canSubmit = (netPrice == 0 || store.selectedReceiptData != nil) && !store.isSubmittingSubscription

                        Button {
                            Task { await store.submitSubscriptionRequest() }
                        } label: {
                            HStack {
                                if store.isSubmittingSubscription {
                                    ProgressView().tint(CaptainColors.creamDarkInk)
                                } else {
                                    Text(language.tr("إرسال طلب \(planLabel)", "Send request for \(planLabel)"))
                                        .font(YabaTypography.titleSmallExtraBold)
                                }
                            }
                            .foregroundColor(canSubmit ? CaptainColors.creamDarkInk : CaptainColors.textMuted)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(canSubmit ? CaptainColors.cream : CaptainColors.card)
                            )
                        }
                        .disabled(!canSubmit)

                        Text(language.tr("يتفعّل الاشتراك فور موافقة الإدارة.", "Subscription activates upon admin approval."))
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(CaptainColors.textMuted)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }

                    // Bottom Support Link (Screens 20 & 22)
                    Button {
                        store.activeDestination = .support
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "headphones")
                            Text(language.tr("تحتاج مساعدة؟ دعم يابه", "Need help? Yaba Support"))
                        }
                        .font(YabaTypography.titleSmallBold)
                        .foregroundColor(CaptainColors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                    }
                }
                .padding(16)
            }
        }
        .background(CaptainColors.bgDeep.ignoresSafeArea())
        .task {
            if store.subscriptionPlans.isEmpty {
                await store.loadSubscriptionData()
            }
        }
        .onChange(of: photoPickerItem) { newItem in
            guard let item = newItem else { return }
            Task {
                guard let rawData = try? await item.loadTransferable(type: Data.self), !rawData.isEmpty else {
                    store.showToast(language.tr("تعذر قراءة صورة الوصل المختارة.", "Could not read selected receipt image."), isError: true)
                    return
                }
                let prepared: (data: Data, ext: String, mime: String)?
                if let uiImage = UIImage(data: rawData),
                   let compressed = await CaptainStore.compressImageForUpload(uiImage),
                   let fmt = CaptainDocumentContract.detectFileFormat(compressed.uploadData) {
                    prepared = (compressed.uploadData, fmt.ext, fmt.mime)
                } else if let fmt = CaptainDocumentContract.detectFileFormat(rawData) {
                    prepared = (rawData, fmt.ext, fmt.mime)
                } else {
                    prepared = nil
                }

                guard let prepared else {
                    store.showToast(language.tr("صيغة الوصل غير مدعومة. اختر JPG أو PNG أو WEBP أو HEIC.", "Unsupported receipt format. Choose JPG, PNG, WEBP, or HEIC."), isError: true)
                    return
                }
                guard prepared.data.count <= CaptainDocumentContract.maxBytes else {
                    store.showToast(language.tr("حجم وصل الاشتراك يتجاوز 10 ميجابايت.", "Subscription receipt exceeds 10 MB."), isError: true)
                    return
                }
                store.selectedReceiptData = prepared.data
                store.selectedReceiptExt = prepared.ext
                store.selectedReceiptMime = prepared.mime
                store.selectedReceiptFileName = "receipt_\(Int(Date().timeIntervalSince1970)).\(prepared.ext)"
            }
        }
        .fileImporter(isPresented: $showPdfImporter, allowedContentTypes: [.pdf, .image, .heic]) { result in
            if case .success(let url) = result {
                Task {
                    let loaded = await Task.detached(priority: .userInitiated) { () -> (raw: Data, fmt: (mime: String, ext: String)?, name: String)? in
                        let accessed = url.startAccessingSecurityScopedResource()
                        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                        guard let raw = try? Data(contentsOf: url), !raw.isEmpty else { return nil }
                        return (raw, CaptainDocumentContract.detectFileFormat(raw), url.lastPathComponent)
                    }.value

                    guard let loaded else {
                        store.showToast(language.tr("تعذر قراءة الملف المختار.", "Could not read selected file."), isError: true)
                        return
                    }

                    let prepared: (data: Data, ext: String, mime: String, name: String)?
                    if let fmt = loaded.fmt {
                        if fmt.ext != "pdf", loaded.raw.count > 1_500_000,
                           let uiImage = UIImage(data: loaded.raw),
                           let compressed = await CaptainStore.compressImageForUpload(uiImage),
                           let cFmt = CaptainDocumentContract.detectFileFormat(compressed.uploadData) {
                            prepared = (compressed.uploadData, cFmt.ext, cFmt.mime, "receipt.\(cFmt.ext)")
                        } else {
                            prepared = (loaded.raw, fmt.ext, fmt.mime, loaded.name)
                        }
                    } else if let uiImage = UIImage(data: loaded.raw),
                              let compressed = await CaptainStore.compressImageForUpload(uiImage),
                              let cFmt = CaptainDocumentContract.detectFileFormat(compressed.uploadData) {
                        prepared = (compressed.uploadData, cFmt.ext, cFmt.mime, "receipt.\(cFmt.ext)")
                    } else {
                        prepared = nil
                    }
                    guard let prepared else {
                        store.showToast(language.tr("صيغة الملف غير مدعومة. اختر PDF أو صورة صالحة.", "Unsupported file format. Choose PDF or a valid image."), isError: true)
                        return
                    }
                    guard prepared.data.count <= CaptainDocumentContract.maxBytes else {
                        store.showToast(language.tr("حجم الملف يتجاوز 10 ميجابايت.", "File size exceeds 10 MB."), isError: true)
                        return
                    }
                    store.selectedReceiptData = prepared.data
                    store.selectedReceiptExt = prepared.ext
                    store.selectedReceiptMime = prepared.mime
                    store.selectedReceiptFileName = prepared.name
                }
            }
        }
    }

    @ViewBuilder
    private func transferNumberCard(transferNumber: String?, fallbackPrice: Int) -> some View {
        let transferNumberText = transferNumber ?? language.tr("جاري التحميل من السيرفر...", "Loading from server...")
        let amountDueText: String? = fallbackPrice > 0
            ? language.tr(
                "المبلغ المستحق: \(BaghdadPeriodClock.formatIqd(effectiveSubPrice(base: fallbackPrice), language: language))",
                "Amount due: \(BaghdadPeriodClock.formatIqd(effectiveSubPrice(base: fallbackPrice), language: language))"
            )
            : nil

        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "wallet.bifold.fill")
                    .foregroundColor(CaptainColors.cream)
                Text(language.tr("رقم الحوالة", "Transfer Number"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(CaptainColors.textPrimary)
            }

            HStack {
                Text(transferNumberText)
                    .font(YabaTypography.font(size: transferNumber == nil ? 14 : 22, weight: .bold))
                    .foregroundColor(transferNumber == nil ? CaptainColors.textMuted : CaptainColors.cream)
                    .environment(\.layoutDirection, .leftToRight)
                    .yabaTabularNumerals()

                Spacer()

                if let transferNumber {
                    Button {
                        UIPasteboard.general.string = transferNumber
                        CaptainSoundManager.shared.playInteractiveTap()
                        store.showToast(language.tr("تم نسخ رقم الحوالة ✓", "Transfer number copied ✓"))
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "doc.on.doc")
                            Text(language.tr("نسخ", "Copy"))
                        }
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(CaptainColors.creamDarkInk)
                        .padding(.horizontal, 16)
                        .frame(height: 40)
                        .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.cream))
                    }
                } else {
                    Button(language.tr("تحديث", "Retry")) {
                        Task { await store.loadSubscriptionData() }
                    }
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(CaptainColors.cream)
                }
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.bgDeep))

            if let amountDueText {
                Text(amountDueText)
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(CaptainColors.textPrimary)
                    .yabaTabularNumerals()
            }
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(CaptainColors.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(CaptainColors.cream, lineWidth: 1.4))
    }

    private func effectiveSubPrice(base: Int) -> Int {
        let vip = store.vipStatus
        let effectiveDiscountPct = (vip.currentLevel == 10 && vip.monthlyCaptainInvites >= 5) ? 100 : vip.captainSubDiscountPct
        return max(0, base - (base * effectiveDiscountPct) / 100)
    }

    private func stepHeader(number: String, title: String) -> some View {
        HStack(spacing: 10) {
            Text(number)
                .font(YabaTypography.labelLargeBold)
                .foregroundColor(CaptainColors.creamDarkInk)
                .frame(width: 26, height: 26)
                .background(Circle().fill(CaptainColors.cream))

            Text(title)
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(CaptainColors.textPrimary)
        }
    }
}
