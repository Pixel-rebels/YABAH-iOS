import MapKit
import SwiftUI
import YabaCore

struct CaptainHomeView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var sessionStore: CaptainSessionStore

    @State private var isOnline = false
    @State private var showDocumentsSheet = false
    @State private var cameraRegion = MKCoordinateRegion(
        center: GeoMath.baghdadCenter.coordinate,
        span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05)
    )

    var body: some View {
        let isArabic = language.isRTL

        ZStack(alignment: .bottom) {
            Map(coordinateRegion: $cameraRegion)
                .ignoresSafeArea()

            VStack {
                HStack {
                    Button {
                        Task { await sessionStore.signOut() }
                    } label: {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(palette.onSurface)
                            .padding(12)
                            .background(Circle().fill(palette.surface))
                            .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
                    }

                    Spacer()

                    Button {
                        showDocumentsSheet = true
                    } label: {
                        Label(
                            isArabic ? "المستندات" : "Documents",
                            systemImage: "doc.text.fill"
                        )
                        .font(YabaTypography.labelLarge)
                        .foregroundColor(palette.onSurface)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Capsule().fill(palette.surface))
                        .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                Spacer()
            }

            // Captain Status Card
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(
                            isOnline
                                ? (isArabic ? "أنت متصل الآن" : "You are Online")
                                : (isArabic ? "غير متصل" : "Offline")
                        )
                        .font(YabaTypography.headlineSmall)
                        .foregroundColor(palette.onSurface)

                        Text(
                            isOnline
                                ? (isArabic ? "جاهز لاستقبال طلبات الركاب القريبة" : "Ready to receive nearby ride requests")
                                : (isArabic ? "فعّل الاتصال للبدء باستقبال الطلبات" : "Go online to start receiving requests")
                        )
                        .font(YabaTypography.bodyMedium)
                        .foregroundColor(palette.onSurfaceVariant)
                    }

                    Spacer()

                    Circle()
                        .fill(isOnline ? YabaColors.successGreen : YabaColors.mutedSlate)
                        .frame(width: 14, height: 14)
                }

                YabaPrimaryButton(
                    isOnline
                        ? (isArabic ? "إيقاف استقبال الطلبات" : "Go Offline")
                        : (isArabic ? "البدء بالعمل (متصل)" : "Go Online"),
                    backgroundColor: isOnline ? YabaColors.dangerRed : YabaColors.turquoise
                ) {
                    isOnline.toggle()
                }
            }
            .padding(20)
            .background(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(palette.surface)
                    .ignoresSafeArea(edges: .bottom)
            )
            .shadow(color: .black.opacity(0.12), radius: 16, y: -4)
        }
        .sheet(isPresented: $showDocumentsSheet) {
            CaptainDocumentsPlaceholderView()
        }
    }
}
