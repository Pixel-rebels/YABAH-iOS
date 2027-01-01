@preconcurrency import CoreLocation
import Foundation
import os
import SwiftUI
import UIKit
import UserNotifications
import YabaCore

private let captainStoreLogger = Logger(subsystem: "Captain.Yaba.Taxi", category: "Store")

struct CaptainLocalDocInfo: Equatable {
    let fileName: String
    let sizeBytes: Int
    let previewData: Data?
}

enum CaptainDocumentNoticeAction: Equatable {
    case goToProfile
    case goToVehicle
    case enterExpiry
}

struct CaptainDocumentNotice: Equatable {
    let message: String
    let action: CaptainDocumentNoticeAction?
}

@MainActor
final class CaptainStore: NSObject, ObservableObject {
    // MARK: - Root Gate & Session State
    enum RootGate: Equatable {
        case splash
        case authenticated
        case unauthenticated
        case maintenance(titleAr: String, messageAr: String)
        case forceUpdate(messageAr: String, storeUrl: String?)
        case banned(phone: String, reasonAr: String)
        case pendingDeletion(remainingDays: Int, scheduledFor: String?)
        case offline(reasonAr: String)
    }

    @Published var rootGate: RootGate = .splash
    @Published var currentSession: UserSession?
    @Published var language: YabaAppLanguage = {
        if let raw = UserDefaults.standard.string(forKey: "yaba_captain_lang"),
           let lang = YabaAppLanguage(rawValue: raw) {
            return lang
        }
        return .arabic
    }() {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "yaba_captain_lang") }
    }

    // Navigation
    @Published var activeDestination: CaptainHubDestination = .homeRadar
    @Published var isDrawerOpen: Bool = false

    // Map Appearance & Radar Filters
    @Published var isDarkMap: Bool = UserDefaults.standard.object(forKey: "yaba_cap_dark_map") as? Bool ?? false {
        didSet { UserDefaults.standard.set(isDarkMap, forKey: "yaba_cap_dark_map") }
    }
    @Published var is3DMapEnabled: Bool = UserDefaults.standard.object(forKey: "yaba_cap_3d_map") as? Bool ?? false {
        didSet { UserDefaults.standard.set(is3DMapEnabled, forKey: "yaba_cap_3d_map") }
    }
    @Published var selectedQuickFilter: String = "all" // "all", "economy", "taxi"
    @Published var returnToHomeEnabled: Bool = false
    @Published var returnHomeUsageCount: Int = 0
    @Published var returnHomeDestinationZone: String = UserDefaults.standard.string(forKey: "yaba_cap_home_zone") ?? "" {
        didSet { UserDefaults.standard.set(returnHomeDestinationZone, forKey: "yaba_cap_home_zone") }
    }
    @Published var dismissedRadarTripIds: Set<String> = []
    @Published var broadcastBanner: InAppBroadcastBanner?
    @Published var broadcastBannerDismissed: Bool = false
    @Published var smartUpdatePolicy: SmartUpdatePolicyState?
    @Published var phase4Bootstrap: Phase4BootstrapState = Phase4BootstrapState(appScope: "captain")
    @Published var serverDestinationMode: CaptainDestinationModeState = CaptainDestinationModeState()
    @Published var mapPublicToken: String? = nil
    @Published var showMapAppearanceCard: Bool = false
    @Published var showRadarClassesSheet: Bool = false
    @Published var bottomSheetDetent: CaptainSheetDetent = .half
    @Published var mapZoomDeltaNonce: Int = 0
    @Published var mapZoomStep: Double = 1.0
    @Published var mapRecenterNonce: Int = 0

    enum CaptainSheetDetent: String {
        case collapsed
        case half
    }

    // Captain Operational State
    @Published var profileStatus: CaptainProfileStatus?
    @Published var isOnline: Bool = false
    @Published var isTogglingOnline: Bool = false
    @Published var isLoadingStatus: Bool = false
    @Published var lastAreaUpdatedTime: String = BaghdadPeriodClock.currentTimeHHMM()

    // Live Location
    @Published var captainCoordinate: CLLocationCoordinate2D = GeoMath.baghdadCenter.coordinate
    @Published var captainHeading: Double = 0
    @Published var captainAccuracyMeters: Double? = nil
    @Published var hasGpsFix: Bool = false
    @Published var locationAuthorized: Bool = true

    // Radar Requests & Active Trip
    @Published var radarSnapshot: RadarSnapshot = RadarSnapshot()
    @Published var radarClasses: RadarClassesSnapshot = RadarClassesSnapshot(
        vehicleLabel: nil,
        seatCount: 4,
        allSelected: true,
        classes: [
            RadarClassOption(code: "economy", nameAr: "أوفر", nameEn: "Economy", maxPassengers: 4, selected: true),
            RadarClassOption(code: "taxi", nameAr: "تكسي", nameEn: "Taxi", maxPassengers: 4, selected: true)
        ]
    )
    @Published var selectedRadarRequestId: String?
    @Published var isSavingRadarClasses: Bool = false
    @Published var isAcceptingTripId: String?
    @Published var isTransitioningTripAction: String?
    @Published var activeTrip: ActiveTripSummary?
    private var lastFastAcceptAt: Date?
    @Published var pendingSettlementTrip: ActiveTripSummary?
    @Published var isSubmittingSettlement: Bool = false
    @Published var isRespondingDestChange: Bool = false
    @Published var isSubmittingTripSafetyAction: Bool = false
    @Published var activeRestriction: CaptainTemporaryRestriction?
    @Published var isSubmittingAppeal: Bool = false
    @Published var tripChatMessages: [TripChatMessage] = []
    @Published var isSendingTripChat: Bool = false

    // Live Demand Hotspots & Pro Insights
    @Published var hotspotsMode: HotspotMode = .mostDemanded
    @Published var hotspotsServiceFilter: HotspotServiceFilter = .all
    @Published var hotspotsSnapshot: DemandHotspotsSnapshot?
    @Published var isLoadingHotspots: Bool = false
    @Published var hotspotsError: String?
    @Published var focusedHotspot: DemandHotspotZone?
    @Published var proInsights: CaptainProInsights = CaptainProInsights()
    @Published var isLoadingProInsights: Bool = false

    // Earnings, Calendar & History
    @Published var selectedYear: Int = BaghdadPeriodClock.currentYearMonth().year
    @Published var selectedMonth: Int = BaghdadPeriodClock.currentYearMonth().month
    @Published var earningsPeriodFilter: String = "week" // "today", "week", "month"
    @Published var financialSummary: CaptainFinancialSummary?
    @Published var isLoadingEarnings: Bool = true
    @Published var earningsError: String?
    @Published var financialCalendar: CaptainFinancialCalendar?
    @Published var isLoadingCalendar: Bool = false
    @Published var calendarError: String?
    @Published var selectedDayDate: String?
    @Published var dayDetails: CaptainDayDetails?
    @Published var isLoadingDayDetails: Bool = false

    @Published var historyCategory: String = "all"
    @Published var historyPeriod: String = "all"
    @Published var historyDateFrom: String?
    @Published var historyDateTo: String?
    @Published var historyTrips: [CaptainHistoryTripItem] = []
    @Published var historyHasMore: Bool = false
    @Published var historyNextCursor: CaptainCursor?
    @Published var isLoadingHistory: Bool = false
    @Published var isLoadingMoreHistory: Bool = false
    @Published var historyError: String?
    @Published var selectedTripDetail: CaptainTripDetail?
    @Published var isLoadingTripDetail: Bool = false

    // Wallet & Tier
    @Published var walletTransactions: [CaptainWalletTransaction] = []
    @Published var isLoadingWallet: Bool = false
    @Published var tierStatus: CaptainTierStatusResponse = CaptainTierStatusResponse()
    @Published var vipStatus: UserVipStatus = UserVipStatus(role: "captain")

    // Documents & Application Onboarding (Persisted in Store so camera/gallery dismissal never resets step/fields)
    @Published var seenWelcomeIntro: Bool = UserDefaults.standard.bool(forKey: "yaba_captain_seen_welcome") {
        didSet { UserDefaults.standard.set(seenWelcomeIntro, forKey: "yaba_captain_seen_welcome") }
    }
    @Published var captainOnboardingStep: Int = 1
    @Published var captainProfileDraft: CaptainProfileDraft = CaptainProfileDraft()
    @Published var savedCaptainProfileDraft: CaptainProfileDraft?
    @Published var captainVehicleDraft: CaptainVehicleDraft = CaptainVehicleDraft()
    @Published var savedCaptainVehicleDraft: CaptainVehicleDraft?
    @Published var captainFormProblems: [String] = []
    @Published var documentExpiryDates: [String: String] = [:]
    @Published var documentsByType: [String: CaptainDocumentRecord] = [:]
    @Published var documentStageByType: [String: CaptainDocumentUploadStatus] = [:]
    @Published var documentFileInfoByType: [String: CaptainLocalDocInfo] = [:]
    @Published var documentErrorByType: [String: String] = [:]
    @Published var documentNoticeByType: [String: CaptainDocumentNotice] = [:]
    @Published var unregisteredPathByType: [String: String] = [:]
    @Published var keptDocumentBytesByType: [String: Data] = [:]
    @Published var awaitingExpiryDocTypes: Set<String> = []
    @Published var activePickerDocType: String?
    @Published var showOnboardingWizardSheet: Bool = false
    @Published var showVipHubSheet: Bool = false
    @Published var uiFeatures: MobileUiFeaturesConfig = MobileUiFeaturesConfig.loadCached(role: "captain")
    @Published var pendingNewCaptainOnboarding: Bool = false
    @Published var isLoadingDocuments: Bool = false
    @Published var isSavingProfile: Bool = false
    @Published var isSavingVehicle: Bool = false
    @Published var uploadingDocType: String?
    @Published var isSubmittingApplication: Bool = false

    // Subscriptions
    @Published var subscriptionPlans: [SubscriptionPlan] = []
    @Published var isLoadingPlans: Bool = false
    @Published var plansError: String?
    @Published var selectedPlanId: String?
    @Published var paymentInstructions: PaymentInstructions = PaymentInstructions(
        ar: "رقم الحوالة الرسمي: 1728895275",
        en: "Official transfer number: 1728895275"
    )
    @Published var latestSubscriptionRequest: SubscriptionRequestInfo?
    @Published var selectedReceiptFileName: String?
    @Published var selectedReceiptData: Data?
    @Published var selectedReceiptMime: String = "image/jpeg"
    @Published var selectedReceiptExt: String = "jpg"
    @Published var transferReferenceInput: String = ""
    @Published var isSubmittingSubscription: Bool = false

    // Notifications, Violations, Lost Items & Support
    @Published var notifications: [CaptainNotificationItem] = []
    @Published var unreadNotificationCount: Int = 0
    @Published var isLoadingNotifications: Bool = false
    @Published var violations: [CaptainViolationRecord] = []
    @Published var appeals: [CaptainEnforcementAppeal] = []
    @Published var lostItems: [CaptainLostItemReport] = []
    @Published var supportTickets: [SupportTicketItem] = []
    @Published var selectedSupportTicket: SupportTicketItem?
    @Published var supportMessages: [SupportMessageItem] = []
    @Published var isLoadingSupport: Bool = false
    @Published var isDeletingAccount: Bool = false

    // Feedback Toast
    @Published var toastMessage: String?
    @Published var toastIsError: Bool = false

    let config: YabaConfig
    let apiClient: ApiClient
    let realtimeClient: PhoenixWebSocketClient
    let chatRealtimeClient: TripChatRealtimeClient
    let maintenanceRealtimeClient: AppMaintenanceRealtimeClient

    private var locationManager: CLLocationManager?
    private var radarPollingTask: Task<Void, Never>?
    private var radarPollSeq: UInt64 = 0
    private var arrivalObservedAtByTripId: [String: Date] = [:]
    private var heartbeatTask: Task<Void, Never>?
    private var tripRealtimeTask: Task<Void, Never>?
    private var tripChatRealtimeTask: Task<Void, Never>?
    private var captainRealtimeTask: Task<Void, Never>?
    private var maintenanceWatchTask: Task<Void, Never>?
    private var isBootstrapping = false
    private var isUpdatingLocation = false
    private var lastStatusRefreshAt: Date?
    private let pushDeviceIdKey = "yaba_captain_push_device_id"

    override init() {
        let cfg = YabaConfig(
            environment: YabaConfig.resolvedBuildEnvironment(),
            appTarget: .captain,
            bundleIdentifier: "Captain.Yaba.Taxi"
        )
        let client = ApiClient(config: cfg)
        self.config = cfg
        self.apiClient = client
        self.realtimeClient = PhoenixWebSocketClient(
            config: cfg,
            authInterceptor: client.authInterceptor
        )
        self.chatRealtimeClient = TripChatRealtimeClient(
            config: cfg,
            authInterceptor: client.authInterceptor
        )
        self.maintenanceRealtimeClient = AppMaintenanceRealtimeClient(config: cfg)
        super.init()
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
        let phone = currentSession?.phoneE164 ?? ""
        await signOut()
        rootGate = .banned(
            phone: phone,
            reasonAr: reasonAr ?? language.tr("تم حظر حسابك من استخدام تطبيق يابة.", "Your account has been suspended.")
        )
    }

    private func ensureLocationManager() -> CLLocationManager {
        if let existing = locationManager {
            return existing
        }
        let manager = CLLocationManager()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = 8
        manager.allowsBackgroundLocationUpdates = true
        manager.pausesLocationUpdatesAutomatically = false
        locationManager = manager
        return manager
    }

    // MARK: - Startup & Session Lifecycle

    func bootstrap() async {
        guard !isBootstrapping else { return }
        isBootstrapping = true
        defer { isBootstrapping = false }
        rootGate = .splash
        startMaintenanceMonitor()

        async let maintTask: AppMaintenanceStatus? = try? apiClient.fetchAppMaintenanceStatus(versionCode: config.versionCode)
        async let outcomeTask: SessionRestoreOutcome = apiClient.restoreOrVerifySession()

        let (maint, outcome) = await (maintTask, outcomeTask)
        if let maint {
            if maint.isActive {
                let localizedMsg = language == .english
                    ? (maint.messageEn.isEmpty ? "We are performing maintenance and updates for YABA Captain." : maint.messageEn)
                    : (maint.messageAr.isEmpty ? "نعود إليكم خلال دقائق قليلة." : maint.messageAr)
                rootGate = .maintenance(
                    titleAr: language.tr("نعمل على صيانة وتحديث نظام كباتن يابة", "System maintenance in progress"),
                    messageAr: localizedMsg
                )
                return
            }
            if maint.updateRequired {
                let localizedMsg = language == .english
                    ? (maint.messageEn.isEmpty ? "A mandatory update is available for YABA Captain." : maint.messageEn)
                    : (maint.messageAr.isEmpty ? "يتوفر إصدار جديد إلزامي من تطبيق كابتن يابة." : maint.messageAr)
                rootGate = .forceUpdate(
                    messageAr: localizedMsg,
                    storeUrl: maint.updateUrl
                )
                return
            }
        }

        switch outcome {
        case .unauthenticated:
            rootGate = .unauthenticated
        case .accountBanned(let phone, let reasonAr):
            rootGate = .banned(phone: phone, reasonAr: reasonAr)
        case .pendingDeletion(_, let remainingDays, let scheduledFor):
            rootGate = .pendingDeletion(remainingDays: remainingDays, scheduledFor: scheduledFor)
        case .serviceUnavailable(let reasonAr, _):
            rootGate = .offline(reasonAr: reasonAr)
        case .authenticated(let session):
            await activateAuthenticatedSession(session)
        }
    }

    func prepareNewCaptainOnboarding(fullName: String) {
        let trimmed = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            captainProfileDraft.legalName = trimmed
        }
        captainOnboardingStep = 1
        pendingNewCaptainOnboarding = true
    }

    func activateAuthenticatedSession(_ session: UserSession) async {
        currentSession = session
        let statusLower = session.accountStatus.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if statusLower == "banned" || statusLower == "suspended" {
            try? await apiClient.signOut()
            currentSession = nil
            pendingNewCaptainOnboarding = false
            rootGate = .banned(
                phone: session.phoneE164,
                reasonAr: language.tr("مخالفة سياسات وشروط استخدام تطبيق يابة.", "Violation of YABA terms and policies.")
            )
            return
        }
        if statusLower == "pending_deletion" {
            pendingNewCaptainOnboarding = false
            rootGate = .pendingDeletion(remainingDays: 30, scheduledFor: nil)
            return
        }
        rootGate = .authenticated
        requestLocationUpdates()
        requestPushAuthorizationIfNeeded()
        startPresenceHeartbeatLoop()
        await refreshAllCoreData()
        await refreshWebsiteParityConfigs(captainId: session.userId)
        startRadarLoop()
        startCaptainBroadcastWatch()

        await loadDocuments()

        let appStatus = (savedCaptainProfileDraft?.applicationStatus ?? profileStatus?.approvalStatus ?? "incomplete")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let requiredDocs = CaptainDocumentContract.types.filter(\.isRequired)
        let hasRejectedDocs = requiredDocs.contains { documentStatus(for: $0.docType) == .rejected }

        if appStatus == "approved" && !hasRejectedDocs {
            pendingNewCaptainOnboarding = false
            activeDestination = .homeRadar
            showOnboardingWizardSheet = false
        } else if ["submitted", "under_review", "pending_review", "pending"].contains(appStatus) && !hasRejectedDocs {
            pendingNewCaptainOnboarding = false
            activeDestination = .portalAndDocs
            showOnboardingWizardSheet = false
        } else if appStatus == "rejected" || appStatus == "requires_correction" || hasRejectedDocs {
            pendingNewCaptainOnboarding = false
            activeDestination = .portalAndDocs
            captainOnboardingStep = 3
            showOnboardingWizardSheet = false
        } else {
            pendingNewCaptainOnboarding = false
            activeDestination = .portalAndDocs
            if savedCaptainProfileDraft == nil {
                captainOnboardingStep = 1
            } else if savedCaptainVehicleDraft == nil {
                captainOnboardingStep = 2
            } else if requiredDocs.contains(where: { !documentStatus(for: $0.docType).isRegistered }) {
                captainOnboardingStep = 3
            } else {
                captainOnboardingStep = 4
            }
            showOnboardingWizardSheet = true
        }
    }

    func restorePendingDeletionAccount() async {
        do {
            try await apiClient.restoreMyAccount()
            await bootstrap()
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر استرجاع الحساب حالياً.", "Could not restore account."), isError: true)
        }
    }

    func signOut() async {
        stopBackgroundLoops()
        maintenanceWatchTask?.cancel()
        maintenanceWatchTask = nil
        await maintenanceRealtimeClient.stop()
        locationManager?.stopUpdatingLocation()
        isUpdatingLocation = false
        if isOnline {
            _ = try? await apiClient.updateCaptainPresence(
                online: false,
                latitude: captainCoordinate.latitude,
                longitude: captainCoordinate.longitude
            )
        }
        await apiClient.sendPresenceDisconnect(reason: "sign_out", loggedOut: true)
        try? await apiClient.signOut()
        await realtimeClient.stop()
        currentSession = nil
        profileStatus = nil
        activeTrip = nil
        isOnline = false
        activeDestination = .homeRadar
        isDrawerOpen = false
        captainOnboardingStep = 1
        captainProfileDraft = CaptainProfileDraft()
        savedCaptainProfileDraft = nil
        captainVehicleDraft = CaptainVehicleDraft()
        savedCaptainVehicleDraft = nil
        captainFormProblems = []
        documentExpiryDates = [:]
        documentsByType = [:]
        documentStageByType = [:]
        documentFileInfoByType = [:]
        documentErrorByType = [:]
        documentNoticeByType = [:]
        unregisteredPathByType = [:]
        keptDocumentBytesByType = [:]
        awaitingExpiryDocTypes = []
        activePickerDocType = nil
        tierStatus = CaptainTierStatusResponse()
        vipStatus = UserVipStatus(role: "captain")
        showOnboardingWizardSheet = false
        pendingNewCaptainOnboarding = false
        rootGate = .unauthenticated
    }

    func requestAccountDeletion(reason: String) async {
        isDeletingAccount = true
        defer { isDeletingAccount = false }
        do {
            try await apiClient.requestAccountDeletion(reason: reason)
            stopBackgroundLoops()
            await realtimeClient.stop()
            currentSession = nil
            rootGate = .unauthenticated
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر إرسال طلب حذف الحساب.", "Could not submit deletion request."), isError: true)
        }
    }

    // MARK: - Core Data & Loops

    func refreshAllCoreData() async {
        async let statusTask: () = refreshCaptainStatus()
        async let classesTask: () = refreshRadarClasses()
        async let tripTask: () = refreshActiveTrip()
        async let notifCountTask: () = refreshUnreadNotificationsCount()
        async let tierTask: () = refreshTierStatus()
        async let vipTask: () = refreshVipStatus()
        async let uiFeatTask: () = refreshMobileUiFeatures()
        async let summaryTask: () = loadFinancialSummary()
        async let enforcementTask: () = loadEnforcementAndViolations()
        _ = await (statusTask, classesTask, tripTask, notifCountTask, tierTask, vipTask, uiFeatTask, summaryTask, enforcementTask)
        if isOnline {
            await loadDemandHotspots()
        }
    }

    func refreshVipStatus() async {
        if let fetched = try? await apiClient.fetchVipStatus(role: "captain") {
            vipStatus = fetched
        }
    }

    func refreshMobileUiFeatures() async {
        guard let remote = await apiClient.fetchMobileUiFeatures(role: "captain") else {
            return
        }
        uiFeatures = remote
        if !remote.vipCenterEnabled && showVipHubSheet {
            showVipHubSheet = false
        }
        if !remote.walletEnabled && activeDestination == .wallet {
            activeDestination = .homeRadar
        }
    }

    func refreshCaptainStatusIfStale(minInterval: TimeInterval = 8) async {
        if let last = lastStatusRefreshAt, Date().timeIntervalSince(last) < minInterval {
            return
        }
        await refreshCaptainStatus()
    }

    func refreshCaptainStatus() async {
        isLoadingStatus = true
        lastStatusRefreshAt = Date()
        defer { isLoadingStatus = false }
        do {
            let status = try await apiClient.fetchCaptainStatus()
            profileStatus = status
            if let rest = status.temporaryRestriction {
                activeRestriction = rest
            }
            if !isTogglingOnline {
                isOnline = status.isOnline && !(status.temporaryRestriction?.isActive ?? false)
            }
            if status.temporaryRestriction?.isActive == true {
                isOnline = false
            }
        } catch {
            captainStoreLogger.error("refreshCaptainStatus failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    func refreshRadarClasses() async {
        if let classes = try? await apiClient.fetchRadarClasses() {
            radarClasses = classes
        }
    }

    func refreshActiveTrip() async {
        if let trip = try? await apiClient.fetchCaptainActiveTrip(), trip.stage.isActive {
            let changedTrip = activeTrip?.tripId != trip.tripId
            activeTrip = trip
            if changedTrip {
                observeTripRealtime(tripId: trip.tripId)
            }
        } else {
            activeTrip = nil
            tripRealtimeTask?.cancel()
            tripRealtimeTask = nil
            tripChatRealtimeTask?.cancel()
            tripChatRealtimeTask = nil
        }
    }

    func toggleOnline(_ desiredOnline: Bool) async {
        guard !isTogglingOnline else { return }
        if desiredOnline {
            if activeRestriction?.isActive == true {
                showToast(
                    language.tr("حسابك مقيد مؤقتاً ولا يمكنك استقبال طلبات حالياً.", "Your account is temporarily restricted from going online."),
                    isError: true
                )
                return
            }
            guard hasGpsFix else {
                requestLocationUpdates()
                showToast(
                    language.tr("يرجى تفعيل الموقع (GPS) أولاً قبل الاتصال بالرادار.", "Waiting for a valid GPS location fix before going online."),
                    isError: true
                )
                return
            }
        }
        isTogglingOnline = true
        defer { isTogglingOnline = false }
        CaptainSoundManager.shared.playInteractiveTap()
        do {
            let result = try await apiClient.updateCaptainPresence(
                online: desiredOnline,
                latitude: hasGpsFix ? captainCoordinate.latitude : nil,
                longitude: hasGpsFix ? captainCoordinate.longitude : nil,
                forceSync: true
            )
            isOnline = result
            lastAreaUpdatedTime = BaghdadPeriodClock.currentTimeHHMM()
            if result {
                CaptainSoundManager.shared.playOnlineReady()
                async let r: () = refreshRadar()
                async let h: () = loadDemandHotspots()
                _ = await (r, h)
            } else {
                radarSnapshot = RadarSnapshot()
            }
            await refreshCaptainStatus()
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر تحديث حالة الاتصال.", "Could not update online status."), isError: true)
        }
    }

    func dismissRadarRequest(_ tripId: String) {
        dismissedRadarTripIds.insert(tripId)
        radarSnapshot = RadarSnapshot(
            requests: radarSnapshot.requests.filter { $0.tripId != tripId },
            radiusM: radarSnapshot.radiusM,
            restricted: radarSnapshot.restricted,
            restriction: radarSnapshot.restriction
        )
        if selectedRadarRequestId == tripId {
            selectedRadarRequestId = radarSnapshot.requests.first?.tripId
        }
    }

    func refreshRadar() async {
        guard isOnline else { return }
        let filterCodes: [String]? = {
            switch selectedQuickFilter {
            case "economy", "eco": return ["economy"]
            case "taxi": return ["taxi"]
            default:
                let sel = radarClasses.selectedCodes
                return sel.isEmpty ? nil : sel
            }
        }()
        radarPollSeq &+= 1
        let mySeq = radarPollSeq
        do {
            let prevIds = Set(radarSnapshot.requests.map(\.tripId))
            let snap = try await apiClient.fetchRadarRequests(classCodes: filterCodes)
            guard mySeq == radarPollSeq else { return }
            var visible = snap.requests.filter { !dismissedRadarTripIds.contains($0.tripId) }
            if returnToHomeEnabled {
                let targetZone = returnHomeDestinationZone.trimmingCharacters(in: .whitespacesAndNewlines)
                if !targetZone.isEmpty {
                    visible = visible.filter {
                        ($0.dropoffArea ?? "").localizedCaseInsensitiveContains(targetZone)
                    }
                }
            }
            radarSnapshot = RadarSnapshot(
                requests: visible,
                radiusM: snap.radiusM,
                restricted: snap.restricted,
                restriction: snap.restriction
            )
            if let restriction = snap.restriction {
                activeRestriction = restriction
            }
            lastAreaUpdatedTime = BaghdadPeriodClock.currentTimeHHMM()
            if snap.restricted {
                isOnline = false
            } else if let firstNew = visible.first(where: { !prevIds.contains($0.tripId) }) {
                CaptainSoundManager.shared.playIncomingTripAlert(dedupTripId: firstNew.tripId)
            }
        } catch {
            // Keep existing requests cleanly without crashing
        }
    }

    func saveRadarClasses(selectedCodes: [String]?) async {
        isSavingRadarClasses = true
        defer { isSavingRadarClasses = false }
        do {
            let updated = try await apiClient.setRadarClasses(classCodes: selectedCodes)
            radarClasses = updated
            showRadarClassesSheet = false
            if isOnline {
                await refreshRadar()
            }
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر حفظ فئات الطلبات.", "Could not save ride classes."), isError: true)
        }
    }

    func acceptRadarTrip(_ tripId: String) async {
        guard isAcceptingTripId == nil else { return }
        isAcceptingTripId = tripId
        YabaHaptics.impact(.medium)
        CaptainSoundManager.shared.playInteractiveTap()
        let offerSnapshot = radarSnapshot.requests.first { $0.tripId == tripId }

        defer { isAcceptingTripId = nil }
        do {
            let trip = try await apiClient.transitionCaptainTrip(
                tripId: tripId,
                tripAction: "accept",
                latitude: hasGpsFix ? captainCoordinate.latitude : nil,
                longitude: hasGpsFix ? captainCoordinate.longitude : nil
            )
            lastFastAcceptAt = Date()
            let immediateTrip = trip ?? offerSnapshot.map { offer in
                ActiveTripSummary(
                    tripId: offer.tripId,
                    stage: .accepted,
                    pickup: LatLngPoint(
                        lat: offer.approxLat,
                        lng: offer.approxLng,
                        addressAr: offer.pickupArea ?? "نقطة الانطلاق",
                        addressEn: offer.pickupArea ?? "Pickup"
                    ),
                    dropoff: LatLngPoint(
                        lat: offer.approxLat,
                        lng: offer.approxLng,
                        addressAr: offer.dropoffArea ?? "الوجهة",
                        addressEn: offer.dropoffArea ?? "Destination"
                    ),
                    fareIqd: offer.fareIqd ?? 0,
                    vehicleClass: offer.classCode,
                    paymentMethod: offer.paymentMethod,
                    tripMode: offer.tripMode.rawValue
                )
            }
            if let immediateTrip {
                activeTrip = immediateTrip
                radarSnapshot = RadarSnapshot(
                    requests: radarSnapshot.requests.filter { $0.tripId != tripId },
                    radiusM: radarSnapshot.radiusM,
                    restricted: radarSnapshot.restricted,
                    restriction: radarSnapshot.restriction
                )
                CaptainSoundManager.shared.playOnlineReady()
                observeTripRealtime(tripId: immediateTrip.tripId)
                if trip == nil {
                    Task { [weak self] in
                        await self?.refreshActiveTrip()
                    }
                }
            } else {
                await refreshActiveTrip()
                radarSnapshot = RadarSnapshot(
                    requests: radarSnapshot.requests.filter { $0.tripId != tripId },
                    radiusM: radarSnapshot.radiusM,
                    restricted: radarSnapshot.restricted,
                    restriction: radarSnapshot.restriction
                )
            }
        } catch let apiError as ApiError {
            Task { [weak self] in
                await self?.refreshActiveTrip()
            }
            if activeTrip == nil {
                showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
            }
        } catch {
            Task { [weak self] in
                await self?.refreshActiveTrip()
            }
            if activeTrip == nil {
                showToast(language.tr("تعذر قبول الطلب.", "Could not accept request."), isError: true)
            }
        }
    }

    func transitionActiveTrip(action: String, reason: String? = nil) async {
        guard let trip = activeTrip, isTransitioningTripAction == nil else { return }
        isTransitioningTripAction = trip.tripId
        CaptainSoundManager.shared.playInteractiveTap()
        toastMessage = nil
        defer { isTransitioningTripAction = nil }
        do {
            let updated = try await apiClient.transitionCaptainTrip(
                tripId: trip.tripId,
                tripAction: action,
                reason: reason,
                latitude: hasGpsFix ? captainCoordinate.latitude : nil,
                longitude: hasGpsFix ? captainCoordinate.longitude : nil,
                accuracyM: hasGpsFix ? captainAccuracyMeters : nil
            )
            if let updated, updated.stage.isActive {
                activeTrip = updated
            } else {
                if action == "complete" {
                    pendingSettlementTrip = updated ?? trip
                    CaptainSoundManager.shared.playTripCompleted()
                    await loadFinancialSummary()
                }
                await refreshActiveTrip()
            }
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر تنفيذ العملية على الرحلة.", "Could not update trip."), isError: true)
        }
    }

    func respondDestinationChange(changeId: String, accept: Bool, declineReason: String? = nil) async {
        guard !isRespondingDestChange else { return }
        isRespondingDestChange = true
        defer { isRespondingDestChange = false }
        CaptainSoundManager.shared.playInteractiveTap()
        do {
            let updated = try await apiClient.respondCaptainDestinationChange(
                changeId: changeId,
                accept: accept,
                declineReason: declineReason
            )
            if let updated, updated.stage.isActive {
                activeTrip = updated
            } else {
                await refreshActiveTrip()
            }
            showToast(
                accept
                    ? language.tr("تمت الموافقة على تغيير الوجهة ✓", "Destination change accepted ✓")
                    : language.tr("تم رفض تغيير الوجهة", "Destination change declined")
            )
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر الرد على تغيير الوجهة.", "Could not respond to destination change."), isError: true)
        }
    }

    func confirmSettlementCash(tripId: String) async {
        guard !isSubmittingSettlement else { return }
        isSubmittingSettlement = true
        defer { isSubmittingSettlement = false }
        do {
            _ = try await apiClient.confirmCashCollection(tripId: tripId)
            pendingSettlementTrip = nil
            await loadFinancialSummary()
            showToast(language.tr("تم تأكيد استلام الأجرة ✓", "Cash collection confirmed ✓"))
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر تأكيد استلام النقد.", "Could not confirm cash receipt."), isError: true)
        }
    }

    func disputeSettlementCash(tripId: String, reason: String) async {
        guard !isSubmittingSettlement else { return }
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        isSubmittingSettlement = true
        defer { isSubmittingSettlement = false }
        do {
            _ = try await apiClient.reportCashDispute(tripId: tripId, reason: trimmed)
            pendingSettlementTrip = nil
            showToast(language.tr("تم فتح بلاغ نزاع مالي للدعم ✓", "Cash dispute ticket submitted ✓"))
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر إرسال النزاع.", "Could not report dispute."), isError: true)
        }
    }

    func rateSettlementPassenger(tripId: String, stars: Int, comment: String?) async {
        do {
            try await apiClient.rateCompletedTrip(tripId: tripId, stars: stars, comment: comment)
            showToast(language.tr("شكراً لتقييمك الراكب ✓", "Passenger rating submitted ✓"))
        } catch {
            // Non-blocking feedback
        }
    }

    func completeEarlyTermination() async {
        guard let trip = activeTrip, !isSubmittingTripSafetyAction else { return }
        isSubmittingTripSafetyAction = true
        defer { isSubmittingTripSafetyAction = false }
        do {
            let updated = try await apiClient.completeCaptainEarlyTermination(tripId: trip.tripId)
            pendingSettlementTrip = updated ?? trip
            CaptainSoundManager.shared.playTripCompleted()
            await refreshActiveTrip()
            await loadFinancialSummary()
            showToast(language.tr("تم إنهاء الرحلة مبكراً وحفظ التسوية.", "Early termination completed."))
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر إتمام الإنهاء المبكر.", "Could not complete early dropoff."), isError: true)
        }
    }

    func emergencyTerminateTrip(reasonCode: String, notes: String? = nil) async {
        guard let trip = activeTrip, !isSubmittingTripSafetyAction else { return }
        isSubmittingTripSafetyAction = true
        defer { isSubmittingTripSafetyAction = false }
        do {
            _ = try await apiClient.captainEmergencyTerminateTrip(
                tripId: trip.tripId,
                reasonCode: reasonCode,
                notes: notes,
                latitude: hasGpsFix ? captainCoordinate.latitude : nil,
                longitude: hasGpsFix ? captainCoordinate.longitude : nil
            )
            await refreshActiveTrip()
            await loadEnforcementAndViolations()
            showToast(language.tr("تم تنفيذ الإنهاء الطارئ وإشعار الدعم.", "Emergency termination sent."))
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر تنفيذ الإنهاء الطارئ.", "Could not submit emergency termination."), isError: true)
        }
    }

    // MARK: - Demand Hotspots & Pro Insights

    func loadDemandHotspots() async {
        isLoadingHotspots = true
        hotspotsError = nil
        defer { isLoadingHotspots = false }
        do {
            hotspotsSnapshot = try await apiClient.fetchCaptainDemandHotspots(
                mode: hotspotsMode,
                serviceFilter: hotspotsServiceFilter,
                latitude: hasGpsFix ? captainCoordinate.latitude : nil,
                longitude: hasGpsFix ? captainCoordinate.longitude : nil
            )
            hotspotsError = nil
        } catch {
            // Keep UI calm with sparse fallback instead of showing intrusive demand-load errors.
            hotspotsError = nil
            if hotspotsSnapshot == nil {
                hotspotsSnapshot = DemandHotspotsSnapshot(
                    mode: hotspotsMode,
                    serviceFilter: hotspotsServiceFilter,
                    governorateAr: "بغداد",
                    zones: [],
                    isSparseData: true
                )
            }
        }
    }

    func loadProInsights() async {
        isLoadingProInsights = true
        defer { isLoadingProInsights = false }
        if let insights = try? await apiClient.fetchCaptainProInsights(period: "today") {
            proInsights = insights
        }
    }

    // MARK: - Earnings, Financial Calendar & Trip History

    func stepMonth(_ delta: Int) async {
        let stepped = BaghdadPeriodClock.stepMonth(year: selectedYear, month: selectedMonth, deltaMonths: delta)
        if delta > 0 && BaghdadPeriodClock.isFutureMonth(year: stepped.year, month: stepped.month) {
            return
        }
        selectedYear = stepped.year
        selectedMonth = stepped.month
        await loadFinancialSummary()
        await loadFinancialCalendar()
    }

    func loadFinancialSummary() async {
        isLoadingEarnings = true
        earningsError = nil
        defer { isLoadingEarnings = false }
        do {
            financialSummary = try await apiClient.fetchCaptainFinancialSummary(year: selectedYear, month: selectedMonth)
        } catch let apiError as ApiError {
            earningsError = apiError.localizedMessage(isArabic: language.isRTL)
        } catch {
            earningsError = language.tr("تعذر تحميل ملخص الأرباح.", "Could not load earnings summary.")
        }
    }

    func loadFinancialCalendar() async {
        isLoadingCalendar = true
        calendarError = nil
        defer { isLoadingCalendar = false }
        do {
            financialCalendar = try await apiClient.fetchCaptainFinancialCalendar(year: selectedYear, month: selectedMonth)
        } catch let apiError as ApiError {
            calendarError = apiError.localizedMessage(isArabic: language.isRTL)
        } catch {
            calendarError = language.tr("تعذر تحميل التقويم المالي.", "Could not load financial calendar.")
        }
    }

    func loadDayDetails(date: String) async {
        selectedDayDate = date
        isLoadingDayDetails = true
        dayDetails = nil
        defer { isLoadingDayDetails = false }
        dayDetails = try? await apiClient.fetchCaptainDayDetails(date: date)
    }

    func loadTripHistory(reset: Bool = true) async {
        if reset {
            isLoadingHistory = true
            historyError = nil
        } else {
            guard historyHasMore, !isLoadingMoreHistory, let cursor = historyNextCursor else { return }
            isLoadingMoreHistory = true
            defer { isLoadingMoreHistory = false }
            do {
                let page = try await apiClient.fetchCaptainTripHistory(
                    category: historyCategory,
                    period: historyPeriod,
                    dateFrom: historyDateFrom,
                    dateTo: historyDateTo,
                    beforeTs: cursor.beforeTs,
                    beforeId: cursor.beforeId
                )
                historyTrips.append(contentsOf: page.trips)
                historyHasMore = page.hasMore
                historyNextCursor = page.nextCursor
            } catch {}
            return
        }
        defer { isLoadingHistory = false }
        do {
            let page = try await apiClient.fetchCaptainTripHistory(
                category: historyCategory,
                period: historyPeriod,
                dateFrom: historyDateFrom,
                dateTo: historyDateTo
            )
            historyTrips = page.trips
            historyHasMore = page.hasMore
            historyNextCursor = page.nextCursor
        } catch let apiError as ApiError {
            historyError = apiError.localizedMessage(isArabic: language.isRTL)
        } catch {
            historyError = language.tr("تعذر تحميل سجل الرحلات.", "Could not load trip history.")
        }
    }

    func openTripDetail(tripId: String) async {
        isLoadingTripDetail = true
        defer { isLoadingTripDetail = false }
        selectedTripDetail = try? await apiClient.fetchCaptainTripDetail(tripId: tripId)
    }

    func loadWalletTransactions() async {
        isLoadingWallet = true
        defer { isLoadingWallet = false }
        if let list = try? await apiClient.fetchCaptainWalletTransactions() {
            walletTransactions = list
        }
    }

    func refreshTierStatus() async {
        if let res = try? await apiClient.fetchCaptainTierStatus() {
            tierStatus = res
        }
    }

    // MARK: - Documents, Onboarding Wizard, Application & Subscriptions

    func loadDocuments() async {
        isLoadingDocuments = true
        defer { isLoadingDocuments = false }
        do {
            async let draftsTask = apiClient.fetchCaptainOnboardingDraft()
            async let docsTask = apiClient.fetchCaptainDocuments()
            let ((remoteProfile, remoteVehicle), list) = try await (draftsTask, docsTask)

            if let remoteProfile {
                savedCaptainProfileDraft = remoteProfile
                captainProfileDraft = remoteProfile
            }
            if let remoteVehicle {
                savedCaptainVehicleDraft = remoteVehicle
                captainVehicleDraft = remoteVehicle
            }

            var dict: [String: CaptainDocumentRecord] = [:]
            for item in list {
                if dict[item.docType] == nil {
                    dict[item.docType] = item
                }
                if let exp = item.expiresAt, !exp.isEmpty,
                   (documentExpiryDates[item.docType]?.isEmpty ?? true) {
                    documentExpiryDates[item.docType] = exp
                }
            }
            documentsByType = dict
        } catch let apiError as ApiError {
            captainStoreLogger.error("loadDocuments API error: \(apiError.localizedDescription, privacy: .public)")
        } catch {
            captainStoreLogger.error("loadDocuments unexpected error: \(error.localizedDescription, privacy: .public)")
        }
    }

    func setOnboardingStep(_ step: Int) {
        captainOnboardingStep = min(4, max(1, step))
    }

    func onDocumentExpiryChanged(docType: String, isoDate: String) {
        guard CaptainDocumentContract.definition(code: docType)?.needsExpiry == true else { return }
        let trimmed = String(isoDate.prefix(10))
        documentExpiryDates[docType] = trimmed
        if awaitingExpiryDocTypes.contains(docType),
           let kept = keptDocumentBytesByType[docType],
           CaptainDocumentContract.validExpiry(docType: docType, expiresAt: trimmed) {
            awaitingExpiryDocTypes.remove(docType)
            documentNoticeByType[docType] = nil
            Task {
                await executeDocumentUpload(docType: docType, data: kept, expiresAt: trimmed, retryObjectPath: nil)
            }
        }
    }

    func precheckDocumentPick(docType: String) -> Bool {
        if savedCaptainProfileDraft == nil {
            documentNoticeByType[docType] = CaptainDocumentNotice(
                message: language.tr("أكمل بياناتك في الخطوة 1 واحفظها أولاً، ثم ارفع المستند.", "Save your details in step 1 first, then upload this document."),
                action: .goToProfile
            )
            return false
        }
        let def = CaptainDocumentContract.definition(code: docType)
        if def?.isVehicle == true && savedCaptainVehicleDraft == nil {
            documentNoticeByType[docType] = CaptainDocumentNotice(
                message: language.tr("أضف معلومات المركبة في الخطوة 2 أولاً قبل رفع صورها.", "Add your vehicle details in step 2 before uploading vehicle photos."),
                action: .goToVehicle
            )
            return false
        }
        let status = documentStatus(for: docType)
        if status.isBusy {
            return false
        }
        if status == .pendingReview {
            documentNoticeByType[docType] = CaptainDocumentNotice(
                message: language.tr("الملف مسجّل بالفعل وينتظر المراجعة.", "This document is already registered and waiting for review."),
                action: nil
            )
            return false
        }
        if status == .approved {
            documentNoticeByType[docType] = CaptainDocumentNotice(
                message: language.tr("هذا المستند معتمد ولا يحتاج رفعاً جديداً.", "This document is approved; no new upload is needed."),
                action: nil
            )
            return false
        }
        documentNoticeByType[docType] = nil
        activePickerDocType = docType
        return true
    }

    func documentStatus(for docType: String) -> CaptainDocumentUploadStatus {
        if let stage = documentStageByType[docType] {
            return stage
        }
        return documentsByType[docType]?.status ?? .notUploaded
    }

    func saveCaptainProfileDraft() async {
        guard !isSavingProfile else { return }
        var draftToSave = captainProfileDraft
        if draftToSave.cityId <= 0 { draftToSave.cityId = 1 }
        let problems = CaptainOnboardingRules.profileProblems(draftToSave)
        if !problems.isEmpty {
            captainFormProblems = problems
            let msg = CaptainOnboardingRules.message(for: problems[0], language: language)
            showToast(msg, isError: true)
            return
        }
        isSavingProfile = true
        captainFormProblems = []
        defer { isSavingProfile = false }
        do {
            let saved = try await apiClient.saveCaptainProfile(draftToSave)
            savedCaptainProfileDraft = saved
            captainProfileDraft = saved
            for key in Array(documentNoticeByType.keys) where documentNoticeByType[key]?.action == .goToProfile {
                documentNoticeByType[key] = nil
            }
            captainOnboardingStep = 2
            showToast(language.tr("تم حفظ بيانات الكابتن بنجاح ✓", "Captain details saved ✓"))
        } catch let apiError as ApiError {
            captainStoreLogger.error("saveCaptainProfileDraft failed: \(apiError.localizedDescription, privacy: .public)")
            showToast(apiError.localizedMessage(for: language), isError: true)
        } catch {
            captainStoreLogger.error("saveCaptainProfileDraft error: \(error.localizedDescription, privacy: .public)")
            showToast(language.tr("تعذر حفظ بيانات الكابتن.", "Could not save captain details."), isError: true)
        }
    }

    func saveCaptainVehicleDraft() async {
        guard !isSavingVehicle else { return }
        guard savedCaptainProfileDraft != nil else {
            captainOnboardingStep = 1
            showToast(language.tr("احفظ بياناتك في الخطوة 1 أولاً.", "Save your details in step 1 first."), isError: true)
            return
        }
        let problems = CaptainOnboardingRules.vehicleProblems(captainVehicleDraft)
        if !problems.isEmpty {
            captainFormProblems = problems
            let msg = CaptainOnboardingRules.message(for: problems[0], language: language)
            showToast(msg, isError: true)
            return
        }
        isSavingVehicle = true
        captainFormProblems = []
        defer { isSavingVehicle = false }
        do {
            let saved = try await apiClient.saveCaptainVehicle(captainVehicleDraft)
            savedCaptainVehicleDraft = saved
            captainVehicleDraft = saved
            for key in Array(documentNoticeByType.keys) where documentNoticeByType[key]?.action == .goToVehicle {
                documentNoticeByType[key] = nil
            }
            captainOnboardingStep = 3
            showToast(language.tr("تم حفظ معلومات المركبة بنجاح ✓", "Vehicle details saved ✓"))
        } catch let apiError as ApiError {
            captainStoreLogger.error("saveCaptainVehicleDraft failed: \(apiError.localizedDescription, privacy: .public)")
            showToast(apiError.localizedMessage(for: language), isError: true)
        } catch {
            captainStoreLogger.error("saveCaptainVehicleDraft error: \(error.localizedDescription, privacy: .public)")
            showToast(language.tr("تعذر حفظ معلومات المركبة.", "Could not save vehicle details."), isError: true)
        }
    }

    func handlePickedImage(_ image: UIImage, docType: String, fileName: String = "photo.jpg") async {
        guard !documentStatus(for: docType).isBusy else { return }
        documentStageByType[docType] = .validating
        documentErrorByType[docType] = nil
        documentNoticeByType[docType] = nil

        let compressed = await Self.compressImageForUpload(image)
        guard let compressed else {
            documentStageByType[docType] = .failed
            documentErrorByType[docType] = language.tr("تعذر ضغط الصورة المختارة. جرّب صورة أخرى.", "Could not process selected image. Try another photo.")
            showToast(language.tr("تعذر قراءة الصورة المختارة.", "Could not read selected image."), isError: true)
            return
        }
        await processPreparedDocumentBytes(
            docType: docType,
            fileName: fileName,
            bytes: compressed.uploadData,
            previewData: compressed.previewData
        )
    }

    func handlePickedFileData(_ rawData: Data, docType: String, fileName: String, isPdfOrUnknown: Bool) async {
        guard !documentStatus(for: docType).isBusy else { return }
        documentStageByType[docType] = .validating
        documentErrorByType[docType] = nil
        documentNoticeByType[docType] = nil

        if !isPdfOrUnknown {
            let prepared: (isImage: Bool, uiImage: UIImage?, previewData: Data?) = await Task.detached(priority: .userInitiated) {
                if let fmt = CaptainDocumentContract.detectFileFormat(rawData), fmt.ext != "pdf" {
                    if rawData.count > 1_500_000, let img = UIImage(data: rawData) {
                        return (true, img, nil)
                    }
                    let preview = await Self.makeThumbnailData(from: rawData)
                    return (true, nil, preview)
                }
                if let heicOrImage = UIImage(data: rawData) {
                    return (true, heicOrImage, nil)
                }
                return (false, nil, nil)
            }.value

            if prepared.isImage {
                if let uiImage = prepared.uiImage {
                    await handlePickedImage(uiImage, docType: docType, fileName: fileName)
                    return
                }
                await processPreparedDocumentBytes(docType: docType, fileName: fileName, bytes: rawData, previewData: prepared.previewData)
                return
            }
        }

        await processPreparedDocumentBytes(docType: docType, fileName: fileName, bytes: rawData, previewData: nil)
    }

    private func processPreparedDocumentBytes(
        docType: String,
        fileName: String,
        bytes: Data,
        previewData: Data?
    ) async {
        documentFileInfoByType[docType] = CaptainLocalDocInfo(
            fileName: fileName,
            sizeBytes: bytes.count,
            previewData: previewData
        )

        guard !bytes.isEmpty else {
            documentStageByType[docType] = .failed
            documentErrorByType[docType] = language.tr("الملف المحدد فارغ.", "The selected file is empty.")
            showToast(language.tr("الملف المحدد فارغ.", "The selected file is empty."), isError: true)
            return
        }
        guard bytes.count <= CaptainDocumentContract.maxBytes else {
            documentStageByType[docType] = .failed
            documentErrorByType[docType] = language.tr("حجم المستند يتجاوز الحد المسموح (10 ميجابايت).", "The selected document exceeds the 10 MB limit.")
            showToast(language.tr("حجم المستند أكبر من 10 ميجابايت.", "Document exceeds 10 MB."), isError: true)
            return
        }
        guard CaptainDocumentContract.detectFileFormat(bytes) != nil else {
            documentStageByType[docType] = .failed
            documentErrorByType[docType] = language.tr("صيغة غير مدعومة. اختر JPG أو PNG أو WEBP أو PDF.", "Unsupported format. Choose JPG, PNG, WEBP, or PDF.")
            showToast(language.tr("صيغة الملف غير مدعومة.", "Unsupported file format."), isError: true)
            return
        }

        keptDocumentBytesByType[docType] = bytes
        let expiry = documentExpiryDates[docType]?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard CaptainDocumentContract.validExpiry(docType: docType, expiresAt: expiry) else {
            documentStageByType[docType] = nil
            awaitingExpiryDocTypes.insert(docType)
            let msg = (expiry?.isEmpty ?? true)
                ? language.tr("أدخل تاريخ انتهاء الوثيقة، وسيبدأ الرفع تلقائياً.", "Enter the document expiry date; upload will start automatically.")
                : language.tr("تاريخ انتهاء الوثيقة غير صحيح. اختر تاريخ اليوم أو بعده.", "Invalid expiry date. Choose today or a later date.")
            documentNoticeByType[docType] = CaptainDocumentNotice(message: msg, action: .enterExpiry)
            return
        }

        awaitingExpiryDocTypes.remove(docType)
        await executeDocumentUpload(docType: docType, data: bytes, expiresAt: expiry, retryObjectPath: nil)
    }

    private func executeDocumentUpload(
        docType: String,
        data: Data,
        expiresAt: String?,
        retryObjectPath: String?
    ) async {
        uploadingDocType = docType
        documentStageByType[docType] = .validating
        documentErrorByType[docType] = nil
        documentNoticeByType[docType] = nil
        defer {
            if uploadingDocType == docType { uploadingDocType = nil }
        }

        do {
            let outcome = try await apiClient.uploadCaptainDocumentStaged(
                docType: docType,
                data: data,
                expiresAt: expiresAt,
                retryObjectPath: retryObjectPath,
                onStorageUploaded: { [weak self] uploadedPath in
                    Task { @MainActor [weak self] in
                        self?.unregisteredPathByType[docType] = uploadedPath
                    }
                }
            ) { [weak self] stage in
                Task { @MainActor [weak self] in
                    self?.documentStageByType[docType] = stage
                }
            }
            if let record = outcome.record {
                keptDocumentBytesByType.removeValue(forKey: docType)
                unregisteredPathByType.removeValue(forKey: docType)
                documentStageByType.removeValue(forKey: docType)
                documentsByType[docType] = record
                let title = CaptainDocumentContract.definition(code: docType).map { language.tr($0.titleAr, $0.titleEn, $0.titleKu) } ?? docType
                showToast(language.tr("تم تسجيل \(title) وهو بانتظار المراجعة ✓", "\(title) registered and waiting for review ✓"))
            }
        } catch let apiError as ApiError {
            captainStoreLogger.error("executeDocumentUpload API error type=\(docType, privacy: .public): \(apiError.localizedDescription, privacy: .public)")
            documentStageByType[docType] = .failed
            documentErrorByType[docType] = apiError.localizedMessage(for: language)
            showToast(apiError.localizedMessage(for: language), isError: true)
        } catch {
            captainStoreLogger.error("executeDocumentUpload error type=\(docType, privacy: .public): \(error.localizedDescription, privacy: .public)")
            documentStageByType[docType] = .failed
            documentErrorByType[docType] = language.tr("فشل رفع المستند. اضغط إعادة المحاولة.", "Upload failed. Tap Retry.")
            showToast(language.tr("فشل رفع المستند.", "Failed to upload document."), isError: true)
        }
    }

    func retryDocumentUpload(docType: String) async {
        guard !documentStatus(for: docType).isBusy else { return }
        let expiry = documentExpiryDates[docType]?.trimmingCharacters(in: .whitespacesAndNewlines)
        if let pendingPath = unregisteredPathByType[docType], !pendingPath.isEmpty {
            await executeDocumentUpload(docType: docType, data: Data(), expiresAt: expiry, retryObjectPath: pendingPath)
            return
        }
        if let kept = keptDocumentBytesByType[docType],
           CaptainDocumentContract.validExpiry(docType: docType, expiresAt: expiry) {
            await executeDocumentUpload(docType: docType, data: kept, expiresAt: expiry, retryObjectPath: nil)
            return
        }
        documentStageByType.removeValue(forKey: docType)
        documentErrorByType.removeValue(forKey: docType)
    }

    func uploadDocument(docType: String, data: Data, fileExtension: String, contentType: String) async {
        await handlePickedFileData(data, docType: docType, fileName: "\(docType).\(fileExtension)", isPdfOrUnknown: fileExtension.lowercased() == "pdf")
    }

    func submitCaptainApplicationFromWizard() async {
        guard !isSubmittingApplication else { return }
        guard let profile = savedCaptainProfileDraft else {
            captainOnboardingStep = 1
            showToast(language.tr("احفظ بيانات الكابتن في الخطوة 1 أولاً.", "Save captain details in step 1 first."), isError: true)
            return
        }
        guard let vehicle = savedCaptainVehicleDraft else {
            captainOnboardingStep = 2
            showToast(language.tr("احفظ معلومات المركبة في الخطوة 2 أولاً.", "Save vehicle details in step 2 first."), isError: true)
            return
        }
        let requiredDocs = CaptainDocumentContract.types.filter(\.isRequired)
        let missing = requiredDocs.filter { !(documentsByType[$0.docType]?.status.isRegistered ?? false) }
        if !missing.isEmpty {
            let uploadedCount = requiredDocs.count - missing.count
            let missingNames = missing.map { language.tr($0.titleAr, $0.titleEn, $0.titleKu) }.joined(separator: "، ")
            captainOnboardingStep = 3
            showToast(
                language.tr(
                    "يجب رفع جميع المستندات المطلوبة أولاً (\(uploadedCount) من \(requiredDocs.count)). المتبقي: \(missingNames)",
                    "Upload all required documents first (\(uploadedCount) of \(requiredDocs.count))."
                ),
                isError: true
            )
            return
        }

        await submitCaptainApplication(
            fullName: profile.legalName,
            phone: currentSession?.phoneE164 ?? profileStatus?.phone ?? "",
            vehicleMake: vehicle.make,
            vehicleModel: vehicle.model,
            vehicleYear: Int(vehicle.manufactureYear) ?? 2020,
            plateNumber: vehicle.plateNumber,
            vehicleClass: vehicle.vehicleType
        )
    }

    func submitCaptainApplication(
        fullName: String,
        phone: String,
        vehicleMake: String,
        vehicleModel: String,
        vehicleYear: Int,
        plateNumber: String,
        vehicleClass: String
    ) async {
        isSubmittingApplication = true
        defer { isSubmittingApplication = false }
        do {
            try await apiClient.submitCaptainApplication(
                fullName: fullName,
                phone: phone,
                vehicleMake: vehicleMake,
                vehicleModel: vehicleModel,
                vehicleYear: vehicleYear,
                plateNumber: plateNumber,
                vehicleClass: vehicleClass
            )
            savedCaptainProfileDraft?.applicationStatus = "submitted"
            captainProfileDraft.applicationStatus = "submitted"
            await refreshCaptainStatus()
            await loadDocuments()
            showOnboardingWizardSheet = false
            showToast(language.tr("تم إرسال طلب الكابتن للمراجعة الإدارية بنجاح ✓", "Captain application submitted for review ✓"))
        } catch let apiError as ApiError {
            captainStoreLogger.error("submitCaptainApplication failed: \(apiError.localizedDescription, privacy: .public)")
            showToast(apiError.localizedMessage(for: language), isError: true)
        } catch {
            captainStoreLogger.error("submitCaptainApplication error: \(error.localizedDescription, privacy: .public)")
            showToast(language.tr("تعذر إرسال طلب الانضمام.", "Could not submit application."), isError: true)
        }
    }

    // Background-only image resizing & compression (`Task.detached`, never blocks Main Thread)
    static func compressImageForUpload(
        _ image: UIImage,
        maxDimension: CGFloat = 1600
    ) async -> (uploadData: Data, previewData: Data?)? {
        await Task.detached(priority: .userInitiated) {
            let size = image.size
            guard size.width > 0, size.height > 0 else { return nil }
            let longest = max(size.width, size.height)
            let scaleFactor = longest > maxDimension ? (maxDimension / longest) : 1.0
            let targetSize = CGSize(
                width: max(1, floor(size.width * scaleFactor)),
                height: max(1, floor(size.height * scaleFactor))
            )

            let renderer = UIGraphicsImageRenderer(size: targetSize)
            let normalizedImage = renderer.image { _ in
                image.draw(in: CGRect(origin: .zero, size: targetSize))
            }

            var finalData: Data?
            for quality in [0.82, 0.68, 0.52, 0.38] as [CGFloat] {
                if let jpeg = normalizedImage.jpegData(compressionQuality: quality),
                   jpeg.count <= CaptainDocumentContract.maxBytes {
                    finalData = jpeg
                    break
                }
            }
            guard let uploadData = finalData else { return nil }

            let thumbLongest: CGFloat = 320
            let thumbScale = min(1.0, thumbLongest / max(targetSize.width, targetSize.height))
            let thumbSize = CGSize(
                width: max(1, floor(targetSize.width * thumbScale)),
                height: max(1, floor(targetSize.height * thumbScale))
            )
            let thumbRenderer = UIGraphicsImageRenderer(size: thumbSize)
            let thumbImg = thumbRenderer.image { _ in
                normalizedImage.draw(in: CGRect(origin: .zero, size: thumbSize))
            }
            return (uploadData, thumbImg.jpegData(compressionQuality: 0.65))
        }.value
    }

    private static func makeThumbnailData(from rawData: Data) async -> Data? {
        await Task.detached(priority: .utility) {
            guard let image = UIImage(data: rawData),
                  image.size.width > 0, image.size.height > 0 else { return nil }
            let longest = max(image.size.width, image.size.height)
            let scale = min(1.0, 320.0 / longest)
            let targetSize = CGSize(
                width: max(1, floor(image.size.width * scale)),
                height: max(1, floor(image.size.height * scale))
            )
            let renderer = UIGraphicsImageRenderer(size: targetSize)
            let thumb = renderer.image { _ in
                image.draw(in: CGRect(origin: .zero, size: targetSize))
            }
            return thumb.jpegData(compressionQuality: 0.65)
        }.value
    }

    func loadSubscriptionData() async {
        isLoadingPlans = true
        plansError = nil
        defer { isLoadingPlans = false }
        do {
            async let plansTask = apiClient.fetchSubscriptionPlans()
            async let instrTask = apiClient.fetchPaymentInstructions()
            let (plans, instr) = try await (plansTask, instrTask)
            subscriptionPlans = plans.filter(\.isActive).sorted { $0.sortOrder < $1.sortOrder }
            if selectedPlanId == nil {
                selectedPlanId = subscriptionPlans.first(where: { $0.code == "monthly" })?.id ?? subscriptionPlans.first?.id
            }
            if !instr.ar.isEmpty || !instr.en.isEmpty {
                paymentInstructions = instr
            }
            if let uid = currentSession?.userId {
                latestSubscriptionRequest = try? await apiClient.fetchLatestSubscriptionRequest(captainId: uid)
            }
        } catch let apiError as ApiError {
            plansError = apiError.localizedMessage(isArabic: language.isRTL)
        } catch {
            plansError = language.tr("تعذر تحميل باقات الاشتراك.", "Could not load plans.")
        }
    }

    func submitSubscriptionRequest() async {
        guard let plan = subscriptionPlans.first(where: { $0.id == selectedPlanId }) ?? subscriptionPlans.first,
              let session = currentSession else {
            return
        }
        let vip = vipStatus
        let effectiveDiscountPct = (vip.currentLevel == 10 && vip.monthlyCaptainInvites >= 5) ? 100 : vip.captainSubDiscountPct
        let finalAmountIqd = max(0, plan.priceIqd - (plan.priceIqd * effectiveDiscountPct) / 100)
        if finalAmountIqd > 0 && selectedReceiptData == nil {
            return
        }
        isSubmittingSubscription = true
        defer { isSubmittingSubscription = false }
        do {
            let uploadedPath: String
            if let receiptData = selectedReceiptData {
                uploadedPath = try await apiClient.uploadCaptainSubscriptionReceipt(
                    data: receiptData,
                    fileExtension: selectedReceiptExt,
                    contentType: selectedReceiptMime
                )
            } else {
                uploadedPath = "vip10-free-referral/\(session.userId)/\(Int(Date().timeIntervalSince1970))"
            }
            let row = SubmitSubscriptionRequestRow(
                captainId: session.userId,
                plan: plan,
                receiptObjectPath: uploadedPath,
                providerReference: CaptainSubscriptionRules.cleanReference(transferReferenceInput),
                discountedAmountIqd: finalAmountIqd
            )
            latestSubscriptionRequest = try await apiClient.submitSubscriptionRequest(row)
            selectedReceiptData = nil
            selectedReceiptFileName = nil
            transferReferenceInput = ""
            await refreshCaptainStatus()
            showToast(language.tr("تم إرسال طلب الاشتراك بنجاح ✓", "Subscription request submitted ✓"))
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر إرسال طلب الاشتراك.", "Could not submit subscription request."), isError: true)
        }
    }

    // MARK: - Notifications, Enforcement, Lost Items & Support

    func refreshUnreadNotificationsCount() async {
        if let count = try? await apiClient.fetchCaptainUnreadNotificationCount() {
            unreadNotificationCount = count
        }
    }

    func loadNotifications() async {
        isLoadingNotifications = true
        defer { isLoadingNotifications = false }
        if let items = try? await apiClient.fetchCaptainNotifications() {
            notifications = items
            unreadNotificationCount = items.filter { !$0.isRead }.count
        }
    }

    func markAllNotificationsRead() async {
        try? await apiClient.markAllCaptainNotificationsRead()
        await loadNotifications()
    }

    func loadEnforcementAndViolations() async {
        if let snap = try? await apiClient.fetchCaptainEnforcementSnapshot() {
            violations = snap.violations
            appeals = snap.appeals
            activeRestriction = snap.restriction ?? profileStatus?.temporaryRestriction
        }
    }

    func submitEnforcementAppeal(restrictionId: String, tripId: String? = nil, reasonText: String) async {
        let trimmed = reasonText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isSubmittingAppeal else { return }
        isSubmittingAppeal = true
        defer { isSubmittingAppeal = false }
        do {
            try await apiClient.submitCaptainEnforcementAppeal(
                restrictionId: restrictionId,
                tripId: tripId,
                reasonText: trimmed
            )
            await loadEnforcementAndViolations()
            showToast(language.tr("تم إرسال الاعتراض للإدارة ✓", "Appeal submitted for review ✓"))
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر إرسال الاعتراض.", "Could not submit appeal."), isError: true)
        }
    }

    func updateLostItemStatus(itemId: String, status: String, returnNote: String? = nil) async {
        do {
            try await apiClient.updateCaptainLostItemStatus(
                itemId: itemId,
                status: status,
                returnNote: returnNote
            )
            await loadLostItems()
            showToast(language.tr("تم تحديث حالة الغرض ✓", "Lost item status updated ✓"))
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر تحديث حالة الغرض.", "Could not update lost item status."), isError: true)
        }
    }

    func loadLostItems() async {
        if let items = try? await apiClient.listCaptainLostItems() {
            lostItems = items
        }
    }

    func reportFoundItem(description: String, tripId: String? = nil) async {
        do {
            try await apiClient.reportCaptainFoundItem(tripId: tripId, itemDescription: description)
            await loadLostItems()
            showToast(language.tr("تم تسجيل البلاغ بنجاح ✓", "Report submitted ✓"))
        } catch {
            showToast(language.tr("تعذر إرسال البلاغ.", "Could not submit report."), isError: true)
        }
    }

    func loadSupportTickets() async {
        isLoadingSupport = true
        defer { isLoadingSupport = false }
        if let list = try? await apiClient.fetchSupportTickets() {
            supportTickets = list
        }
    }

    func openSupportTicket(category: String, subject: String, message: String) async {
        do {
            _ = try await apiClient.createSupportTicket(
                OpenSupportTicketRequest(
                    userRole: "captain",
                    category: category,
                    subject: subject,
                    message: message
                )
            )
            await loadSupportTickets()
            showToast(language.tr("تم فتح تذكرة الدعم بنجاح ✓", "Support ticket opened ✓"))
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر فتح تذكرة الدعم.", "Could not open ticket."), isError: true)
        }
    }

    func loadSupportMessages(ticket: SupportTicketItem) async {
        selectedSupportTicket = ticket
        if let msgs = try? await apiClient.fetchSupportMessages(ticketId: ticket.id) {
            supportMessages = msgs
        }
    }

    func replySupportTicket(message: String) async {
        guard let ticket = selectedSupportTicket else { return }
        do {
            _ = try await apiClient.replySupportTicket(ticketId: ticket.id, message: message)
            await loadSupportMessages(ticket: ticket)
        } catch {
            showToast(language.tr("تعذر إرسال الرد.", "Could not send reply."), isError: true)
        }
    }

    // MARK: - Trip Chat

    func loadTripChatMessages() async {
        guard let tripId = activeTrip?.tripId else { return }
        if let msgs = try? await apiClient.fetchTripMessages(tripId: tripId) {
            tripChatMessages = msgs
            try? await apiClient.markTripMessagesRead(tripId: tripId)
        }
    }

    func sendTripChatMessage(_ text: String) async {
        guard let tripId = activeTrip?.tripId, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        isSendingTripChat = true
        defer { isSendingTripChat = false }
        if (try? await apiClient.sendTripMessage(tripId: tripId, body: text)) != nil {
            await loadTripChatMessages()
        }
    }

    // MARK: - Loops, Realtime & Helpers

    private func startRadarLoop() {
        radarPollingTask?.cancel()
        radarPollingTask = Task { [weak self] in
            var hotspotCycle = 0
            while !Task.isCancelled {
                guard let self else { return }
                if self.isOnline && self.activeTrip == nil {
                    await self.refreshRadar()
                    if hotspotCycle % 3 == 0 {
                        await self.loadDemandHotspots()
                    }
                    hotspotCycle &+= 1
                }
                if self.activeTrip != nil {
                    await self.refreshActiveTrip()
                }
                try? await Task.sleep(nanoseconds: 5_000_000_000)
            }
        }
    }

    private func startPresenceHeartbeatLoop() {
        heartbeatTask?.cancel()
        heartbeatTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let outcome = await self.apiClient.sendPresenceHeartbeatWithOutcome()
                if outcome.revoked {
                    let phone = self.currentSession?.phoneE164 ?? ""
                    await self.signOut()
                    if outcome.banned {
                        self.rootGate = .banned(
                            phone: phone,
                            reasonAr: outcome.banReason ?? self.language.tr("تم حظر حسابك من استخدام تطبيق يابة.", "Your account has been suspended.")
                        )
                    }
                    return
                }
                if self.isOnline && self.hasGpsFix {
                    _ = try? await self.apiClient.updateCaptainPresence(
                        online: true,
                        latitude: self.captainCoordinate.latitude,
                        longitude: self.captainCoordinate.longitude
                    )
                }
                let ns = UInt64(max(15, outcome.nextIntervalSeconds) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: ns)
            }
        }
    }

    private func observeTripRealtime(tripId: String) {
        tripRealtimeTask?.cancel()
        tripRealtimeTask = Task { [weak self] in
            guard let self else { return }
            let stream = await self.realtimeClient.watchTrip(tripId: tripId, captainId: self.currentSession?.userId)
            for await event in stream {
                if Task.isCancelled { break }
                switch event {
                case .subscribed:
                    if let fastAt = self.lastFastAcceptAt, Date().timeIntervalSince(fastAt) < 1.5 {
                        break
                    }
                    await self.refreshActiveTrip()
                case .postgresChange:
                    await self.refreshActiveTrip()
                case .forceLogout(let reasonAr):
                    await self.handleInstantBanForceLogout(reasonAr: reasonAr)
                    return
                case .captainMoved, .disconnected:
                    break
                case .rideOffer(let tripId, let pickupLat, let pickupLng, let pickupAddress, let dropoffAddress, let vehicleClass, let fareIqd, let distanceM, let vipLevel, let expiresInSec):
                    await self.handleIncomingRideOffer(
                        tripId: tripId,
                        pickupLat: pickupLat,
                        pickupLng: pickupLng,
                        pickupAddress: pickupAddress,
                        dropoffAddress: dropoffAddress,
                        vehicleClass: vehicleClass,
                        fareIqd: fareIqd,
                        distanceM: distanceM,
                        vipLevel: vipLevel,
                        expiresInSec: expiresInSec
                    )
                case .rideTaken(let tripId, let takenBy):
                    await self.handleRideTaken(tripId: tripId, takenBy: takenBy)
                }
            }
        }
        tripChatRealtimeTask?.cancel()
        tripChatRealtimeTask = Task { [weak self] in
            guard let self else { return }
            let chatStream = await self.chatRealtimeClient.watchChat(tripId: tripId)
            for await chatEvent in chatStream {
                if Task.isCancelled { break }
                switch chatEvent {
                case .messageRow, .messagePing, .readReceipt, .subscribed:
                    await self.loadTripChatMessages()
                case .disconnected:
                    break
                }
            }
        }
    }

    // MARK: - Captain Broadcast (ride_offer / ride_taken)

    /// Subscribes to the captain broadcast topic (`captain:<cid>`) so the captain
    /// receives real-time ride offers (`ride_offer`) from H3DispatchService.
    /// Called once when the captain authenticates and goes online.
    private func startCaptainBroadcastWatch() {
        guard let captainId = currentSession?.userId else { return }
        captainRealtimeTask?.cancel()
        captainRealtimeTask = Task { [weak self] in
            guard let self else { return }
            let stream = await self.realtimeClient.watchCaptain(captainId: captainId)
            for await event in stream {
                if Task.isCancelled { break }
                switch event {
                case .rideOffer(let tripId, let pickupLat, let pickupLng, let pickupAddress, let dropoffAddress, let vehicleClass, let fareIqd, let distanceM, let vipLevel, let expiresInSec):
                    await self.handleIncomingRideOffer(
                        tripId: tripId,
                        pickupLat: pickupLat,
                        pickupLng: pickupLng,
                        pickupAddress: pickupAddress,
                        dropoffAddress: dropoffAddress,
                        vehicleClass: vehicleClass,
                        fareIqd: fareIqd,
                        distanceM: distanceM,
                        vipLevel: vipLevel,
                        expiresInSec: expiresInSec
                    )
                case .rideTaken(let tripId, let takenBy):
                    await self.handleRideTaken(tripId: tripId, takenBy: takenBy)
                case .subscribed:
                    captainStoreLogger.info("Captain broadcast watch subscribed to captain:\(captainId)")
                case .forceLogout(let reasonAr):
                    await self.handleInstantBanForceLogout(reasonAr: reasonAr)
                    return
                case .disconnected:
                    break
                default:
                    break
                }
            }
        }
    }

    /// Handles an incoming ride offer broadcast. Presents a one-tap accept UI
    /// to the captain and auto-removes the offer from radar after expiry.
    private func handleIncomingRideOffer(
        tripId: String,
        pickupLat: Double,
        pickupLng: Double,
        pickupAddress: String?,
        dropoffAddress: String?,
        vehicleClass: String,
        fareIqd: Int?,
        distanceM: Int,
        vipLevel: Int,
        expiresInSec: Int
    ) async {
        // Dismiss any previously offered trip that hasn't been accepted yet
        if let pending = selectedRadarRequestId,
           pending != tripId {
            dismissRadarRequest(pending)
        }

        // Show the offer as a radar request so the captain can one-tap accept
        let expiresAtIso = ISO8601DateFormatter().string(from: Date().addingTimeInterval(TimeInterval(expiresInSec)))
        let offer = RadarRequestItem(
            tripId: tripId,
            classCode: vehicleClass,
            approxLat: pickupLat,
            approxLng: pickupLng,
            pickupArea: pickupAddress ?? "نقطة الانطلاق",
            dropoffArea: dropoffAddress ?? "الوجهة",
            distanceToPickupM: distanceM,
            fareIqd: fareIqd,
            expiresAtIso: expiresAtIso
        )

        await MainActor.run {
            radarSnapshot = RadarSnapshot(
                requests: [offer] + radarSnapshot.requests.filter { $0.tripId != tripId },
                radiusM: radarSnapshot.radiusM,
                restricted: radarSnapshot.restricted,
                restriction: radarSnapshot.restriction
            )
            selectedRadarRequestId = tripId
            showToast(
                "طلب رحلة جديد – مسافة \(distanceM)م, أجرة \(fareIqd ?? 0) د.ع",
                isError: false
            )
        }

        // Auto-remove offer after expiry if not accepted
        Task {
            try? await Task.sleep(nanoseconds: UInt64(max(1, expiresInSec) * 1_000_000_000))
            await MainActor.run {
                if selectedRadarRequestId == tripId {
                    dismissRadarRequest(tripId)
                }
            }
        }
    }

    /// Handles a ride_taken broadcast: another captain accepted the ride.
    /// Remove it from the radar so the captain stops seeing it.
    private func handleRideTaken(tripId: String, takenBy: String) async {
        await MainActor.run {
            dismissRadarRequest(tripId)
            if takenBy == currentSession?.userId {
                // We took it — refresh to get the active trip
                Task {
                    await refreshActiveTrip()
                }
            }
        }
        captainStoreLogger.info("Ride \(tripId) taken by captain \(takenBy)")
    }

    func requestPushAuthorizationIfNeeded() {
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
            appType: .captain,
            deviceLabel: UIDevice.current.name,
            appVersion: appVersion,
            notificationsPermitted: true
        )
        if let deviceId = try? await apiClient.registerPushDevice(req), !deviceId.isEmpty {
            UserDefaults.standard.set(deviceId, forKey: pushDeviceIdKey)
        }
    }

    func dismissBroadcastBanner() {
        if let key = broadcastBanner?.dismissKey, !key.isEmpty {
            UserDefaults.standard.set(key, forKey: "yaba_dismissed_broadcast_id_captain")
        }
        broadcastBannerDismissed = true
    }

    func handleBroadcastRoute(_ route: String) {
        let normalized = route.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if normalized.contains("vip") {
            if uiFeatures.vipCenterEnabled {
                showVipHubSheet = true
            }
        } else if normalized.contains("sub") {
            activeDestination = .subscriptions
        } else if normalized.contains("earn") {
            activeDestination = .earnings
        } else if normalized.contains("notif") {
            activeDestination = .notifications
        }
    }

    func refreshWebsiteParityConfigs(captainId: String) async {
        await refreshMobileUiFeatures()
        Task {
            if let boot = await apiClient.fetchPhase4Bootstrap(appScope: "captain") {
                await MainActor.run { self.phase4Bootstrap = boot }
            }
        }
        if let banner = await apiClient.fetchInAppBroadcastBanner(),
           banner.enabled,
           banner.matches(appTarget: "captain") {
            let dismissedId = UserDefaults.standard.string(forKey: "yaba_dismissed_broadcast_id_captain")
            broadcastBanner = banner
            broadcastBannerDismissed = (dismissedId == banner.dismissKey)
        } else {
            broadcastBanner = nil
            broadcastBannerDismissed = true
        }
        if let update = await apiClient.checkSmartAppUpdate(
            installedVersionCode: config.versionCode,
            hasActiveTrip: activeTrip != nil
        ) {
            smartUpdatePolicy = update
        }
        if let mode = await apiClient.fetchCaptainDestinationMode(captainId: captainId) {
            serverDestinationMode = mode
            returnHomeUsageCount = mode.remainingUses
            returnToHomeEnabled = mode.enabled
            if let label = mode.labelAr, !label.isEmpty {
                returnHomeDestinationZone = label
            }
        }
        if let mapCfg = try? await apiClient.fetchMapConfig(),
           !mapCfg.publicToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            mapPublicToken = mapCfg.publicToken.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private func startMaintenanceMonitor() {
        maintenanceWatchTask?.cancel()
        maintenanceWatchTask = Task { [weak self] in
            guard let self else { return }
            let stream = await maintenanceRealtimeClient.watchMaintenance()
            for await event in stream {
                if case .maintenanceChanged = event {
                    await self.refreshMaintenanceOnForeground()
                }
            }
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
        let type = (userInfo["type"] as? String)?.lowercased() ?? ""
        if type.contains("sub") {
            activeDestination = .subscriptions
        } else if type.contains("vip") {
            if uiFeatures.vipCenterEnabled {
                showVipHubSheet = true
            }
        } else if type.contains("earn") || type.contains("payout") {
            activeDestination = .earnings
        } else if type.contains("wallet") {
            activeDestination = uiFeatures.walletEnabled ? .wallet : .earnings
        } else if type.contains("violat") || type.contains("enforce") {
            activeDestination = .violations
        } else if type.contains("support") || type.contains("doc") {
            activeDestination = .support
        } else if type.contains("trip") || type.contains("radar") || type.contains("offer") || type.contains("chat") {
            activeDestination = .homeRadar
            bottomSheetDetent = .half
            await refreshActiveTrip()
            if isOnline && activeTrip == nil {
                await refreshRadar()
            }
        } else if type.contains("notif") {
            activeDestination = .notifications
        } else {
            await refreshAllCoreData()
        }
    }

    func refreshMaintenanceOnForeground() async {
        let hasProtectedTrip = activeTrip != nil || pendingSettlementTrip != nil
        if let maint = try? await apiClient.fetchAppMaintenanceStatus(versionCode: config.versionCode) {
            if maint.isActive {
                if hasProtectedTrip {
                    showToast(
                        language == .english
                            ? maint.messageEn
                            : "صيانة جارية — تگدر تكمّل رحلتك الحالية بشكل طبيعي."
                    )
                } else {
                    rootGate = .maintenance(
                        titleAr: language.tr("نعمل على صيانة وتحديث نظام كباتن يابة", "System maintenance in progress"),
                        messageAr: language == .english ? maint.messageEn : maint.messageAr
                    )
                }
            } else if maint.updateRequired && !hasProtectedTrip {
                rootGate = .forceUpdate(
                    messageAr: language == .english ? maint.messageEn : maint.messageAr,
                    storeUrl: maint.updateUrl
                )
            } else if case .maintenance = rootGate {
                await bootstrap()
            }
        }
        if case .authenticated = rootGate, let capId = currentSession?.userId {
            Task { await refreshWebsiteParityConfigs(captainId: capId) }
        }
        if let update = await apiClient.checkSmartAppUpdate(
            installedVersionCode: config.versionCode,
            hasActiveTrip: hasProtectedTrip
        ) {
            smartUpdatePolicy = update
        }
    }

    private func stopBackgroundLoops() {
        radarPollingTask?.cancel()
        radarPollingTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        tripRealtimeTask?.cancel()
        tripRealtimeTask = nil
        tripChatRealtimeTask?.cancel()
        tripChatRealtimeTask = nil
        captainRealtimeTask?.cancel()
        captainRealtimeTask = nil
    }

    func arrivalDate(for trip: ActiveTripSummary) -> Date {
        if let parsed = YabaDateParser.parseISO8601(trip.arrivedAtIso) {
            arrivalObservedAtByTripId[trip.tripId] = parsed
            return parsed
        }
        if let existing = arrivalObservedAtByTripId[trip.tripId] {
            return existing
        }
        let now = Date()
        arrivalObservedAtByTripId[trip.tripId] = now
        return now
    }

    func setDestinationMode(
        enabled: Bool,
        zoneAr: String? = nil,
        zoneEn: String? = nil,
        targetLat: Double? = nil,
        targetLng: Double? = nil
    ) async {
        guard let uid = currentSession?.userId else { return }
        let cleanAr = zoneAr?.trimmingCharacters(in: .whitespacesAndNewlines)
        if enabled && (cleanAr ?? "").isEmpty { return }
        do {
            let updated = try await apiClient.updateCaptainDestinationMode(
                captainId: uid,
                enabled: enabled,
                targetLat: targetLat,
                targetLng: targetLng,
                labelAr: cleanAr,
                labelEn: zoneEn?.trimmingCharacters(in: .whitespacesAndNewlines) ?? cleanAr
            )
            serverDestinationMode = updated
            returnHomeUsageCount = updated.remainingUses
            returnToHomeEnabled = updated.enabled
            if let serverLabel = updated.labelAr, !serverLabel.isEmpty {
                returnHomeDestinationZone = serverLabel
            }
            if updated.enabled {
                showToast(language.tr("تم ضبط وجهة البيت: \(returnHomeDestinationZone)", "Go-Home zone: \(returnHomeDestinationZone)"))
            } else {
                showToast(language.tr("تم إيقاف وضع اتجاهي للبيت.", "Toward-Home mode disabled."))
            }
            if isOnline {
                await refreshRadar()
            }
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
            if let refreshed = await apiClient.fetchCaptainDestinationMode(captainId: uid) {
                serverDestinationMode = refreshed
                returnHomeUsageCount = refreshed.remainingUses
                returnToHomeEnabled = refreshed.enabled
            }
        } catch {
            showToast(language.tr("تعذر تحديث وضع اتجاهي للبيت حالياً.", "Unable to update Toward-Home mode right now."), isError: true)
        }
    }

    func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .background:
            stopBackgroundLoops()
        case .active:
            guard case .authenticated = rootGate else { return }
            if heartbeatTask == nil {
                startPresenceHeartbeatLoop()
            }
            if radarPollingTask == nil {
                startRadarLoop()
            }
        default:
            break
        }
    }

    func requestLocationUpdates() {
        let manager = ensureLocationManager()
        let status = manager.authorizationStatus
        switch status {
        case .notDetermined:
            manager.requestAlwaysAuthorization()
        case .authorizedWhenInUse:
            manager.requestAlwaysAuthorization()
            locationAuthorized = true
            if !isUpdatingLocation {
                isUpdatingLocation = true
                manager.startUpdatingLocation()
            }
        case .authorizedAlways:
            locationAuthorized = true
            if !isUpdatingLocation {
                isUpdatingLocation = true
                manager.startUpdatingLocation()
            }
        default:
            locationAuthorized = false
            isUpdatingLocation = false
        }
    }

    func recenterMap() {
        requestLocationUpdates()
        mapRecenterNonce &+= 1
    }

    func zoomMap(delta: Double) {
        mapZoomStep = delta
        mapZoomDeltaNonce &+= 1
    }

    func extractTransferNumber() -> String? {
        let source = language.isRTL ? paymentInstructions.ar : paymentInstructions.en
        return source.components(separatedBy: CharacterSet.decimalDigits.inverted)
            .first(where: { $0.count >= 6 })
    }

    func showToast(_ message: String, isError: Bool = false) {
        toastMessage = message
        toastIsError = isError
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_500_000_000)
            if self?.toastMessage == message {
                self?.toastMessage = nil
            }
        }
    }
}

extension CaptainStore: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        // Offload GPS coordinate validation & distance calculation off MainActor
        Task.detached(priority: .utility) { [weak self] in
            guard loc.coordinate.latitude.isFinite,
                  loc.coordinate.longitude.isFinite,
                  abs(loc.coordinate.latitude) > 0.001 || abs(loc.coordinate.longitude) > 0.001 else {
                return
            }
            let coord = loc.coordinate
            let course = (loc.course >= 0 && loc.course.isFinite) ? loc.course : nil
            let accuracy = (loc.horizontalAccuracy > 0 && loc.horizontalAccuracy.isFinite) ? loc.horizontalAccuracy : nil
            await MainActor.run { [weak self] in
                guard let self else { return }
                if let course { self.captainHeading = course }
                if let accuracy { self.captainAccuracyMeters = accuracy }
                if !self.hasGpsFix {
                    self.hasGpsFix = true
                    self.captainCoordinate = coord
                    return
                }
                let prev = CLLocation(latitude: self.captainCoordinate.latitude, longitude: self.captainCoordinate.longitude)
                let next = CLLocation(latitude: coord.latitude, longitude: coord.longitude)
                if next.distance(from: prev) >= 3.0 {
                    self.captainCoordinate = coord
                }
            }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        let authorized = (status == .authorizedWhenInUse || status == .authorizedAlways)
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.locationAuthorized = authorized
            if authorized, !self.isUpdatingLocation {
                self.isUpdatingLocation = true
                self.ensureLocationManager().startUpdatingLocation()
            } else if !authorized {
                self.isUpdatingLocation = false
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        captainStoreLogger.warning("CLLocationManager didFailWithError: \(error.localizedDescription, privacy: .public)")
    }
}
