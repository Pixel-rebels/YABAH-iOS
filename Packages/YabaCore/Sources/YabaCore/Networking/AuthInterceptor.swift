import Foundation
#if canImport(UIKit)
import UIKit
#endif

/// Thread-safe token & trusted-device metadata manager mirroring `vc23` (`YabahRepository.kt` + `DevicePresenceManager.kt`),
/// including the `vc23` 404 `USER_NOT_FOUND` / `ACCOUNT_DELETED` session-clear fix.
public actor AuthInterceptor {
    private let config: YabaConfig
    private let keychain: KeychainManager
    private let urlSession: URLSession

    private var cachedSession: UserSession?
    private var activeRefreshTask: Task<UserSession?, Never>?

    private static let installIdKey = "yaba_trusted_installation_id"
    private static let deviceIdKey = "yaba_trusted_device_id"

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

    /// Returns a valid access token, refreshing silently if expired, empty, or within 60 seconds of expiry.
    public func validAccessToken() async -> String? {
        guard let session = currentSession() else {
            return nil
        }
        if !session.accessToken.isEmpty && !session.isExpiringSoon(leewaySeconds: 60) {
            return session.accessToken
        }
        guard let refreshed = await refreshSessionIfNeeded() else {
            return session.accessToken.isEmpty ? nil : session.accessToken
        }
        return refreshed.accessToken
    }

    /// Forces a single coalesced `/auth/v1/token?grant_type=refresh_token` call with `502..504`/network retry
    /// and explicit revocation / `404 USER_NOT_FOUND` handling (`vc23`).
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

            let meta = await Self.trustedDeviceMetadata(config: config)
            var request = URLRequest(url: refreshURL)
            request.httpMethod = "POST"
            request.setValue(config.publishableKey, forHTTPHeaderField: "apikey")
            request.setValue("Bearer \(config.publishableKey)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            Self.applyStandardHeaders(to: &request, config: config, meta: meta, includeTrustedDevice: true)

            let body: [String: Any] = [
                "refresh_token": refreshToken,
                "installation_id": meta.installationId,
                "device_id": meta.deviceId,
                "app_type": config.appTarget.rawValue,
                "device_model": meta.deviceModel,
                "os_version": meta.osVersion,
                "app_version": meta.appVersion
            ]
            request.httpBody = try? JSONSerialization.data(withJSONObject: body)

            for attempt in 0..<2 {
                do {
                    let (data, response) = try await urlSession.data(for: request)
                    guard let http = response as? HTTPURLResponse else {
                        return nil
                    }
                    if [502, 503, 504].contains(http.statusCode), attempt == 0 {
                        try? await Task.sleep(nanoseconds: 400_000_000)
                        continue
                    }
                    let rawBody = String(data: data, encoding: .utf8) ?? ""
                    if Self.shouldClearSessionOnAuthFailure(statusCode: http.statusCode, rawBody: rawBody) {
                        try? clearSession()
                        return nil
                    }
                    if (400..<500).contains(http.statusCode) {
                        return nil
                    }
                    guard (200..<300).contains(http.statusCode),
                          let payload = try? JSONDecoder().decode(AuthTokenResponse.self, from: data),
                          !payload.accessToken.isEmpty else {
                        return nil
                    }

                    let resolvedUserId = (payload.user?.id.isEmpty == false ? payload.user?.id : nil) ?? session.userId
                    let updated = UserSession(
                        userId: resolvedUserId,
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
                    if attempt == 0 {
                        try? await Task.sleep(nanoseconds: 350_000_000)
                        continue
                    }
                    return nil
                }
            }
            return nil
        }

        activeRefreshTask = task
        return await task.value
    }

    public static func shouldClearSessionOnAuthFailure(statusCode: Int, rawBody: String) -> Bool {
        let lower = rawBody.lowercased()
        if statusCode == 404 && (lower.contains("user_not_found") || lower.contains("account_deleted")) {
            return true
        }
        let revocationMarkers = [
            "invalid_grant",
            "invalid_or_expired_refresh_token",
            "refresh_token_revoked",
            "refresh_token_not_found",
            "refresh_token_already_used",
            "refresh_token_required",
            "user_not_found",
            "session_not_found",
            "bad_jwt"
        ]
        if (statusCode == 400 || statusCode == 401 || statusCode == 403 || statusCode == 404)
            && revocationMarkers.contains(where: { lower.contains($0) }) {
            return true
        }
        return false
    }

    /// Applies standard YABA headers (`apikey`, `Authorization`, `Content-Type`, app type, version code & device metadata).
    public func authorize(
        _ request: inout URLRequest,
        requireUserToken: Bool,
        includeTrustedDevice: Bool = false
    ) async throws {
        request.setValue(config.publishableKey, forHTTPHeaderField: "apikey")
        if request.value(forHTTPHeaderField: "Content-Type") == nil {
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let meta = await Self.trustedDeviceMetadata(config: config)
        Self.applyStandardHeaders(to: &request, config: config, meta: meta, includeTrustedDevice: includeTrustedDevice)

        if requireUserToken {
            guard let token = await validAccessToken(), !token.isEmpty else {
                throw ApiError.invalidSession
            }
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        } else {
            let token = await validAccessToken()
            let bearer = (token?.isEmpty == false ? token : nil) ?? config.publishableKey
            request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        }
    }

    public struct TrustedDeviceMetadata: Sendable {
        public let installationId: String
        public let deviceId: String
        public let deviceModel: String
        public let osVersion: String
        public let appVersion: String
    }

    @MainActor
    private static func readUIDeviceFields() -> (idfv: String?, model: String, osVersion: String) {
        #if canImport(UIKit)
        let dev = UIDevice.current
        return (dev.identifierForVendor?.uuidString, dev.model, "iOS \(dev.systemVersion)")
        #else
        return (nil, "Apple", ProcessInfo.processInfo.operatingSystemVersionString)
        #endif
    }

    public static func trustedDeviceMetadata(config: YabaConfig) async -> TrustedDeviceMetadata {
        let defaults = UserDefaults.standard
        let uiFields = await readUIDeviceFields()

        let installId: String
        if let existing = defaults.string(forKey: installIdKey), !existing.isEmpty {
            installId = existing
        } else {
            let generated = UUID().uuidString
            defaults.set(generated, forKey: installIdKey)
            installId = generated
        }

        let deviceId: String
        if let idfv = uiFields.idfv, !idfv.isEmpty {
            deviceId = idfv
        } else if let existing = defaults.string(forKey: deviceIdKey), !existing.isEmpty {
            deviceId = existing
        } else {
            let generated = UUID().uuidString
            defaults.set(generated, forKey: deviceIdKey)
            deviceId = generated
        }

        let appVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
            ?? "1.3.19"

        return TrustedDeviceMetadata(
            installationId: installId,
            deviceId: deviceId,
            deviceModel: uiFields.model,
            osVersion: uiFields.osVersion,
            appVersion: appVersion
        )
    }

    private static func applyStandardHeaders(
        to request: inout URLRequest,
        config: YabaConfig,
        meta: TrustedDeviceMetadata,
        includeTrustedDevice: Bool
    ) {
        request.setValue("ios", forHTTPHeaderField: "X-Yaba-App-Platform")
        request.setValue(config.appTarget.rawValue, forHTTPHeaderField: "X-Yaba-App-Type")
        request.setValue(String(config.versionCode), forHTTPHeaderField: "X-Yaba-Version-Code")
        if includeTrustedDevice {
            request.setValue(meta.installationId, forHTTPHeaderField: "X-Yaba-Installation-Id")
            request.setValue(meta.deviceId, forHTTPHeaderField: "X-Yaba-Device-Id")
            request.setValue(meta.deviceModel, forHTTPHeaderField: "X-Yaba-Device-Model")
            request.setValue(meta.osVersion, forHTTPHeaderField: "X-Yaba-Os-Version")
            request.setValue(meta.appVersion, forHTTPHeaderField: "X-Yaba-App-Version")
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
