import Foundation

// MARK: - Phone Ban & Account Status (`check_phone_ban_status`, `get_my_account_status`)

public struct CheckPhoneBanRequest: Codable, Sendable {
    public let phone: String

    enum CodingKeys: String, CodingKey {
        case phone = "p_phone"
    }

    public init(phone: String) {
        self.phone = phone
    }
}

public struct PhoneBanStatus: Codable, Sendable, Equatable {
    public let isBanned: Bool
    public let phoneE164: String?
    public let reasonAr: String?
    public let accountStatus: String?
    public let remainingGraceDays: Int?
    public let deletionScheduledFor: String?

    public var banReasonAr: String? { reasonAr }

    enum CodingKeys: String, CodingKey {
        case isBanned = "is_banned"
        case phoneE164 = "phone_e164"
        case reasonAr = "reason_ar"
        case banReasonAr = "ban_reason_ar"
        case accountStatus = "account_status"
        case remainingGraceDays = "remaining_grace_days"
        case deletionScheduledFor = "deletion_scheduled_for"
    }

    public init(
        isBanned: Bool = false,
        phoneE164: String? = nil,
        reasonAr: String? = nil,
        accountStatus: String? = nil,
        remainingGraceDays: Int? = nil,
        deletionScheduledFor: String? = nil
    ) {
        self.isBanned = isBanned
        self.phoneE164 = phoneE164
        self.reasonAr = reasonAr
        self.accountStatus = accountStatus
        self.remainingGraceDays = remainingGraceDays
        self.deletionScheduledFor = deletionScheduledFor
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let status = c.decodeNonBlankStringIfPresent(forKey: .accountStatus)
        let rawBanned = c.decodeFlexibleBoolIfPresent(forKey: .isBanned) ?? false
        self.isBanned = rawBanned || (status?.caseInsensitiveCompare("suspended") == .orderedSame)
        self.phoneE164 = c.decodeNonBlankStringIfPresent(forKey: .phoneE164)
        self.reasonAr = c.decodeNonBlankStringIfPresent(forKey: .reasonAr)
            ?? c.decodeNonBlankStringIfPresent(forKey: .banReasonAr)
        self.accountStatus = status
        self.remainingGraceDays = c.decodeFlexibleIntIfPresent(forKey: .remainingGraceDays)
        self.deletionScheduledFor = c.decodeNonBlankStringIfPresent(forKey: .deletionScheduledFor)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(isBanned, forKey: .isBanned)
        try c.encodeIfPresent(phoneE164, forKey: .phoneE164)
        try c.encodeIfPresent(reasonAr, forKey: .reasonAr)
        try c.encodeIfPresent(accountStatus, forKey: .accountStatus)
        try c.encodeIfPresent(remainingGraceDays, forKey: .remainingGraceDays)
        try c.encodeIfPresent(deletionScheduledFor, forKey: .deletionScheduledFor)
    }
}

// MARK: - Service & Maintenance Status (`taxi_rider_service_status`, `get_app_maintenance_status`)

public struct RiderServiceStatus: Codable, Sendable, Equatable {
    public let pricingEnabled: Bool
    public let paymentMethod: String?

    enum CodingKeys: String, CodingKey {
        case pricingEnabled = "pricing_enabled"
        case paymentMethod = "payment_method"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.pricingEnabled = c.decodeFlexibleBoolIfPresent(forKey: .pricingEnabled) ?? true
        self.paymentMethod = c.decodeNonBlankStringIfPresent(forKey: .paymentMethod)
    }
}

public struct AppMaintenanceRequest: Codable, Sendable {
    public let appType: String
    public let versionCode: Int

    enum CodingKeys: String, CodingKey {
        case appType = "p_app_type"
        case versionCode = "p_version_code"
    }

    public init(appType: YabaAppTarget, versionCode: Int) {
        self.appType = appType.rawValue
        self.versionCode = versionCode
    }
}

public struct AppMaintenanceStatus: Codable, Sendable, Equatable {
    public let appType: String
    public let isActive: Bool
    public let maintenanceId: String?
    public let endsAtIso: String?
    public let baghdadEndTimeAr: String?
    public let remainingSeconds: Int
    public let messageAr: String
    public let messageEn: String
    public let minSupportedVersionCode: Int
    public let updateRequired: Bool
    public let updateUrl: String?
    public let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case appType = "app_type"
        case isActive = "is_active"
        case maintenanceId = "maintenance_id"
        case endsAtIso = "ends_at"
        case baghdadEndTimeAr = "baghdad_end_time_ar"
        case remainingSeconds = "remaining_seconds"
        case messageAr = "message_ar"
        case messageEn = "message_en"
        case minSupportedVersionCode = "min_supported_version_code"
        case updateRequired = "update_required"
        case updateUrl = "update_url"
        case updatedAt = "updated_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.appType = c.decodeNonBlankStringIfPresent(forKey: .appType) ?? "passenger"
        self.isActive = c.decodeFlexibleBoolIfPresent(forKey: .isActive) ?? false
        self.maintenanceId = c.decodeNonBlankStringIfPresent(forKey: .maintenanceId)
        self.endsAtIso = c.decodeNonBlankStringIfPresent(forKey: .endsAtIso)
        self.baghdadEndTimeAr = c.decodeNonBlankStringIfPresent(forKey: .baghdadEndTimeAr)
        self.remainingSeconds = max(0, c.decodeFlexibleIntIfPresent(forKey: .remainingSeconds) ?? 0)
        self.messageAr = c.decodeNonBlankStringIfPresent(forKey: .messageAr) ?? ""
        self.messageEn = c.decodeNonBlankStringIfPresent(forKey: .messageEn) ?? ""
        self.minSupportedVersionCode = max(1, c.decodeFlexibleIntIfPresent(forKey: .minSupportedVersionCode) ?? 1)
        self.updateRequired = c.decodeFlexibleBoolIfPresent(forKey: .updateRequired) ?? false
        self.updateUrl = c.decodeNonBlankStringIfPresent(forKey: .updateUrl)
        self.updatedAt = c.decodeNonBlankStringIfPresent(forKey: .updatedAt)
    }
}

// MARK: - Account Deletion & Settings

public struct AccountDeletionRequest: Codable, Sendable {
    public let reason: String

    enum CodingKeys: String, CodingKey {
        case reason = "p_reason"
    }

    public init(reason: String = "user_requested") {
        let trimmed = String(reason.trimmingCharacters(in: .whitespacesAndNewlines).prefix(240))
        self.reason = trimmed.isEmpty ? "user_requested" : trimmed
    }
}

public struct AppSettingRow: Codable, Sendable {
    public let value: Bool?

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.value = c.decodeFlexibleBoolIfPresent(forKey: .value)
    }
}

// MARK: - Passenger Enforcement (`taxi-trips`: `enforcement_status` / `submit_enforcement_appeal`)

public struct EnforcementAppealRequest: Codable, Sendable {
    public let action: String
    public let role: String
    public let restrictionId: String
    public let tripId: String?
    public let reasonText: String

    enum CodingKeys: String, CodingKey {
        case action, role
        case restrictionId = "restriction_id"
        case tripId = "trip_id"
        case reasonText = "reason_text"
    }

    public init(restrictionId: String, tripId: String?, reasonText: String) {
        self.action = YabaEndpoints.Trips.Action.submitEnforcementAppeal.rawValue
        self.role = "passenger"
        self.restrictionId = restrictionId
        self.tripId = tripId
        self.reasonText = String(reasonText.trimmingCharacters(in: .whitespacesAndNewlines).prefix(1000))
    }
}

public struct EnforcementAppealResponse: Codable, Sendable {
    public let ok: Bool
    public let appealId: String?
    public let ticketId: String?

    enum CodingKeys: String, CodingKey {
        case ok
        case appealId = "appeal_id"
        case ticketId = "ticket_id"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? true
        self.appealId = c.decodeNonBlankStringIfPresent(forKey: .appealId)
        self.ticketId = c.decodeNonBlankStringIfPresent(forKey: .ticketId)
    }
}


public struct CancellationReasonOption: Codable, Sendable, Equatable, Identifiable {
    public var id: String { code }
    public let code: String
    public let labelAr: String
    public let labelEn: String
    public let exempt: Bool
    public let requiresNote: Bool

    enum CodingKeys: String, CodingKey {
        case code
        case labelAr = "label_ar"
        case labelEn = "label_en"
        case exempt
        case requiresNote = "requires_note"
    }

    public init(code: String, labelAr: String, labelEn: String, exempt: Bool = false, requiresNote: Bool = false) {
        self.code = code
        self.labelAr = labelAr
        self.labelEn = labelEn
        self.exempt = exempt
        self.requiresNote = requiresNote
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let codeVal = c.decodeNonBlankStringIfPresent(forKey: .code) ?? "other"
        let preset = Self.defaultOption(forCode: codeVal)
        let rawAr = c.decodeNonBlankStringIfPresent(forKey: .labelAr)
        let rawEn = c.decodeNonBlankStringIfPresent(forKey: .labelEn)
        let humanized = codeVal.replacingOccurrences(of: "_", with: " ").capitalized

        self.code = codeVal
        self.labelAr = Self.isRawCodeLabel(rawAr, code: codeVal) ? (preset?.labelAr ?? humanized) : (rawAr ?? humanized)
        self.labelEn = Self.isRawCodeLabel(rawEn, code: codeVal) ? (preset?.labelEn ?? humanized) : (rawEn ?? humanized)
        self.exempt = c.decodeFlexibleBoolIfPresent(forKey: .exempt) ?? preset?.exempt ?? false
        self.requiresNote = c.decodeFlexibleBoolIfPresent(forKey: .requiresNote) ?? preset?.requiresNote ?? (codeVal.lowercased() == "other")
    }

    public func localizedLabel(for language: YabaAppLanguage) -> String {
        let preset = Self.defaultOption(forCode: code)
        let humanized = code.replacingOccurrences(of: "_", with: " ").capitalized
        let resolvedAr = Self.isRawCodeLabel(labelAr, code: code) ? (preset?.labelAr ?? humanized) : labelAr
        let resolvedEn = Self.isRawCodeLabel(labelEn, code: code) ? (preset?.labelEn ?? humanized) : labelEn
        return language.tr(resolvedAr, resolvedEn)
    }

    private static func defaultOption(forCode code: String) -> CancellationReasonOption? {
        let normalized = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return passengerDefaults.first { $0.code == normalized }
    }

    private static func isRawCodeLabel(_ value: String?, code: String) -> Bool {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return true
        }
        if trimmed.caseInsensitiveCompare(code.trimmingCharacters(in: .whitespacesAndNewlines)) == .orderedSame {
            return true
        }
        return trimmed.contains("_") && !trimmed.contains(" ")
    }

    /// Exact fallback presets matching Android `PassengerEnforcementCatalog.defaultCancelReasons`.
    public static let passengerDefaults: [CancellationReasonOption] = [
        CancellationReasonOption(code: "changed_mind", labelAr: "غيّرت رأيي / لم أعد بحاجة للرحلة", labelEn: "Changed my mind"),
        CancellationReasonOption(code: "wrong_location", labelAr: "أدخلت الموقع بالخطأ", labelEn: "Entered wrong location"),
        CancellationReasonOption(code: "captain_delayed", labelAr: "تأخر الكابتن بالوصول", labelEn: "Captain delayed", exempt: true),
        CancellationReasonOption(code: "captain_asked_to_cancel", labelAr: "الكابتن طلب الإلغاء", labelEn: "Captain asked to cancel", exempt: true),
        CancellationReasonOption(code: "identity_mismatch", labelAr: "عدم تطابق السيارة أو الكابتن", labelEn: "Vehicle/captain mismatch", exempt: true),
        CancellationReasonOption(code: "technical_issue", labelAr: "مشكلة تقنية في التطبيق", labelEn: "Technical issue", exempt: true),
        CancellationReasonOption(code: "other", labelAr: "سبب آخر (اكتب السبب)", labelEn: "Other reason", requiresNote: true)
    ]
}

public struct PassengerRestrictionInfo: Codable, Sendable, Equatable {
    public let id: String
    public let status: String
    public let remainingSeconds: Int
    public let reasonAr: String?
    public let appealStatus: String?

    enum CodingKeys: String, CodingKey {
        case id, status
        case remainingSeconds = "remaining_seconds"
        case reasonAr = "reason_ar"
        case appealStatus = "appeal_status"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? ""
        self.status = c.decodeNonBlankStringIfPresent(forKey: .status) ?? "active"
        self.remainingSeconds = max(0, c.decodeFlexibleIntIfPresent(forKey: .remainingSeconds) ?? 0)
        self.reasonAr = c.decodeNonBlankStringIfPresent(forKey: .reasonAr)
        self.appealStatus = c.decodeNonBlankStringIfPresent(forKey: .appealStatus)
    }
}

public struct EnforcementPolicyConfig: Codable, Sendable, Equatable {
    public let gracePeriodSeconds: Int
    public let allowedReasons: [CancellationReasonOption]

    enum CodingKeys: String, CodingKey {
        case gracePeriodSeconds = "grace_period_seconds"
        case allowedReasons = "allowed_reasons"
    }

    public init(gracePeriodSeconds: Int = 30, allowedReasons: [CancellationReasonOption] = CancellationReasonOption.passengerDefaults) {
        self.gracePeriodSeconds = gracePeriodSeconds
        self.allowedReasons = allowedReasons.isEmpty ? CancellationReasonOption.passengerDefaults : allowedReasons
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.gracePeriodSeconds = max(0, c.decodeFlexibleIntIfPresent(forKey: .gracePeriodSeconds) ?? 30)
        let reasons = (try? c.decodeIfPresent([CancellationReasonOption].self, forKey: .allowedReasons)) ?? []
        self.allowedReasons = reasons.isEmpty ? CancellationReasonOption.passengerDefaults : reasons
    }
}

public struct EnforcementStatusSnapshot: Codable, Sendable, Equatable {
    public let restricted: Bool
    public let restriction: PassengerRestrictionInfo?
    public let policy: EnforcementPolicyConfig

    enum CodingKeys: String, CodingKey {
        case restricted, restriction, policy
    }

    public init(restricted: Bool = false, restriction: PassengerRestrictionInfo? = nil, policy: EnforcementPolicyConfig = EnforcementPolicyConfig()) {
        self.restricted = restricted
        self.restriction = restriction
        self.policy = policy
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let r = try? c.decodeIfPresent(PassengerRestrictionInfo.self, forKey: .restriction)
        let flag = c.decodeFlexibleBoolIfPresent(forKey: .restricted)
            ?? (r != nil && r?.status == "active" && (r?.remainingSeconds ?? 0) > 0)
        self.restricted = flag
        self.restriction = flag ? r : nil
        self.policy = (try? c.decodeIfPresent(EnforcementPolicyConfig.self, forKey: .policy)) ?? EnforcementPolicyConfig()
    }
}

public struct ControlledCancelResult: Codable, Sendable, Equatable {
    public let outcomeCode: String?
    public let withinGracePeriod: Bool
    public let exemptReason: Bool
    public let penaltyApplied: Bool
    public let restriction: PassengerRestrictionInfo?

    enum CodingKeys: String, CodingKey {
        case outcomeCode = "outcome_code"
        case withinGracePeriod = "within_grace_period"
        case exemptReason = "exempt_reason"
        case penaltyApplied = "penalty_applied"
        case restriction
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.outcomeCode = c.decodeNonBlankStringIfPresent(forKey: .outcomeCode)
        self.withinGracePeriod = c.decodeFlexibleBoolIfPresent(forKey: .withinGracePeriod) ?? false
        self.exemptReason = c.decodeFlexibleBoolIfPresent(forKey: .exemptReason) ?? false
        self.penaltyApplied = c.decodeFlexibleBoolIfPresent(forKey: .penaltyApplied) ?? false
        self.restriction = try? c.decodeIfPresent(PassengerRestrictionInfo.self, forKey: .restriction)
    }
}
