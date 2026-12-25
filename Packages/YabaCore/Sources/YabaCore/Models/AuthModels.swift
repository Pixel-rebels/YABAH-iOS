import Foundation

// MARK: - Auth Capabilities & Verification Status

public struct AuthSettingsResponse: Codable, Sendable {
    public let external: ExternalProviders?
    public let phoneEnabled: Bool?

    public struct ExternalProviders: Codable, Sendable {
        public let phone: Bool?
        public let email: Bool?
        public let anonymousUsers: Bool?

        enum CodingKeys: String, CodingKey {
            case phone, email
            case anonymousUsers = "anonymous_users"
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.phone = c.decodeFlexibleBoolIfPresent(forKey: .phone)
            self.email = c.decodeFlexibleBoolIfPresent(forKey: .email)
            self.anonymousUsers = c.decodeFlexibleBoolIfPresent(forKey: .anonymousUsers)
        }
    }

    enum CodingKeys: String, CodingKey {
        case external
        case phoneEnabled = "phone_enabled"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.external = try? c.decodeIfPresent(ExternalProviders.self, forKey: .external)
        self.phoneEnabled = c.decodeFlexibleBoolIfPresent(forKey: .phoneEnabled)
    }
}

public struct AuthCapabilities: Codable, Sendable, Equatable {
    public let phoneOtpEnabled: Bool
    public let emailPasswordEnabled: Bool
    public let quickPhoneSignupEnabled: Bool

    public init(
        phoneOtpEnabled: Bool,
        emailPasswordEnabled: Bool,
        quickPhoneSignupEnabled: Bool
    ) {
        self.phoneOtpEnabled = phoneOtpEnabled
        self.emailPasswordEnabled = emailPasswordEnabled
        self.quickPhoneSignupEnabled = quickPhoneSignupEnabled
    }
}

/// Response of `POST /rest/v1/rpc/my_phone_verification_status`.
public struct PhoneVerificationStatus: Codable, Sendable, Equatable {
    public let phoneE164: String?
    public let phoneVerified: Bool
    public let isAnonymous: Bool
    public let hasOpenConflict: Bool
    public let requireVerifiedPhone: Bool
    public let phoneOtpEnabled: Bool

    enum CodingKeys: String, CodingKey {
        case phoneE164 = "phone_e164"
        case phoneVerified = "phone_verified"
        case isAnonymous = "is_anonymous"
        case hasOpenConflict = "has_open_conflict"
        case requireVerifiedPhone = "require_verified_phone"
        case phoneOtpEnabled = "phone_otp_enabled"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.phoneE164 = c.decodeNonBlankStringIfPresent(forKey: .phoneE164)
        self.phoneVerified = c.decodeFlexibleBoolIfPresent(forKey: .phoneVerified) ?? false
        self.isAnonymous = c.decodeFlexibleBoolIfPresent(forKey: .isAnonymous) ?? false
        self.hasOpenConflict = c.decodeFlexibleBoolIfPresent(forKey: .hasOpenConflict) ?? false
        self.requireVerifiedPhone = c.decodeFlexibleBoolIfPresent(forKey: .requireVerifiedPhone) ?? false
        self.phoneOtpEnabled = c.decodeFlexibleBoolIfPresent(forKey: .phoneOtpEnabled) ?? false
    }
}

// MARK: - Pre-Auth Phone Status Check (No PII / No Data Leakage)

public enum PhoneNextStep: String, Codable, Sendable, Equatable {
    case login
    case signup
}

public struct CheckPhoneRequest: Encodable, Sendable {
    public let phone: String
    public let appType: String

    enum CodingKeys: String, CodingKey {
        case phone
        case appType = "app_type"
    }

    public init(phone: String, appType: String) {
        self.phone = phone
        self.appType = appType
    }
}

/// Strict pre-OTP check response: exposes ONLY `exists` and `nextStep` without leaking PII or ban details.
public struct PhoneCheckStatus: Decodable, Sendable, Equatable {
    public let exists: Bool
    public let nextStep: PhoneNextStep
    public let captainExists: Bool?
    public let usedEndpointFallback: Bool

    public var isNewCaptainForCaptainApp: Bool {
        !exists || nextStep == .signup || captainExists == false
    }

    enum CodingKeys: String, CodingKey {
        case exists
        case nextStep = "next_step"
        case captainExists = "captain_exists"
    }

    public init(exists: Bool, nextStep: PhoneNextStep? = nil, captainExists: Bool? = nil, usedEndpointFallback: Bool = false) {
        self.exists = exists
        self.nextStep = nextStep ?? (exists ? .login : .signup)
        self.captainExists = captainExists
        self.usedEndpointFallback = usedEndpointFallback
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let parsedExists = c.decodeFlexibleBoolIfPresent(forKey: .exists)
        let parsedCaptainExists = c.decodeFlexibleBoolIfPresent(forKey: .captainExists)
        let rawNext = c.decodeNonBlankStringIfPresent(forKey: .nextStep)?.lowercased()
        let parsedNext: PhoneNextStep?
        switch rawNext {
        case "login": parsedNext = .login
        case "signup", "register": parsedNext = .signup
        default: parsedNext = nil
        }

        if let parsedExists {
            self.exists = parsedExists
            self.nextStep = parsedNext ?? (parsedExists ? .login : .signup)
            self.captainExists = parsedCaptainExists
            self.usedEndpointFallback = false
        } else if let parsedNext {
            self.exists = (parsedNext == .login)
            self.nextStep = parsedNext
            self.captainExists = parsedCaptainExists
            self.usedEndpointFallback = false
        } else {
            throw DecodingError.dataCorruptedError(
                forKey: .exists,
                in: c,
                debugDescription: "Missing boolean exists or next_step in PhoneCheckStatus response."
            )
        }
    }
}

// MARK: - Auth Request Payloads

public struct OtpRequest: Codable, Sendable {
    public let phone: String
    public let channel: String
    public let createUser: Bool

    enum CodingKeys: String, CodingKey {
        case phone, channel
        case createUser = "create_user"
    }

    public init(phone: String, channel: String = "sms", createUser: Bool = true) {
        self.phone = phone
        self.channel = channel
        self.createUser = createUser
    }
}

public struct VerifyOtpRequest: Codable, Sendable {
    public let phone: String
    public let token: String
    public let type: String

    public init(phone: String, token: String, type: String = "sms") {
        self.phone = phone
        self.token = token
        self.type = type
    }
}

public struct DevAuthRequest: Codable, Sendable {
    public let phone: String
    public let fullName: String
    public let installationId: String?
    public let deviceId: String?
    public let appType: String?
    public let platform: String?
    public let deviceModel: String?
    public let osVersion: String?
    public let appVersion: String?

    enum CodingKeys: String, CodingKey {
        case phone
        case fullName = "full_name"
        case installationId = "installation_id"
        case deviceId = "device_id"
        case appType = "app_type"
        case platform
        case deviceModel = "device_model"
        case osVersion = "os_version"
        case appVersion = "app_version"
    }

    public init(
        phone: String,
        fullName: String,
        installationId: String? = nil,
        deviceId: String? = nil,
        appType: String? = nil,
        platform: String? = "ios",
        deviceModel: String? = nil,
        osVersion: String? = nil,
        appVersion: String? = nil
    ) {
        self.phone = phone
        self.fullName = fullName
        self.installationId = installationId
        self.deviceId = deviceId
        self.appType = appType
        self.platform = platform
        self.deviceModel = deviceModel
        self.osVersion = osVersion
        self.appVersion = appVersion
    }
}

public struct EmailPasswordSignInRequest: Codable, Sendable {
    public let email: String
    public let password: String

    public init(email: String, password: String) {
        self.email = email
        self.password = password
    }
}

public struct PhoneLinkRequest: Codable, Sendable {
    public let phone: String

    public init(phone: String) {
        self.phone = phone
    }
}

public struct ProfileNameUpdateRequest: Codable, Sendable {
    public let fullName: String

    enum CodingKeys: String, CodingKey {
        case fullName = "full_name"
    }

    public init(fullName: String) {
        self.fullName = fullName
    }
}

// MARK: - Auth & Profile Responses

public struct AuthSessionResponse: Decodable, Sendable {
    public let accessToken: String
    public let refreshToken: String?
    public let expiresIn: TimeInterval?
    public let expiresAt: TimeInterval?
    public let user: AuthUserRecord?

    public struct AuthUserRecord: Decodable, Sendable {
        public let id: String
        public let phone: String?
        public let userMetadata: UserMetadata?

        public struct UserMetadata: Decodable, Sendable {
            public let fullName: String?

            enum CodingKeys: String, CodingKey {
                case fullName = "full_name"
            }

            public init(from decoder: Decoder) throws {
                let c = try decoder.container(keyedBy: CodingKeys.self)
                self.fullName = c.decodeNonBlankStringIfPresent(forKey: .fullName)
            }
        }

        enum CodingKeys: String, CodingKey {
            case id, phone
            case userMetadata = "user_metadata"
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? ""
            self.phone = c.decodeNonBlankStringIfPresent(forKey: .phone)
            self.userMetadata = try? c.decodeIfPresent(UserMetadata.self, forKey: .userMetadata)
        }
    }

    public struct SessionEnvelope: Decodable, Sendable {
        public let accessToken: String?
        public let refreshToken: String?
        public let expiresIn: TimeInterval?
        public let expiresAt: TimeInterval?

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case refreshToken = "refresh_token"
            case expiresIn = "expires_in"
            case expiresAt = "expires_at"
        }

        public init(from decoder: Decoder) throws {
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

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let nested = try? c.decodeIfPresent(SessionEnvelope.self, forKey: .session)
        self.accessToken = c.decodeNonBlankStringIfPresent(forKey: .accessToken)
            ?? nested?.accessToken
            ?? ""
        self.refreshToken = c.decodeNonBlankStringIfPresent(forKey: .refreshToken)
            ?? nested?.refreshToken
        self.expiresIn = c.decodeFlexibleDoubleIfPresent(forKey: .expiresIn)
            ?? nested?.expiresIn
        self.expiresAt = c.decodeFlexibleDoubleIfPresent(forKey: .expiresAt)
            ?? nested?.expiresAt
        self.user = try? c.decodeIfPresent(AuthUserRecord.self, forKey: .user)
    }

    public var resolvedExpiresAtEpochSeconds: TimeInterval {
        if let expiresAt, expiresAt > 0 {
            return expiresAt
        }
        return Date().timeIntervalSince1970 + (expiresIn ?? 3600)
    }
}

public struct ProfileRow: Codable, Sendable {
    public let fullName: String?
    public let accountStatus: String?
    public let banReasonAr: String?
    public let deletionRequestedAt: String?
    public let deletionScheduledFor: String?

    enum CodingKeys: String, CodingKey {
        case fullName = "full_name"
        case accountStatus = "account_status"
        case banReasonAr = "ban_reason_ar"
        case deletionRequestedAt = "deletion_requested_at"
        case deletionScheduledFor = "deletion_scheduled_for"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.fullName = c.decodeNonBlankStringIfPresent(forKey: .fullName)
        self.accountStatus = c.decodeNonBlankStringIfPresent(forKey: .accountStatus)
        self.banReasonAr = c.decodeNonBlankStringIfPresent(forKey: .banReasonAr)
        self.deletionRequestedAt = c.decodeNonBlankStringIfPresent(forKey: .deletionRequestedAt)
        self.deletionScheduledFor = c.decodeNonBlankStringIfPresent(forKey: .deletionScheduledFor)
    }
}

public struct UserRoleRow: Codable, Sendable {
    public let role: String?

    enum CodingKeys: String, CodingKey {
        case role
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.role = c.decodeNonBlankStringIfPresent(forKey: .role)
    }
}
