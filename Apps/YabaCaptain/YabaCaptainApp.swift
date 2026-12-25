import SwiftUI
import UIKit
import UserNotifications
import YabaCore

final class YabaCaptainAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    weak var captainStore: CaptainStore?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let hexToken = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        guard !hexToken.isEmpty else { return }
        Task { @MainActor [weak self] in
            await self?.captainStore?.registerPushToken(hexToken)
        }
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .badge]
    }
}

@main
struct YabaCaptainApp: App {
    @UIApplicationDelegateAdaptor(YabaCaptainAppDelegate.self) private var appDelegate
    @StateObject private var store = CaptainStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        YabaTypography.prewarmFontsInBackground()
    }

    var body: some Scene {
        WindowGroup {
            YabaTheme(language: store.language, colorScheme: .dark) {
                ZStack {
                    rootContent

                    if case .authenticated = store.rootGate, store.isDrawerOpen {
                        Color.black.opacity(0.55)
                            .ignoresSafeArea()
                            .onTapGesture {
                                withAnimation(DesignSystem.Motion.sheetSpring) {
                                    store.isDrawerOpen = false
                                }
                            }
                            .transition(.opacity)

                        HStack(spacing: 0) {
                            CaptainNavigationDrawerView()
                                .environmentObject(store)
                                .frame(width: min(320, UIScreen.main.bounds.width * 0.82))
                            Spacer(minLength: 0)
                        }
                        .transition(.move(edge: .leading))
                        .zIndex(20)
                    }

                    if let toast = store.toastMessage {
                        VStack {
                            Spacer()
                            CaptainBannerToast(message: toast, isError: store.toastIsError) {
                                store.toastMessage = nil
                            }
                            .padding(.horizontal, 16)
                            .padding(.bottom, 22)
                        }
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .zIndex(30)
                    }
                }
                .animation(DesignSystem.Motion.sheetSpring, value: store.isDrawerOpen)
                .task {
                    appDelegate.captainStore = store
                    await store.bootstrap()
                }
                .onChange(of: scenePhase) { phase in
                    if phase == .active, case .authenticated = store.rootGate {
                        Task {
                            await store.refreshCaptainStatusIfStale()
                            await store.refreshMaintenanceOnForeground()
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        switch store.rootGate {
        case .splash:
            CaptainSplashScreen()

        case .unauthenticated:
            CaptainAuthView()
                .environmentObject(store)

        case .maintenance(let titleAr, let messageAr):
            CaptainGateActionScreen(
                icon: "wrench.and.screwdriver.fill",
                iconColor: CaptainColors.amberGold,
                title: titleAr,
                message: messageAr,
                primaryTitle: store.language.tr("إعادة التحقق", "Retry")
            ) {
                Task { await store.bootstrap() }
            }

        case .forceUpdate(let messageAr, let storeUrl):
            CaptainGateActionScreen(
                icon: "arrow.down.circle.fill",
                iconColor: CaptainColors.cream,
                title: store.language.tr("تحديث مطلوب للتطبيق", "Update Required"),
                message: messageAr,
                primaryTitle: store.language.tr("تحديث الآن", "Update Now")
            ) {
                if let raw = storeUrl, let url = URL(string: raw) {
                    UIApplication.shared.open(url)
                }
            }

        case .banned(let phone, let reasonAr):
            CaptainGateActionScreen(
                icon: "hand.raised.fill",
                iconColor: CaptainColors.redDanger,
                title: store.language.tr("تم حظر رقمك من الدخول إلى يابه", "Account Banned"),
                message: phone,
                detail: reasonAr,
                primaryTitle: store.language.tr("العودة لتسجيل الدخول برقم آخر", "Sign in with another number")
            ) {
                store.rootGate = .unauthenticated
            }

        case .pendingDeletion(let remainingDays, _):
            CaptainGateActionScreen(
                icon: "clock.arrow.2.circlepath",
                iconColor: CaptainColors.amberGold,
                title: store.language.tr("حسابك مجدول للحذف", "Account Scheduled for Deletion"),
                message: store.language.tr(
                    "متبقي \(remainingDays) يوماً قبل الحذف النهائي. يمكنك استرجاع حسابك الآن.",
                    "\(remainingDays) days remaining before permanent deletion. You can restore your account now."
                ),
                primaryTitle: store.language.tr("استرجاع حسابي الآن", "Restore My Account Now"),
                primaryAction: { Task { await store.restorePendingDeletionAccount() } },
                secondaryTitle: store.language.tr("إبقاء الحساب محذوفاً وتسجيل الخروج", "Keep Deleted & Sign Out"),
                secondaryAction: { Task { await store.signOut() } }
            )

        case .offline(let reasonAr):
            CaptainGateActionScreen(
                icon: "wifi.slash",
                iconColor: CaptainColors.redSoftInk,
                title: store.language.tr("تعذّر الاتصال بالإنترنت", "No Internet Connection"),
                message: reasonAr,
                primaryTitle: store.language.tr("إعادة المحاولة", "Retry")
            ) {
                Task { await store.bootstrap() }
            }

        case .authenticated:
            authenticatedDestinationView
                .environmentObject(store)
        }
    }

    @ViewBuilder
    private var authenticatedDestinationView: some View {
        switch store.activeDestination {
        case .homeRadar:
            CaptainHomeView()
        case .earnings:
            CaptainEarningsAndCalendarView()
        case .tripHistory:
            CaptainTripHistoryView()
        case .portalAndDocs:
            CaptainPortalView()
        case .subscriptions:
            CaptainSubscriptionView()
        case .profileAndSettings:
            CaptainProfileSettingsView()
        case .wallet:
            CaptainWalletView()
        case .challengesAndDemand:
            CaptainChallengesAndDemandView()
        case .notifications:
            CaptainNotificationsView()
        case .vehicleAndProfile:
            CaptainVehicleAndProfileView()
        case .violations:
            CaptainViolationsView()
        case .support:
            CaptainSupportView()
        }
    }
}
