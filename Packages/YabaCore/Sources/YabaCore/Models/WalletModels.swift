import Foundation

// MARK: - Captain Subscription & Payment Models

public struct SubscriptionPlan: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let code: String
    public let nameAr: String
    public let nameEn: String
    public let priceIqd: Int
    public let durationDays: Int
    public let sortOrder: Int
    public let isActive: Bool

    enum CodingKeys: String, CodingKey {
        case id, code
        case nameAr = "name_ar"
        case nameEn = "name_en"
        case priceIqd = "price_iqd"
        case durationDays = "duration_days"
        case sortOrder = "sort_order"
        case isActive = "is_active"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? ""
        let rawCode = c.decodeNonBlankStringIfPresent(forKey: .code) ?? ""
        self.code = rawCode
        self.nameAr = c.decodeNonBlankStringIfPresent(forKey: .nameAr) ?? rawCode
        self.nameEn = c.decodeNonBlankStringIfPresent(forKey: .nameEn) ?? rawCode
        self.priceIqd = c.decodeFlexibleIntIfPresent(forKey: .priceIqd) ?? 0
        self.durationDays = c.decodeFlexibleIntIfPresent(forKey: .durationDays) ?? 30
        self.sortOrder = c.decodeFlexibleIntIfPresent(forKey: .sortOrder) ?? 0
        self.isActive = c.decodeFlexibleBoolIfPresent(forKey: .isActive) ?? true
    }
}

public struct PaymentInstructions: Codable, Sendable, Equatable {
    public let ar: String
    public let en: String

    public init(ar: String = "", en: String = "") {
        self.ar = ar
        self.en = en
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ar = c.decodeNonBlankStringIfPresent(forKey: .ar) ?? ""
        self.en = c.decodeNonBlankStringIfPresent(forKey: .en) ?? ""
    }
}

public struct SubscriptionRequestInfo: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let status: String
    public let planNameAr: String
    public let amountIqd: Int
    public let durationDays: Int
    public let submittedAt: String?
    public let rejectionReason: String?

    enum CodingKeys: String, CodingKey {
        case id, status
        case planNameAr = "plan_name_ar_snapshot"
        case amountIqd = "amount_iqd_snapshot"
        case durationDays = "duration_days_snapshot"
        case submittedAt = "submitted_at"
        case rejectionReason = "rejection_reason"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? ""
        self.status = c.decodeNonBlankStringIfPresent(forKey: .status) ?? "pending"
        self.planNameAr = c.decodeNonBlankStringIfPresent(forKey: .planNameAr) ?? ""
        self.amountIqd = c.decodeFlexibleIntIfPresent(forKey: .amountIqd) ?? 0
        self.durationDays = c.decodeFlexibleIntIfPresent(forKey: .durationDays) ?? 30
        self.submittedAt = c.decodeNonBlankStringIfPresent(forKey: .submittedAt)
        self.rejectionReason = c.decodeNonBlankStringIfPresent(forKey: .rejectionReason)
    }
}

public struct SubmitSubscriptionRequestRow: Codable, Sendable {
    public let captainId: String
    public let planId: String
    public let planCodeSnapshot: String
    public let planNameArSnapshot: String
    public let amountIqdSnapshot: Int
    public let durationDaysSnapshot: Int
    public let paymentMethod: String
    public let receiptObjectPath: String
    public let providerReference: String?

    enum CodingKeys: String, CodingKey {
        case captainId = "captain_id"
        case planId = "plan_id"
        case planCodeSnapshot = "plan_code_snapshot"
        case planNameArSnapshot = "plan_name_ar_snapshot"
        case amountIqdSnapshot = "amount_iqd_snapshot"
        case durationDaysSnapshot = "duration_days_snapshot"
        case paymentMethod = "payment_method"
        case receiptObjectPath = "receipt_object_path"
        case providerReference = "provider_reference"
    }

    public init(
        captainId: String,
        plan: SubscriptionPlan,
        receiptObjectPath: String,
        providerReference: String?
    ) {
        self.captainId = captainId
        self.planId = plan.id
        self.planCodeSnapshot = plan.code
        self.planNameArSnapshot = plan.nameAr
        self.amountIqdSnapshot = plan.priceIqd
        self.durationDaysSnapshot = plan.durationDays
        self.paymentMethod = "manual_receipt"
        self.receiptObjectPath = receiptObjectPath
        self.providerReference = providerReference
    }
}

// MARK: - Cash Collection Settlement (`taxi-trips`)

public struct ConfirmCashRequest: Codable, Sendable {
    public let action: String
    public let tripId: String

    enum CodingKeys: String, CodingKey {
        case action
        case tripId = "trip_id"
    }

    public init(tripId: String) {
        self.action = YabaEndpoints.Trips.Action.confirmCash.rawValue
        self.tripId = tripId
    }
}

public struct DisputeCashRequest: Codable, Sendable {
    public let action: String
    public let tripId: String
    public let reason: String

    enum CodingKeys: String, CodingKey {
        case action
        case tripId = "trip_id"
        case reason
    }

    public init(tripId: String, reason: String) {
        self.action = YabaEndpoints.Trips.Action.disputeCash.rawValue
        self.tripId = tripId
        self.reason = reason
    }
}

public struct CashSettlementResponse: Codable, Sendable {
    public let ok: Bool
    public let trip: CashTripStatus?

    public struct CashTripStatus: Codable, Sendable {
        public let cashCollectionStatus: String?

        enum CodingKeys: String, CodingKey {
            case cashCollectionStatus = "cash_collection_status"
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            self.cashCollectionStatus = c.decodeNonBlankStringIfPresent(forKey: .cashCollectionStatus)
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? false
        self.trip = try? c.decodeIfPresent(CashTripStatus.self, forKey: .trip)
    }
}

// MARK: - AI Assistant Entitlement & Local Voice Config (`taxi-assistant`)

public struct AiCreditBalance: Codable, Sendable, Equatable {
    public let grantedCredits: Double
    public let availableCredits: Double
    public let reservedCredits: Double
    public let consumedCredits: Double
    public let lowBalanceThresholdCredits: Double
    public let lowBalanceWarning: Bool

    enum CodingKeys: String, CodingKey {
        case grantedCredits = "granted_credits"
        case availableCredits = "available_credits"
        case reservedCredits = "reserved_credits"
        case consumedCredits = "consumed_credits"
        case lowBalanceThresholdCredits = "low_balance_threshold_credits"
        case lowBalanceWarning = "low_balance_warning"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.grantedCredits = c.decodeFlexibleDoubleIfPresent(forKey: .grantedCredits) ?? 0
        self.availableCredits = c.decodeFlexibleDoubleIfPresent(forKey: .availableCredits) ?? 0
        self.reservedCredits = c.decodeFlexibleDoubleIfPresent(forKey: .reservedCredits) ?? 0
        self.consumedCredits = c.decodeFlexibleDoubleIfPresent(forKey: .consumedCredits) ?? 0
        self.lowBalanceThresholdCredits = c.decodeFlexibleDoubleIfPresent(forKey: .lowBalanceThresholdCredits) ?? 250
        self.lowBalanceWarning = c.decodeFlexibleBoolIfPresent(forKey: .lowBalanceWarning) ?? false
    }
}

public struct LocalVoiceConfig: Codable, Sendable, Equatable {
    public let passengerFreeVoiceEnabled: Bool
    public let captainFreeVoiceEnabled: Bool
    public let supportAutoReplyEnabled: Bool
    public let paidAiCaptainEnabled: Bool
    public let paidAiPassengerEnabled: Bool
    public let realtimeVoiceName: String
    public let maxSessionMinutes: Int
    public let idleTimeoutSeconds: Int

    enum CodingKeys: String, CodingKey {
        case config
        case localVoiceConfig = "local_voice_config"
        case passengerFreeVoiceEnabled = "passenger_free_voice_enabled"
        case captainFreeVoiceEnabled = "captain_free_voice_enabled"
        case supportAutoReplyEnabled = "support_auto_reply_enabled"
        case autoReplyEnabled = "auto_reply_enabled"
        case paidAiCaptainEnabled = "paid_ai_captain_enabled"
        case paidAiPassengerEnabled = "paid_ai_passenger_enabled"
        case realtimeVoiceName = "realtime_voice_name"
        case maxSessionMinutes = "max_session_minutes"
        case idleTimeoutSeconds = "idle_timeout_seconds"
    }

    public init(from decoder: Decoder) throws {
        let root = try decoder.container(keyedBy: CodingKeys.self)
        let c: KeyedDecodingContainer<CodingKeys>
        if let nested = try? root.nestedContainer(keyedBy: CodingKeys.self, forKey: .config) {
            c = nested
        } else if let nested = try? root.nestedContainer(keyedBy: CodingKeys.self, forKey: .localVoiceConfig) {
            c = nested
        } else {
            c = root
        }

        self.passengerFreeVoiceEnabled = c.decodeFlexibleBoolIfPresent(forKey: .passengerFreeVoiceEnabled)
            ?? root.decodeFlexibleBoolIfPresent(forKey: .passengerFreeVoiceEnabled)
            ?? true
        self.captainFreeVoiceEnabled = c.decodeFlexibleBoolIfPresent(forKey: .captainFreeVoiceEnabled)
            ?? root.decodeFlexibleBoolIfPresent(forKey: .captainFreeVoiceEnabled)
            ?? true
        self.supportAutoReplyEnabled = c.decodeFlexibleBoolIfPresent(forKey: .supportAutoReplyEnabled)
            ?? c.decodeFlexibleBoolIfPresent(forKey: .autoReplyEnabled)
            ?? true
        self.paidAiCaptainEnabled = c.decodeFlexibleBoolIfPresent(forKey: .paidAiCaptainEnabled)
            ?? root.decodeFlexibleBoolIfPresent(forKey: .paidAiCaptainEnabled)
            ?? false
        self.paidAiPassengerEnabled = c.decodeFlexibleBoolIfPresent(forKey: .paidAiPassengerEnabled)
            ?? root.decodeFlexibleBoolIfPresent(forKey: .paidAiPassengerEnabled)
            ?? false
        self.realtimeVoiceName = c.decodeNonBlankStringIfPresent(forKey: .realtimeVoiceName)
            ?? root.decodeNonBlankStringIfPresent(forKey: .realtimeVoiceName)
            ?? "shimmer"
        let rawMaxMin = c.decodeFlexibleIntIfPresent(forKey: .maxSessionMinutes)
            ?? root.decodeFlexibleIntIfPresent(forKey: .maxSessionMinutes)
            ?? 5
        let rawIdle = c.decodeFlexibleIntIfPresent(forKey: .idleTimeoutSeconds)
            ?? root.decodeFlexibleIntIfPresent(forKey: .idleTimeoutSeconds)
            ?? 45
        self.maxSessionMinutes = min(60, max(1, rawMaxMin))
        self.idleTimeoutSeconds = min(600, max(10, rawIdle))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(passengerFreeVoiceEnabled, forKey: .passengerFreeVoiceEnabled)
        try c.encode(captainFreeVoiceEnabled, forKey: .captainFreeVoiceEnabled)
        try c.encode(supportAutoReplyEnabled, forKey: .supportAutoReplyEnabled)
        try c.encode(paidAiCaptainEnabled, forKey: .paidAiCaptainEnabled)
        try c.encode(paidAiPassengerEnabled, forKey: .paidAiPassengerEnabled)
        try c.encode(realtimeVoiceName, forKey: .realtimeVoiceName)
        try c.encode(maxSessionMinutes, forKey: .maxSessionMinutes)
        try c.encode(idleTimeoutSeconds, forKey: .idleTimeoutSeconds)
    }
}
