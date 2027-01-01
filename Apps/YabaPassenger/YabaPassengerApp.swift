import Network
import SwiftUI
import UIKit
import UserNotifications
import YabaCore
#if canImport(MapboxMaps)
import MapboxMaps
#endif
#if canImport(FirebaseCore)
import FirebaseCore
#endif
#if canImport(FirebaseMessaging)
import FirebaseMessaging
#endif

// MARK: - Root Gate State (`AuthSessionState` in `MainActivity.kt`)

enum PassengerRootGateState: Equatable {
    case restoring
    case unauthenticated
    case authenticated(UserSession)
    case accountBanned(phone: String, reasonAr: String)
    case pendingDeletion(session: UserSession, remainingDays: Int, scheduledFor: String?)
    case serviceUnavailable(reasonAr: String, hasSavedSession: Bool)
}

enum PassengerPushDeepLink: Equatable {
    case notifications
    case supportTicket(ticketId: String?)
    case trip(tripId: String, openChat: Bool, openRating: Bool)
    case familyTracking(sessionId: String)
}

// MARK: - App Delegate for APNs / Firebase Messaging & Deep Links

final class YabaPassengerAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    weak var sessionStore: PassengerSessionStore?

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
        #if canImport(MapboxMaps)
        if let rawToken = Bundle.main.object(forInfoDictionaryKey: "MBXAccessToken") as? String {
            let token = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
            if !token.isEmpty && !token.contains("$(") && !token.contains("YOUR_") && !token.contains("REPLACE_WITH") {
                MapboxOptions.accessToken = token
            }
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
                await self?.sessionStore?.registerPushToken(tokenToUse)
            }
        }
        #elseif canImport(FirebaseMessaging)
        Messaging.messaging().apnsToken = deviceToken
        Messaging.messaging().token { [weak self] fcmToken, _ in
            guard let tokenToUse = fcmToken?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !tokenToUse.isEmpty else { return }
            Task { @MainActor [weak self] in
                await self?.sessionStore?.registerPushToken(tokenToUse)
            }
        }
        #else
        let hexToken = deviceToken.map { String(format: "%02.2hhx", $0) }.joined()
        guard !hexToken.isEmpty else { return }
        Task { @MainActor [weak self] in
            await self?.sessionStore?.registerPushToken(hexToken)
        }
        #endif
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let userInfo = notification.request.content.userInfo
        Task { @MainActor [weak self] in
            await self?.sessionStore?.handleIncomingPush(userInfo: userInfo, opened: false, appState: "foreground")
        }
        return [.banner, .sound, .badge]
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let userInfo = response.notification.request.content.userInfo
        Task { @MainActor [weak self] in
            await self?.sessionStore?.handleIncomingPush(userInfo: userInfo, opened: true, appState: "background")
        }
    }
}

#if canImport(FirebaseMessaging)
extension YabaPassengerAppDelegate: MessagingDelegate {
    func messaging(_ messaging: Messaging, didReceiveRegistrationToken fcmToken: String?) {
        guard let clean = fcmToken?.trimmingCharacters(in: .whitespacesAndNewlines),
              !clean.isEmpty else { return }
        Task { @MainActor [weak self] in
            await self?.sessionStore?.registerPushToken(clean)
        }
    }
}
#endif

@main
struct YabaPassengerApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @UIApplicationDelegateAdaptor(YabaPassengerAppDelegate.self) private var appDelegate
    @StateObject private var sessionStore = PassengerSessionStore()
    @StateObject private var networkMonitor = YabaNetworkMonitor()

    init() {
        URLCache.shared = URLCache(
            memoryCapacity: DesignSystem.Network.memoryCacheBytes,
            diskCapacity: DesignSystem.Network.diskCacheBytes,
            directory: nil
        )
        YabaTypography.registerBundledFontsIfNeeded()
        Self.configureMapboxTokenFromEnvironmentOrPlist()
    }

    var body: some Scene {
        WindowGroup {
            // Centralized reactive Dual-Theme (`system` / `light` / `dark`) persisted via `yaba_app_theme`.
            YabaTheme(language: sessionStore.language) {
                ZStack(alignment: .top) {
                    rootContentView
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if sessionStore.shouldShowBlockingMaintenance,
                       let maint = sessionStore.maintenanceStatus {
                        YabaMaintenanceBlockingView(status: maint) {
                            Task { await sessionStore.refreshMaintenanceStatus() }
                        }
                        .zIndex(50)
                    } else if sessionStore.shouldShowInTripMaintenanceBanner,
                              let maint = sessionStore.maintenanceStatus {
                        YabaInTripMaintenanceBanner(status: maint) {
                            sessionStore.dismissedInTripMaintenanceBanner = true
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                        .zIndex(40)
                    }

                    YabaSmartUpdateOverlayView(policy: sessionStore.smartUpdatePolicy)
                        .zIndex(42)

                    if networkMonitor.isOffline && sessionStore.gateState != .restoring {
                        YabaOfflineBanner(language: sessionStore.language) {
                            Task {
                                await sessionStore.refreshMaintenanceStatus()
                                if case .serviceUnavailable = sessionStore.gateState {
                                    await sessionStore.restoreSession()
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                        .zIndex(45)
                        .transition(.move(edge: .top).combined(with: .opacity))
                    }
                }
                .animation(DesignSystem.Motion.quickSpring, value: networkMonitor.isOffline)
                .onOpenURL { url in
                    sessionStore.handleDeepLink(url: url)
                }
                .onChange(of: scenePhase) { phase in
                    if phase == .active {
                        Task { await sessionStore.refreshMaintenanceStatus() }
                        guard sessionStore.currentSession != nil else { return }
                        sessionStore.startPresenceHeartbeat()
                        Task { await sessionStore.refreshWebsiteParityConfigs() }
                    } else if phase == .background {
                        guard sessionStore.currentSession != nil else { return }
                        Task {
                            await sessionStore.stopPresenceHeartbeat(reason: "backgrounded", loggedOut: false)
                        }
                    }
                }
                .task {
                    appDelegate.sessionStore = sessionStore
                    sessionStore.startBootstrapIfNeeded()
                }
            }
        }
    }

    @ViewBuilder
    private var rootContentView: some View {
        switch sessionStore.gateState {
        case .restoring:
            YabaSplashLoadingView()

        case .serviceUnavailable(let reasonAr, let hasSavedSession):
            YabaServiceUnavailableView(
                reasonAr: reasonAr,
                hasSavedSession: hasSavedSession,
                onRetry: {
                    Task { await sessionStore.restoreSession() }
                },
                onSignInDifferentAccount: hasSavedSession ? {
                    Task { await sessionStore.signOut() }
                } : nil
            )

        case .unauthenticated:
            PassengerAuthView()
                .environmentObject(sessionStore)

        case .accountBanned(let phone, let reasonAr):
            YabaAccountBannedView(phone: phone, reasonAr: reasonAr) {
                sessionStore.gateState = .unauthenticated
            }

        case .pendingDeletion(let session, let remainingDays, let scheduledFor):
            YabaPendingDeletionView(
                fullName: session.fullName,
                remainingDays: remainingDays,
                scheduledFor: scheduledFor,
                isRestoring: sessionStore.isRestoringPendingAccount,
                onRestoreAccount: {
                    Task { await sessionStore.restorePendingDeletionAccount() }
                },
                onKeepDeletedAndSignOut: {
                    Task { await sessionStore.signOut() }
                }
            )

        case .authenticated:
            PassengerHomeView()
                .environmentObject(sessionStore)
                .sheet(isPresented: $sessionStore.showCompleteProfileSheet) {
                    YabaCompleteProfileNameSheet { name in
                        await sessionStore.saveRequiredFullName(name)
                    }
                }
        }
    }

    /// Reads `MBXAccessToken` safely from `Bundle.main` (`Info.plist`) or environment without hardcoding secrets.
    static func configureMapboxTokenFromEnvironmentOrPlist() {
        let plistToken = (Bundle.main.object(forInfoDictionaryKey: "MBXAccessToken") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let envToken = (ProcessInfo.processInfo.environment["MAPBOX_ACCESS_TOKEN"]
            ?? ProcessInfo.processInfo.environment["MBXAccessToken"])?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let resolved = [plistToken, envToken]
            .compactMap { $0 }
            .first { token in
                !token.isEmpty
                    && !token.contains("$(")
                    && !token.contains("YOUR_")
                    && !token.contains("REPLACE_WITH")
            }

        #if canImport(MapboxMaps)
        if let resolved {
            MapboxOptions.accessToken = resolved
        }
        #endif
    }
}

// MARK: - Session Store (`YabahViewModel` Session / Maintenance / Preferences / Push Coordinator)

@MainActor
final class PassengerSessionStore: ObservableObject {
    @Published var gateState: PassengerRootGateState = .restoring
    @Published var currentSession: UserSession?
    @Published var language: YabaAppLanguage
    @Published var maintenanceStatus: AppMaintenanceStatus?
    @Published var dismissedInTripMaintenanceBanner: Bool = false
    @Published var isRestoringPendingAccount: Bool = false
    @Published var hasProtectedActiveTrip: Bool = false
    @Published var pendingDeepLink: PassengerPushDeepLink?
    @Published var isMapboxTokenReady: Bool = false
    @Published var enable3dVehicles: Bool = true
    @Published var broadcastBanner: InAppBroadcastBanner?
    @Published var broadcastBannerDismissed: Bool = false
    @Published var smartUpdatePolicy: SmartUpdatePolicyState?
    @Published var phase4Bootstrap: Phase4BootstrapState = Phase4BootstrapState(appScope: "passenger")
    @Published var showCompleteProfileSheet: Bool = false
    @Published var passengerAvatarPath: String? = nil
    @Published var passengerAvatarUrl: String? = nil

    @Published var interactiveSoundsEnabled: Bool {
        didSet { UserDefaults.standard.set(interactiveSoundsEnabled, forKey: "yaba_interactive_sounds") }
    }
    @Published var tripNotificationSoundsEnabled: Bool {
        didSet { UserDefaults.standard.set(tripNotificationSoundsEnabled, forKey: "yaba_trip_notif_sounds") }
    }
    @Published var vibrationEnabled: Bool {
        didSet { UserDefaults.standard.set(vibrationEnabled, forKey: "yaba_vibration") }
    }

    let config: YabaConfig
    let apiClient: ApiClient
    let realtimeClient: PhoenixWebSocketClient
    let maintenanceRealtimeClient: AppMaintenanceRealtimeClient
    let placesSearchService = BaghdadPlacesSearchService()

    private let pushDeviceIdKey = "yaba_registered_push_device_id"
    private var hasStartedBootstrap: Bool = false
    private var bootstrapTask: Task<Void, Never>?
    private var maintenanceWatchTask: Task<Void, Never>?
    private var presenceHeartbeatTask: Task<Void, Never>?

    var shouldShowBlockingMaintenance: Bool {
        guard gateState != .restoring, let maint = maintenanceStatus else { return false }
        let needsBlock = maint.isActive || maint.updateRequired
        return needsBlock && !hasProtectedActiveTrip
    }

    var shouldShowInTripMaintenanceBanner: Bool {
        guard gateState != .restoring, let maint = maintenanceStatus else { return false }
        return maint.isActive && hasProtectedActiveTrip && !dismissedInTripMaintenanceBanner
    }

    func refreshMyAvatar() async {
        guard currentSession != nil else {
            passengerAvatarPath = nil
            passengerAvatarUrl = nil
            return
        }
        if let snap = await apiClient.fetchMyAvatar() {
            passengerAvatarPath = snap.avatarPath
            passengerAvatarUrl = snap.avatarUrl
        }
    }

    init() {
        ServiceAreaGeometry.preloadAsync()
        let cfg = YabaConfig(
            environment: YabaConfig.resolvedBuildEnvironment(),
            appTarget: .passenger,
            bundleIdentifier: "yaba.taxi"
        )
        let client = ApiClient(config: cfg)
        self.config = cfg
        self.apiClient = client
        self.realtimeClient = PhoenixWebSocketClient(
            config: cfg,
            authInterceptor: client.authInterceptor
        )
        self.maintenanceRealtimeClient = AppMaintenanceRealtimeClient(config: cfg)

        let savedLangRaw = UserDefaults.standard.string(forKey: "yaba_app_language") ?? YabaAppLanguage.arabic.rawValue
        self.language = YabaAppLanguage(rawValue: savedLangRaw) ?? .arabic

        let defaults = UserDefaults.standard
        self.interactiveSoundsEnabled = defaults.object(forKey: "yaba_interactive_sounds") as? Bool ?? true
        self.tripNotificationSoundsEnabled = defaults.object(forKey: "yaba_trip_notif_sounds") as? Bool ?? true
        self.vibrationEnabled = defaults.object(forKey: "yaba_vibration") as? Bool ?? true
        YabaPassengerApp.configureMapboxTokenFromEnvironmentOrPlist()
        #if canImport(MapboxMaps)
        self.isMapboxTokenReady = !MapboxOptions.accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        #else
        self.isMapboxTokenReady = true
        #endif

        NotificationCenter.default.addObserver(
            forName: .yabaAccountBannedForceLogout,
            object: nil,
            queue: .main
        ) { [weak self] note in
            let reason = note.userInfo?["reasonAr"] as? String
            Task { @MainActor [weak self] in
                await self?.handleInstantBanForceLogout(reasonAr: reason)
            }
        }
    }

    func handleInstantBanForceLogout(reasonAr: String?) async {
        let bannedPhone = currentSession?.phoneE164 ?? ""
        await signOut()
        gateState = .accountBanned(
            phone: bannedPhone,
            reasonAr: reasonAr ?? "تم حظر رقمك من الدخول إلى يابة من قبل الإدارة."
        )
    }

    func setLanguage(_ newLanguage: YabaAppLanguage) {
        language = newLanguage
        UserDefaults.standard.set(newLanguage.rawValue, forKey: "yaba_app_language")
    }

    func startBootstrapIfNeeded() {
        guard !hasStartedBootstrap else { return }
        hasStartedBootstrap = true
        bootstrapTask = Task { [weak self] in
            await self?.bootstrap()
        }
    }

    func bootstrap() async {
        YabaBundleResources.preloadCommonAssetsAsync()
        Task { await placesSearchService.preload() }
        Task { await refreshRemoteMapTokenIfMissing() }
        Task { await refreshWebsiteParityConfigs() }
        Task {
            if let boot = await apiClient.fetchPhase4Bootstrap(appScope: "passenger") {
                self.phase4Bootstrap = boot
            }
        }
        startMaintenanceMonitor()
        await restoreSession()
    }

    func restoreSession() async {
        gateState = .restoring
        let hasSavedSession = await apiClient.authInterceptor.currentSession() != nil
        let outcome = await restoreSessionWithWatchdog(
            timeoutSeconds: 10,
            hasSavedSession: hasSavedSession
        )
        switch outcome {
        case .unauthenticated:
            currentSession = nil
            gateState = .unauthenticated
        case .authenticated(let session):
            await finalizeAuthenticatedSession(session)
        case .accountBanned(let phone, let reasonAr):
            currentSession = nil
            gateState = .accountBanned(phone: phone, reasonAr: reasonAr)
        case .pendingDeletion(let session, let remainingDays, let scheduledFor):
            currentSession = session
            gateState = .pendingDeletion(session: session, remainingDays: remainingDays, scheduledFor: scheduledFor)
        case .serviceUnavailable(let reasonAr, let hasSaved):
            gateState = .serviceUnavailable(reasonAr: reasonAr, hasSavedSession: hasSaved)
        }
    }

    private func restoreSessionWithWatchdog(
        timeoutSeconds: UInt64,
        hasSavedSession: Bool
    ) async -> SessionRestoreOutcome {
        let client = apiClient
        let fallbackReason = ApiError.networkUnavailable.localizedMessage(for: language)

        return await withTaskGroup(of: SessionRestoreOutcome.self) { group in
            group.addTask {
                await client.restoreOrVerifySession()
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: timeoutSeconds * 1_000_000_000)
                if hasSavedSession {
                    return .serviceUnavailable(reasonAr: fallbackReason, hasSavedSession: true)
                }
                return .unauthenticated
            }

            let first = await group.next()
            group.cancelAll()
            if let first {
                return first
            }
            return hasSavedSession
                ? .serviceUnavailable(reasonAr: fallbackReason, hasSavedSession: true)
                : .unauthenticated
        }
    }

    func finalizeAuthenticatedSession(_ session: UserSession) async {
        currentSession = session
        let statusLower = session.accountStatus.lowercased()
        if statusLower == "banned" || statusLower == "suspended" {
            try? await apiClient.signOut()
            currentSession = nil
            gateState = .accountBanned(
                phone: session.phoneE164,
                reasonAr: "مخالفة سياسات وشروط استخدام تطبيق يابة."
            )
            return
        }
        if statusLower == "pending_deletion" {
            gateState = .pendingDeletion(session: session, remainingDays: 30, scheduledFor: nil)
            return
        }
        Task { await refreshRemoteMapTokenIfMissing() }
        Task { await refreshWebsiteParityConfigs() }
        gateState = .authenticated(session)
        startPresenceHeartbeat()

        if session.fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 350_000_000)
                guard let self, case .authenticated(let active) = self.gateState,
                      active.fullName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                self.showCompleteProfileSheet = true
            }
        } else {
            showCompleteProfileSheet = false
        }

        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 600_000_000)
            self?.requestPushPermissionAndRegister()
        }
    }

    func restorePendingDeletionAccount() async {
        isRestoringPendingAccount = true
        defer { isRestoringPendingAccount = false }
        do {
            try await apiClient.restoreMyAccount()
            await restoreSession()
        } catch {
            // Keep screen open so user can retry or sign out
        }
    }

    func saveRequiredFullName(_ name: String) async -> String? {
        do {
            try await apiClient.updateProfileName(fullName: name)
            if let refreshed = await apiClient.currentSession() {
                currentSession = refreshed
                showCompleteProfileSheet = false
                gateState = .authenticated(refreshed)
            }
            return nil
        } catch let apiError as ApiError {
            return apiError.localizedMessage(for: language)
        } catch {
            return ApiError.networkUnavailable.localizedMessage(for: language)
        }
    }

    /// Falls back to backend `taxi-map-config` public token when `MBXAccessToken` is not injected at build time.
    func refreshRemoteMapTokenIfMissing() async {
        #if canImport(MapboxMaps)
        if !MapboxOptions.accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            isMapboxTokenReady = true
            return
        }
        if let cfg = try? await apiClient.fetchMapConfig() {
            enable3dVehicles = cfg.enable3dVehicles
            if !cfg.publicToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                MapboxOptions.accessToken = cfg.publicToken.trimmingCharacters(in: .whitespacesAndNewlines)
                isMapboxTokenReady = true
            }
        }
        #endif
    }

    func dismissBroadcastBanner() {
        if let key = broadcastBanner?.dismissKey, !key.isEmpty {
            UserDefaults.standard.set(key, forKey: "yaba_dismissed_broadcast_id_passenger")
        }
        broadcastBannerDismissed = true
    }

    func refreshWebsiteParityConfigs() async {
        if let banner = await apiClient.fetchInAppBroadcastBanner(),
           banner.enabled,
           banner.matches(appTarget: "passenger") {
            let dismissedId = UserDefaults.standard.string(forKey: "yaba_dismissed_broadcast_id_passenger")
            broadcastBanner = banner
            broadcastBannerDismissed = (dismissedId == banner.dismissKey)
        } else {
            broadcastBanner = nil
            broadcastBannerDismissed = true
        }
        if let flag3d = await apiClient.fetchEnable3dVehiclesSetting() {
            enable3dVehicles = flag3d
        }
        if let update = await apiClient.checkSmartAppUpdate(
            installedVersionCode: config.versionCode,
            hasActiveTrip: hasProtectedActiveTrip
        ) {
            smartUpdatePolicy = update
        }
    }

    func refreshMaintenanceStatus() async {
        if let status = try? await apiClient.fetchAppMaintenanceStatus(versionCode: config.versionCode) {
            maintenanceStatus = status
            if !status.isActive {
                dismissedInTripMaintenanceBanner = false
            }
        }
    }

    private func startMaintenanceMonitor() {
        maintenanceWatchTask?.cancel()
        maintenanceWatchTask = Task { [weak self] in
            guard let self else { return }
            await self.refreshMaintenanceStatus()
            let stream = await self.maintenanceRealtimeClient.watchMaintenance()
            for await event in stream {
                if Task.isCancelled { break }
                if case .maintenanceChanged = event {
                    await self.refreshMaintenanceStatus()
                }
            }
        }
    }

    // MARK: - Push Notifications (`taxi-notifications` & `ack_push_delivery`)

    private func requestPushPermissionAndRegister() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            guard granted else { return }
            Task { @MainActor in
                UIApplication.shared.registerForRemoteNotifications()
            }
        }
    }

    func registerPushToken(_ token: String) async {
        guard currentSession != nil, !token.isEmpty else { return }
        let appVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        let req = RegisterPushDeviceRequest(
            deviceToken: token,
            appType: .passenger,
            deviceLabel: UIDevice.current.name,
            appVersion: appVersion,
            notificationsPermitted: true
        )
        if let deviceId = try? await apiClient.registerPushDevice(req), !deviceId.isEmpty {
            UserDefaults.standard.set(deviceId, forKey: pushDeviceIdKey)
        }
    }

    func handleIncomingPush(userInfo: [AnyHashable: Any], opened: Bool, appState: String) async {
        let notificationId = (userInfo["notification_id"] as? String) ?? (userInfo["message_id"] as? String)
        let savedDeviceId = UserDefaults.standard.string(forKey: pushDeviceIdKey)
        if let notificationId, !notificationId.isEmpty {
            try? await apiClient.ackPushDelivery(
                AckPushDeliveryRequest(
                    notificationId: notificationId,
                    deviceId: savedDeviceId,
                    appState: appState,
                    displayed: true,
                    opened: opened
                )
            )
        }
        guard opened else { return }

        if let deepLinkStr = userInfo["deep_link"] as? String, let url = URL(string: deepLinkStr) {
            handleDeepLink(url: url)
            return
        }
        let type = (userInfo["type"] as? String)?.lowercased() ?? ""
        let tripId = userInfo["trip_id"] as? String
        let ticketId = userInfo["ticket_id"] as? String
        let sessionId = (userInfo["session_id"] as? String) ?? (userInfo["share_session_id"] as? String)

        if type == "family_share_joined", let tripId {
            pendingDeepLink = .trip(tripId: tripId, openChat: false, openRating: false)
        } else if type.hasPrefix("family_share_"), let sessionId {
            pendingDeepLink = .familyTracking(sessionId: sessionId)
        } else if type == "support_reply" || type == "appeal_resolved" || ticketId != nil {
            pendingDeepLink = .supportTicket(ticketId: ticketId)
        } else if type == "trip_chat_message", let tripId {
            pendingDeepLink = .trip(tripId: tripId, openChat: true, openRating: false)
        } else if type == "trip_completed", let tripId {
            pendingDeepLink = .trip(tripId: tripId, openChat: false, openRating: true)
        } else if let tripId {
            pendingDeepLink = .trip(tripId: tripId, openChat: false, openRating: false)
        } else {
            pendingDeepLink = .notifications
        }
    }

    func handleDeepLink(url: URL) {
        guard let scheme = url.scheme?.lowercased(), scheme == "yaba" || scheme == "yabah" else { return }
        let host = url.host?.lowercased() ?? ""
        let parts = url.pathComponents.filter { $0 != "/" }

        switch host {
        case "support":
            let validTicket = parts.first.flatMap { UUID(uuidString: $0) != nil ? $0 : nil }
            pendingDeepLink = .supportTicket(ticketId: validTicket)
        case "notifications":
            pendingDeepLink = .notifications
        case "family-track":
            if let sessionId = parts.first, UUID(uuidString: sessionId) != nil {
                pendingDeepLink = .familyTracking(sessionId: sessionId)
            }
        case "trip":
            if let tripId = parts.first, UUID(uuidString: tripId) != nil {
                let tail = parts.dropFirst().first?.lowercased()
                pendingDeepLink = .trip(
                    tripId: tripId,
                    openChat: tail == "chat",
                    openRating: tail == "rate"
                )
            }
        default:
            break
        }
    }

    func startPresenceHeartbeat() {
        guard currentSession != nil else { return }
        presenceHeartbeatTask?.cancel()
        presenceHeartbeatTask = Task { @MainActor [weak self] in
            var intervalSeconds: TimeInterval = 30
            while !Task.isCancelled {
                guard let self, self.currentSession != nil else { break }
                let outcome = await self.apiClient.sendPresenceHeartbeatWithOutcome()
                if outcome.revoked {
                    self.presenceHeartbeatTask = nil
                    let bannedPhone = self.currentSession?.phoneE164 ?? ""
                    await self.signOut()
                    if outcome.banned {
                        self.gateState = .accountBanned(
                            phone: bannedPhone,
                            reasonAr: outcome.banReason ?? "تم حظر رقمك من الدخول إلى يابة من قبل الإدارة."
                        )
                    }
                    break
                }
                intervalSeconds = outcome.nextIntervalSeconds
                let nanos = UInt64(max(15.0, min(120.0, intervalSeconds)) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: nanos)
            }
        }
    }

    func stopPresenceHeartbeat(reason: String = "backgrounded", loggedOut: Bool = false) async {
        presenceHeartbeatTask?.cancel()
        presenceHeartbeatTask = nil
        guard currentSession != nil else { return }
        await apiClient.sendPresenceDisconnect(reason: reason, loggedOut: loggedOut)
    }

    func signOut() async {
        maintenanceWatchTask?.cancel()
        maintenanceWatchTask = nil
        await maintenanceRealtimeClient.stop()
        await stopPresenceHeartbeat(reason: "logout", loggedOut: true)
        if let savedDeviceId = UserDefaults.standard.string(forKey: pushDeviceIdKey), !savedDeviceId.isEmpty {
            try? await apiClient.deactivatePushDevice(deviceId: savedDeviceId)
            UserDefaults.standard.removeObject(forKey: pushDeviceIdKey)
        }
        try? await apiClient.signOut()
        await realtimeClient.stop()
        currentSession = nil
        hasProtectedActiveTrip = false
        gateState = .unauthenticated
    }
}

// MARK: - Live Network Connectivity Monitor (`NWPathMonitor`) & Offline Banner

@MainActor
final class YabaNetworkMonitor: ObservableObject {
    @Published private(set) var isOffline: Bool = false

    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "taxi.yaba.network.monitor")

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let offline = (path.status != .satisfied)
            Task { @MainActor [weak self] in
                self?.isOffline = offline
            }
        }
        monitor.start(queue: queue)
    }

    deinit {
        monitor.cancel()
    }
}

private struct YabaOfflineBanner: View {
    let language: YabaAppLanguage
    let onRetry: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.slash")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(YabaColors.pureWhite)

            Text(language.tr("لا يوجد اتصال بالإنترنت — جاري انتظار الشبكة", "No internet connection — waiting for network"))
                .font(YabaTypography.labelMediumBold)
                .foregroundColor(YabaColors.pureWhite)
                .lineLimit(2)

            Spacer(minLength: 4)

            Button {
                YabaHaptics.impact(.light)
                onRetry()
            } label: {
                Text(language.tr("إعادة المحاولة", "Retry"))
                    .font(YabaTypography.labelSmallExtraBold)
                    .foregroundColor(YabaColors.deepCharcoal)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(YabaColors.pureWhite))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(.ultraThinMaterial)
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(YabaColors.dangerRed.opacity(0.90))
            }
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.white.opacity(0.26), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.24), radius: 14, y: 6)
    }
}
