import SwiftUI
import UIKit
import UserNotifications
import YabaCore
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseMessaging)
import FirebaseMessaging
#endif

final class YabaCaptainAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    weak var captainStore: CaptainStore?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        #if canImport(FirebaseCore)
        if let plistPath = Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist"),
           let plistDict = NSDictionary(contentsOfFile: plistPath),
           let googleAppId = plistDict["GOOGLE_APP_ID"] as? String,
           !googleAppId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           !googleAppId.contains("REPLACE_WITH_"),
           let options = FirebaseOptions(contentsOfFile: plistPath) {
            if FirebaseApp.app() == nil {
                FirebaseApp.configure(options: options)
            }
            #if canImport(FirebaseMessaging)
            Messaging.messaging().delegate = self
            #endif
        }
        #endif
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        #if canImport(FirebaseMessaging) && canImport(FirebaseCore)
        guard FirebaseApp.app() != nil else { return }
        Messaging.messaging().apnsToken = deviceToken
        Messaging.messaging().token { [weak self] fcmToken, _ in
            guard let tokenToUse = fcmToken?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !tokenToUse.isEmpty else { return }
            Task { @MainActor [weak self] in
                await self?.captainStore?.registerPushToken(tokenToUse)
            }
        }
        #elseif canImport(FirebaseMessaging)
        Messaging.messaging().apnsToken = deviceToken
        Messaging.messaging().token { [weak self] fcmToken, _ in
            guard let tokenToUse = fcmToken?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !tokenToUse.isEmpty else { return }
            Task { @MainActor [weak self] in
                await self?.captainStore?.registerPushToken(tokenToUse)
            }
        }
        #else
        let hexToken = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        guard !hexToken.isEmpty else { return }
        Task { @MainActor [weak self] in
            await self?.captainStore?.registerPushToken(hexToken)
        }
        #endif
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let userInfo = notification.request.content.userInfo
        await captainStore?.handleIncomingPush(userInfo: userInfo, opened: false, appState: "foreground")
        return [.banner, .sound, .badge]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        await captainStore?.handleIncomingPush(userInfo: userInfo, opened: true, appState: "background")
    }
}

#if canImport(FirebaseMessaging)
extension YabaCaptainAppDelegate: MessagingDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let clean = fcmToken?.trimmingCharacters(in: .whitespacesAndNewlines),
              !clean.isEmpty else { return }
        Task { @MainActor [weak self] in
            await self?.captainStore?.registerPushToken(clean)
        }
    }
}
#endif

@main
struct YabaCaptainApp: App {
    @UIApplicationDelegateAdaptor(YabaCaptainAppDelegate.self) private var appDelegate
    @StateObject private var store = CaptainStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        YabaTypography.registerBundledFontsIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            // Centralized reactive Dual-Theme (`system` / `light` / `dark`) persisted via `yaba_app_theme`.
            YabaTheme(language: store.language) {
                GeometryReader { proxy in
                    ZStack {
                        rootContent

                        YabaSmartUpdateOverlayView(policy: store.smartUpdatePolicy)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .zIndex(25)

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
                                    .frame(width: min(320, proxy.size.width * 0.82))
                                Spacer(minLength: 0)
                            }
                            .transition(.move(edge: .leading))
                            .zIndex(20)
                        }

                        if let toast = store.toastMessage {
                            VStack {
                                CaptainBannerToast(message: toast, isError: store.toastIsError) {
                                    store.toastMessage = nil
                                }
                                .padding(.horizontal, 16)
                                .padding(.top, 58)
                                Spacer()
                            }
                            .transition(.move(edge: .top).combined(with: .opacity))
                            .zIndex(30)
                        }
                    }
                }
                .animation(DesignSystem.Motion.sheetSpring, value: store.isDrawerOpen)
                .task {
                    appDelegate.captainStore = store
                    await store.bootstrap()
                }
                .onChange(of: scenePhase) { phase in
                    store.handleScenePhaseChange(phase)
                    if phase == .active {
                        Task {
                            if case .authenticated = store.rootGate {
                                await store.refreshCaptainStatusIfStale()
                            }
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
                title: store.language.tr("تم حظر رقمك من الدخول إلى يابة", "Account Banned"),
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
            if store.uiFeatures.walletEnabled {
                CaptainWalletView()
            } else {
                CaptainHomeView()
            }
        case .challengesAndDemand:
            CaptainChallengesAndDemandView()
        case .medals:
            YabaMedalsView(
                apiClient: store.apiClient,
                role: "captain",
                onBack: { store.activeDestination = .homeRadar },
                onOpenMenu: {
                    withAnimation(DesignSystem.Motion.sheetSpring) {
                        store.isDrawerOpen = true
                    }
                }
            )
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
