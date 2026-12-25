import AVFoundation
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import YabaCore

/// 1:1 Android-parity `CaptainFourStepOnboardingWizard` (`CaptainWorkspaceScreen.kt`)
/// styled in the official YABA Captain adaptive palette (`CaptainColors`), IBM Plex Sans Arabic fonts & full RTL.
///
/// Key guarantees:
/// - All drafts, current step (`1...4`), expiry dates, and picked `docType` live inside `CaptainStore`,
///   so dismissing the Camera (`UIImagePickerController`) or Gallery (`PhotosPicker`) NEVER resets step or fields.
/// - Images are resized & JPEG-compressed off the main thread (`Task.detached`) before upload.
struct CaptainOnboardingWizardView: View {
    @Environment(\.yabaLanguage) private var language
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var store: CaptainStore

    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var showPdfImporter: Bool = false
    @State private var showCameraPicker: Bool = false
    @State private var activeDateField: OnboardingDateTarget?
    @State private var tempPickedDate: Date = Date()
    @State private var previewImage: UIImage?
    @State private var previewTitle: String = ""

    private enum OnboardingDateTarget: Identifiable {
        case licenseExpiry
        case dateOfBirth
        case registrationExpiry
        case documentExpiry(docType: String, title: String)

        var id: String {
            switch self {
            case .licenseExpiry: return "license_expiry_date"
            case .dateOfBirth: return "date_of_birth"
            case .registrationExpiry: return "registration_expiry_date"
            case .documentExpiry(let docType, _): return "doc_\(docType)"
            }
        }
    }

    private var requiredDocuments: [CaptainDocumentRequirement] {
        CaptainDocumentContract.types.filter(\.isRequired)
    }

    private var uploadedRequiredCount: Int {
        requiredDocuments.filter { store.documentStatus(for: $0.docType).isRegistered }.count
    }

    var body: some View {
        let isDark = (colorScheme == .dark)
        VStack(alignment: .leading, spacing: 14) {
            // 4-Step Interactive Header Pills
            stepPillsBar

            // Server Application Status Pill
            if let appStatus = store.savedCaptainProfileDraft?.applicationStatus ?? store.profileStatus?.approvalStatus,
               !appStatus.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundColor(CaptainColors.amberGold)
                    Text("\(language.tr("حالة الطلب:", "Application:")) \(applicationStatusLabel(appStatus))")
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(CaptainColors.amberGold)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CaptainColors.amberBg))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CaptainColors.amberGold.opacity(0.38), lineWidth: 1))
            }

            // Current Step Content
            switch store.captainOnboardingStep {
            case 1:
                stepOneProfileForm
            case 2:
                stepTwoVehicleForm
            case 3:
                stepThreeDocumentsUpload
            default:
                stepFourReviewAndSubmit
            }

            // Step Navigation Footer (Previous / Next)
            stepFooterNavigation
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(CaptainColors.surface.opacity(0.94)))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [CaptainColors.glassTopHighlight, CaptainColors.cardBorder],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.1
                )
        )
        .shadow(color: Color.black.opacity(isDark ? 0.34 : 0.06), radius: 16, y: 8)
        .sheet(item: $activeDateField) { target in
            datePickerSheet(for: target)
        }
        .sheet(isPresented: $showCameraPicker) {
            CaptainCameraImagePicker { image in
                guard let docType = store.activePickerDocType else { return }
                Task {
                    await store.handlePickedImage(image, docType: docType, fileName: "camera_\(docType).jpg")
                }
            }
            .ignoresSafeArea()
        }
        .sheet(item: Binding(
            get: { previewImage.map { PreviewPhotoItem(image: $0, title: previewTitle) } },
            set: { item in
                if item == nil { previewImage = nil }
            }
        )) { item in
            NavigationStack {
                ZStack {
                    Color.black.ignoresSafeArea()
                    Image(uiImage: item.image)
                        .resizable()
                        .scaledToFit()
                        .padding(16)
                }
                .navigationTitle(item.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(language.tr("إغلاق", "Close")) { previewImage = nil }
                    }
                }
            }
            .environment(\.layoutDirection, language.layoutDirection)
        }
        .onChange(of: selectedPhotoItem) { newItem in
            guard let item = newItem, let docType = store.activePickerDocType else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    if let uiImage = UIImage(data: data) {
                        await store.handlePickedImage(uiImage, docType: docType, fileName: "gallery_\(docType).jpg")
                    } else {
                        await store.handlePickedFileData(data, docType: docType, fileName: "gallery_\(docType)", isPdfOrUnknown: false)
                    }
                } else {
                    store.documentErrorByType[docType] = language.tr("تعذر قراءة الصورة المختارة.", "Could not read selected photo.")
                    store.documentStageByType[docType] = .failed
                }
                selectedPhotoItem = nil
            }
        }
        .fileImporter(isPresented: $showPdfImporter, allowedContentTypes: [.pdf, .image, .heic]) { result in
            guard let docType = store.activePickerDocType else { return }
            switch result {
            case .success(let url):
                let fileName = url.lastPathComponent
                let isPdf = url.pathExtension.lowercased() == "pdf"
                Task {
                    let fileData: Data? = await Task.detached(priority: .userInitiated) {
                        let accessed = url.startAccessingSecurityScopedResource()
                        defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                        return try? Data(contentsOf: url)
                    }.value
                    if let fileData {
                        await store.handlePickedFileData(fileData, docType: docType, fileName: fileName, isPdfOrUnknown: isPdf)
                    } else {
                        store.documentStageByType[docType] = .failed
                        store.documentErrorByType[docType] = language.tr("تعذر قراءة الملف المحدد.", "Could not read selected file.")
                    }
                }
            case .failure:
                store.showToast(language.tr("تعذر فتح مدير الملفات.", "Could not open file manager."), isError: true)
            }
        }
    }

    // MARK: - Step Pills

    private var stepPillsBar: some View {
        let steps: [(num: Int, title: String, done: Bool)] = [
            (1, language.tr("1. البيانات", "1. Info"), store.savedCaptainProfileDraft != nil),
            (2, language.tr("2. المركبة", "2. Car"), store.savedCaptainVehicleDraft != nil),
            (3, language.tr("3. المستندات", "3. Docs"), !requiredDocuments.isEmpty && uploadedRequiredCount == requiredDocuments.count),
            (4, language.tr("4. الإرسال", "4. Submit"), store.savedCaptainProfileDraft?.applicationStatus == "submitted" || store.savedCaptainProfileDraft?.applicationStatus == "approved")
        ]

        return HStack(spacing: 6) {
            ForEach(steps, id: \.num) { item in
                let active = store.captainOnboardingStep == item.num
                Button {
                    store.setOnboardingStep(item.num)
                } label: {
                    Text(item.done && !active ? "\(item.title) ✓" : item.title)
                        .font(active ? YabaTypography.labelSmallBold : YabaTypography.labelSmall)
                        .foregroundColor(active ? CaptainColors.creamDarkInk : CaptainColors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.78)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .padding(.horizontal, 4)
                        .background(
                            Capsule()
                                .fill(active ? CaptainColors.cream : CaptainColors.card)
                        )
                        .overlay(
                            Capsule()
                                .stroke(active ? CaptainColors.glassTopHighlight : CaptainColors.cardBorder, lineWidth: active ? 1.4 : 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: - Step 1: Captain Profile Details

    private var stepOneProfileForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(language.tr("الخطوة 1: بياناتك وإجازة السوق", "Step 1: Your details and driving licence"))
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(CaptainColors.textPrimary)

            // Classification admin-only notice
            infoBanner(
                text: language.tr(
                    "يتم تحديد واعتماد تصنيف الكابتن (رجالي / نسائي) حصراً من قبل الإدارة بعد مراجعة الوثائق الرسمية، ولا يمكن تعديله من التطبيق.",
                    "Captain category (Male / Female) is verified and assigned exclusively by administration after reviewing official documents."
                ),
                tint: CaptainColors.textSecondary
            )

            wizardTextField(
                label: language.tr("الاسم الكامل كما في الهوية", "Full legal name"),
                placeholder: language.tr("الاسم الثلاثي أو الرباعي", "Full legal name"),
                fieldKey: "legal_name",
                text: $store.captainProfileDraft.legalName
            )

            wizardTextField(
                label: language.tr("رقم إجازة السوق", "Driving licence number"),
                placeholder: language.tr("رقم الإجازة", "Licence number"),
                fieldKey: "license_number",
                text: $store.captainProfileDraft.licenseNumber
            )

            wizardDateField(
                label: language.tr("تاريخ انتهاء الإجازة", "Licence expiry date"),
                fieldKey: "license_expiry_date",
                text: Binding(
                    get: { store.captainProfileDraft.licenseExpiryDate },
                    set: { store.captainProfileDraft.licenseExpiryDate = String($0.prefix(10)) }
                )
            ) {
                openDatePicker(.licenseExpiry, currentIso: store.captainProfileDraft.licenseExpiryDate, defaultYearsOffset: 2)
            }

            wizardDateField(
                label: language.tr("تاريخ الميلاد (18 سنة فأكثر)", "Date of birth (18+ years)"),
                fieldKey: "date_of_birth",
                text: Binding(
                    get: { store.captainProfileDraft.dateOfBirth },
                    set: { store.captainProfileDraft.dateOfBirth = String($0.prefix(10)) }
                )
            ) {
                openDatePicker(.dateOfBirth, currentIso: store.captainProfileDraft.dateOfBirth, defaultYearsOffset: -25)
            }

            wizardTextField(
                label: language.tr("آخر 4 أرقام من الهوية (اختياري)", "Last 4 ID digits (optional)"),
                placeholder: "1234",
                fieldKey: "national_id_last4",
                keyboard: .numberPad,
                text: Binding(
                    get: { store.captainProfileDraft.nationalIdLast4 },
                    set: { store.captainProfileDraft.nationalIdLast4 = String($0.filter(\.isNumber).prefix(4)) }
                )
            )

            wizardTextField(
                label: language.tr("العنوان (اختياري)", "Address (optional)"),
                placeholder: language.tr("المنطقة / الشارع", "District / Street"),
                fieldKey: "address",
                text: $store.captainProfileDraft.address
            )

            // Identity & Vehicle Commitment Notice
            infoBanner(
                text: language.tr(
                    "تعهّد مطابقة الهوية والمركبة: يجب أن تطابق صورتك الشخصية ونوع السيارة ورقم اللوحة البيانات المرفوعة 100%. أي اختلاف يؤدي إلى حظر الحساب فوراً.",
                    "Identity & Vehicle Commitment: Your photo, vehicle model, and plate number must match your approved profile 100%."
                ),
                tint: CaptainColors.amberGold
            )

            Button {
                Task { await store.saveCaptainProfileDraft() }
            } label: {
                HStack(spacing: 8) {
                    if store.isSavingProfile {
                        ProgressView().tint(CaptainColors.creamDarkInk)
                    } else {
                        Text(language.tr("حفظ البيانات والمتابعة", "Save and continue"))
                            .font(YabaTypography.titleMediumExtraBold)
                    }
                }
                .foregroundColor(CaptainColors.creamDarkInk)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CaptainColors.cream))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(CaptainColors.glassTopHighlight, lineWidth: 1))
            }
            .disabled(store.isSavingProfile)
        }
    }

    // MARK: - Step 2: Vehicle Information

    private var stepTwoVehicleForm: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(language.tr("الخطوة 2: معلومات المركبة", "Step 2: Vehicle details"))
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(CaptainColors.textPrimary)

            if store.savedCaptainProfileDraft == nil {
                blockerNote(language.tr("احفظ بياناتك في الخطوة 1 أولاً.", "Save your details in step 1 first."))
            }

            // Vehicle Type Pills (sedan / suv / van / tuktuk)
            HStack(spacing: 6) {
                ForEach(CaptainOnboardingRules.vehicleTypes.filter { $0 != "other" }, id: \.self) { type in
                    let selected = store.captainVehicleDraft.vehicleType == type
                    Button {
                        store.captainVehicleDraft.vehicleType = type
                    } label: {
                        Text(vehicleTypeLabel(type))
                            .font(selected ? YabaTypography.labelMediumBold : YabaTypography.labelMedium)
                            .foregroundColor(selected ? CaptainColors.creamDarkInk : CaptainColors.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(selected ? CaptainColors.cream : CaptainColors.card))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(selected ? CaptainColors.cream : CaptainColors.cardBorder, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }

            wizardTextField(
                label: language.tr("الشركة المصنعة", "Make"),
                placeholder: language.tr("مثال: كيا، هيونداي، تويوتا", "e.g. Kia, Hyundai, Toyota"),
                fieldKey: "make",
                text: $store.captainVehicleDraft.make
            )

            wizardTextField(
                label: language.tr("الموديل", "Model"),
                placeholder: language.tr("مثال: إلنترا، سيراتو، كورولا", "e.g. Elantra, Cerato"),
                fieldKey: "model",
                text: $store.captainVehicleDraft.model
            )

            HStack(spacing: 10) {
                wizardTextField(
                    label: language.tr("سنة الصنع", "Year"),
                    placeholder: "2022",
                    fieldKey: "manufacture_year",
                    keyboard: .numberPad,
                    text: Binding(
                        get: { store.captainVehicleDraft.manufactureYear },
                        set: { store.captainVehicleDraft.manufactureYear = String($0.filter(\.isNumber).prefix(4)) }
                    )
                )

                wizardTextField(
                    label: language.tr("عدد المقاعد", "Seats"),
                    placeholder: "4",
                    fieldKey: "seat_count",
                    keyboard: .numberPad,
                    text: Binding(
                        get: { store.captainVehicleDraft.seatCount },
                        set: { store.captainVehicleDraft.seatCount = String($0.filter(\.isNumber).prefix(2)) }
                    )
                )
            }

            HStack(spacing: 10) {
                wizardTextField(
                    label: language.tr("اللون", "Colour"),
                    placeholder: language.tr("أبيض، فضي...", "White, Silver..."),
                    fieldKey: "color",
                    text: $store.captainVehicleDraft.color
                )

                wizardTextField(
                    label: language.tr("رقم اللوحة", "Plate number"),
                    placeholder: language.tr("بغداد 12345 أ", "Plate number"),
                    fieldKey: "plate_number",
                    text: $store.captainVehicleDraft.plateNumber
                )
            }

            wizardDateField(
                label: language.tr("تاريخ انتهاء السنوية (اختياري)", "Registration expiry (optional)"),
                fieldKey: "registration_expiry_date",
                text: Binding(
                    get: { store.captainVehicleDraft.registrationExpiryDate },
                    set: { store.captainVehicleDraft.registrationExpiryDate = String($0.prefix(10)) }
                )
            ) {
                openDatePicker(.registrationExpiry, currentIso: store.captainVehicleDraft.registrationExpiryDate, defaultYearsOffset: 2)
            }

            if let vStatus = store.savedCaptainVehicleDraft?.approvalStatus, !vStatus.isEmpty {
                Text("\(language.tr("حالة المركبة:", "Vehicle status:")) \(reviewStatusLabel(vStatus))")
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(CaptainColors.amberGold)
            }

            Button {
                Task { await store.saveCaptainVehicleDraft() }
            } label: {
                HStack(spacing: 8) {
                    if store.isSavingVehicle {
                        ProgressView().tint(CaptainColors.creamDarkInk)
                    } else {
                        Text(language.tr("حفظ المركبة والمتابعة", "Save vehicle and continue"))
                            .font(YabaTypography.titleMediumExtraBold)
                    }
                }
                .foregroundColor(CaptainColors.creamDarkInk)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(store.savedCaptainProfileDraft != nil ? CaptainColors.cream : CaptainColors.cream.opacity(0.42))
                )
            }
            .disabled(store.isSavingVehicle || store.savedCaptainProfileDraft == nil)
        }
    }

    // MARK: - Step 3: Documents Upload (10 Documents + Camera + Gallery + PDF + Preview)

    private var stepThreeDocumentsUpload: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(language.tr("الخطوة 3: المستندات المطلوبة", "Step 3: Required documents"))
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(CaptainColors.textPrimary)
                Spacer()
                Text("\(uploadedRequiredCount) / \(requiredDocuments.count)")
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(uploadedRequiredCount == requiredDocuments.count ? CaptainColors.greenBright : CaptainColors.amberGold)
                    .yabaTabularNumerals()
            }

            Text(
                language.tr(
                    "التقط صورة بالكاميرا أو اختر من الألبوم أو PDF (يُضغط تلقائياً ≤ 10 ميجابايت). يظهر المستند كـ«بانتظار المراجعة» بعد تسجيله فعلياً في الخادم.",
                    "Capture via camera, pick a photo, or choose PDF (auto-compressed ≤ 10 MB). Documents show “Pending review” once registered."
                )
            )
            .font(YabaTypography.bodySmall)
            .foregroundColor(CaptainColors.textMuted)

            if store.savedCaptainProfileDraft == nil {
                blockerNote(language.tr("أكمل بيانات الكابتن في الخطوة 1 قبل رفع المستندات.", "Complete captain details in step 1 before uploading documents."))
            }

            Button {
                Task { await store.loadDocuments() }
            } label: {
                HStack(spacing: 6) {
                    if store.isLoadingDocuments {
                        ProgressView().scaleEffect(0.8).tint(CaptainColors.cream)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                    Text(
                        store.isLoadingDocuments
                            ? language.tr("جارٍ تحديث المستندات...", "Refreshing documents...")
                            : language.tr("تحديث حالة المستندات", "Refresh document status")
                    )
                }
                .font(YabaTypography.labelLargeBold)
                .foregroundColor(CaptainColors.cream)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CaptainColors.surfaceElevated))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1.2))
            }
            .disabled(store.isLoadingDocuments)

            ForEach(CaptainDocumentContract.types) { req in
                let docTitle = language.tr(req.titleAr, req.titleEn, req.titleKu)
                VStack(alignment: .leading, spacing: 6) {
                    if req.needsExpiry {
                        wizardDateField(
                            label: language.tr("تاريخ انتهاء \(docTitle)", "Expiry date (\(docTitle))"),
                            fieldKey: "doc_expiry_\(req.docType)",
                            isError: store.awaitingExpiryDocTypes.contains(req.docType),
                            text: Binding(
                                get: { store.documentExpiryDates[req.docType] ?? "" },
                                set: { store.onDocumentExpiryChanged(docType: req.docType, isoDate: $0) }
                            )
                        ) {
                            openDatePicker(
                                .documentExpiry(docType: req.docType, title: docTitle),
                                currentIso: store.documentExpiryDates[req.docType] ?? "",
                                defaultYearsOffset: 2
                            )
                        }
                    }

                    if req.isVehicle && store.savedCaptainVehicleDraft == nil && store.savedCaptainProfileDraft != nil {
                        blockerNote(language.tr("أضف معلومات المركبة في الخطوة 2 قبل رفع صورها.", "Add your vehicle details in step 2 before uploading vehicle photos."))
                    }

                    documentCard(for: req)
                }
            }
        }
    }

    private func documentCard(for req: CaptainDocumentRequirement) -> some View {
        let docType = req.docType
        let status = store.documentStatus(for: docType)
        let record = store.documentsByType[docType]
        let localInfo = store.documentFileInfoByType[docType]
        let notice = store.documentNoticeByType[docType]
        let errorText = store.documentErrorByType[docType]
        let title = language.tr(req.titleAr, req.titleEn, req.titleKu)

        let borderColor: Color = {
            if status.isRegistered { return CaptainColors.greenBorder }
            if status == .failed || status == .rejected { return CaptainColors.redDanger }
            if status.isBusy { return CaptainColors.cream }
            return CaptainColors.cardBorder
        }()

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Image(
                    systemName: status.isRegistered ? "checkmark.circle.fill"
                        : ((status == .failed || status == .rejected) ? "exclamationmark.triangle.fill" : "doc.text.fill")
                )
                .foregroundColor(
                    status.isRegistered ? CaptainColors.greenBright
                        : ((status == .failed || status == .rejected) ? CaptainColors.redSoftInk : CaptainColors.amberGold)
                )

                Text(title)
                    .font(YabaTypography.titleSmallBold)
                    .foregroundColor(CaptainColors.textPrimary)
                    .lineLimit(2)

                Spacer()

                if status.isBusy {
                    HStack(spacing: 6) {
                        ProgressView().scaleEffect(0.75).tint(CaptainColors.cream)
                        Text(statusLabel(status))
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(CaptainColors.cream)
                    }
                } else {
                    Text(statusLabel(status))
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(
                            status.isRegistered ? CaptainColors.greenBright
                                : (status == .notUploaded ? CaptainColors.amberGold : CaptainColors.redSoftInk)
                        )
                }
            }

            // Local Preview Thumbnail + Filename + Size
            if let localInfo {
                HStack(spacing: 10) {
                    if let previewData = localInfo.previewData, let uiImg = UIImage(data: previewData) {
                        Button {
                            if let fullData = store.keptDocumentBytesByType[docType], let fullImg = UIImage(data: fullData) {
                                previewImage = fullImg
                            } else {
                                previewImage = uiImg
                            }
                            previewTitle = title
                        } label: {
                            Image(uiImage: uiImg)
                                .resizable()
                                .scaledToFill()
                                .frame(width: 56, height: 56)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(CaptainColors.amberGold, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        Text(localInfo.fileName)
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(CaptainColors.textPrimary)
                            .lineLimit(1)
                        Text(formatFileSize(localInfo.sizeBytes))
                            .font(YabaTypography.labelSmall)
                            .foregroundColor(CaptainColors.textMuted)
                        if localInfo.previewData != nil {
                            Text(language.tr("اضغط على الصورة للمعاينة", "Tap thumbnail to preview"))
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(CaptainColors.amberGold)
                        }
                    }
                    Spacer()
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CaptainColors.surfaceElevated))
            }

            // Error / Rejection Message
            if status == .rejected {
                Text(record?.rejectionReason ?? language.tr("المستند مرفوض أو منتهي. ارفع نسخة جديدة واضحة.", "Rejected or expired. Upload a clear new copy."))
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(CaptainColors.redSoftInk)
            } else if status == .failed, let errorText, !errorText.isEmpty {
                Text(errorText)
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(CaptainColors.redSoftInk)
            }

            // Notice + Action Jump Button
            if let notice {
                HStack(spacing: 8) {
                    Text(notice.message)
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(CaptainColors.amberGold)
                    Spacer()
                    if let action = notice.action {
                        Button {
                            switch action {
                            case .goToProfile: store.setOnboardingStep(1)
                            case .goToVehicle: store.setOnboardingStep(2)
                            case .enterExpiry:
                                openDatePicker(
                                    .documentExpiry(docType: docType, title: title),
                                    currentIso: store.documentExpiryDates[docType] ?? "",
                                    defaultYearsOffset: 2
                                )
                            }
                        } label: {
                            Text(
                                action == .goToProfile ? language.tr("إلى الخطوة 1", "Step 1")
                                    : (action == .goToVehicle ? language.tr("إلى الخطوة 2", "Step 2")
                                        : language.tr("اختيار التاريخ", "Pick date"))
                            )
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(CaptainColors.creamDarkInk)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(CaptainColors.cream))
                        }
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CaptainColors.amberBg))
            }

            // Action Buttons Row: Camera + Gallery Photo + PDF + Retry
            HStack(spacing: 8) {
                Button {
                    guard store.precheckDocumentPick(docType: docType) else { return }
                    openCameraSafely()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "camera.fill")
                        Text(language.tr("كاميرا", "Camera"))
                            .lineLimit(1)
                    }
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(CaptainColors.creamDarkInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CaptainColors.cream))
                }
                .disabled(status.isBusy)

                if canPickDirectly(for: req) {
                    PhotosPicker(
                        selection: Binding(
                            get: { store.activePickerDocType == docType ? selectedPhotoItem : nil },
                            set: { newItem in
                                store.activePickerDocType = docType
                                selectedPhotoItem = newItem
                            }
                        ),
                        matching: .images
                    ) {
                        HStack(spacing: 4) {
                            Image(systemName: "photo.on.rectangle")
                            Text(language.tr("صورة", "Photo"))
                                .lineLimit(1)
                        }
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(CaptainColors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CaptainColors.surfaceElevated))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CaptainColors.cream.opacity(0.65), lineWidth: 1.2))
                    }
                    .disabled(status.isBusy)
                } else {
                    Button {
                        _ = store.precheckDocumentPick(docType: docType)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "photo.on.rectangle")
                            Text(language.tr("صورة", "Photo"))
                                .lineLimit(1)
                        }
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(CaptainColors.textMuted)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1.2))
                    }
                    .disabled(status.isBusy)
                }

                Button {
                    guard store.precheckDocumentPick(docType: docType) else { return }
                    showPdfImporter = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "doc.fill")
                        Text("PDF")
                            .lineLimit(1)
                    }
                    .font(YabaTypography.labelMediumBold)
                    .foregroundColor(CaptainColors.amberGold)
                    .frame(width: 78, height: 44)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CaptainColors.amberGold, lineWidth: 1.2))
                }
                .disabled(status.isBusy)

                if status == .failed {
                    Button {
                        Task { await store.retryDocumentUpload(docType: docType) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(Color.white)
                            .frame(width: 44, height: 44)
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CaptainColors.redDanger))
                    }
                }
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(CaptainColors.card))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(borderColor, lineWidth: 1.2))
    }

    // MARK: - Step 4: Review & Submit

    private var stepFourReviewAndSubmit: some View {
        let missing = requiredDocuments.filter { !store.documentStatus(for: $0.docType).isRegistered }
        let allDocsUploaded = !requiredDocuments.isEmpty && missing.isEmpty

        return VStack(alignment: .leading, spacing: 12) {
            Text(language.tr("الخطوة 4: المراجعة وإرسال الطلب", "Step 4: Review and submit"))
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(CaptainColors.textPrimary)

            VStack(alignment: .leading, spacing: 10) {
                checklistLine(done: store.savedCaptainProfileDraft != nil, text: language.tr("بيانات الكابتن محفوظة", "Captain details saved"))
                checklistLine(done: store.savedCaptainVehicleDraft != nil, text: language.tr("معلومات المركبة محفوظة", "Vehicle details saved"))
                checklistLine(
                    done: allDocsUploaded,
                    text: language.tr(
                        "المستندات المسجّلة: \(uploadedRequiredCount) من \(requiredDocuments.count)",
                        "Registered documents: \(uploadedRequiredCount) of \(requiredDocuments.count)"
                    )
                )

                Text(
                    language.tr(
                        "يُرسل طلبك إلى إدارة يابه لمراجعة المستندات والمركبة. لا يُعتمد أي مستند تلقائياً.",
                        "Your application goes to YABA administration for review of documents and vehicle."
                    )
                )
                .font(YabaTypography.bodyMedium)
                .foregroundColor(CaptainColors.textSecondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.card))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1))

            if !allDocsUploaded {
                let missingNames = missing.map { language.tr($0.titleAr, $0.titleEn, $0.titleKu) }.joined(separator: "، ")
                blockerNote(
                    language.tr(
                        "لا يمكن إرسال الطلب قبل رفع جميع المستندات المطلوبة (\(uploadedRequiredCount) من \(requiredDocuments.count)). المتبقي: \(missingNames)",
                        "Upload all required documents first (\(uploadedRequiredCount) of \(requiredDocuments.count)). Missing: \(missingNames)"
                    )
                )

                Button {
                    store.setOnboardingStep(3)
                } label: {
                    Text(language.tr("العودة لرفع المستندات الناقصة", "Go back to upload missing documents"))
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(CaptainColors.amberGold)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CaptainColors.amberGold, lineWidth: 1.2))
                }
            }

            Button {
                Task { await store.submitCaptainApplicationFromWizard() }
            } label: {
                HStack(spacing: 8) {
                    if store.isSubmittingApplication {
                        ProgressView().tint(CaptainColors.creamDarkInk)
                    } else {
                        Text(language.tr("إرسال طلب الانضمام للمراجعة", "Submit application for review"))
                            .font(YabaTypography.titleMediumExtraBold)
                    }
                }
                .foregroundColor(CaptainColors.creamDarkInk)
                .frame(maxWidth: .infinity)
                .frame(height: 52)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill((store.savedCaptainProfileDraft != nil && store.savedCaptainVehicleDraft != nil && allDocsUploaded)
                            ? CaptainColors.cream
                            : CaptainColors.cream.opacity(0.42))
                )
            }
            .disabled(store.isSubmittingApplication || store.savedCaptainProfileDraft == nil || store.savedCaptainVehicleDraft == nil || !allDocsUploaded)
        }
    }

    // MARK: - Footer Navigation

    private var stepFooterNavigation: some View {
        HStack {
            if store.captainOnboardingStep > 1 {
                Button {
                    store.setOnboardingStep(store.captainOnboardingStep - 1)
                } label: {
                    Text(language.tr("السابق", "Previous"))
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(CaptainColors.textPrimary)
                        .padding(.horizontal, 18)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.surfaceElevated))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1.2))
                }
            }

            Spacer()

            if store.captainOnboardingStep < 4 {
                Button {
                    store.setOnboardingStep(store.captainOnboardingStep + 1)
                } label: {
                    Text(language.tr("التالي", "Next"))
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(CaptainColors.creamDarkInk)
                        .padding(.horizontal, 22)
                        .frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.cream))
                }
            }
        }
        .padding(.top, 4)
    }

    // MARK: - Form Primitives

    private func wizardTextField(
        label: String,
        placeholder: String,
        fieldKey: String,
        keyboard: UIKeyboardType = .default,
        text: Binding<String>
    ) -> some View {
        let hasError = store.captainFormProblems.contains(fieldKey)
        return VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(YabaTypography.labelMediumBold)
                .foregroundColor(hasError ? CaptainColors.redSoftInk : CaptainColors.textSecondary)

            TextField(placeholder, text: text)
                .font(YabaTypography.bodyLarge)
                .foregroundColor(CaptainColors.textPrimary)
                .keyboardType(keyboard)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.card))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(hasError ? CaptainColors.redDanger : CaptainColors.cardBorder, lineWidth: 1.2)
                )

            if hasError {
                Text(CaptainOnboardingRules.message(for: fieldKey, language: language))
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(CaptainColors.redSoftInk)
            }
        }
    }

    private func wizardDateField(
        label: String,
        fieldKey: String,
        isError: Bool = false,
        text: Binding<String>,
        onPickCalendar: @escaping () -> Void
    ) -> some View {
        let hasError = isError || store.captainFormProblems.contains(fieldKey)
        return VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(YabaTypography.labelMediumBold)
                .foregroundColor(hasError ? CaptainColors.redSoftInk : CaptainColors.textSecondary)

            HStack(spacing: 8) {
                TextField("YYYY-MM-DD", text: text)
                    .font(YabaTypography.bodyLarge)
                    .foregroundColor(CaptainColors.textPrimary)
                    .environment(\.layoutDirection, .leftToRight)
                    .keyboardType(.numbersAndPunctuation)

                Button(action: onPickCalendar) {
                    Image(systemName: "calendar")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(CaptainColors.amberGold)
                        .frame(width: 36, height: 36)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(CaptainColors.surfaceElevated))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.card))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(hasError ? CaptainColors.redDanger : CaptainColors.cardBorder, lineWidth: 1.2)
            )

            if store.captainFormProblems.contains(fieldKey) {
                Text(CaptainOnboardingRules.message(for: fieldKey, language: language))
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(CaptainColors.redSoftInk)
            }
        }
    }

    private func infoBanner(text: String, tint: Color) -> some View {
        Text(text)
            .font(YabaTypography.labelSmall)
            .foregroundColor(tint)
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(CaptainColors.card))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(CaptainColors.cardBorder, lineWidth: 1))
    }

    private func blockerNote(_ text: String) -> some View {
        Text(text)
            .font(YabaTypography.bodySmallBold)
            .foregroundColor(CaptainColors.amberGold)
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(CaptainColors.amberBg))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(CaptainColors.amberGold.opacity(0.45), lineWidth: 1))
    }

    private func checklistLine(done: BooleanLike, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: done ? "checkmark.circle.fill" : "exclamationmark.circle")
                .foregroundColor(done ? CaptainColors.greenBright : CaptainColors.amberGold)
            Text(text)
                .font(YabaTypography.labelLargeBold)
                .foregroundColor(CaptainColors.textSecondary)
        }
    }

    // MARK: - Date Picker & Camera Helpers

    private func openDatePicker(_ target: OnboardingDateTarget, currentIso: String, defaultYearsOffset: Int) {
        if let parsed = CaptainOnboardingRules.parseIsoDay(currentIso) {
            tempPickedDate = parsed
        } else {
            tempPickedDate = Calendar(identifier: .gregorian).date(byAdding: .year, value: defaultYearsOffset, to: Date()) ?? Date()
        }
        activeDateField = target
    }

    private func datePickerSheet(for target: OnboardingDateTarget) -> some View {
        NavigationStack {
            VStack {
                DatePicker(
                    "",
                    selection: $tempPickedDate,
                    displayedComponents: [.date]
                )
                .datePickerStyle(.graphical)
                .labelsHidden()
                .tint(CaptainColors.cream)
                .padding()
                Spacer()
            }
            .background(CaptainColors.bgDeep.ignoresSafeArea())
            .navigationTitle(language.tr("اختيار التاريخ", "Pick Date"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("إلغاء", "Cancel")) { activeDateField = nil }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(language.tr("تم", "Done")) {
                        let iso = CaptainOnboardingRules.formatIsoDay(tempPickedDate)
                        switch target {
                        case .licenseExpiry:
                            store.captainProfileDraft.licenseExpiryDate = iso
                        case .dateOfBirth:
                            store.captainProfileDraft.dateOfBirth = iso
                        case .registrationExpiry:
                            store.captainVehicleDraft.registrationExpiryDate = iso
                        case .documentExpiry(let docType, _):
                            store.onDocumentExpiryChanged(docType: docType, isoDate: iso)
                        }
                        activeDateField = nil
                    }
                    .fontWeight(.bold)
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func canPickDirectly(for req: CaptainDocumentRequirement) -> Bool {
        if store.savedCaptainProfileDraft == nil { return false }
        if req.isVehicle && store.savedCaptainVehicleDraft == nil { return false }
        let st = store.documentStatus(for: req.docType)
        return !st.isBusy && st != .pendingReview && st != .approved
    }

    private func openCameraSafely() {
        guard UIImagePickerController.isSourceTypeAvailable(.camera) else {
            store.showToast(
                language.tr("الكاميرا غير متوفرة على هذا الجهاز. يمكنك اختيار صورة من المعرض.", "Camera is unavailable on this device. Please choose from Photo Library."),
                isError: true
            )
            return
        }
        let camStatus = AVCaptureDevice.authorizationStatus(for: .video)
        switch camStatus {
        case .authorized:
            showCameraPicker = true
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor in
                    if granted {
                        showCameraPicker = true
                    } else {
                        store.showToast(
                            language.tr("يرجى تفعيل صلاحية الكاميرا من الإعدادات لالتقاط المستندات.", "Please allow camera access in Settings."),
                            isError: true
                        )
                    }
                }
            }
        default:
            store.showToast(
                language.tr("صلاحية الكاميرا مرفوضة. فعّلها من إعدادات الآيفون أو اختر صورة من الألبوم.", "Camera permission denied. Enable it in Settings or pick from Photos."),
                isError: true
            )
        }
    }

    private func statusLabel(_ status: CaptainDocumentUploadStatus) -> String {
        switch status {
        case .notUploaded: return language.tr("بانتظار الرفع", "Not uploaded")
        case .validating: return language.tr("جارٍ التحقق…", "Checking…")
        case .uploadingStorage: return language.tr("جارٍ رفع الملف…", "Uploading…")
        case .registeringDatabase: return language.tr("جارٍ تسجيل المستند…", "Registering…")
        case .verifying: return language.tr("جارٍ التأكيد…", "Confirming…")
        case .pendingReview: return language.tr("بانتظار المراجعة", "Pending review")
        case .approved: return language.tr("تم الاعتماد ✓", "Approved ✓")
        case .rejected: return language.tr("مرفوض — أعد الرفع", "Rejected — re-upload")
        case .failed: return language.tr("لم يكتمل", "Failed")
        }
    }

    private func vehicleTypeLabel(_ type: String) -> String {
        switch type {
        case "sedan": return language.tr("سيدان", "Sedan")
        case "suv": return language.tr("دفع رباعي", "SUV")
        case "van": return language.tr("فان", "Van")
        case "tuktuk": return language.tr("تك تك", "TukTuk")
        default: return language.tr("أخرى", "Other")
        }
    }

    private func applicationStatusLabel(_ status: String) -> String {
        switch status.lowercased() {
        case "submitted": return language.tr("تم الإرسال للمراجعة", "Submitted")
        case "under_review", "pending_review": return language.tr("قيد المراجعة الإدارية", "Under Review")
        case "approved": return language.tr("معتمد ✓", "Approved ✓")
        case "requires_correction": return language.tr("مطلوب تعديل", "Requires Correction")
        case "rejected": return language.tr("مرفوض", "Rejected")
        case "suspended": return language.tr("موقوف مؤقتاً", "Suspended")
        default: return language.tr("مسودة غير مكتملة", "Incomplete Draft")
        }
    }

    private func reviewStatusLabel(_ status: String) -> String {
        switch status.lowercased() {
        case "approved", "verified": return language.tr("معتمدة ✓", "Approved ✓")
        case "rejected": return language.tr("مرفوضة", "Rejected")
        default: return language.tr("بانتظار المراجعة", "Pending Review")
        }
    }

    private func formatFileSize(_ bytes: Int) -> String {
        if bytes >= 1024 * 1024 {
            return String(format: "%.1f MB", locale: Locale(identifier: "en_US_POSIX"), Double(bytes) / (1024.0 * 1024.0))
        }
        return "\(max(1, bytes / 1024)) KB"
    }
}

private typealias BooleanLike = Bool

private struct PreviewPhotoItem: Identifiable {
    let id = UUID()
    let image: UIImage
    let title: String
}

/// Safe `UIImagePickerController` wrapper for Camera capture (`sourceType = .camera`).
struct CaptainCameraImagePicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let onImageCaptured: (UIImage) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.allowsEditing = false
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        private let parent: CaptainCameraImagePicker

        init(_ parent: CaptainCameraImagePicker) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let img = info[.originalImage] as? UIImage {
                parent.onImageCaptured(img)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
