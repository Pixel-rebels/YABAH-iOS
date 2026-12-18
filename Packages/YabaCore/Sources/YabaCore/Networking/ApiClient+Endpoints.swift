import Foundation

/// Typed API methods for all YABAH Backend endpoints (`https://api-dev.yaba.taxi`).
public extension ApiClient {

    // MARK: - 1. Auth & Profile

    func fetchAuthCapabilities() async throws -> AuthCapabilities {
        let settings: AuthSettingsResponse = try await send(
            path: YabaEndpoints.Auth.settings,
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: false
        )
        let serverPhoneEnabled = settings.external?.phone ?? settings.phoneEnabled ?? false
        let otpSettingRows: [AppSettingRow] = (try? await send(
            path: YabaEndpoints.System.appSetting(key: "phone_otp_enabled"),
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: false
        )) ?? []
        let remoteOtpEnabled = otpSettingRows.first?.value ?? false
        let phoneEnabled = serverPhoneEnabled && (config.environment == .dev || remoteOtpEnabled)
        let emailEnabled = settings.external?.email ?? true
        let anonEnabled = settings.external?.anonymousUsers ?? false
        let devQuickEnabled = config.environment == .dev && !config.publishableKey.isEmpty

        return AuthCapabilities(
            phoneOtpEnabled: phoneEnabled,
            emailPasswordEnabled: emailEnabled,
            quickPhoneSignupEnabled: phoneEnabled ? false : (anonEnabled || devQuickEnabled)
        )
    }

    func signInWithDevAuth(rawPhone: String, fullName: String) async throws -> UserSession {
        guard let normalized = GeoMath.normalizeIraqiPhone(rawPhone) else {
            throw ApiError.invalidPhoneNumber
        }
        let payload = DevAuthRequest(
            phone: normalized,
            fullName: fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        let authResponse: AuthSessionResponse = try await send(
            path: YabaEndpoints.Auth.devAuth,
            method: "POST",
            body: payload,
            requireUserToken: false
        )
        let session = UserSession(
            userId: authResponse.user?.id ?? "",
            accessToken: authResponse.accessToken,
            refreshToken: authResponse.refreshToken,
            fullName: authResponse.user?.userMetadata?.fullName ?? payload.fullName,
            phoneE164: normalized,
            isPhoneVerified: true,
            role: config.appTarget.rawValue,
            accountStatus: "active",
            expiresAtEpochSeconds: authResponse.resolvedExpiresAtEpochSeconds
        )
        try await authInterceptor.saveSession(session)
        return session
    }

    func startPhoneLink(rawPhone: String) async throws -> String {
        guard let normalized = GeoMath.normalizeIraqiPhone(rawPhone) else {
            throw ApiError.invalidPhoneNumber
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Auth.user,
            method: "PUT",
            body: PhoneLinkRequest(phone: normalized),
            requireUserToken: true
        )
        return normalized
    }

    func verifyPhoneLink(rawPhone: String, code: String) async throws -> UserSession {
        guard let normalized = GeoMath.normalizeIraqiPhone(rawPhone) else {
            throw ApiError.invalidPhoneNumber
        }
        let existing = await currentSession()
        let authResponse: AuthSessionResponse = try await send(
            path: YabaEndpoints.Auth.verify,
            method: "POST",
            body: VerifyOtpRequest(
                phone: normalized,
                token: code.trimmingCharacters(in: .whitespacesAndNewlines),
                type: "phone_change"
            ),
            requireUserToken: true
        )
        let session = UserSession(
            userId: authResponse.user?.id ?? existing?.userId ?? "",
            accessToken: authResponse.accessToken,
            refreshToken: authResponse.refreshToken ?? existing?.refreshToken,
            fullName: authResponse.user?.userMetadata?.fullName ?? existing?.fullName ?? "",
            phoneE164: normalized,
            isPhoneVerified: true,
            role: existing?.role ?? config.appTarget.rawValue,
            accountStatus: existing?.accountStatus ?? "active",
            expiresAtEpochSeconds: authResponse.resolvedExpiresAtEpochSeconds
        )
        try await authInterceptor.saveSession(session)
        return session
    }

    func fetchPhoneVerificationStatus() async throws -> PhoneVerificationStatus {
        try await send(
            path: YabaEndpoints.Auth.phoneVerificationStatus,
            method: "POST",
            body: EmptyCodable(),
            requireUserToken: true
        )
    }

    func updateProfileName(fullName: String) async throws {
        guard let session = await currentSession() else {
            throw ApiError.invalidSession
        }
        let trimmed = fullName.trimmingCharacters(in: .whitespacesAndNewlines)
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Auth.profile(userId: session.userId),
            method: "PATCH",
            body: ProfileNameUpdateRequest(fullName: trimmed),
            extraHeaders: ["Prefer": "return=minimal"],
            requireUserToken: true
        )
        let updated = UserSession(
            userId: session.userId,
            accessToken: session.accessToken,
            refreshToken: session.refreshToken,
            fullName: trimmed,
            phoneE164: session.phoneE164,
            isPhoneVerified: session.isPhoneVerified,
            role: session.role,
            accountStatus: session.accountStatus,
            expiresAtEpochSeconds: session.expiresAtEpochSeconds
        )
        try await authInterceptor.saveSession(updated)
    }

    // MARK: - 2. System Status, Ban & Maintenance

    func checkPhoneBanStatus(rawPhone: String) async throws -> PhoneBanStatus {
        let normalized = GeoMath.normalizeIraqiPhone(rawPhone) ?? rawPhone.trimmingCharacters(in: .whitespacesAndNewlines)
        return try await send(
            path: YabaEndpoints.System.checkPhoneBanStatus,
            method: "POST",
            body: CheckPhoneBanRequest(phone: normalized),
            requireUserToken: false
        )
    }

    func fetchMyAccountStatus() async throws -> PhoneBanStatus {
        try await send(
            path: YabaEndpoints.System.myAccountStatus,
            method: "POST",
            body: EmptyCodable(),
            requireUserToken: true
        )
    }

    func fetchRiderServiceStatus() async throws -> RiderServiceStatus {
        try await send(
            path: YabaEndpoints.System.riderServiceStatus,
            method: "POST",
            body: EmptyCodable(),
            requireUserToken: true
        )
    }

    func fetchAppMaintenanceStatus(versionCode: Int) async throws -> AppMaintenanceStatus {
        try await send(
            path: YabaEndpoints.System.appMaintenanceStatus,
            method: "POST",
            body: AppMaintenanceRequest(appType: config.appTarget, versionCode: versionCode),
            requireUserToken: false
        )
    }

    func requestAccountDeletion(reason: String = "user_requested") async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.System.requestAccountDeletion,
            method: "POST",
            body: AccountDeletionRequest(reason: reason),
            requireUserToken: true
        )
        try await authInterceptor.clearSession()
    }

    func restoreMyAccount() async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.System.restoreMyAccount,
            method: "POST",
            body: EmptyCodable(),
            requireUserToken: true
        )
    }

    // MARK: - 3. Pricing, Routes & Vehicle Classes

    func fetchVehicleClasses() async throws -> [VehicleClassOption] {
        try await send(
            path: YabaEndpoints.Trips.vehicleClasses,
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
    }

    func fetchPassengerRoute(request: PassengerRouteRequest) async throws -> VerifiedRoutePayload? {
        let envelope: PassengerRouteEnvelope = try await send(
            path: YabaEndpoints.Trips.passengerRoute,
            method: "POST",
            body: request,
            requireUserToken: true
        )
        return envelope.route
    }

    func fetchFareQuote(request: QuoteFareRequest) async throws -> ServerFareQuote? {
        let envelope: FareQuoteEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiPricing,
            method: "POST",
            body: request,
            requireUserToken: true
        )
        return envelope.quote
    }

    func fetchQuoteClassFares(quoteId: String) async throws -> [ClassFareOption] {
        try await send(
            path: YabaEndpoints.Trips.quoteClassFares,
            method: "POST",
            body: QuoteClassFaresRequest(quoteId: quoteId),
            requireUserToken: true
        )
    }

    func quoteDestinationChange(tripId: String, dropoff: LatLngPoint) async throws -> FareRevision? {
        let envelope: FareRevisionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiPricing,
            method: "POST",
            body: QuoteDestinationChangeRequest(tripId: tripId, dropoff: dropoff),
            requireUserToken: true
        )
        return envelope.revision
    }

    // MARK: - 4. Trips, Destination Change & Chat

    func requestTrip(_ payload: RequestTripPayload) async throws -> ActiveTripSummary? {
        let envelope: TripActionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: payload,
            requireUserToken: true
        )
        return envelope.trip
    }

    func fetchTripDetails(tripId: String) async throws -> ActiveTripSummary? {
        let envelope: TripActionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: [
                "action": YabaEndpoints.Trips.Action.tripDetails.rawValue,
                "trip_id": tripId
            ],
            requireUserToken: true
        )
        return envelope.trip
    }

    func fetchTripHistory() async throws -> [ActiveTripSummary] {
        let envelope: TripActionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ["action": YabaEndpoints.Trips.Action.tripHistory.rawValue],
            requireUserToken: true
        )
        return envelope.trips ?? []
    }

    func transitionTrip(_ request: TransitionTripRequest) async throws {
        let _: TripActionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: request,
            requireUserToken: true
        )
    }

    func rateCompletedTrip(tripId: String, stars: Int, comment: String? = nil) async throws {
        let _: TripActionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: RateTripRequest(tripId: tripId, stars: stars, comment: comment),
            requireUserToken: true
        )
    }

    func cancelDestinationChange(tripId: String, changeId: String? = nil) async throws {
        var payload: [String: String] = [
            "action": YabaEndpoints.Trips.Action.cancelDestinationChange.rawValue,
            "trip_id": tripId
        ]
        if let changeId, !changeId.isEmpty {
            payload["change_id"] = changeId
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: payload,
            requireUserToken: true
        )
    }

    func sendTripMessage(tripId: String, body: String, clientMessageId: String = UUID().uuidString) async throws -> TripChatMessage? {
        let messages: [TripChatMessage] = try await send(
            path: YabaEndpoints.Trips.sendTripMessage,
            method: "POST",
            body: SendTripMessageRequest(tripId: tripId, body: body, clientMessageId: clientMessageId),
            requireUserToken: true
        )
        return messages.first
    }

    func fetchTripMessages(tripId: String, limit: Int = 50) async throws -> [TripChatMessage] {
        try await send(
            path: YabaEndpoints.Trips.listTripMessages,
            method: "POST",
            body: ListTripMessagesRequest(tripId: tripId, limit: limit),
            requireUserToken: true
        )
    }

    func fetchActiveTripContact(tripId: String) async throws -> TripContactInfo {
        try await send(
            path: YabaEndpoints.Trips.activeTripContact,
            method: "POST",
            body: ["p_trip_id": tripId],
            requireUserToken: true
        )
    }

    // MARK: - 5. Places, Venue Gates & Map Config

    func fetchMapConfig() async throws -> MapRuntimeConfig {
        try await send(
            path: YabaEndpoints.Places.mapConfig,
            method: "POST",
            body: ["action": "public_map_token"],
            requireUserToken: true
        )
    }

    func searchPlaces(_ request: SearchPlacesRequest) async throws -> [PlaceSuggestion] {
        try await send(
            path: YabaEndpoints.Places.searchPlaces,
            method: "POST",
            body: request,
            requireUserToken: true
        )
    }

    func logSearchGap(query: String, governorateCode: String = "baghdad") async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Places.logSearchGap,
            method: "POST",
            body: LogSearchGapRequest(query: query, governorateCode: governorateCode),
            requireUserToken: true
        )
    }

    func submitMissingPlace(_ request: SubmitMissingPlaceRequest) async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Places.submitMissingPlace,
            method: "POST",
            body: request,
            requireUserToken: true
        )
    }

    func fetchSavedPlaces() async throws -> [SavedPlaceItem] {
        try await send(
            path: YabaEndpoints.Places.savedPlaces,
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
    }

    // MARK: - 6. Wallet, Subscriptions & Cash Settlement

    func fetchSubscriptionPlans() async throws -> [SubscriptionPlan] {
        try await send(
            path: YabaEndpoints.Wallet.subscriptionPlans,
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
    }

    func fetchLatestSubscriptionRequest(captainId: String) async throws -> SubscriptionRequestInfo? {
        let items: [SubscriptionRequestInfo] = try await send(
            path: YabaEndpoints.Wallet.latestSubscriptionRequest(captainId: captainId),
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
        return items.first
    }

    func submitSubscriptionRequest(_ row: SubmitSubscriptionRequestRow) async throws -> SubscriptionRequestInfo? {
        let items: [SubscriptionRequestInfo] = try await send(
            path: YabaEndpoints.Wallet.submitSubscriptionRequest,
            method: "POST",
            body: row,
            extraHeaders: ["Prefer": "return=representation"],
            requireUserToken: true
        )
        return items.first
    }

    func confirmCashCollection(tripId: String) async throws -> String {
        let response: CashSettlementResponse = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ConfirmCashRequest(tripId: tripId),
            requireUserToken: true
        )
        return response.trip?.cashCollectionStatus ?? "collected"
    }

    func reportCashDispute(tripId: String, reason: String) async throws -> String {
        let response: CashSettlementResponse = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: DisputeCashRequest(tripId: tripId, reason: reason),
            requireUserToken: true
        )
        return response.trip?.cashCollectionStatus ?? "disputed"
    }

    // MARK: - 7. Notifications, Support & Assistant

    func registerPushDevice(_ request: RegisterPushDeviceRequest) async throws -> String? {
        let response: RegisterPushDeviceResponse = try await send(
            path: YabaEndpoints.Notifications.taxiNotifications,
            method: "POST",
            body: request,
            requireUserToken: true
        )
        return response.device?.id
    }

    func deactivatePushDevice(deviceId: String) async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Notifications.taxiNotifications,
            method: "POST",
            body: DeactivatePushDeviceRequest(deviceId: deviceId),
            requireUserToken: true
        )
    }

    func ackPushDelivery(_ request: AckPushDeliveryRequest) async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Notifications.ackPushDelivery,
            method: "POST",
            body: request,
            requireUserToken: true
        )
    }

    func fetchNotifications() async throws -> [UserNotificationItem] {
        try await send(
            path: YabaEndpoints.Notifications.list,
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
    }

    func markNotificationRead(notificationId: String) async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Notifications.markRead(notificationId: notificationId),
            method: "PATCH",
            body: MarkNotificationReadPatch(),
            extraHeaders: ["Prefer": "return=minimal"],
            requireUserToken: true
        )
    }

    func markAllNotificationsRead() async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Notifications.markAllRead,
            method: "PATCH",
            body: MarkNotificationReadPatch(),
            extraHeaders: ["Prefer": "return=minimal"],
            requireUserToken: true
        )
    }

    func fetchSupportTickets() async throws -> [SupportTicketItem] {
        try await send(
            path: YabaEndpoints.Support.tickets,
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
    }

    func createSupportTicket(_ request: OpenSupportTicketRequest) async throws -> SupportTicketItem? {
        let response: SupportTicketResponseEnvelope = try await send(
            path: YabaEndpoints.Support.taxiSupport,
            method: "POST",
            body: request,
            requireUserToken: true
        )
        return response.ticket
    }

    func fetchSupportMessages(ticketId: String) async throws -> [SupportMessageItem] {
        try await send(
            path: YabaEndpoints.Support.messages(ticketId: ticketId),
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
    }

    func replySupportTicket(ticketId: String, message: String) async throws -> SupportMessageItem? {
        let response: SupportTicketResponseEnvelope = try await send(
            path: YabaEndpoints.Wallet.taxiWallet,
            method: "POST",
            body: ReplySupportTicketRequest(ticketId: ticketId, message: message),
            requireUserToken: true
        )
        return response.message
    }

    func submitLostItemRecovery(_ request: LostItemRecoveryRequest) async throws -> LostItemRecoveryResponse {
        try await send(
            path: YabaEndpoints.Support.lostItemRecovery,
            method: "POST",
            body: request,
            requireUserToken: false
        )
    }

    func fetchLocalVoiceConfig() async throws -> LocalVoiceConfig {
        try await send(
            path: YabaEndpoints.Assistant.taxiAssistant,
            method: "POST",
            body: ["action": YabaEndpoints.Assistant.Action.localVoiceConfig.rawValue],
            requireUserToken: true
        )
    }

    func fetchSupportQuickReplies(role: YabaAppTarget = .passenger) async throws -> [SupportQuickReplyItem] {
        struct QuickRepliesEnvelope: Decodable {
            let quickReplies: [SupportQuickReplyItem]?
            let items: [SupportQuickReplyItem]?
            let replies: [SupportQuickReplyItem]?

            enum CodingKeys: String, CodingKey {
                case quickReplies = "quick_replies"
                case items, replies
            }
        }
        let envelope: QuickRepliesEnvelope = try await send(
            path: YabaEndpoints.Assistant.taxiAssistant,
            method: "POST",
            body: [
                "action": YabaEndpoints.Assistant.Action.supportQuickReplies.rawValue,
                "role": role.rawValue
            ],
            requireUserToken: true
        )
        return (envelope.quickReplies ?? envelope.items ?? envelope.replies ?? [])
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    func fetchPaymentInstructions() async throws -> PaymentInstructions {
        struct SettingWrapper: Decodable {
            let value: PaymentInstructions?
        }
        let rows: [SettingWrapper] = try await send(
            path: YabaEndpoints.Wallet.paymentInstructions,
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
        return rows.first?.value ?? PaymentInstructions()
    }
}
