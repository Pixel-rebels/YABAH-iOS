import Foundation

/// Shared HTTP client communicating with `https://api-dev.yaba.taxi` via URLSession + TLS 1.3.
public final class ApiClient: Sendable {
    public let config: YabaConfig
    public let authInterceptor: AuthInterceptor
    private let session: URLSession
    private let decoder: JSONDecoder
    private let encoder: JSONEncoder

    public init(
        config: YabaConfig,
        keychain: KeychainManager = KeychainManager()
    ) {
        let configuration = URLSessionConfiguration.default
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 60
        configuration.waitsForConnectivity = true

        let urlSession = URLSession(configuration: configuration)
        self.config = config
        self.session = urlSession
        self.authInterceptor = AuthInterceptor(config: config, keychain: keychain, urlSession: urlSession)
        self.decoder = JSONDecoder()
        self.encoder = JSONEncoder()
    }

    // MARK: - Phone OTP Authentication (`/auth/v1/otp`, `/auth/v1/verify`)

    /// Requests an SMS OTP for a normalized Iraqi phone number (`+9647[3-9]xxxxxxxx`).
    public func requestPhoneOTP(rawPhone: String) async throws -> String {
        guard let normalized = GeoMath.normalizeIraqiPhone(rawPhone) else {
            throw ApiError.invalidPhoneNumber
        }

        let payload = OtpRequestPayload(phone: normalized, channel: "sms", createUser: true)
        let _: EmptyResponse = try await send(
            path: "auth/v1/otp",
            method: "POST",
            body: payload,
            requireUserToken: false
        )
        return normalized
    }

    /// Verifies an SMS OTP code and persists the resulting session in iOS Keychain.
    public func verifyPhoneOTP(rawPhone: String, code: String) async throws -> UserSession {
        guard let normalized = GeoMath.normalizeIraqiPhone(rawPhone) else {
            throw ApiError.invalidPhoneNumber
        }

        let payload = VerifyOtpPayload(
            phone: normalized,
            token: code.trimmingCharacters(in: .whitespacesAndNewlines),
            type: "sms"
        )
        let authResponse: VerifyOtpResponse = try await send(
            path: "auth/v1/verify",
            method: "POST",
            body: payload,
            requireUserToken: false
        )

        let expiresAt = authResponse.expiresAt
            ?? (Date().timeIntervalSince1970 + (authResponse.expiresIn ?? 3600))

        let session = UserSession(
            userId: authResponse.user?.id ?? "",
            accessToken: authResponse.accessToken,
            refreshToken: authResponse.refreshToken,
            fullName: authResponse.user?.userMetadata?.fullName ?? "",
            phoneE164: normalized,
            isPhoneVerified: true,
            role: config.appTarget.rawValue,
            accountStatus: "active",
            expiresAtEpochSeconds: expiresAt
        )
        try await authInterceptor.saveSession(session)
        return session
    }

    public func currentSession() async -> UserSession? {
        await authInterceptor.currentSession()
    }

    public func signOut() async throws {
        _ = try? await send(
            path: "auth/v1/logout",
            method: "POST",
            body: Optional<EmptyPayload>.none,
            requireUserToken: true
        ) as EmptyResponse
        try await authInterceptor.clearSession()
    }

    // MARK: - Core Cities & Active Trip

    public func fetchCities() async throws -> [IraqiCity] {
        try await send(
            path: "rest/v1/cities?select=id,code,name_ar,name_en,is_active,rides_enabled,center_lat,center_lng,service_radius_m",
            method: "GET",
            body: Optional<EmptyPayload>.none,
            requireUserToken: false
        )
    }

    public func fetchActiveTripDetails() async throws -> ActiveTripSummary? {
        let response: TaxiTripsDetailEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ["action": YabaEndpoints.Trips.Action.activeTrip.rawValue],
            requireUserToken: true
        )
        return response.trip
    }

    // MARK: - Generic Request Pipeline with 401 Refresh Retry

    public func send<ResponseBody: Decodable, RequestBody: Encodable>(
        path: String,
        method: String = "GET",
        body: RequestBody? = nil,
        extraHeaders: [String: String] = [:],
        requireUserToken: Bool = true
    ) async throws -> ResponseBody {
        guard !config.publishableKey.isEmpty else {
            throw ApiError.invalidConfiguration
        }

        let cleanPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: cleanPath, relativeTo: config.baseURL)?.absoluteURL else {
            throw ApiError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        if let body {
            request.httpBody = try encoder.encode(body)
        }
        try await authInterceptor.authorize(&request, requireUserToken: requireUserToken)
        for (header, value) in extraHeaders {
            request.setValue(value, forHTTPHeaderField: header)
        }

        let (data, httpResponse) = try await perform(request)

        // Retry once after refreshing token if unauthorized.
        if httpResponse.statusCode == 401 && requireUserToken {
            if await authInterceptor.refreshSessionIfNeeded() != nil {
                var retriedRequest = request
                try await authInterceptor.authorize(&retriedRequest, requireUserToken: true)
                for (header, value) in extraHeaders {
                    retriedRequest.setValue(value, forHTTPHeaderField: header)
                }
                let (retryData, retryResponse) = try await perform(retriedRequest)
                return try decodeResponse(data: retryData, response: retryResponse)
            }
            throw ApiError.unauthorized
        }

        return try decodeResponse(data: data, response: httpResponse)
    }

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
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
                return try decoder.decode(ResponseBody.self, from: data)
            } catch {
                throw ApiError.decodingFailed
            }
        }

        if response.statusCode == 401 {
            throw ApiError.unauthorized
        }
        if response.statusCode == 429 {
            let retryAfter = response.value(forHTTPHeaderField: "Retry-After").flatMap(Int.init)
            throw ApiError.rateLimited(retryAfterSeconds: retryAfter)
        }

        let serverMessage = String(data: data, encoding: .utf8) ?? ""
        if serverMessage.localizedCaseInsensitiveContains("banned") {
            throw ApiError.phoneBanned(reasonAr: "تم حظر رقمك من الدخول إلى يابه من قبل الإدارة.")
        }

        throw ApiError.serverError(
            statusCode: response.statusCode,
            messageAr: "تعذر إتمام الطلب حالياً. يرجى المحاولة مجدداً.",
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
}

private struct VerifyOtpResponse: Decodable {
    let accessToken: String
    let refreshToken: String?
    let expiresIn: TimeInterval?
    let expiresAt: TimeInterval?
    let user: VerifyUser?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case expiresAt = "expires_at"
        case user
    }

    struct VerifyUser: Decodable {
        let id: String
        let userMetadata: UserMeta?

        enum CodingKeys: String, CodingKey {
            case id
            case userMetadata = "user_metadata"
        }
    }

    struct UserMeta: Decodable {
        let fullName: String?

        enum CodingKeys: String, CodingKey {
            case fullName = "full_name"
        }
    }
}

private struct TaxiTripsDetailEnvelope: Decodable {
    let trip: ActiveTripSummary?
}
