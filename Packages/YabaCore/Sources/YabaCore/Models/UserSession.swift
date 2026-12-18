import Foundation

/// Authenticated user session stored securely in Keychain (mirrors Android `AuthenticatedUserSession`).
public struct UserSession: Codable, Sendable, Equatable {
    public let userId: String
    public let accessToken: String
    public let refreshToken: String?
    public let fullName: String
    public let phoneE164: String
    public let isPhoneVerified: Bool
    public let role: String
    public let accountStatus: String
    public let expiresAtEpochSeconds: TimeInterval

    public init(
        userId: String,
        accessToken: String,
        refreshToken: String?,
        fullName: String,
        phoneE164: String,
        isPhoneVerified: Bool,
        role: String = "passenger",
        accountStatus: String = "active",
        expiresAtEpochSeconds: TimeInterval
    ) {
        self.userId = userId
        self.accessToken = accessToken
        self.refreshToken = refreshToken
        self.fullName = fullName
        self.phoneE164 = phoneE164
        self.isPhoneVerified = isPhoneVerified
        self.role = role
        self.accountStatus = accountStatus
        self.expiresAtEpochSeconds = expiresAtEpochSeconds
    }

    public func isExpiringSoon(leewaySeconds: TimeInterval = 60) -> Bool {
        Date().timeIntervalSince1970 >= (expiresAtEpochSeconds - leewaySeconds)
    }
}
