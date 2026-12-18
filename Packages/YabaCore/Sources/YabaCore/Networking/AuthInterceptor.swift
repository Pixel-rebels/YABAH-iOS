import Foundation

/// Thread-safe token lifecycle manager that injects auth headers and coalesces concurrent token refreshes.
public actor AuthInterceptor {
    private let config: YabaConfig
    private let keychain: KeychainManager
    private let urlSession: URLSession

    private var cachedSession: UserSession?
    private var activeRefreshTask: Task<UserSession?, Never>?

    public init(
        config: YabaConfig,
        keychain: KeychainManager = KeychainManager(),
        urlSession: URLSession = .shared
    ) {
        self.config = config
        self.keychain = keychain
        self.urlSession = urlSession
        self.cachedSession = try? keychain.loadSession()
    }

    public func currentSession() -> UserSession? {
        if let cachedSession {
            return cachedSession
        }
        let loaded = try? keychain.loadSession()
        cachedSession = loaded
        return loaded
    }

    public func saveSession(_ session: UserSession) throws {
        try keychain.saveSession(session)
        cachedSession = session
    }

    public func clearSession() throws {
        try keychain.clearSession()
        cachedSession = nil
    }

    /// Returns a valid access token, refreshing silently if within 60 seconds of expiry.
    public func validAccessToken() async -> String? {
        guard let session = currentSession() else {
            return nil
        }
        if !session.isExpiringSoon(leewaySeconds: 60) {
            return session.accessToken
        }
        guard let refreshed = await refreshSessionIfNeeded() else {
            return session.accessToken
        }
        return refreshed.accessToken
    }

    /// Forces a single coalesced `/auth/v1/token?grant_type=refresh_token` call.
    public func refreshSessionIfNeeded() async -> UserSession? {
        if let existingTask = activeRefreshTask {
            return await existingTask.value
        }

        let task = Task<UserSession?, Never> {
            defer { activeRefreshTask = nil }
            guard let session = currentSession(),
                  let refreshToken = session.refreshToken,
                  !refreshToken.isEmpty else {
                return nil
            }

            let url = config.baseURL.appendingPathComponent("auth/v1/token")
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
                return nil
            }
            components.queryItems = [URLQueryItem(name: "grant_type", value: "refresh_token")]
            guard let refreshURL = components.url else {
                return nil
            }

            var request = URLRequest(url: refreshURL)
            request.httpMethod = "POST"
            request.setValue(config.publishableKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(config.publishableKey)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.setValue("ios", forHTTPHeaderField: "X-Yaba-App-Platform")
            request.setValue(config.appTarget.rawValue, forHTTPHeaderField: "X-Yaba-App-Target")

            let body = ["refresh_token": refreshToken]
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)

            do {
                let (data, response) = try await urlSession.data(for: request)
                guard let http = response as? HTTPURLResponse else {
                    return nil
                }
                if http.statusCode == 400 || http.statusCode == 401 {
                    let rawBody = String(data: data, encoding: .utf8)?.lowercased() ?? ""
                    if rawBody.contains("invalid_grant") || rawBody.contains("refresh_token_not_found") {
                        try? clearSession()
                    }
                    return nil
                }
                guard (200..<300).contains(http.statusCode),
                      let payload = try? JSONDecoder().decode(AuthTokenResponse.self, from: data),
                      !payload.accessToken.isEmpty else {
                    return nil
                }

                let updated = UserSession(
                    userId: payload.user?.id ?? session.userId,
                    accessToken: payload.accessToken,
                    refreshToken: payload.refreshToken ?? refreshToken,
                    fullName: session.fullName,
                    phoneE164: session.phoneE164,
                    isPhoneVerified: session.isPhoneVerified,
                    role: session.role,
                    accountStatus: session.accountStatus,
                    expiresAtEpochSeconds: payload.resolvedExpiresAtEpochSeconds
                )
                try? saveSession(updated)
                return updated
            } catch {
                // Keep local tokens on transient network errors (mirrors Android `RefreshOutcome.TransientError`).
                return nil
            }
        }

        activeRefreshTask = task
        return await task.value
    }

    /// Applies standard YABA headers (`apikey`, `Authorization`, `Content-Type`, platform tags).
    public func authorize(_ request: inout URLRequest, requireUserToken: Bool) async throws {
        request.setValue(config.publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("ios", forHTTPHeaderField: "X-Yaba-App-Platform")
        request.setValue(config.appTarget.rawValue, forHTTPHeaderField: "X-Yaba-App-Target")

        if requireUserToken {
            guard let token = await validAccessToken(), !token.isEmpty else {
                throw ApiError.invalidSession
            }
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
    }
}

private struct AuthTokenResponse: Decodable {
    let accessToken: String
    let refreshToken: String?
    let expiresIn: TimeInterval?
    let expiresAt: TimeInterval?
    let user: AuthUserPayload?

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case expiresAt = "expires_at"
        case user
    }

    var resolvedExpiresAtEpochSeconds: TimeInterval {
        if let expiresAt, expiresAt > 0 {
            return expiresAt
        }
        return Date().timeIntervalSince1970 + (expiresIn ?? 3600)
    }
}

private struct AuthUserPayload: Decodable {
    let id: String
    let phone: String?
}
