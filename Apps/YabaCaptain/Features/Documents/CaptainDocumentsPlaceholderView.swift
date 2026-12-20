import SwiftUI
import YabaCore

struct CaptainDocumentsPlaceholderView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss

    private struct DocumentRequirementItem: Identifiable {
        let id: String
        let titleAr: String
        let titleEn: String
        let icon: String
    }

    private let requiredDocs: [DocumentRequirementItem] = [
        DocumentRequirementItem(id: "national_id", titleAr: "البطاقة الوطنية الموحدة", titleEn: "National ID Card", icon: "person.text.rectangle"),
        DocumentRequirementItem(id: "driver_license", titleAr: "إجازة السوق سارية المفعول", titleEn: "Valid Driver License", icon: "car.badge.gearshape"),
        DocumentRequirementItem(id: "vehicle_registration", titleAr: "السنوية (إجازة المركبة)", titleEn: "Vehicle Registration", icon: "doc.richtext"),
        DocumentRequirementItem(id: "vehicle_photo", titleAr: "صورة حديثة للمركبة", titleEn: "Recent Vehicle Photo", icon: "camera.fill")
    ]

    var body: some View {
        let isArabic = language.isRTL

        NavigationStack {
            List {
                Section {
                    ForEach(requiredDocs) { item in
                        HStack(spacing: 12) {
                            Image(systemName: item.icon)
                                .foregroundColor(palette.primary)
                                .frame(width: 28)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(isArabic ? item.titleAr : item.titleEn)
                                    .font(YabaTypography.titleSmall)
                                    .foregroundColor(palette.onSurface)
                                Text(isArabic ? "بانتظار الرفع والمراجعة" : "Pending upload & review")
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                            }

                            Spacer()

                            Image(systemName: language.isRTL ? "chevron.left" : "chevron.right")
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(palette.onSurfaceVariant)
                        }
                        .padding(.vertical, 6)
                    }
                } header: {
                    Text(isArabic ? "المستمسكات المطلوبة للتفعيل" : "Required Verification Documents")
                        .font(YabaTypography.labelMedium)
                }
            }
            .navigationTitle(isArabic ? "مستندات الكابتن" : "Captain Documents")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isArabic ? "إغلاق" : "Close") {
                        dismiss()
                    }
                }
            }
        }
    }
}
