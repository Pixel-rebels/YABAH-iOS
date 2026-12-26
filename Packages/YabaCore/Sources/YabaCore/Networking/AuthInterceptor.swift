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
    private var hasLoadedInitialSession = false
    private var activeRefreshTask: Task<UserSession?, Never>?
    private var sessionGeneration: UInt64 = 0

    private static let installIdKey = "yaba_trusted_installation_id"
    private static let deviceIdKey = "yaba_trusted_device_id"
    private static let keychainInstallAccount = "yaba.trusted.installation_id"
    private static let keychainDeviceAccount = "yaba.trusted.device_id"
    private static let metadataKeychain = KeychainManager()

    private final class TrustedMetadataCache: @unchecked Sendable {
        let lock = NSLock()
        var cachedByKey: [String: TrustedDeviceMetadata] = [:]
    }
    private static let metadataCache = TrustedMetadataCache()

    public init(
        config: YabaConfig,
        keychain: KeychainManager = KeychainManager(),
        urlSession: URLSession = .shared
    ) {
        self.config = config
        self.keychain = keychain
        self.urlSession = urlSession
    }

    public func currentSession() -> UserSession? {
        if hasLoadedInitialSession {
            return cachedSession
        }
        hasLoadedInitialSession = true
        let loaded = try? keychain.loadSession()
        cachedSession = loaded
        return loaded
    }

    public func saveSession(_ session: UserSession) throws {
        sessionGeneration &+= 1
        try keychain.saveSession(session)
        cachedSession = session
        hasLoadedInitialSession = true
    }

    public func clearSession() throws {
        sessionGeneration &+= 1
        activeRefreshTask?.cancel()
        activeRefreshTask = nil
        try keychain.clearSession()
        cachedSession = nil
        hasLoadedInitialSession = true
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

        let generation = sessionGeneration
        let task = Task<UserSession?, Never> {
            defer { activeRefreshTask = nil }
            guard !Task.isCancelled,
                  generation == sessionGeneration,
                  let session = currentSession(),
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
                "platform": meta.platform,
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
                    guard !Task.isCancelled, generation == sessionGeneration else {
                        return nil
                    }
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
        includeTrustedDevice: Bool = true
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
        public let platform: String
        public let deviceModel: String
        public let osVersion: String
        public let appVersion: String
    }

    private static func readAppleHardwareMachine() -> String {
        if let simModel = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"],
           !simModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return simModel.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var systemInfo = utsname()
        uname(&systemInfo)
        let mirror = Mirror(reflecting: systemInfo.machine)
        let identifier = mirror.children.reduce(into: "") { acc, element in
            guard let value = element.value as? Int8, value != 0 else { return }
            acc.append(Character(UnicodeScalar(UInt8(value))))
        }
        return identifier.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func readableAppleDeviceModel(machine: String, fallbackModel: String) -> String {
        let known: [String: String] = [
            "iPhone12,1": "Apple iPhone 11",
            "iPhone12,3": "Apple iPhone 11 Pro",
            "iPhone12,5": "Apple iPhone 11 Pro Max",
            "iPhone12,8": "Apple iPhone SE (2nd gen)",
            "iPhone13,1": "Apple iPhone 12 mini",
            "iPhone13,2": "Apple iPhone 12",
            "iPhone13,3": "Apple iPhone 12 Pro",
            "iPhone13,4": "Apple iPhone 12 Pro Max",
            "iPhone14,2": "Apple iPhone 13 Pro",
            "iPhone14,3": "Apple iPhone 13 Pro Max",
            "iPhone14,4": "Apple iPhone 13 mini",
            "iPhone14,5": "Apple iPhone 13",
            "iPhone14,6": "Apple iPhone SE (3rd gen)",
            "iPhone14,7": "Apple iPhone 14",
            "iPhone14,8": "Apple iPhone 14 Plus",
            "iPhone15,2": "Apple iPhone 14 Pro",
            "iPhone15,3": "Apple iPhone 14 Pro Max",
            "iPhone15,4": "Apple iPhone 15",
            "iPhone15,5": "Apple iPhone 15 Plus",
            "iPhone16,1": "Apple iPhone 15 Pro",
            "iPhone16,2": "Apple iPhone 15 Pro Max",
            "iPhone17,1": "Apple iPhone 16 Pro",
            "iPhone17,2": "Apple iPhone 16 Pro Max",
            "iPhone17,3": "Apple iPhone 16",
            "iPhone17,4": "Apple iPhone 16 Plus",
            "iPhone17,5": "Apple iPhone 16e",
            "iPhone18,1": "Apple iPhone 17 Pro",
            "iPhone18,2": "Apple iPhone 17 Pro Max",
            "iPhone18,3": "Apple iPhone 17",
            "iPhone18,4": "Apple iPhone 17 Air"
        ]
        if let mapped = known[machine] {
            return mapped
        }
        if !machine.isEmpty {
            return "Apple \(machine)"
        }
        return fallbackModel.isEmpty ? "Apple iPhone" : "Apple \(fallbackModel)"
    }

    @MainActor
    private static func readUIDeviceFields() -> (idfv: String?, model: String, osVersion: String) {
        let machine = readAppleHardwareMachine()
        #if canImport(UIKit)
        let dev = UIDevice.current
        let modelName = readableAppleDeviceModel(machine: machine, fallbackModel: dev.model)
        return (dev.identifierForVendor?.uuidString, modelName, "iOS \(dev.systemVersion)")
        #else
        let modelName = readableAppleDeviceModel(machine: machine, fallbackModel: "iPhone")
        return (nil, modelName, ProcessInfo.processInfo.operatingSystemVersionString)
        #endif
    }

    private static func normalizedIosStableId(from raw: String) -> String {
        let compact = raw.replacingOccurrences(of: "-", with: "").lowercased()
        let body = String(compact.prefix(20))
        return body.isEmpty ? "ios-\(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(20))" : "ios-\(body)"
    }

    private static func loadOrPersistKeychainId(
        account: String,
        legacyDefaultsKey: String,
        preferredSeed: String? = nil
    ) -> String {
        if let data = try? metadataKeychain.load(account: account),
           let existing = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !existing.isEmpty {
            return existing.hasPrefix("ios-") ? existing : normalizedIosStableId(from: existing)
        }

        let defaults = UserDefaults.standard
        let candidate: String
        if let preferredSeed, !preferredSeed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            candidate = normalizedIosStableId(from: preferredSeed)
        } else if let legacy = defaults.string(forKey: legacyDefaultsKey),
                  !legacy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            candidate = legacy.hasPrefix("ios-") ? legacy : normalizedIosStableId(from: legacy)
        } else {
            candidate = normalizedIosStableId(from: UUID().uuidString)
        }

        if let data = candidate.data(using: .utf8) {
            try? metadataKeychain.save(data: data, account: account)
        }
        return candidate
    }

    public static func trustedDeviceMetadata(config: YabaConfig) async -> TrustedDeviceMetadata {
        let cacheKey = "\(config.appTarget.rawValue):\(config.versionCode)"
        metadataCache.lock.lock()
        if let cached = metadataCache.cachedByKey[cacheKey] {
            metadataCache.lock.unlock()
            return cached
        }
        metadataCache.lock.unlock()

        let uiFields = await readUIDeviceFields()

        let installId = loadOrPersistKeychainId(
            account: keychainInstallAccount,
            legacyDefaultsKey: installIdKey
        )
        let deviceId = loadOrPersistKeychainId(
            account: keychainDeviceAccount,
            legacyDefaultsKey: deviceIdKey,
            preferredSeed: uiFields.idfv
        )

        let shortVersion = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let buildNumber = (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedShort = (shortVersion?.isEmpty == false ? shortVersion : nil) ?? "1.3.19"
        let appVersion: String
        if let buildNumber, !buildNumber.isEmpty {
            appVersion = "\(resolvedShort)+\(buildNumber)"
        } else {
            appVersion = resolvedShort
        }

        let built = TrustedDeviceMetadata(
            installationId: installId,
            deviceId: deviceId,
            platform: "ios",
            deviceModel: uiFields.model,
            osVersion: uiFields.osVersion,
            appVersion: appVersion
        )
        metadataCache.lock.lock()
        metadataCache.cachedByKey[cacheKey] = built
        metadataCache.lock.unlock()
        return built
    }

    private static func applyStandardHeaders(
        to request: inout URLRequest,
        config: YabaConfig,
        meta: TrustedDeviceMetadata,
        includeTrustedDevice: Bool
    ) {
        request.setValue("ios", forHTTPHeaderField: "X-Yaba-App-Platform")
        request.setValue("ios", forHTTPHeaderField: "X-Yaba-Platform")
        request.setValue(config.appTarget.rawValue, forHTTPHeaderField: "X-Yaba-App-Type")
        request.setValue(String(config.versionCode), forHTTPHeaderField: "X-Yaba-Version-Code")
        if includeTrustedDevice {
            request.setValue(meta.installationId, forHTTPHeaderField: "X-Yaba-Installation-Id")
            request.setValue(meta.deviceId, forHTTPHeaderField: "X-Yaba-Device-Id")
            request.setValue(meta.deviceModel, forHTTPHeaderField: "X-Yaba-Device-Model")
            request.setValue(meta.osVersion, forHTTPHeaderField: "X-Yaba-Os-Version")
            request.setValue(meta.appVersion, forHTTPHeaderField: "X-Yaba-App-Version")
            let targetLabel = config.appTarget == .captain ? "YabaCaptain" : "YabaPassenger"
            request.setValue("\(targetLabel)/\(meta.appVersion) (\(meta.deviceModel); \(meta.osVersion))", forHTTPHeaderField: "User-Agent")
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
