import Foundation

public struct InAppBroadcastBanner: Codable, Sendable, Equatable {
    public let enabled: Bool
    public let id: String?
    public let title: String?
    public let message: String
    public let textAr: String
    public let textEn: String
    public let level: String
    public let targetApp: String
    public let actionRoute: String?
    public let updatedAt: String?

    public init(
        enabled: Bool = false,
        id: String? = nil,
        title: String? = nil,
        message: String = "",
        textAr: String = "",
        textEn: String = "",
        level: String = "info",
        targetApp: String = "all",
        actionRoute: String? = nil,
        updatedAt: String? = nil
    ) {
        self.enabled = enabled
        self.id = id
        self.title = title
        self.message = message
        self.textAr = textAr
        self.textEn = textEn
        self.level = level
        self.targetApp = targetApp
        self.actionRoute = actionRoute
        self.updatedAt = updatedAt
    }

    enum CodingKeys: String, CodingKey {
        case enabled
        case id
        case title
        case message
        case textAr = "text_ar"
        case textEn = "text_en"
        case level
        case targetApp = "target_app"
        case actionRoute = "action_route"
        case updatedAt = "updated_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.enabled = c.decodeFlexibleBoolIfPresent(forKey: .enabled) ?? false
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id)
        self.title = c.decodeNonBlankStringIfPresent(forKey: .title)
        let decodedTextAr = c.decodeNonBlankStringIfPresent(forKey: .textAr)
        let decodedMessage = c.decodeNonBlankStringIfPresent(forKey: .message)
        self.message = decodedMessage ?? decodedTextAr ?? ""
        self.textAr = decodedTextAr ?? decodedMessage ?? ""
        self.textEn = c.decodeNonBlankStringIfPresent(forKey: .textEn) ?? self.message
        self.level = c.decodeNonBlankStringIfPresent(forKey: .level) ?? "info"
        self.targetApp = c.decodeNonBlankStringIfPresent(forKey: .targetApp) ?? "all"
        self.actionRoute = c.decodeNonBlankStringIfPresent(forKey: .actionRoute)
        self.updatedAt = c.decodeNonBlankStringIfPresent(forKey: .updatedAt)
    }

    public func matches(appTarget: String) -> Bool {
        let normalized = targetApp.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized.isEmpty || normalized == "all" || normalized == appTarget.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public var dismissKey: String {
        if let id = id?.trimmingCharacters(in: .whitespacesAndNewlines), !id.isEmpty {
            return id
        }
        if let updatedAt = updatedAt?.trimmingCharacters(in: .whitespacesAndNewlines), !updatedAt.isEmpty {
            return updatedAt
        }
        let body = !message.isEmpty ? message : (!textAr.isEmpty ? textAr : textEn)
        return String(body.prefix(64))
    }
}

public struct ActivePromoItem: Codable, Sendable, Equatable, Identifiable {
    public var id: String { code }
    public let code: String
    public let titleAr: String
    public let descriptionAr: String?
    public let discountType: String
    public let discountValue: Int
    public let maxDiscountIqd: Int?
    public let minAmountIqd: Int
    public let firstOrderOnly: Bool
    public let endsAt: String?

    enum CodingKeys: String, CodingKey {
        case code
        case titleAr = "title_ar"
        case descriptionAr = "description_ar"
        case discountType = "discount_type"
        case discountValue = "discount_value"
        case maxDiscountIqd = "max_discount_iqd"
        case minAmountIqd = "min_amount_iqd"
        case firstOrderOnly = "first_order_only"
        case endsAt = "ends_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.code = c.decodeNonBlankStringIfPresent(forKey: .code) ?? ""
        self.titleAr = c.decodeNonBlankStringIfPresent(forKey: .titleAr) ?? self.code
        self.descriptionAr = c.decodeNonBlankStringIfPresent(forKey: .descriptionAr)
        self.discountType = c.decodeNonBlankStringIfPresent(forKey: .discountType) ?? "fixed"
        self.discountValue = c.decodeFlexibleIntIfPresent(forKey: .discountValue) ?? 0
        self.maxDiscountIqd = c.decodeFlexibleIntIfPresent(forKey: .maxDiscountIqd)
        self.minAmountIqd = c.decodeFlexibleIntIfPresent(forKey: .minAmountIqd) ?? 0
        self.firstOrderOnly = c.decodeFlexibleBoolIfPresent(forKey: .firstOrderOnly) ?? false
        self.endsAt = c.decodeNonBlankStringIfPresent(forKey: .endsAt)
    }
}

public enum SmartUpdateDecision: String, Sendable, Equatable {
    case noUpdate = "NO_UPDATE"
    case optionalUpdate = "OPTIONAL_UPDATE"
    case requiredUpdate = "REQUIRED_UPDATE"
    case deferredUpdate = "DEFERRED_UPDATE"
}

public struct SmartUpdatePolicyState: Sendable, Equatable {
    public let decision: SmartUpdateDecision
    public let installedVersionCode: Int
    public let latestVersionCode: Int
    public let latestVersionName: String
    public let minSupportedVersionCode: Int
    public let storeUrl: String?
    public let releaseNotesAr: String
    public let releaseNotesEn: String
    public let deferredBannerAr: String

    public init(
        decision: SmartUpdateDecision = .noUpdate,
        installedVersionCode: Int = 1,
        latestVersionCode: Int = 1,
        latestVersionName: String = "",
        minSupportedVersionCode: Int = 1,
        storeUrl: String? = nil,
        releaseNotesAr: String = "",
        releaseNotesEn: String = "",
        deferredBannerAr: String = ""
    ) {
        self.decision = decision
        self.installedVersionCode = installedVersionCode
        self.latestVersionCode = latestVersionCode
        self.latestVersionName = latestVersionName
        self.minSupportedVersionCode = minSupportedVersionCode
        self.storeUrl = storeUrl
        self.releaseNotesAr = releaseNotesAr
        self.releaseNotesEn = releaseNotesEn
        self.deferredBannerAr = deferredBannerAr
    }
}

public struct CampaignTimeResponse: Decodable, Sendable {
    public let serverTimeEpochMs: Int64

    enum CodingKeys: String, CodingKey {
        case serverTimeEpochMs = "server_time_epoch_ms"
        case camelServerTimeEpochMs = "serverTimeEpochMs"
        case epochMs = "epoch_ms"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        if let v = try? c.decodeIfPresent(Int64.self, forKey: .serverTimeEpochMs) {
            self.serverTimeEpochMs = v
        } else if let v = try? c.decodeIfPresent(Int64.self, forKey: .camelServerTimeEpochMs) {
            self.serverTimeEpochMs = v
        } else if let v = try? c.decodeIfPresent(Int64.self, forKey: .epochMs) {
            self.serverTimeEpochMs = v
        } else {
            self.serverTimeEpochMs = Int64(Date().timeIntervalSince1970 * 1000)
        }
    }
}

public struct CampaignConfigResponse: Decodable, Sendable, Equatable {
    public let enabled: Bool
    public let campaignId: String
    public let titleAr: String
    public let titleEn: String
    public let subtitleAr: String?
    public let subtitleEn: String?
    public let targetEpochMs: Int64?
    public let coverUrl: String?
    public let playbackReady: Bool
    public let impressionStatus: String?

    enum CodingKeys: String, CodingKey {
        case enabled
        case campaignId = "campaign_id"
        case titleAr = "title_ar"
        case titleEn = "title_en"
        case subtitleAr = "subtitle_ar"
        case subtitleEn = "subtitle_en"
        case targetEpochMs = "target_epoch_ms"
        case coverUrl = "cover_url"
        case playbackReady = "playback_ready"
        case impressionStatus = "impression_status"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.enabled = c.decodeFlexibleBoolIfPresent(forKey: .enabled) ?? false
        self.campaignId = c.decodeNonBlankStringIfPresent(forKey: .campaignId) ?? "newyear_2027"
        self.titleAr = c.decodeNonBlankStringIfPresent(forKey: .titleAr) ?? "احتفالية يابه"
        self.titleEn = c.decodeNonBlankStringIfPresent(forKey: .titleEn) ?? "YABA Campaign"
        self.subtitleAr = c.decodeNonBlankStringIfPresent(forKey: .subtitleAr)
        self.subtitleEn = c.decodeNonBlankStringIfPresent(forKey: .subtitleEn)
        self.targetEpochMs = try? c.decodeIfPresent(Int64.self, forKey: .targetEpochMs)
        self.coverUrl = c.decodeNonBlankStringIfPresent(forKey: .coverUrl)
        self.playbackReady = c.decodeFlexibleBoolIfPresent(forKey: .playbackReady) ?? false
        self.impressionStatus = c.decodeNonBlankStringIfPresent(forKey: .impressionStatus)
    }
}

public struct CampaignAuthorizationResponse: Decodable, Sendable {
    public let campaignId: String
    public let sessionId: String
    public let playbackUrl: String
    public let coverUrl: String?

    enum CodingKeys: String, CodingKey {
        case campaignId = "campaign_id"
        case sessionId = "session_id"
        case playbackUrl = "playback_url"
        case coverUrl = "cover_url"
    }
}

public struct CaptainDestinationModeState: Codable, Sendable, Equatable {
    public let enabled: Bool
    public let targetLat: Double?
    public let targetLng: Double?
    public let labelAr: String?
    public let labelEn: String?
    public let dailyUsed: Int
    public let dailyLimit: Int

    public init(
        enabled: Bool = false,
        targetLat: Double? = nil,
        targetLng: Double? = nil,
        labelAr: String? = nil,
        labelEn: String? = nil,
        dailyUsed: Int = 0,
        dailyLimit: Int = 2
    ) {
        self.enabled = enabled
        self.targetLat = targetLat
        self.targetLng = targetLng
        self.labelAr = labelAr
        self.labelEn = labelEn
        self.dailyUsed = dailyUsed
        self.dailyLimit = dailyLimit
    }

    public var remainingUses: Int { max(0, dailyLimit - dailyUsed) }

    enum CodingKeys: String, CodingKey {
        case enabled
        case targetLat = "target_lat"
        case targetLng = "target_lng"
        case labelAr = "label_ar"
        case labelEn = "label_en"
        case dailyUsed = "daily_used"
        case dailyLimit = "daily_limit"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.enabled = c.decodeFlexibleBoolIfPresent(forKey: .enabled) ?? false
        self.targetLat = c.decodeFlexibleDoubleIfPresent(forKey: .targetLat)
        self.targetLng = c.decodeFlexibleDoubleIfPresent(forKey: .targetLng)
        self.labelAr = c.decodeNonBlankStringIfPresent(forKey: .labelAr)
        self.labelEn = c.decodeNonBlankStringIfPresent(forKey: .labelEn)
        self.dailyUsed = max(0, c.decodeFlexibleIntIfPresent(forKey: .dailyUsed) ?? 0)
        self.dailyLimit = max(1, c.decodeFlexibleIntIfPresent(forKey: .dailyLimit) ?? 2)
    }
}
