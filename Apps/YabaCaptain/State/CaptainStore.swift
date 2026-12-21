@preconcurrency import CoreLocation
import Foundation
import SwiftUI
import YabaCore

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
    @Published var selectedQuickFilter: String = "all" // "all", "eco", "taxi"
    @Published var returnToHomeEnabled: Bool = false
    @Published var returnHomeUsageCount: Int = 2
    @Published var showYearCountdownBanner: Bool = true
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
    @Published var hasGpsFix: Bool = false
    @Published var locationAuthorized: Bool = true

    // Radar Requests & Active Trip
    @Published var radarSnapshot: RadarSnapshot = RadarSnapshot()
    @Published var radarClasses: RadarClassesSnapshot = RadarClassesSnapshot(
        vehicleLabel: nil,
        seatCount: 4,
        allSelected: true,
        classes: [
            RadarClassOption(code: "eco", nameAr: "أوفر", nameEn: "Eco", maxPassengers: 4, selected: true),
            RadarClassOption(code: "taxi", nameAr: "تكسي", nameEn: "Taxi", maxPassengers: 4, selected: true)
        ]
    )
    @Published var selectedRadarRequestId: String?
    @Published var isSavingRadarClasses: Bool = false
    @Published var isAcceptingTripId: String?
    @Published var activeTrip: ActiveTripSummary?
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

    // Documents & Application Onboarding
    @Published var documentsByType: [String: CaptainDocumentRecord] = [:]
    @Published var isLoadingDocuments: Bool = false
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

    private let locationManager = CLLocationManager()
    private var radarPollingTask: Task<Void, Never>?
    private var heartbeatTask: Task<Void, Never>?
    private var tripRealtimeTask: Task<Void, Never>?

    override init() {
        let cfg = YabaConfig(
            environment: .dev,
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
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        locationManager.distanceFilter = 8
    }

    // MARK: - Startup & Session Lifecycle

    func bootstrap() async {
        rootGate = .splash

        if let maint = try? await apiClient.fetchAppMaintenanceStatus(versionCode: config.versionCode) {
            if maint.isActive {
                let localizedMsg = language == .english
                    ? (maint.messageEn.isEmpty ? "We are performing maintenance and updates for YABA Captain." : maint.messageEn)
                    : (maint.messageAr.isEmpty ? "نعود إليكم خلال دقائق قليلة." : maint.messageAr)
                rootGate = .maintenance(
                    titleAr: language.tr("نعمل على صيانة وتحديث نظام كباتن يابه", "System maintenance in progress"),
                    messageAr: localizedMsg
                )
                return
            }
            if maint.updateRequired {
                let localizedMsg = language == .english
                    ? (maint.messageEn.isEmpty ? "A mandatory update is available for YABA Captain." : maint.messageEn)
                    : (maint.messageAr.isEmpty ? "يتوفر إصدار جديد إلزامي من تطبيق كابتن يابه." : maint.messageAr)
                rootGate = .forceUpdate(
                    messageAr: localizedMsg,
                    storeUrl: maint.updateUrl
                )
                return
            }
        }

        let outcome = await apiClient.restoreOrVerifySession()
        switch outcome {
        case .unauthenticated:
            rootGate = .unauthenticated
        case .accountBanned(let phone, let reasonAr):
            rootGate = .banned(phone: phone, reasonAr: reasonAr)
        case .pendingDeletion(_, let remainingDays, let scheduledFor):
            rootGate = .pendingDeletion(remainingDays: remainingDays, scheduledFor: scheduledFor)
        case .serviceUnavailable(let reasonAr, let hasSavedSession):
            if hasSavedSession, let cached = await apiClient.currentSession() {
                await activateAuthenticatedSession(cached)
            } else {
                rootGate = .offline(reasonAr: reasonAr)
            }
        case .authenticated(let session):
            await activateAuthenticatedSession(session)
        }
    }

    func activateAuthenticatedSession(_ session: UserSession) async {
        currentSession = session
        rootGate = .authenticated
        requestLocationUpdates()
        startPresenceHeartbeatLoop()
        await refreshAllCoreData()
        startRadarLoop()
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
        await apiClient.sendPresenceDisconnect(reason: "sign_out", loggedOut: true)
        try? await apiClient.signOut()
        await realtimeClient.stop()
        currentSession = nil
        profileStatus = nil
        activeTrip = nil
        isOnline = false
        activeDestination = .homeRadar
        isDrawerOpen = false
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
        async let summaryTask: () = loadFinancialSummary()
        _ = await (statusTask, classesTask, tripTask, notifCountTask, tierTask, summaryTask)
    }

    func refreshCaptainStatus() async {
        isLoadingStatus = true
        defer { isLoadingStatus = false }
        do {
            let status = try await apiClient.fetchCaptainStatus()
            profileStatus = status
            if !isTogglingOnline {
                isOnline = status.isOnline && !(status.temporaryRestriction?.isActive ?? false)
            }
            if status.temporaryRestriction?.isActive == true {
                isOnline = false
            }
        } catch {
            // Keep existing profile status on transient network hiccup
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
        }
    }

    func toggleOnline(_ desiredOnline: Bool) async {
        guard !isTogglingOnline else { return }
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

    func refreshRadar() async {
        guard isOnline else { return }
        let filterCodes: [String]? = {
            switch selectedQuickFilter {
            case "eco": return ["eco"]
            case "taxi": return ["taxi"]
            default:
                let sel = radarClasses.selectedCodes
                return sel.isEmpty ? nil : sel
            }
        }()
        do {
            let prevIds = Set(radarSnapshot.requests.map(\.tripId))
            let snap = try await apiClient.fetchRadarRequests(classCodes: filterCodes)
            radarSnapshot = snap
            lastAreaUpdatedTime = BaghdadPeriodClock.currentTimeHHMM()
            if snap.restricted {
                isOnline = false
            } else if let firstNew = snap.requests.first(where: { !prevIds.contains($0.tripId) }) {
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
        defer { isAcceptingTripId = nil }
        CaptainSoundManager.shared.playInteractiveTap()
        do {
            let trip = try await apiClient.transitionCaptainTrip(
                tripId: tripId,
                tripAction: "accept",
                latitude: hasGpsFix ? captainCoordinate.latitude : nil,
                longitude: hasGpsFix ? captainCoordinate.longitude : nil
            )
            if let trip {
                activeTrip = trip
                observeTripRealtime(tripId: trip.tripId)
            } else {
                await refreshActiveTrip()
            }
            radarSnapshot = RadarSnapshot(
                requests: radarSnapshot.requests.filter { $0.tripId != tripId },
                radiusM: radarSnapshot.radiusM,
                restricted: radarSnapshot.restricted,
                restriction: radarSnapshot.restriction
            )
            CaptainSoundManager.shared.playOnlineReady()
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر قبول الطلب.", "Could not accept request."), isError: true)
        }
    }

    func transitionActiveTrip(action: String, reason: String? = nil) async {
        guard let trip = activeTrip else { return }
        CaptainSoundManager.shared.playInteractiveTap()
        do {
            let updated = try await apiClient.transitionCaptainTrip(
                tripId: trip.tripId,
                tripAction: action,
                reason: reason,
                latitude: hasGpsFix ? captainCoordinate.latitude : nil,
                longitude: hasGpsFix ? captainCoordinate.longitude : nil
            )
            if let updated, updated.stage.isActive {
                activeTrip = updated
            } else {
                await refreshActiveTrip()
                if action == "complete" {
                    CaptainSoundManager.shared.playTripCompleted()
                    await loadFinancialSummary()
                }
            }
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر تنفيذ العملية على الرحلة.", "Could not update trip."), isError: true)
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
        } catch let apiError as ApiError {
            hotspotsError = apiError.localizedMessage(isArabic: language.isRTL)
        } catch {
            hotspotsError = language.tr("تعذر تحميل مناطق الطلب حالياً.", "Unable to load hotspots right now.")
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

    // MARK: - Documents, Application & Subscriptions

    func loadDocuments() async {
        isLoadingDocuments = true
        defer { isLoadingDocuments = false }
        if let list = try? await apiClient.fetchCaptainDocuments() {
            var dict: [String: CaptainDocumentRecord] = [:]
            for item in list {
                if dict[item.docType] == nil {
                    dict[item.docType] = item
                }
            }
            documentsByType = dict
        }
    }

    func uploadDocument(docType: String, data: Data, fileExtension: String, contentType: String) async {
        uploadingDocType = docType
        defer { uploadingDocType = nil }
        do {
            _ = try await apiClient.uploadCaptainDocument(
                docType: docType,
                data: data,
                fileExtension: fileExtension,
                contentType: contentType
            )
            await loadDocuments()
            showToast(language.tr("تم رفع المستند وإرساله للمراجعة ✓", "Document uploaded for review ✓"))
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("فشل رفع المستند.", "Failed to upload document."), isError: true)
        }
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
            await refreshCaptainStatus()
            showToast(language.tr("تم إرسال طلب الكابتن للمراجعة بنجاح ✓", "Captain application submitted ✓"))
        } catch let apiError as ApiError {
            showToast(apiError.localizedMessage(isArabic: language.isRTL), isError: true)
        } catch {
            showToast(language.tr("تعذر إرسال طلب الانضمام.", "Could not submit application."), isError: true)
        }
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
              let receiptData = selectedReceiptData,
              let session = currentSession else {
            return
        }
        isSubmittingSubscription = true
        defer { isSubmittingSubscription = false }
        do {
            let uploadedPath = try await apiClient.uploadCaptainSubscriptionReceipt(
                data: receiptData,
                fileExtension: selectedReceiptExt,
                contentType: selectedReceiptMime
            )
            let row = SubmitSubscriptionRequestRow(
                captainId: session.userId,
                plan: plan,
                receiptObjectPath: uploadedPath,
                providerReference: CaptainSubscriptionRules.cleanReference(transferReferenceInput)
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
            while !Task.isCancelled {
                guard let self else { return }
                if self.isOnline && self.activeTrip == nil {
                    await self.refreshRadar()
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
                    await self.signOut()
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
                case .postgresChange, .subscribed:
                    await self.refreshActiveTrip()
                case .captainMoved, .disconnected:
                    break
                }
            }
        }
    }

    private func stopBackgroundLoops() {
        radarPollingTask?.cancel()
        radarPollingTask = nil
        heartbeatTask?.cancel()
        heartbeatTask = nil
        tripRealtimeTask?.cancel()
        tripRealtimeTask = nil
    }

    func requestLocationUpdates() {
        let status = locationManager.authorizationStatus
        switch status {
        case .notDetermined:
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            locationAuthorized = true
            locationManager.startUpdatingLocation()
        default:
            locationAuthorized = false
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

    func extractTransferNumber() -> String {
        let source = language.isRTL ? paymentInstructions.ar : paymentInstructions.en
        let digits = source.components(separatedBy: CharacterSet.decimalDigits.inverted)
            .first(where: { $0.count >= 6 })
        return digits ?? "1728895275"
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
        guard let loc = locations.last,
              loc.coordinate.latitude.isFinite,
              loc.coordinate.longitude.isFinite,
              abs(loc.coordinate.latitude) > 0.001 || abs(loc.coordinate.longitude) > 0.001 else {
            return
        }
        let coord = loc.coordinate
        Task { @MainActor [weak self] in
            self?.captainCoordinate = coord
            self?.hasGpsFix = true
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        let authorized = (status == .authorizedWhenInUse || status == .authorizedAlways)
        Task { @MainActor [weak self] in
            self?.locationAuthorized = authorized
            if authorized {
                self?.locationManager.startUpdatingLocation()
            }
        }
    }
}
