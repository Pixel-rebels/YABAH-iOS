import Foundation

public enum SessionRestoreOutcome: Sendable, Equatable {
    case unauthenticated
    case authenticated(UserSession)
    case accountBanned(phone: String, reasonAr: String)
    case pendingDeletion(session: UserSession, remainingDays: Int, scheduledFor: String?)
    case serviceUnavailable(reasonAr: String, hasSavedSession: Bool)
}

/// Shared HTTP client communicating with `https://api.yaba.taxi` via URLSession + TLS 1.2+.
public final class ApiClient: Sendable {
    public let config: YabaConfig
    public let authInterceptor: AuthInterceptor
    private let session: URLSession

    public init(
        config: YabaConfig,
        keychain: KeychainManager = KeychainManager()
    ) {
        let configuration = URLSessionConfiguration.default
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
        configuration.timeoutIntervalForRequest = DesignSystem.Network.requestTimeoutSeconds
        configuration.timeoutIntervalForResource = DesignSystem.Network.resourceTimeoutSeconds
        configuration.waitsForConnectivity = false
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        // Memory-only URLCache (`diskCapacity: 0`) avoids synchronous SQLite disk init on startup
        // and prevents unencrypted disk caching of sensitive trip/auth JSON payloads.
        configuration.urlCache = URLCache(
            memoryCapacity: DesignSystem.Network.memoryCacheBytes,
            diskCapacity: 0,
            diskPath: nil
        )

        let urlSession = URLSession(configuration: configuration)
        self.config = config
        self.session = urlSession
        self.authInterceptor = AuthInterceptor(config: config, keychain: keychain, urlSession: urlSession)
    }

    // MARK: - Phone OTP Authentication (`/auth/v1/otp`, `/auth/v1/verify`)

    /// Requests an SMS OTP for a normalized Iraqi phone number (`+9647[3-9]xxxxxxxx`).
    public func requestPhoneOTP(rawPhone: String, createUser: Bool = true) async throws -> String {
        guard let normalized = GeoMath.normalizeIraqiPhone(rawPhone) else {
            throw ApiError.invalidPhoneNumber
        }

        let payload = OtpRequestPayload(phone: normalized, channel: "sms", createUser: createUser)
        let _: EmptyResponse = try await send(
            path: YabaEndpoints.Auth.otp,
            method: "POST",
            body: payload,
            requireUserToken: false
        )
        return normalized
    }

    /// Verifies an SMS OTP code, persists session in Keychain only when real tokens exist, and enriches profile.
    public func verifyPhoneOTP(rawPhone: String, code: String) async throws -> UserSession {
        guard let normalized = GeoMath.normalizeIraqiPhone(rawPhone) else {
            throw ApiError.invalidPhoneNumber
        }

        let meta = await AuthInterceptor.trustedDeviceMetadata(config: config)
        let payload = VerifyOtpPayload(
            phone: normalized,
            token: code.trimmingCharacters(in: .whitespacesAndNewlines),
            type: "sms",
            installationId: meta.installationId,
            deviceId: meta.deviceId,
            appType: config.appTarget.rawValue,
            platform: meta.platform,
            deviceModel: meta.deviceModel,
            osVersion: meta.osVersion,
            appVersion: meta.appVersion
        )
        let authResponse: VerifyOtpResponse = try await send(
            path: YabaEndpoints.Auth.verify,
            method: "POST",
            body: payload,
            requireUserToken: false,
            includeTrustedDeviceHeaders: true
        )

        let accessToken = authResponse.accessToken.trimmingCharacters(in: .whitespacesAndNewlines)
        let refreshToken = (authResponse.refreshToken ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let userId = (authResponse.user?.id ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !accessToken.isEmpty, !refreshToken.isEmpty, !userId.isEmpty else {
            throw ApiError.invalidSession
        }

        let expiresAt = authResponse.expiresAt
            ?? (Date().timeIntervalSince1970 + (authResponse.expiresIn ?? 3600))

        let initialSession = UserSession(
            userId: userId,
            accessToken: accessToken,
            refreshToken: refreshToken,
            fullName: authResponse.user?.userMetadata?.fullName ?? "",
            phoneE164: normalized,
            isPhoneVerified: true,
            role: config.appTarget.rawValue,
            accountStatus: "active",
            expiresAtEpochSeconds: expiresAt
        )
        try await authInterceptor.saveSession(initialSession)
        return await enrichSession(initialSession)
    }

    /// Verifies persisted session against `/auth/v1/user`, `profiles`, `user_roles`, and account status RPC.
    /// Includes `vc23` 404 `USER_NOT_FOUND`/`ACCOUNT_DELETED` reopen fix and `502..504`/403 recovery.
    public func restoreOrVerifySession() async -> SessionRestoreOutcome {
        guard let saved = await authInterceptor.currentSession(),
              (!saved.accessToken.isEmpty || (saved.refreshToken?.isEmpty == false)) else {
            return .unauthenticated
        }

        var working = saved
        if working.accessToken.isEmpty || working.isExpiringSoon(leewaySeconds: 60) {
            if let refreshed = await authInterceptor.refreshSessionIfNeeded() {
                working = refreshed
            } else if await authInterceptor.currentSession() == nil {
                return .unauthenticated
            }
        }

        do {
            let userRow: AuthUserDetailResponse = try await send(
                path: "auth/v1/user",
                method: "GET",
                body: Optional<EmptyPayload>.none,
                requireUserToken: true,
                includeTrustedDeviceHeaders: true
            )

            let userId = userRow.id.isEmpty ? working.userId : userRow.id
            let resolvedPhone = (userRow.phone?.isEmpty == false ? userRow.phone : nil) ?? working.phoneE164
            let metaName = userRow.userMetadata?.fullName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let baseSession = UserSession(
                userId: userId,
                accessToken: working.accessToken,
                refreshToken: working.refreshToken,
                fullName: metaName.isEmpty ? working.fullName : metaName,
                phoneE164: resolvedPhone,
                isPhoneVerified: (userRow.phoneConfirmedAt != nil) || working.isPhoneVerified,
                role: working.role,
                accountStatus: working.accountStatus,
                expiresAtEpochSeconds: working.expiresAtEpochSeconds
            )
            let enriched = await enrichSession(baseSession)

            // Check account ban / pending deletion status from server
            if let statusInfo = try? await fetchMyAccountStatus() {
                let status = (statusInfo.accountStatus ?? "").lowercased()
                if status == "banned" || status == "suspended" || statusInfo.isBanned {
                    let reason = (statusInfo.banReasonAr?.isEmpty == false ? statusInfo.banReasonAr : nil)
                        ?? "مخالفة سياسات وشروط استخدام تطبيق يابة."
                    try? await authInterceptor.clearSession()
                    return .accountBanned(phone: enriched.phoneE164, reasonAr: reason)
                }
                if status == "pending_deletion" {
                    let days = max(0, statusInfo.remainingGraceDays ?? 30)
                    return .pendingDeletion(
                        session: enriched,
                        remainingDays: days,
                        scheduledFor: statusInfo.deletionScheduledFor
                    )
                }
            }

            if enriched.accountStatus.lowercased() == "banned" || enriched.accountStatus.lowercased() == "suspended" {
                try? await authInterceptor.clearSession()
                return .accountBanned(phone: enriched.phoneE164, reasonAr: "مخالفة سياسات وشروط استخدام تطبيق يابة.")
            }

            return .authenticated(enriched)
        } catch let apiError as ApiError {
            let isArabicUI = (UserDefaults.standard.string(forKey: "yaba_app_language") ?? "ar") != "en"
            switch apiError {
            case .unauthorized, .invalidSession:
                try? await authInterceptor.clearSession()
                return .unauthenticated
            case .backendCode(let statusCode, let code, _, _):
                let upper = code.uppercased()
                if statusCode == 404 && (upper.contains("USER_NOT_FOUND") || upper.contains("ACCOUNT_DELETED")) {
                    try? await authInterceptor.clearSession()
                    return .unauthenticated
                }
                return .serviceUnavailable(
                    reasonAr: apiError.localizedMessage(isArabic: isArabicUI),
                    hasSavedSession: true
                )
            case .phoneBanned(let reason):
                try? await authInterceptor.clearSession()
                return .accountBanned(phone: saved.phoneE164, reasonAr: reason)
            case .networkUnavailable:
                return .serviceUnavailable(
                    reasonAr: apiError.localizedMessage(isArabic: isArabicUI),
                    hasSavedSession: true
                )
            default:
                return .serviceUnavailable(
                    reasonAr: apiError.localizedMessage(isArabic: isArabicUI),
                    hasSavedSession: true
                )
            }
        } catch {
            return .serviceUnavailable(
                reasonAr: ApiError.networkUnavailable.localizedMessage(isArabic: true),
                hasSavedSession: true
            )
        }
    }

    public func enrichSession(_ session: UserSession) async -> UserSession {
        guard !session.userId.isEmpty else { return session }

        async let nameRows: [ProfileFullNameRow]? = try? send(
            path: YabaEndpoints.Auth.profileFullName(userId: session.userId),
            method: "GET",
            body: Optional<EmptyPayload>.none,
            requireUserToken: true
        )
        async let statusRows: [ProfileStatusRow]? = try? send(
            path: YabaEndpoints.Auth.profileStatus(userId: session.userId),
            method: "GET",
            body: Optional<EmptyPayload>.none,
            requireUserToken: true
        )
        async let roleRows: [UserRoleRow]? = try? send(
            path: YabaEndpoints.Auth.userRoles(userId: session.userId),
            method: "GET",
            body: Optional<EmptyPayload>.none,
            requireUserToken: true
        )

        let fullName = (await nameRows)?.first?.fullName ?? session.fullName
        let accountStatus = (await statusRows)?.first?.accountStatus ?? session.accountStatus
        let roles = (await roleRows)?.compactMap(\.role) ?? []
        let resolvedRole = roles.contains(config.appTarget.rawValue)
            ? config.appTarget.rawValue
            : (roles.first ?? session.role)

        let updated = UserSession(
            userId: session.userId,
            accessToken: session.accessToken,
            refreshToken: session.refreshToken,
            fullName: fullName.trimmingCharacters(in: .whitespacesAndNewlines),
            phoneE164: session.phoneE164,
            isPhoneVerified: session.isPhoneVerified,
            role: resolvedRole,
            accountStatus: accountStatus,
            expiresAtEpochSeconds: session.expiresAtEpochSeconds
        )
        try? await authInterceptor.saveSession(updated)
        return updated
    }

    public func currentSession() async -> UserSession? {
        await authInterceptor.currentSession()
    }

    public func signOut() async throws {
        let meta = await AuthInterceptor.trustedDeviceMetadata(config: config)
        let saved = await authInterceptor.currentSession()
        let payload = LogoutRequestPayload(
            installationId: meta.installationId,
            deviceId: meta.deviceId,
            appType: config.appTarget.rawValue,
            platform: meta.platform,
            refreshToken: saved?.refreshToken
        )
        _ = try? await send(
            path: YabaEndpoints.Auth.logout,
            method: "POST",
            body: payload,
            requireUserToken: true,
            includeTrustedDeviceHeaders: true
        ) as EmptyResponse
        try await authInterceptor.clearSession()
    }

    // MARK: - Core Cities & Active Trip

    public func fetchCities() async throws -> [IraqiCity] {
        try await send(
            path: YabaEndpoints.Places.cities,
            method: "GET",
            body: Optional<EmptyPayload>.none,
            requireUserToken: false
        )
    }

    public func fetchActiveTripDetails() async throws -> ActiveTripSummary? {
        let response: TripActionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ["action": YabaEndpoints.Trips.Action.activeTrip.rawValue],
            requireUserToken: true
        )
        return response.details ?? response.trip
    }

    // MARK: - Storage Upload & Authenticated Image Download

    private static func sanitizedStoragePath(_ raw: String, allowSlashes: Bool) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains("\\"),
              !trimmed.contains("?"),
              !trimmed.contains("#") else {
            return nil
        }
        let lowered = trimmed.lowercased()
        guard !lowered.contains("%2e"),
              !lowered.contains("%2f"),
              !lowered.contains("%5c") else {
            return nil
        }
        guard trimmed.unicodeScalars.allSatisfy({ $0.value >= 0x20 && $0.value != 0x7F }) else {
            return nil
        }
        let clean = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !clean.isEmpty else { return nil }
        let segments = clean.split(separator: "/", omittingEmptySubsequences: false)
        if !allowSlashes && segments.count != 1 { return nil }
        for seg in segments {
            if seg.isEmpty || seg == "." || seg == ".." {
                return nil
            }
        }
        return clean
    }

    public func uploadStorageObject(
        bucket: String,
        objectPath: String,
        data: Data,
        contentType: String = "image/jpeg",
        upsert: Bool = true
    ) async throws -> String {
        guard let cleanBucket = Self.sanitizedStoragePath(bucket, allowSlashes: false),
              let cleanObject = Self.sanitizedStoragePath(objectPath, allowSlashes: true) else {
            throw ApiError.invalidURL
        }
        let path = YabaEndpoints.Wallet.storageObject(bucket: cleanBucket, path: cleanObject)
        guard let url = URL(string: path, relativeTo: config.baseURL)?.absoluteURL else {
            throw ApiError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = data
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        request.setValue(upsert ? "true" : "false", forHTTPHeaderField: "x-upsert")
        try await authInterceptor.authorize(&request, requireUserToken: true)

        let (respData, httpResponse) = try await perform(request)
        if !(200..<300).contains(httpResponse.statusCode) {
            throw mapServerError(statusCode: httpResponse.statusCode, data: respData, response: httpResponse)
        }
        return cleanObject
    }

    public func downloadAuthenticatedStorageData(bucket: String, objectPath: String) async -> Data? {
        guard let cleanBucket = Self.sanitizedStoragePath(bucket, allowSlashes: false),
              let cleanObject = Self.sanitizedStoragePath(objectPath, allowSlashes: true) else {
            return nil
        }
        let path = "storage/v1/object/authenticated/\(cleanBucket)/\(cleanObject)"
        guard let url = URL(string: path, relativeTo: config.baseURL)?.absoluteURL else { return nil }

        var request = URLRequest(url: url, cachePolicy: .returnCacheDataElseLoad, timeoutInterval: DesignSystem.Network.requestTimeoutSeconds)
        request.httpMethod = "GET"
        do {
            try await authInterceptor.authorize(&request, requireUserToken: true)
        } catch {
            return nil
        }
        guard let (data, response) = try? await perform(request),
              (200..<300).contains(response.statusCode),
              !data.isEmpty else {
            return nil
        }
        return data
    }

    // MARK: - Generic Request Pipeline with 401 Refresh Retry

    public func send<ResponseBody: Decodable, RequestBody: Encodable>(
        path: String,
        method: String = "GET",
        body: RequestBody? = nil,
        extraHeaders: [String: String] = [:],
        timeoutInterval: TimeInterval? = nil,
        requireUserToken: Bool = true,
        includeTrustedDeviceHeaders: Bool = true
    ) async throws -> ResponseBody {
        let cleanPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: cleanPath, relativeTo: config.baseURL)?.absoluteURL else {
            throw ApiError.invalidURL
        }

        var request = URLRequest(url: url)
        if let timeoutInterval {
            request.timeoutInterval = timeoutInterval
        }
        request.httpMethod = method
        if let body {
            request.httpBody = try JSONEncoder().encode(body)
        }
        try await authInterceptor.authorize(
            &request,
            requireUserToken: requireUserToken,
            includeTrustedDevice: includeTrustedDeviceHeaders
        )
        for (header, value) in extraHeaders {
            request.setValue(value, forHTTPHeaderField: header)
        }

        let (data, httpResponse) = try await performWithTransientRetry(request)

        // Retry once after refreshing token if unauthorized (401 or 403 bad_jwt).
        if (httpResponse.statusCode == 401 || httpResponse.statusCode == 403) && requireUserToken {
            let raw = String(data: data, encoding: .utf8) ?? ""
            let lower = raw.lowercased()
            if httpResponse.statusCode == 403 && (lower.contains("account_banned") || lower.contains("phone_banned") || lower.contains("banned")) {
                let bannedErr = mapServerError(statusCode: httpResponse.statusCode, data: data, response: httpResponse)
                try? await authInterceptor.clearSession()
                let reason = bannedErr.localizedMessage(for: .arabic)
                await MainActor.run {
                    NotificationCenter.default.post(
                        name: .yabaAccountBannedForceLogout,
                        object: nil,
                        userInfo: ["reasonAr": reason]
                    )
                }
                throw bannedErr
            }
            let shouldAttemptRefresh = httpResponse.statusCode == 401 || lower.contains("jwt") || lower.contains("token")
            if shouldAttemptRefresh {
                if await authInterceptor.refreshSessionIfNeeded() != nil {
                    var retriedRequest = request
                    try await authInterceptor.authorize(
                        &retriedRequest,
                        requireUserToken: true,
                        includeTrustedDevice: includeTrustedDeviceHeaders
                    )
                    for (header, value) in extraHeaders {
                        retriedRequest.setValue(value, forHTTPHeaderField: header)
                    }
                    let (retryData, retryResponse) = try await perform(retriedRequest)
                    return try decodeResponse(data: retryData, response: retryResponse)
                }
                if httpResponse.statusCode == 401 {
                    throw ApiError.unauthorized
                }
            }
        }

        return try decodeResponse(data: data, response: httpResponse)
    }

    private func performWithTransientRetry(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let isIdempotent = (request.httpMethod ?? "GET").uppercased() == "GET"
        let retryDelaysNs: [UInt64] = isIdempotent ? [300_000_000, 800_000_000] : []

        var attempt = 0
        while true {
            do {
                let (data, response) = try await perform(request)
                if attempt < retryDelaysNs.count, [502, 503, 504].contains(response.statusCode) {
                    try? await Task.sleep(nanoseconds: retryDelaysNs[attempt])
                    attempt += 1
                    continue
                }
                return (data, response)
            } catch ApiError.networkUnavailable where attempt < retryDelaysNs.count {
                try? await Task.sleep(nanoseconds: retryDelaysNs[attempt])
                attempt += 1
            }
        }
    }

    func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw ApiError.networkUnavailable
            }
            return (data, http)
        } catch let apiError as ApiError {
            throw apiError
        } catch {
            throw ApiError.networkUnavailable
        }
    }

    private func decodeResponse<ResponseBody: Decodable>(
        data: Data,
        response: HTTPURLResponse
    ) throws -> ResponseBody {
        if (200..<300).contains(response.statusCode) {
            if ResponseBody.self == EmptyCodable.self, let empty = EmptyCodable() as? ResponseBody {
                return empty
            }
            if ResponseBody.self == EmptyResponse.self, let empty = EmptyResponse() as? ResponseBody {
                return empty
            }
            do {
                return try JSONDecoder().decode(ResponseBody.self, from: data)
            } catch {
                throw ApiError.decodingFailed
            }
        }

        throw mapServerError(statusCode: response.statusCode, data: data, response: response)
    }

    internal func mapServerError(statusCode: Int, data: Data, response: HTTPURLResponse?) -> ApiError {
        if statusCode == 401 {
            return .unauthorized
        }
        if statusCode == 429 {
            let retryAfter = response?.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init)
            return .rateLimited(retryAfterSeconds: retryAfter)
        }

        let rawString = String(data: data, encoding: .utf8) ?? ""
        let lower = rawString.lowercased()
        let parsedEnvelope = try? JSONDecoder().decode(ServerErrorEnvelope.self, from: data)
        let code = (parsedEnvelope?.error ?? parsedEnvelope?.code ?? "").uppercased()
        let serverMessageAr = parsedEnvelope?.messageAr ?? parsedEnvelope?.reasonAr ?? parsedEnvelope?.details?.messageAr ?? parsedEnvelope?.details?.reasonAr
        let distM = parsedEnvelope?.distanceM ?? parsedEnvelope?.details?.distanceM
        let maxRadiusM = parsedEnvelope?.maxRadiusM ?? parsedEnvelope?.details?.maxRadiusM
        let remSeconds = parsedEnvelope?.remainingSeconds ?? parsedEnvelope?.details?.remainingSeconds

        if lower.contains("banned") || code == "PHONE_BANNED" || code == "ACCOUNT_BANNED" {
            return .phoneBanned(reasonAr: serverMessageAr ?? "تم حظر رقمك من الدخول إلى يابة من قبل الإدارة.")
        }
        if code == "ARRIVAL_TOO_FAR_FROM_PICKUP" || lower.contains("arrival_too_far_from_pickup") {
            let msgAr: String
            if let serverMessageAr, !serverMessageAr.isEmpty {
                msgAr = serverMessageAr
            } else if let distM, let maxRadiusM {
                msgAr = "أنت بعيد عن نقطة الالتقاء (\(Int(distM.rounded())) م؛ الحد المسموح \(Int(maxRadiusM.rounded())) م). اقترب من موقع الراكب وأعد المحاولة."
            } else {
                msgAr = "أنت بعيد عن نقطة التقاء الراكب. اقترب من نقطة الانطلاق ثم أعد المحاولة."
            }
            return .backendCode(
                statusCode: statusCode,
                code: code.isEmpty ? "ARRIVAL_TOO_FAR_FROM_PICKUP" : code,
                messageAr: msgAr,
                messageEn: "You are too far from the pickup point. Move closer and retry."
            )
        }
        if code == "WAIT_TIME_NOT_ELAPSED" || lower.contains("wait_time_not_elapsed") {
            let msgAr: String
            if let serverMessageAr, !serverMessageAr.isEmpty {
                msgAr = serverMessageAr
            } else if let remSeconds, remSeconds > 0 {
                msgAr = "لا يمكن الإلغاء قبل انتهاء مدة الانتظار المجانية (متبقي \(remSeconds) ث)."
            } else {
                msgAr = "لا يمكن الإلغاء لعدم حضور الراكب قبل انتهاء مدة الانتظار المجانية."
            }
            return .backendCode(
                statusCode: statusCode,
                code: code.isEmpty ? "WAIT_TIME_NOT_ELAPSED" : code,
                messageAr: msgAr,
                messageEn: "Free waiting time has not elapsed yet."
            )
        }
        if code == "CAPTAIN_TEMP_RESTRICTED" || lower.contains("captain_temp_restricted") {
            return .backendCode(
                statusCode: statusCode,
                code: "CAPTAIN_TEMP_RESTRICTED",
                messageAr: serverMessageAr ?? "تم تقييد حسابك مؤقتاً بسبب الإلغاءات المتكررة.",
                messageEn: "Your account is temporarily restricted due to repeated cancellations."
            )
        }
        if code == "TRIP_CANNOT_BE_CANCELLED_IN_PROGRESS" || lower.contains("trip_cannot_be_cancelled_in_progress") {
            return .backendCode(
                statusCode: statusCode,
                code: "TRIP_CANNOT_BE_CANCELLED_IN_PROGRESS",
                messageAr: serverMessageAr ?? "لا يمكن إلغاء الرحلة أثناء سيرها. استخدم خيار طوارئ عند الضرورة.",
                messageEn: "Trip cannot be cancelled in progress. Use emergency termination if needed."
            )
        }
        if code == "USE_DROPOFF_ACTION_TO_COMPLETE" || lower.contains("use_dropoff_action_to_complete") {
            return .backendCode(
                statusCode: statusCode,
                code: "USE_DROPOFF_ACTION_TO_COMPLETE",
                messageAr: serverMessageAr ?? "يرجى إنهاء الرحلة عبر تأكيد نقطة النزول.",
                messageEn: "Complete the trip via dropoff confirmation."
            )
        }
        if code == "TRIP_NOT_AVAILABLE" || code == "TRIP_ALREADY_TAKEN" {
            return .backendCode(
                statusCode: statusCode,
                code: code,
                messageAr: serverMessageAr ?? "هذا الطلب لم يعد متاحاً أو تم قبوله من كابتن آخر.",
                messageEn: "This ride request is no longer available."
            )
        }
        if code == "TRIP_ALREADY_ACCEPTED" {
            return .backendCode(
                statusCode: statusCode,
                code: code,
                messageAr: serverMessageAr ?? "الكابتن قَبِل طلبك! رحلتك الآن فعّالة.",
                messageEn: "A captain accepted your ride! Your trip is now active."
            )
        }
        if code == "CAPTAIN_HAS_ACTIVE_TRIP" {
            return .backendCode(
                statusCode: statusCode,
                code: code,
                messageAr: serverMessageAr ?? "لديك رحلة نشطة حالياً بالفعل.",
                messageEn: "You already have an active trip."
            )
        }
        if code == "CAPTAIN_OFFLINE_OR_LOCATION_STALE" || code == "CAPTAIN_NOT_ELIGIBLE_OR_OFFLINE" {
            return .backendCode(
                statusCode: statusCode,
                code: code,
                messageAr: serverMessageAr ?? "أنت غير متصل حالياً أو لم يُحدّث موقعك بعد.",
                messageEn: "You are offline or your GPS location needs refreshing."
            )
        }
        if code == "TRIP_CLASS_NOT_ALLOWED" {
            return .backendCode(
                statusCode: statusCode,
                code: code,
                messageAr: serverMessageAr ?? "فئة هذا الطلب غير مفعّلة في إعداداتك الحالية.",
                messageEn: "This ride class is not enabled in your settings."
            )
        }
        if code == "NOT_TRIP_PARTICIPANT" {
            return .backendCode(
                statusCode: statusCode,
                code: code,
                messageAr: serverMessageAr ?? "هذه الرحلة لم تعد مسندة لحسابك.",
                messageEn: "This trip is no longer assigned to your account."
            )
        }
        if code == "OTP_INSUFFICIENT_BALANCE" {
            return .backendCode(
                statusCode: statusCode,
                code: code,
                messageAr: "خدمة إرسال رمز التحقق غير متاحة مؤقتاً. يرجى المحاولة بعد قليل.",
                messageEn: "OTP delivery is temporarily unavailable. Please try again shortly."
            )
        }
        if code == "ACTIVE_TRIP_EXISTS" {
            return .backendCode(
                statusCode: statusCode,
                code: code,
                messageAr: "لديك رحلة نشطة حالياً. جارٍ استعادتها...",
                messageEn: "You already have an active trip. Restoring it now..."
            )
        }
        if code == "FARE_QUOTE_EXPIRED" || code == "FARE_QUOTE_ALREADY_USED" {
            return .backendCode(
                statusCode: statusCode,
                code: code,
                messageAr: "انتهت صلاحية عرض السعر. يرجى تحديث التسعيرة والمحاولة مجدداً.",
                messageEn: "Fare quote expired. Please refresh pricing and try again."
            )
        }
        if code == "PASSENGER_TEMP_RESTRICTED" {
            return .backendCode(
                statusCode: statusCode,
                code: code,
                messageAr: serverMessageAr ?? "تم تقييد البحث مؤقتاً بسبب الإلغاءات المتكررة.",
                messageEn: "Trip requests are temporarily restricted due to repeated cancellations."
            )
        }
        if !code.isEmpty {
            return .backendCode(
                statusCode: statusCode,
                code: code,
                messageAr: serverMessageAr ?? "تعذر إتمام الطلب حالياً. يرجى المحاولة مجدداً.",
                messageEn: parsedEnvelope?.message ?? "Could not complete the request right now. Please try again."
            )
        }

        return .serverError(
            statusCode: statusCode,
            messageAr: serverMessageAr ?? "تعذر إتمام الطلب حالياً. يرجى المحاولة مجدداً.",
            messageEn: "Could not complete the request right now. Please try again."
        )
    }
}

// MARK: - Internal Payloads

private struct EmptyPayload: Encodable {}
private struct EmptyResponse: Decodable {}
public struct EmptyCodable: Codable, Sendable {
    public init() {}
}

private struct ServerErrorEnvelope: Decodable {
    let error: String?
    let code: String?
    let message: String?
    let messageAr: String?
    let reasonAr: String?
    let distanceM: Double?
    let maxRadiusM: Double?
    let remainingSeconds: Int?
    let details: ErrorDetails?

    struct ErrorDetails: Decodable {
        let messageAr: String?
        let reasonAr: String?
        let distanceM: Double?
        let maxRadiusM: Double?
        let remainingSeconds: Int?

        enum CodingKeys: String, CodingKey {
            case messageAr = "message_ar"
            case reasonAr = "reason_ar"
            case distanceM = "distance_m"
            case maxRadiusM = "max_radius_m"
            case remainingSeconds = "remaining_seconds"
        }
    }

    enum CodingKeys: String, CodingKey {
        case error, code, message, details
        case messageAr = "message_ar"
        case reasonAr = "reason_ar"
        case distanceM = "distance_m"
        case maxRadiusM = "max_radius_m"
        case remainingSeconds = "remaining_seconds"
    }
}

private struct OtpRequestPayload: Encodable {
    let phone: String
    let channel: String
    let createUser: Bool

    enum CodingKeys: String, CodingKey {
        case phone, channel
        case createUser = "create_user"
    }
}

private struct VerifyOtpPayload: Encodable {
    let phone: String
    let token: String
    let type: String
    let installationId: String
    let deviceId: String
    let appType: String
    let platform: String
    let deviceModel: String
    let osVersion: String
    let appVersion: String

    enum CodingKeys: String, CodingKey {
        case phone, token, type
        case installationId = "installation_id"
        case deviceId = "device_id"
        case appType = "app_type"
        case platform
        case deviceModel = "device_model"
        case osVersion = "os_version"
        case appVersion = "app_version"
    }
}

private struct LogoutRequestPayload: Encodable {
    let installationId: String
    let deviceId: String
    let appType: String
    let platform: String
    let refreshToken: String?

    enum CodingKeys: String, CodingKey {
        case installationId = "installation_id"
        case deviceId = "device_id"
        case appType = "app_type"
        case platform
        case refreshToken = "refresh_token"
    }
}

private struct VerifyOtpResponse: Decodable {
    let accessToken: String
    let refreshToken: String?
    let expiresIn: TimeInterval?
    let expiresAt: TimeInterval?
    let user: VerifyUser?

    struct SessionBox: Decodable {
        let accessToken: String?
        let refreshToken: String?
        let expiresIn: TimeInterval?
        let expiresAt: TimeInterval?

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case refreshToken = "refresh_token"
            case expiresIn = "expires_in"
            case expiresAt = "expires_at"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.accessToken = c.decodeNonBlankStringIfPresent(forKey: .accessToken)
            self.refreshToken = c.decodeNonBlankStringIfPresent(forKey: .refreshToken)
            self.expiresIn = c.decodeFlexibleDoubleIfPresent(forKey: .expiresIn)
            self.expiresAt = c.decodeFlexibleDoubleIfPresent(forKey: .expiresAt)
        }
    }

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case expiresAt = "expires_at"
        case user
        case session
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let nested = try? c.decodeIfPresent(SessionBox.self, forKey: .session)
        self.accessToken = c.decodeNonBlankStringIfPresent(forKey: .accessToken)
            ?? nested?.accessToken
            ?? ""
        self.refreshToken = c.decodeNonBlankStringIfPresent(forKey: .refreshToken)
            ?? nested?.refreshToken
        self.expiresIn = c.decodeFlexibleDoubleIfPresent(forKey: .expiresIn)
            ?? nested?.expiresIn
        self.expiresAt = c.decodeFlexibleDoubleIfPresent(forKey: .expiresAt)
            ?? nested?.expiresAt
        self.user = try? c.decodeIfPresent(VerifyUser.self, forKey: .user)
    }

    struct VerifyUser: Decodable {
        let id: String
        let userMetadata: UserMeta?

        enum CodingKeys: String, CodingKey {
            case id
            case userMetadata = "user_metadata"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? ""
            self.userMetadata = try? c.decodeIfPresent(UserMeta.self, forKey: .userMetadata)
        }
    }

    struct UserMeta: Decodable {
        let fullName: String?

        enum CodingKeys: String, CodingKey {
            case fullName = "full_name"
        }

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.fullName = c.decodeNonBlankStringIfPresent(forKey: .fullName)
        }
    }
}

private struct AuthUserDetailResponse: Decodable {
    let id: String
    let phone: String?
    let phoneConfirmedAt: String?
    let userMetadata: VerifyOtpResponse.UserMeta?

    enum CodingKeys: String, CodingKey {
        case id, phone
        case phoneConfirmedAt = "phone_confirmed_at"
        case userMetadata = "user_metadata"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? ""
        self.phone = c.decodeNonBlankStringIfPresent(forKey: .phone)
        self.phoneConfirmedAt = c.decodeNonBlankStringIfPresent(forKey: .phoneConfirmedAt)
        self.userMetadata = try? c.decodeIfPresent(VerifyOtpResponse.UserMeta.self, forKey: .userMetadata)
    }
}

private struct ProfileFullNameRow: Decodable {
    let fullName: String

    enum CodingKeys: String, CodingKey {
        case fullName = "full_name"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.fullName = c.decodeNonBlankStringIfPresent(forKey: .fullName) ?? ""
    }
}

private struct ProfileStatusRow: Decodable {
    let accountStatus: String

    enum CodingKeys: String, CodingKey {
        case accountStatus = "account_status"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.accountStatus = c.decodeNonBlankStringIfPresent(forKey: .accountStatus) ?? "active"
    }
}
