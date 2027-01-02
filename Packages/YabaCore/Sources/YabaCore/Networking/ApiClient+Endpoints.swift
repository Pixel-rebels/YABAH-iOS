import Foundation

/// Typed API methods for all YABAH Backend endpoints (`https://api.yaba.taxi`).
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

        #if DEBUG
        let anonEnabled = settings.external?.anonymousUsers ?? false
        let devQuickEnabled = config.environment == .dev && !config.publishableKey.isEmpty
        let quickSignupEnabled = phoneEnabled ? false : (anonEnabled || devQuickEnabled)
        #else
        let quickSignupEnabled = false
        #endif

        return AuthCapabilities(
            phoneOtpEnabled: phoneEnabled,
            emailPasswordEnabled: emailEnabled,
            quickPhoneSignupEnabled: quickSignupEnabled
        )
    }

    /// Pre-OTP phone registration check returning ONLY `{ exists, next_step }` with strict Iraqi Regex validation.
    /// Falls back safely to direct OTP flow only when `taxi-check-phone` is not yet deployed (`404`/`405`/`501`).
    func checkPhoneStatus(phone: String) async throws -> PhoneCheckStatus {
        guard let normalized = GeoMath.normalizeIraqiPhone(phone),
              GeoMath.isValidNormalizedIraqiPhone(normalized) else {
            throw ApiError.invalidPhoneNumber
        }
        do {
            return try await send(
                path: YabaEndpoints.Auth.checkPhone,
                method: "POST",
                body: CheckPhoneRequest(phone: normalized, appType: config.appTarget.rawValue),
                requireUserToken: false
            )
        } catch let apiError as ApiError {
            if let status = apiError.statusCode, [404, 405, 501].contains(status) {
                return PhoneCheckStatus(exists: true, nextStep: .login, usedEndpointFallback: true)
            }
            throw apiError
        }
    }

    #if DEBUG
    func signInWithDevAuth(rawPhone: String, fullName: String) async throws -> UserSession {
        guard config.environment == .dev else {
            throw ApiError.invalidConfiguration
        }
        guard let normalized = GeoMath.normalizeIraqiPhone(rawPhone) else {
            throw ApiError.invalidPhoneNumber
        }
        let meta = await AuthInterceptor.trustedDeviceMetadata(config: config)
        let payload = DevAuthRequest(
            phone: normalized,
            fullName: fullName.trimmingCharacters(in: .whitespacesAndNewlines),
            installationId: meta.installationId,
            deviceId: meta.deviceId,
            appType: config.appTarget.rawValue,
            platform: meta.platform,
            deviceModel: meta.deviceModel,
            osVersion: meta.osVersion,
            appVersion: meta.appVersion
        )
        let authResponse: AuthSessionResponse = try await send(
            path: YabaEndpoints.Auth.devAuth,
            method: "POST",
            body: payload,
            requireUserToken: false,
            includeTrustedDeviceHeaders: true
        )
        let accessToken = authResponse.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let userId = (authResponse.user?.id ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !accessToken.isEmpty, !userId.isEmpty else {
            throw ApiError.invalidSession
        }
        let session = UserSession(
            userId: userId,
            accessToken: accessToken,
            refreshToken: authResponse.refreshToken,
            fullName: authResponse.user?.userMetadata?.fullName ?? payload.fullName,
            phoneE164: normalized,
            isPhoneVerified: true,
            role: config.appTarget.rawValue,
            accountStatus: "active",
            expiresAtEpochSeconds: authResponse.resolvedExpiresAtEpochSeconds
        )
        try await authInterceptor.saveSession(session)
        return await enrichSession(session)
    }
    #endif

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
        let resolvedUserId = (authResponse.user?.id ?? existing?.userId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanToken = authResponse.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanToken.isEmpty, !resolvedUserId.isEmpty else {
            throw ApiError.invalidSession
        }
        let session = UserSession(
            userId: resolvedUserId,
            accessToken: cleanToken,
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
        return envelope.details ?? envelope.trip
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
        return envelope.details ?? envelope.trip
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

    func previewPromo(code: String, amountIqd: Int, cityId: Int = 1) async throws -> PromoPreviewResult {
        struct PromoPreviewBody: Encodable {
            let action: String
            let promoCode: String
            let amountIqd: Int
            let cityId: Int

            enum CodingKeys: String, CodingKey {
                case action
                case promoCode = "promo_code"
                case amountIqd = "amount_iqd"
                case cityId = "city_id"
            }
        }
        return try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: PromoPreviewBody(
                action: YabaEndpoints.Trips.Action.previewPromo.rawValue,
                promoCode: code.trimmingCharacters(in: .whitespacesAndNewlines),
                amountIqd: max(1, amountIqd),
                cityId: cityId
            ),
            requireUserToken: true
        )
    }

    func transitionTrip(_ request: TransitionTripRequest) async throws {
        let _: TripActionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: request,
            requireUserToken: true
        )
    }

    func cancelPassengerTripControlled(
        tripId: String,
        reasonCode: String,
        reasonNote: String? = nil,
        reasonText: String? = nil,
        onlyIfSearching: Bool = false,
        idempotencyKey: String = UUID().uuidString,
        cancelStage: TripCancelStage? = nil
    ) async throws -> ControlledCancelResult {
        struct ControlledCancelBody: Encodable {
            let action: String
            let tripId: String
            let tripAction: String
            let reasonCode: String
            let reasonNote: String?
            let reason: String?
            let idempotencyKey: String
            let onlyIfSearching: Bool?
            let cancelStage: TripCancelStage?

            enum CodingKeys: String, CodingKey {
                case action
                case tripId = "trip_id"
                case tripAction = "trip_action"
                case reasonCode = "reason_code"
                case reasonNote = "reason_note"
                case reason
                case idempotencyKey = "idempotency_key"
                case onlyIfSearching = "only_if_searching"
                case cancelStage = "cancel_stage"
            }
        }

        return try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ControlledCancelBody(
                action: YabaEndpoints.Trips.Action.transitionTrip.rawValue,
                tripId: tripId,
                tripAction: "cancel",
                reasonCode: reasonCode,
                reasonNote: reasonNote,
                reason: reasonText ?? reasonNote ?? reasonCode,
                idempotencyKey: idempotencyKey,
                onlyIfSearching: onlyIfSearching ? true : nil,
                cancelStage: cancelStage
            ),
            requireUserToken: true
        )
    }

    func rateCompletedTrip(
        tripId: String,
        stars: Int,
        comment: String? = nil,
        tags: [String]? = nil,
        tipIqd: Int? = nil,
        addFavorite: Bool? = nil
    ) async throws {
        struct DirectRateBody: Encodable {
            let stars: Int
            let comment: String?
            let tags: [String]?
            let addFavorite: Bool?

            enum CodingKeys: String, CodingKey {
                case stars, comment, tags
                case addFavorite = "add_favorite"
            }
        }
        do {
            let _: EmptyCodable = try await send(
                path: YabaEndpoints.PassengerRest.rateTrip(tripId: tripId),
                method: "POST",
                body: DirectRateBody(
                    stars: stars,
                    comment: comment,
                    tags: tags.map { Array($0.prefix(10)) },
                    addFavorite: (stars == 5 && addFavorite == true) ? true : nil
                ),
                requireUserToken: true
            )
        } catch let apiError as ApiError where apiError.statusCode == 404 {
            let _: TripActionEnvelope = try await send(
                path: YabaEndpoints.Trips.taxiTrips,
                method: "POST",
                body: RateTripRequest(tripId: tripId, stars: stars, comment: comment, tags: tags, tipIqd: tipIqd, addFavorite: addFavorite),
                requireUserToken: true
            )
        }
    }

    func convertRoundTripToOneWay(tripId: String) async throws -> ActiveTripSummary? {
        let envelope: TripActionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: [
                "action": YabaEndpoints.Trips.Action.convertRoundTripToOneWay.rawValue,
                "trip_id": tripId
            ],
            requireUserToken: true
        )
        return envelope.details ?? envelope.trip
    }

    // MARK: - 4B. Mid-Trip Destination Change, Pickup Spot, Termination & Enforcement

    func initDestinationChange(tripId: String) async throws -> DestinationChangeInitData {
        try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: [
                "action": YabaEndpoints.Trips.Action.initDestinationChange.rawValue,
                "trip_id": tripId
            ],
            requireUserToken: true
        )
    }

    func previewDestinationChange(
        tripId: String,
        tripMode: TripBookingMode,
        isReturnToPickupShortcut: Bool = false,
        returnEndpointType: String? = nil,
        dropoff: LatLngPoint?,
        secondStop: LatLngPoint? = nil,
        anchor: DestinationChangeAnchor? = nil
    ) async throws -> DestinationChangePreview {
        struct DestChangeBody: Encodable {
            let action: String
            let tripId: String
            let tripMode: String
            let isReturnToPickupShortcut: Bool
            let returnEndpointType: String?
            let dropoff: QuoteWaypointInput?
            let secondStop: QuoteWaypointInput?
            let anchorLatitude: Double?
            let anchorLongitude: Double?

            enum CodingKeys: String, CodingKey {
                case action
                case tripId = "trip_id"
                case tripMode = "trip_mode"
                case isReturnToPickupShortcut = "is_return_to_pickup_shortcut"
                case returnEndpointType = "return_endpoint_type"
                case dropoff
                case secondStop = "second_stop"
                case anchorLatitude = "anchor_latitude"
                case anchorLongitude = "anchor_longitude"
            }
        }

        return try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: DestChangeBody(
                action: YabaEndpoints.Trips.Action.previewDestinationChange.rawValue,
                tripId: tripId,
                tripMode: tripMode.rawValue,
                isReturnToPickupShortcut: isReturnToPickupShortcut,
                returnEndpointType: returnEndpointType,
                dropoff: dropoff.map(QuoteWaypointInput.init(point:)),
                secondStop: secondStop.map(QuoteWaypointInput.init(point:)),
                anchorLatitude: anchor?.latitude,
                anchorLongitude: anchor?.longitude
            ),
            requireUserToken: true
        )
    }

    func requestDestinationChange(
        tripId: String,
        tripMode: TripBookingMode,
        isReturnToPickupShortcut: Bool = false,
        returnEndpointType: String? = nil,
        dropoff: LatLngPoint?,
        secondStop: LatLngPoint? = nil,
        anchor: DestinationChangeAnchor? = nil,
        idempotencyKey: String = UUID().uuidString
    ) async throws -> TripDestinationChangeRecord? {
        struct RequestDestChangeBody: Encodable {
            let action: String
            let tripId: String
            let tripMode: String
            let isReturnToPickupShortcut: Bool
            let returnEndpointType: String?
            let dropoff: QuoteWaypointInput?
            let secondStop: QuoteWaypointInput?
            let anchorLatitude: Double?
            let anchorLongitude: Double?
            let idempotencyKey: String

            enum CodingKeys: String, CodingKey {
                case action
                case tripId = "trip_id"
                case tripMode = "trip_mode"
                case isReturnToPickupShortcut = "is_return_to_pickup_shortcut"
                case returnEndpointType = "return_endpoint_type"
                case dropoff
                case secondStop = "second_stop"
                case anchorLatitude = "anchor_latitude"
                case anchorLongitude = "anchor_longitude"
                case idempotencyKey = "idempotency_key"
            }
        }
        struct DestChangeResultEnvelope: Decodable {
            let change: TripDestinationChangeRecord?
        }

        let res: DestChangeResultEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: RequestDestChangeBody(
                action: YabaEndpoints.Trips.Action.requestDestinationChange.rawValue,
                tripId: tripId,
                tripMode: tripMode.rawValue,
                isReturnToPickupShortcut: isReturnToPickupShortcut,
                returnEndpointType: returnEndpointType,
                dropoff: dropoff.map(QuoteWaypointInput.init(point:)),
                secondStop: secondStop.map(QuoteWaypointInput.init(point:)),
                anchorLatitude: anchor?.latitude,
                anchorLongitude: anchor?.longitude,
                idempotencyKey: idempotencyKey
            ),
            requireUserToken: true
        )
        return res.change
    }

    func fetchDestinationChangeState(tripId: String) async throws -> DestinationChangeStateSnapshot {
        try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: [
                "action": YabaEndpoints.Trips.Action.getDestinationChangeState.rawValue,
                "trip_id": tripId
            ],
            requireUserToken: true
        )
    }

    func fetchOpenFareRevision(tripId: String) async throws -> FareRevision? {
        let envelope: FareRevisionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: [
                "action": YabaEndpoints.Trips.Action.fareRevision.rawValue,
                "trip_id": tripId
            ],
            requireUserToken: true
        )
        return envelope.revision
    }

    func respondFareRevision(revisionId: String, accept: Bool) async throws {
        struct RespondBody: Encodable {
            let action: String
            let revisionId: String
            let accept: Bool

            enum CodingKeys: String, CodingKey {
                case action
                case revisionId = "revision_id"
                case accept
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: RespondBody(
                action: YabaEndpoints.Trips.Action.respondFareRevision.rawValue,
                revisionId: revisionId,
                accept: accept
            ),
            requireUserToken: true
        )
    }

    func updatePickupSpot(
        tripId: String,
        point: LatLngPoint,
        gateLabel: String? = nil,
        landmarkNote: String? = nil,
        venueGateId: String? = nil
    ) async throws {
        struct UpdateSpotBody: Encodable {
            let action: String
            let tripId: String
            let pickupLatitude: Double
            let pickupLongitude: Double
            let pickupAddress: String
            let pickupGateLabel: String?
            let pickupLandmarkNote: String?
            let pickupVenueGateId: String?

            enum CodingKeys: String, CodingKey {
                case action
                case tripId = "trip_id"
                case pickupLatitude = "pickup_latitude"
                case pickupLongitude = "pickup_longitude"
                case pickupAddress = "pickup_address"
                case pickupGateLabel = "pickup_gate_label"
                case pickupLandmarkNote = "pickup_landmark_note"
                case pickupVenueGateId = "pickup_venue_gate_id"
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: UpdateSpotBody(
                action: YabaEndpoints.Trips.Action.updatePickupSpot.rawValue,
                tripId: tripId,
                pickupLatitude: point.lat,
                pickupLongitude: point.lng,
                pickupAddress: point.addressAr.isEmpty ? point.addressEn : point.addressAr,
                pickupGateLabel: gateLabel,
                pickupLandmarkNote: landmarkNote,
                pickupVenueGateId: venueGateId
            ),
            requireUserToken: true
        )
    }

    func dropoffAction(
        tripId: String,
        action: String,
        lat: Double? = nil,
        lng: Double? = nil,
        reason: String? = nil
    ) async throws {
        struct DropoffBody: Encodable {
            let pTripId: String
            let pAction: String
            let pLat: Double?
            let pLng: Double?
            let pReason: String?

            enum CodingKeys: String, CodingKey {
                case pTripId = "p_trip_id"
                case pAction = "p_action"
                case pLat = "p_lat"
                case pLng = "p_lng"
                case pReason = "p_reason"
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.dropoffAction,
            method: "POST",
            body: DropoffBody(pTripId: tripId, pAction: action, pLat: lat, pLng: lng, pReason: reason),
            requireUserToken: true
        )
    }

    func requestPassengerEarlyTermination(tripId: String, reason: String? = nil, lat: Double? = nil, lng: Double? = nil) async throws {
        struct EarlyTermBody: Encodable {
            let action: String
            let tripId: String
            let reason: String?
            let latitude: Double?
            let longitude: Double?

            enum CodingKeys: String, CodingKey {
                case action
                case tripId = "trip_id"
                case reason, latitude, longitude
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: EarlyTermBody(
                action: YabaEndpoints.Trips.Action.requestEarlyTermination.rawValue,
                tripId: tripId,
                reason: reason,
                latitude: lat,
                longitude: lng
            ),
            requireUserToken: true
        )
    }

    func confirmPassengerEarlyTermination(tripId: String, confirm: Bool) async throws {
        struct ConfirmBody: Encodable {
            let action: String
            let tripId: String
            let confirm: Bool

            enum CodingKeys: String, CodingKey {
                case action
                case tripId = "trip_id"
                case confirm
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ConfirmBody(
                action: YabaEndpoints.Trips.Action.confirmEarlyTermination.rawValue,
                tripId: tripId,
                confirm: confirm
            ),
            requireUserToken: true
        )
    }

    func emergencyTerminatePassengerTrip(tripId: String, reasonCode: String = "safety_emergency", notes: String? = nil, lat: Double? = nil, lng: Double? = nil) async throws {
        struct EmergencyBody: Encodable {
            let action: String
            let tripId: String
            let reasonCode: String
            let notes: String?
            let latitude: Double?
            let longitude: Double?

            enum CodingKeys: String, CodingKey {
                case action
                case tripId = "trip_id"
                case reasonCode = "reason_code"
                case notes, latitude, longitude
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: EmergencyBody(
                action: YabaEndpoints.Trips.Action.emergencyTerminateTrip.rawValue,
                tripId: tripId,
                reasonCode: reasonCode,
                notes: notes,
                latitude: lat,
                longitude: lng
            ),
            requireUserToken: true
        )
    }

    func fetchPassengerEnforcementStatus() async throws -> EnforcementStatusSnapshot {
        try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: [
                "action": YabaEndpoints.Trips.Action.enforcementStatus.rawValue,
                "role": "passenger"
            ],
            requireUserToken: true
        )
    }

    func submitPassengerEnforcementAppeal(_ request: EnforcementAppealRequest) async throws -> EnforcementAppealResponse {
        try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: request,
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

    func markTripMessagesRead(tripId: String) async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.markTripMessagesRead,
            method: "POST",
            body: ["p_trip_id": tripId],
            requireUserToken: true
        )
    }

    func fetchTripUnreadCount(tripId: String) async throws -> Int {
        try await send(
            path: YabaEndpoints.Trips.tripChatUnreadCount,
            method: "POST",
            body: ["p_trip_id": tripId],
            requireUserToken: true
        )
    }

    func fetchActiveTripContact(tripId: String) async throws -> TripContactInfo {
        if let list: [TripContactInfo] = try? await send(
            path: YabaEndpoints.Trips.activeTripContact,
            method: "POST",
            body: ["p_trip_id": tripId],
            requireUserToken: true
        ), let first = list.first {
            return first
        }
        return try await send(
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
            requireUserToken: false
        )
    }

    func fetchNearbyCaptains(lat: Double, lng: Double, radiusM: Int = 5000) async throws -> [NearbyCaptainMarker] {
        struct NearbyCaptainsEnvelope: Decodable {
            let captains: [NearbyCaptainMarker]?
            let drivers: [NearbyCaptainMarker]?
            let items: [NearbyCaptainMarker]?
            let data: [NearbyCaptainMarker]?
        }
        let envelope: NearbyCaptainsEnvelope = try await send(
            path: YabaEndpoints.Places.nearbyCaptains(lat: lat, lng: lng, radiusM: radiusM),
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
        return envelope.captains ?? envelope.drivers ?? envelope.items ?? envelope.data ?? []
    }

    func fetchNearbyVenueGates(lat: Double, lng: Double, radiusM: Int = 350) async throws -> [VenueGateItem] {
        struct VenueGatesBody: Encodable {
            let action: String
            let latitude: Double
            let longitude: Double
            let radiusM: Int

            enum CodingKeys: String, CodingKey {
                case action, latitude, longitude
                case radiusM = "radius_m"
            }
        }
        struct VenueGatesEnvelope: Decodable {
            let gates: [VenueGateItem]?
        }
        let res: VenueGatesEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: VenueGatesBody(
                action: YabaEndpoints.Trips.Action.listNearbyVenueGates.rawValue,
                latitude: lat,
                longitude: lng,
                radiusM: radiusM
            ),
            requireUserToken: true
        )
        return res.gates ?? []
    }

    func fetchRecentDestinations(passengerId: String, limit: Int = 20) async throws -> [RecentDestinationItem] {
        try await send(
            path: YabaEndpoints.Places.recentDestinations(passengerId: passengerId, limit: limit),
            method: "GET",
            body: Optional<EmptyCodable>.none,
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

    func resolveGovernorate(lat: Double, lng: Double, accuracyM: Double? = nil) async throws -> GeoResolveResponse {
        try await send(
            path: YabaEndpoints.Places.geoResolve,
            method: "POST",
            body: GeoResolveRequest(latitude: lat, longitude: lng, appType: config.appTarget.rawValue, accuracyM: accuracyM, isMock: false),
            requireUserToken: false
        )
    }

    func fetchInAppBroadcastBanner() async -> InAppBroadcastBanner? {
        struct SettingRow: Decodable {
            let value: InAppBroadcastBanner?
        }
        guard let rows: [SettingRow] = try? await send(
            path: YabaEndpoints.Parity.appSettingsBroadcast,
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: false
        ) else { return nil }
        return rows.first?.value
    }

    func fetchEnable3dVehiclesSetting() async -> Bool? {
        struct BoolSettingRow: Decodable {
            let value: Bool?
        }
        guard let rows: [BoolSettingRow] = try? await send(
            path: YabaEndpoints.Parity.appSettings3dVehicles,
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: false
        ) else { return nil }
        return rows.first?.value
    }

    func fetchActivePromos() async -> [ActivePromoItem] {
        struct Req: Encodable {
            let action: String
        }
        struct Env: Decodable {
            let ok: Bool?
            let promos: [ActivePromoItem]?
        }
        // Prefer RPC get_active_promo_codes -> Edge get_active_promo_codes -> list_active_promos -> REST /api/v1/promos/active.
        if let rpcPromos: [ActivePromoItem] = try? await send(
            path: YabaEndpoints.Parity.getActivePromoCodesRpc,
            method: "POST",
            body: EmptyCodable(),
            requireUserToken: true
        ), !rpcPromos.isEmpty {
            return rpcPromos
        }
        for action in [
            YabaEndpoints.Trips.Action.getActivePromoCodes.rawValue,
            YabaEndpoints.Trips.Action.listActivePromos.rawValue
        ] {
            if let res: Env = try? await send(
                path: YabaEndpoints.Trips.taxiTrips,
                method: "POST",
                body: Req(action: action),
                requireUserToken: true
            ), let promos = res.promos, !promos.isEmpty {
                return promos
            }
        }
        if let res: Env = try? await send(
            path: YabaEndpoints.Parity.promosActive,
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        ), let promos = res.promos {
            return promos
        }
        return []
    }

    func checkSmartAppUpdate(installedVersionCode: Int, hasActiveTrip: Bool) async -> SmartUpdatePolicyState? {
        struct UpdateCheckBody: Encodable {
            let appType: String
            let platform = "ios"
            let installedVersionCode: Int
            let hasActiveTrip: Bool

            enum CodingKeys: String, CodingKey {
                case appType = "app_type"
                case platform
                case installedVersionCode = "installed_version_code"
                case hasActiveTrip = "has_active_trip"
            }
        }
        struct UpdateCheckResponse: Decodable {
            let decision: String?
            let latestVersionCode: Int?
            let latestVersionName: String?
            let minSupportedVersionCode: Int?
            let storeUrl: String?
            let releaseNotesAr: String?
            let releaseNotesEn: String?
            let deferredBannerAr: String?

            enum CodingKeys: String, CodingKey {
                case decision
                case latestVersionCode = "latest_version_code"
                case latestVersionName = "latest_version_name"
                case minSupportedVersionCode = "min_supported_version_code"
                case storeUrl = "store_url"
                case releaseNotesAr = "release_notes_ar"
                case releaseNotesEn = "release_notes_en"
                case deferredBannerAr = "deferred_banner_ar"
            }
        }

        if let res: UpdateCheckResponse = try? await send(
            path: YabaEndpoints.Parity.appUpdateCheck,
            method: "POST",
            body: UpdateCheckBody(
                appType: config.appTarget.rawValue,
                installedVersionCode: installedVersionCode,
                hasActiveTrip: hasActiveTrip
            ),
            requireUserToken: false
        ) {
            let decision = SmartUpdateDecision(rawValue: res.decision ?? "") ?? .noUpdate
            return SmartUpdatePolicyState(
                decision: decision,
                installedVersionCode: installedVersionCode,
                latestVersionCode: max(1, res.latestVersionCode ?? installedVersionCode),
                latestVersionName: res.latestVersionName ?? "",
                minSupportedVersionCode: max(1, res.minSupportedVersionCode ?? 1),
                storeUrl: res.storeUrl,
                releaseNotesAr: res.releaseNotesAr ?? "",
                releaseNotesEn: res.releaseNotesEn ?? "",
                deferredBannerAr: res.deferredBannerAr ?? ""
            )
        }

        struct PolicyRow: Decodable {
            let latestVersionCode: Int?
            let latestVersionName: String?
            let minSupportedVersionCode: Int?
            let storeUrl: String?
            let releaseNotesAr: String?
            let releaseNotesEn: String?
            let deferredBannerAr: String?

            enum CodingKeys: String, CodingKey {
                case latestVersionCode = "latest_version_code"
                case latestVersionName = "latest_version_name"
                case minSupportedVersionCode = "min_supported_version_code"
                case storeUrl = "store_url"
                case releaseNotesAr = "release_notes_ar"
                case releaseNotesEn = "release_notes_en"
                case deferredBannerAr = "deferred_banner_ar"
            }
        }
        guard let rows: [PolicyRow] = try? await send(
            path: YabaEndpoints.Parity.appUpdatePolicies(appType: config.appTarget.rawValue),
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: false
        ), let row = rows.first else {
            return nil
        }
        let minCode = max(1, row.minSupportedVersionCode ?? 1)
        let latestCode = max(1, row.latestVersionCode ?? installedVersionCode)
        let decision: SmartUpdateDecision
        if installedVersionCode < minCode {
            decision = hasActiveTrip ? .deferredUpdate : .requiredUpdate
        } else if installedVersionCode < latestCode {
            decision = .optionalUpdate
        } else {
            decision = .noUpdate
        }
        return SmartUpdatePolicyState(
            decision: decision,
            installedVersionCode: installedVersionCode,
            latestVersionCode: latestCode,
            latestVersionName: row.latestVersionName ?? "",
            minSupportedVersionCode: minCode,
            storeUrl: row.storeUrl,
            releaseNotesAr: row.releaseNotesAr ?? "",
            releaseNotesEn: row.releaseNotesEn ?? "",
            deferredBannerAr: row.deferredBannerAr ?? ""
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
        struct SavedPlacesEnvelope: Decodable {
            let places: [SavedPlaceItem]?
        }
        if let res: SavedPlacesEnvelope = try? await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ["action": YabaEndpoints.Trips.Action.listSavedPlaces.rawValue],
            requireUserToken: true
        ), let places = res.places {
            return places
        }
        return try await send(
            path: YabaEndpoints.Places.savedPlaces,
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
    }

    func upsertSavedPlace(
        id: String? = nil,
        label: String,
        kind: String = "other",
        address: String,
        latitude: Double,
        longitude: Double,
        gateLabel: String? = nil,
        landmarkNote: String? = nil,
        venueGateId: String? = nil
    ) async throws -> [SavedPlaceItem] {
        struct UpsertPlaceBody: Encodable {
            let action: String
            let id: String?
            let label: String
            let kind: String
            let address: String
            let latitude: Double
            let longitude: Double
            let gateLabel: String?
            let landmarkNote: String?
            let venueGateId: String?

            enum CodingKeys: String, CodingKey {
                case action, id, label, kind, address, latitude, longitude
                case gateLabel = "gate_label"
                case landmarkNote = "landmark_note"
                case venueGateId = "venue_gate_id"
            }
        }
        struct UpsertPlaceEnvelope: Decodable {
            let places: [SavedPlaceItem]?
        }
        let res: UpsertPlaceEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: UpsertPlaceBody(
                action: YabaEndpoints.Trips.Action.upsertSavedPlace.rawValue,
                id: id,
                label: label,
                kind: kind,
                address: address,
                latitude: latitude,
                longitude: longitude,
                gateLabel: gateLabel,
                landmarkNote: landmarkNote,
                venueGateId: venueGateId
            ),
            requireUserToken: true
        )
        if let places = res.places { return places }
        return (try? await fetchSavedPlaces()) ?? []
    }

    func deleteSavedPlace(id: String) async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: [
                "action": YabaEndpoints.Trips.Action.deleteSavedPlace.rawValue,
                "id": id
            ],
            requireUserToken: true
        )
    }

    func fetchSavedCommutes() async throws -> [SavedCommuteItem] {
        struct CommutesEnvelope: Decodable {
            let commutes: [SavedCommuteItem]?
        }
        let res: CommutesEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ["action": YabaEndpoints.Trips.Action.listSavedCommutes.rawValue],
            requireUserToken: true
        )
        return res.commutes ?? []
    }

    func upsertSavedCommute(
        label: String,
        pickup: LatLngPoint,
        dropoff: LatLngPoint,
        preferredVehicleClass: String = "taxi"
    ) async throws {
        struct UpsertCommuteBody: Encodable {
            let action: String
            let label: String
            let pickupAddress: String
            let pickupLatitude: Double
            let pickupLongitude: Double
            let dropoffAddress: String
            let dropoffLatitude: Double
            let dropoffLongitude: Double
            let preferredVehicleClass: String

            enum CodingKeys: String, CodingKey {
                case action, label
                case pickupAddress = "pickup_address"
                case pickupLatitude = "pickup_latitude"
                case pickupLongitude = "pickup_longitude"
                case dropoffAddress = "dropoff_address"
                case dropoffLatitude = "dropoff_latitude"
                case dropoffLongitude = "dropoff_longitude"
                case preferredVehicleClass = "preferred_vehicle_class"
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: UpsertCommuteBody(
                action: YabaEndpoints.Trips.Action.upsertSavedCommute.rawValue,
                label: label,
                pickupAddress: pickup.addressAr.isEmpty ? pickup.addressEn : pickup.addressAr,
                pickupLatitude: pickup.lat,
                pickupLongitude: pickup.lng,
                dropoffAddress: dropoff.addressAr.isEmpty ? dropoff.addressEn : dropoff.addressAr,
                dropoffLatitude: dropoff.lat,
                dropoffLongitude: dropoff.lng,
                preferredVehicleClass: preferredVehicleClass
            ),
            requireUserToken: true
        )
    }

    func deleteSavedCommute(id: String) async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: [
                "action": YabaEndpoints.Trips.Action.deleteSavedCommute.rawValue,
                "id": id
            ],
            requireUserToken: true
        )
    }

    // MARK: - 6. Passenger Wallet, Subscriptions & Cash Settlement

    func fetchWalletSummary(limit: Int = 30) async throws -> PassengerWalletSummary {
        struct SummaryBody: Encodable {
            let action: String
            let limit: Int
        }
        return try await send(
            path: YabaEndpoints.Wallet.taxiWallet,
            method: "POST",
            body: SummaryBody(action: YabaEndpoints.Wallet.Action.summary.rawValue, limit: limit),
            requireUserToken: true
        )
    }

    func requestWalletTopup(
        amountIqd: Int,
        transferMethod: String,
        senderReference: String,
        receiptImageData: Data
    ) async throws -> WalletTopupRequestItem? {
        guard let session = await currentSession(), !session.userId.isEmpty else {
            throw ApiError.invalidSession
        }
        let objectPath = "\(session.userId)/topup-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(8)).jpg"
        let uploadedPath = try await uploadStorageObject(
            bucket: "taxi-receipts",
            objectPath: objectPath,
            data: receiptImageData,
            contentType: "image/jpeg"
        )
        struct TopupEnvelope: Decodable {
            let request: WalletTopupRequestItem?
        }
        let res: TopupEnvelope = try await send(
            path: YabaEndpoints.Wallet.taxiWallet,
            method: "POST",
            body: RequestTopupPayload(
                amountIqd: amountIqd,
                transferMethod: transferMethod,
                senderReference: senderReference,
                receiptObjectPath: uploadedPath
            ),
            requireUserToken: true
        )
        return res.request
    }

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
        struct NotificationsListEnvelope: Decodable {
            let notifications: [UserNotificationItem]?
            let items: [UserNotificationItem]?
        }
        struct ListBody: Encodable {
            let action = YabaEndpoints.Notifications.Action.listNotifications.rawValue
            let appType: String
            let limit = 50
            enum CodingKeys: String, CodingKey {
                case action, limit
                case appType = "app_type"
            }
        }
        let targetApp = config.appTarget.rawValue
        let rawList: [UserNotificationItem]
        do {
            let env: NotificationsListEnvelope = try await send(
                path: YabaEndpoints.Notifications.taxiNotifications,
                method: "POST",
                body: ListBody(appType: targetApp),
                requireUserToken: true
            )
            rawList = env.notifications ?? env.items ?? []
        } catch {
            rawList = try await send(
                path: YabaEndpoints.Notifications.list,
                method: "GET",
                body: Optional<EmptyCodable>.none,
                requireUserToken: true
            )
        }
        let otherRole = config.appTarget == .captain ? "passenger" : "captain"
        return rawList.filter { item in
            let appT = item.targetAppType?.lowercased()
            let roleH = item.roleHint?.lowercased()
            return appT != otherRole && roleH != otherRole
        }
    }

    func markNotificationRead(notificationId: String) async throws {
        struct MarkBody: Encodable {
            let action = YabaEndpoints.Notifications.Action.markRead.rawValue
            let appType: String
            let notificationId: String
            enum CodingKeys: String, CodingKey {
                case action
                case appType = "app_type"
                case notificationId = "notification_id"
            }
        }
        do {
            let _: EmptyCodable = try await send(
                path: YabaEndpoints.Notifications.taxiNotifications,
                method: "POST",
                body: MarkBody(appType: config.appTarget.rawValue, notificationId: notificationId),
                requireUserToken: true
            )
        } catch {
            let _: EmptyCodable = try await send(
                path: YabaEndpoints.Notifications.markRead(notificationId: notificationId),
                method: "PATCH",
                body: MarkNotificationReadPatch(),
                extraHeaders: ["Prefer": "return=minimal"],
                requireUserToken: true
            )
        }
    }

    func markAllNotificationsRead() async throws {
        struct MarkAllBody: Encodable {
            let action = YabaEndpoints.Notifications.Action.markAllRead.rawValue
            let appType: String
            enum CodingKeys: String, CodingKey {
                case action
                case appType = "app_type"
            }
        }
        do {
            let _: EmptyCodable = try await send(
                path: YabaEndpoints.Notifications.taxiNotifications,
                method: "POST",
                body: MarkAllBody(appType: config.appTarget.rawValue),
                requireUserToken: true
            )
        } catch {
            let _: EmptyCodable = try await send(
                path: YabaEndpoints.Notifications.markAllRead,
                method: "PATCH",
                body: MarkNotificationReadPatch(),
                extraHeaders: ["Prefer": "return=minimal"],
                requireUserToken: true
            )
        }
    }

    // MARK: - 9. Family Trip Share, Scheduled Rides, Favorite Captains & Presence (`vc23`)

    func fetchFamilyShareStatus(tripId: String) async throws -> FamilyShareOwnerStatusResult {
        try await send(
            path: YabaEndpoints.FamilyShare.taxiTripShare,
            method: "POST",
            body: ["action": YabaEndpoints.FamilyShare.Action.status.rawValue, "trip_id": tripId],
            requireUserToken: true
        )
    }

    func inviteFamilyRecipient(tripId: String, recipientPhone: String, label: String?) async throws -> FamilyShareInviteResult {
        struct InviteBody: Encodable {
            let action = YabaEndpoints.FamilyShare.Action.invite.rawValue
            let tripId: String
            let recipientPhone: String
            let recipientLabel: String?
            enum CodingKeys: String, CodingKey {
                case action
                case tripId = "trip_id"
                case recipientPhone = "recipient_phone"
                case recipientLabel = "recipient_label"
            }
        }
        return try await send(
            path: YabaEndpoints.FamilyShare.taxiTripShare,
            method: "POST",
            body: InviteBody(tripId: tripId, recipientPhone: recipientPhone, recipientLabel: label),
            requireUserToken: true
        )
    }

    func regenerateFamilyInviteCode(tripId: String, recipientId: String) async throws -> String {
        struct RegenResp: Decodable {
            let inviteCode: String?
            enum CodingKeys: String, CodingKey { case inviteCode = "invite_code" }
        }
        let res: RegenResp = try await send(
            path: YabaEndpoints.FamilyShare.taxiTripShare,
            method: "POST",
            body: [
                "action": YabaEndpoints.FamilyShare.Action.regenerateCode.rawValue,
                "trip_id": tripId,
                "recipient_id": recipientId
            ],
            requireUserToken: true
        )
        return res.inviteCode ?? ""
    }

    func revokeFamilyRecipient(tripId: String, recipientId: String) async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.FamilyShare.taxiTripShare,
            method: "POST",
            body: [
                "action": YabaEndpoints.FamilyShare.Action.revokeRecipient.rawValue,
                "trip_id": tripId,
                "recipient_id": recipientId
            ],
            requireUserToken: true
        )
    }

    func stopAllFamilyShare(tripId: String) async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.FamilyShare.taxiTripShare,
            method: "POST",
            body: [
                "action": YabaEndpoints.FamilyShare.Action.stopAll.rawValue,
                "trip_id": tripId
            ],
            requireUserToken: true
        )
    }

    func joinFamilyTripShare(ownerPhone: String, inviteCode: String) async throws -> FamilyTrackedTripSnapshot {
        struct JoinResp: Decodable {
            let snapshot: FamilyTrackedTripSnapshot?
        }
        let env: JoinResp = try await send(
            path: YabaEndpoints.FamilyShare.taxiTripShare,
            method: "POST",
            body: [
                "action": YabaEndpoints.FamilyShare.Action.join.rawValue,
                "owner_phone": ownerPhone,
                "invite_code": inviteCode
            ],
            requireUserToken: true
        )
        if let snap = env.snapshot { return snap }
        throw ApiError.decodingFailed
    }

    func fetchFollowedFamilyTrips() async throws -> [FollowedTripSummary] {
        struct FollowedEnv: Decodable {
            let sessions: [FollowedTripSummary]?
        }
        let env: FollowedEnv = try await send(
            path: YabaEndpoints.FamilyShare.taxiTripShare,
            method: "POST",
            body: ["action": YabaEndpoints.FamilyShare.Action.myFollowedTrips.rawValue],
            requireUserToken: true
        )
        return env.sessions ?? []
    }

    func fetchFamilySnapshot(sessionId: String) async throws -> FamilySnapshotResult {
        struct SnapEnv: Decodable {
            let ended: Bool?
            let snapshot: FamilyTrackedTripSnapshot?
            let sessionId: String?
            let reason: String?
            let stageCode: String?
            let messageAr: String?
            let messageEn: String?
            let messageKu: String?
            enum CodingKeys: String, CodingKey {
                case ended, snapshot, reason
                case sessionId = "session_id"
                case stageCode = "stage_code"
                case messageAr = "message_ar"
                case messageEn = "message_en"
                case messageKu = "message_ku"
            }
        }
        let env: SnapEnv = try await send(
            path: YabaEndpoints.FamilyShare.taxiTripShare,
            method: "POST",
            body: ["action": YabaEndpoints.FamilyShare.Action.snapshot.rawValue, "session_id": sessionId],
            requireUserToken: true
        )
        if env.ended == true || env.snapshot == nil {
            return .ended(FamilyTrackingEndedInfo(
                sessionId: env.sessionId ?? sessionId,
                reason: env.reason,
                stageCode: env.stageCode,
                messageAr: env.messageAr ?? "انتهت جلسة المتابعة العائلية لهذه الرحلة.",
                messageEn: env.messageEn ?? "Family tracking session has ended.",
                messageKu: env.messageKu ?? "بەدواداچوونی خێزانی کۆتایی هات."
            ))
        }
        if let snapshot = env.snapshot {
            return .active(snapshot)
        }
        return .ended(FamilyTrackingEndedInfo(
            sessionId: env.sessionId ?? sessionId,
            reason: env.reason,
            stageCode: env.stageCode,
            messageAr: env.messageAr ?? "انتهت جلسة المتابعة العائلية لهذه الرحلة.",
            messageEn: env.messageEn ?? "Family tracking session has ended.",
            messageKu: env.messageKu ?? "بەدواداچوونی خێزانی کۆتایی هات."
        ))
    }

    func fetchScheduledRides() async throws -> [ScheduledRideItem] {
        struct ScheduledEnv: Decodable {
            let scheduledRides: [ScheduledRideItem]?
            let rides: [ScheduledRideItem]?
            enum CodingKeys: String, CodingKey {
                case scheduledRides = "scheduled_rides"
                case rides
            }
        }
        let env: ScheduledEnv = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ["action": YabaEndpoints.Trips.Action.listScheduledRides.rawValue],
            requireUserToken: true
        )
        return env.scheduledRides ?? env.rides ?? []
    }

    func createScheduledRide(_ request: CreateScheduledRideRequest) async throws -> ScheduledRideItem? {
        struct CreateEnv: Decodable {
            let scheduledRide: ScheduledRideItem?
            let ride: ScheduledRideItem?
            enum CodingKeys: String, CodingKey {
                case scheduledRide = "scheduled_ride"
                case ride
            }
        }
        let env: CreateEnv = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: request,
            requireUserToken: true
        )
        return env.scheduledRide ?? env.ride
    }

    func rescheduleScheduledRide(id: String, deltaMinutes: Int = 30) async throws {
        struct ReschedBody: Encodable {
            let action = YabaEndpoints.Trips.Action.rescheduleRide.rawValue
            let scheduledRideId: String
            let deltaMinutes: Int
            enum CodingKeys: String, CodingKey {
                case action
                case scheduledRideId = "scheduled_ride_id"
                case deltaMinutes = "delta_minutes"
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ReschedBody(scheduledRideId: id, deltaMinutes: deltaMinutes),
            requireUserToken: true
        )
    }

    func cancelScheduledRide(id: String) async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: [
                "action": YabaEndpoints.Trips.Action.cancelScheduledRide.rawValue,
                "scheduled_ride_id": id
            ],
            requireUserToken: true
        )
    }

    func approveScheduledRideFare(id: String, approve: Bool) async throws {
        struct ApproveBody: Encodable {
            let action = YabaEndpoints.Trips.Action.approvePendingScheduleFare.rawValue
            let scheduledRideId: String
            let approve: Bool
            enum CodingKeys: String, CodingKey {
                case action
                case scheduledRideId = "scheduled_ride_id"
                case approve
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ApproveBody(scheduledRideId: id, approve: approve),
            requireUserToken: true
        )
    }

    func fetchFavoriteCaptains(passengerId: String) async throws -> [FavoriteCaptainItem] {
        struct FavEnv: Decodable {
            let captains: [FavoriteCaptainItem]?
            let favoriteCaptains: [FavoriteCaptainItem]?
            enum CodingKeys: String, CodingKey {
                case captains
                case favoriteCaptains = "favorite_captains"
            }
        }
        let env: FavEnv = try await send(
            path: YabaEndpoints.PassengerRest.favoriteCaptains(passengerId: passengerId),
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
        return env.captains ?? env.favoriteCaptains ?? []
    }

    func addFavoriteCaptain(passengerId: String, captainId: String, tripId: String?) async throws {
        struct FavBody: Encodable {
            let captainId: String
            let tripId: String?
            enum CodingKeys: String, CodingKey {
                case captainId = "captain_id"
                case tripId = "trip_id"
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.PassengerRest.favoriteCaptains(passengerId: passengerId),
            method: "POST",
            body: FavBody(captainId: captainId, tripId: tripId),
            requireUserToken: true
        )
    }

    func removeFavoriteCaptain(passengerId: String, captainId: String) async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.PassengerRest.deleteFavoriteCaptain(passengerId: passengerId, captainId: captainId),
            method: "DELETE",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
    }

    func sendPresenceHeartbeat() async {
        _ = await sendPresenceHeartbeatWithOutcome()
    }

    func sendPresenceHeartbeatWithOutcome() async -> PresenceHeartbeatOutcome {
        let meta = await AuthInterceptor.trustedDeviceMetadata(config: config)
        let payload = PresenceHeartbeatPayload(
            installationId: meta.installationId,
            deviceId: meta.deviceId,
            appType: config.appTarget.rawValue,
            platform: meta.platform,
            deviceModel: meta.deviceModel,
            osVersion: meta.osVersion,
            appVersion: meta.appVersion
        )
        do {
            let response: PresenceHeartbeatResponse = try await send(
                path: YabaEndpoints.Presence.heartbeat,
                method: "POST",
                body: payload,
                requireUserToken: true,
                includeTrustedDeviceHeaders: true
            )
            let interval = response.heartbeatIntervalSeconds ?? 30
            let clamped = min(120, max(15, interval))
            return PresenceHeartbeatOutcome(revoked: false, nextIntervalSeconds: clamped)
        } catch let apiError as ApiError {
            switch apiError {
            case .unauthorized:
                return PresenceHeartbeatOutcome(revoked: true, nextIntervalSeconds: 30)
            case .phoneBanned(let reasonAr):
                return PresenceHeartbeatOutcome(revoked: true, nextIntervalSeconds: 30, banned: true, banReason: reasonAr)
            case .backendCode(let statusCode, let code, let messageAr, _):
                let upper = code.uppercased()
                if upper.contains("BANNED") || upper.contains("SUSPENDED") || statusCode == 403 {
                    return PresenceHeartbeatOutcome(revoked: true, nextIntervalSeconds: 30, banned: true, banReason: messageAr)
                }
                if statusCode == 401 || upper.contains("SESSION_REVOKED") || upper.contains("REVERIFICATION_REQUIRED") {
                    return PresenceHeartbeatOutcome(revoked: true, nextIntervalSeconds: 30)
                }
                return PresenceHeartbeatOutcome(revoked: false, nextIntervalSeconds: 30)
            default:
                return PresenceHeartbeatOutcome(revoked: false, nextIntervalSeconds: 30)
            }
        } catch {
            return PresenceHeartbeatOutcome(revoked: false, nextIntervalSeconds: 30)
        }
    }

    func sendPresenceDisconnect(reason: String = "backgrounded", loggedOut: Bool = false) async {
        let meta = await AuthInterceptor.trustedDeviceMetadata(config: config)
        let payload = PresenceDisconnectPayload(
            installationId: meta.installationId,
            deviceId: meta.deviceId,
            appType: config.appTarget.rawValue,
            platform: meta.platform,
            deviceModel: meta.deviceModel,
            osVersion: meta.osVersion,
            appVersion: meta.appVersion,
            reason: reason,
            loggedOut: loggedOut
        )
        let _: EmptyCodable? = try? await send(
            path: YabaEndpoints.Presence.disconnect,
            method: "POST",
            body: payload,
            requireUserToken: true,
            includeTrustedDeviceHeaders: true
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
        do {
            let response: SupportTicketResponseEnvelope = try await send(
                path: YabaEndpoints.Support.taxiSupport,
                method: "POST",
                body: request,
                requireUserToken: true
            )
            return response.ticket
        } catch let apiError as ApiError where apiError.statusCode == 404 {
            let fallback: SupportTicketResponseEnvelope = try await send(
                path: YabaEndpoints.Wallet.taxiWallet,
                method: "POST",
                body: request.asWalletOpenTicketPayload(),
                requireUserToken: true
            )
            return fallback.ticket
        }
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

public struct PresenceHeartbeatOutcome: Sendable, Equatable {
    public let revoked: Bool
    public let nextIntervalSeconds: TimeInterval
    public let banned: Bool
    public let banReason: String?

    public init(revoked: Bool, nextIntervalSeconds: TimeInterval = 30, banned: Bool = false, banReason: String? = nil) {
        self.revoked = revoked
        self.nextIntervalSeconds = nextIntervalSeconds
        self.banned = banned
        self.banReason = banReason
    }
}

private struct PresenceHeartbeatPayload: Encodable {
    let installationId: String
    let deviceId: String
    let appType: String
    let platform: String
    let deviceModel: String
    let osVersion: String
    let appVersion: String

    enum CodingKeys: String, CodingKey {
        case installationId = "installation_id"
        case deviceId = "device_id"
        case appType = "app_type"
        case platform
        case deviceModel = "device_model"
        case osVersion = "os_version"
        case appVersion = "app_version"
    }
}

private struct PresenceHeartbeatResponse: Decodable {
    let heartbeatIntervalSeconds: TimeInterval?

    enum CodingKeys: String, CodingKey {
        case heartbeatIntervalSeconds = "heartbeat_interval_seconds"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.heartbeatIntervalSeconds = c.decodeFlexibleDoubleIfPresent(forKey: .heartbeatIntervalSeconds)
    }
}

private struct PresenceDisconnectPayload: Encodable {
    let installationId: String
    let deviceId: String
    let appType: String
    let platform: String
    let deviceModel: String
    let osVersion: String
    let appVersion: String
    let reason: String
    let loggedOut: Bool

    enum CodingKeys: String, CodingKey {
        case installationId = "installation_id"
        case deviceId = "device_id"
        case appType = "app_type"
        case platform
        case deviceModel = "device_model"
        case osVersion = "os_version"
        case appVersion = "app_version"
        case reason
        case loggedOut = "logged_out"
    }
}
