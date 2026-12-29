import Foundation

/// Shared iOS Medals & Achievements models synchronized 1:1 with
/// `/functions/v1/taxi-medals` and Admin Web `MedalsControlPage`.
public struct YabaMedalsSystemSettings: Codable, Sendable, Equatable {
    public let featureEnabled: Bool
    public let globalEnabled: Bool
    public let animationsEnabled: Bool
    public let soundsEnabled: Bool
    public let unlockShowcaseEnabled: Bool
    public let packagesCurrentlyActive: Bool
    public let minAppVersionIos: String?
    public let announcementAr: String?
    public let announcementEn: String?

    enum CodingKeys: String, CodingKey {
        case featureEnabled = "feature_enabled"
        case globalEnabled = "global_enabled"
        case animationsEnabled = "animations_enabled"
        case soundsEnabled = "sounds_enabled"
        case unlockShowcaseEnabled = "unlock_showcase_enabled"
        case packagesCurrentlyActive = "packages_currently_active"
        case minAppVersionIos = "min_app_version_ios"
        case announcementAr = "announcement_ar"
        case announcementEn = "announcement_en"
    }
}

public struct YabaMedalTierDefinition: Codable, Sendable, Equatable, Identifiable {
    public var id: Int { tier }
    public let tier: Int
    public let tierKey: String
    public let tierBadgeAr: String
    public let titleAr: String
    public let threshold: Int
    public let conditionAr: String
    public let rewardAr: String
    public let futureRewardAr: String?
    public let rewardStatus: String?

    enum CodingKeys: String, CodingKey {
        case tier
        case tierKey = "tier_key"
        case tierBadgeAr = "tier_badge_ar"
        case titleAr = "title_ar"
        case threshold
        case conditionAr = "condition_ar"
        case rewardAr = "reward_ar"
        case futureRewardAr = "future_reward_ar"
        case rewardStatus = "reward_status"
    }
}

public struct YabaMedalProgressItem: Codable, Sendable, Equatable, Identifiable {
    public var id: String { medalCode }
    public let medalCode: String
    public let role: String
    public let sortOrder: Int
    public let nameAr: String
    public let nameEn: String?
    public let subtitleAr: String
    public let howItWorksAr: String
    public let metricType: String
    public let assetSlug: String
    public let imageUrl: String?
    public let customTierImages: [String: String]?
    public let glowPrimaryHex: String?
    public let glowSecondaryHex: String?
    public let soundEnabled: Bool?
    public let animationEnabled: Bool?
    public let currentValue: Int
    public let unlockedTier: Int
    public let isUnlocked: Bool
    public let isMaxed: Bool
    public let currentTierTitleAr: String
    public let currentTierBadgeAr: String
    public let currentRewardAr: String?
    public let nextThreshold: Int
    public let remainingToNext: Int
    public let progressPct: Double
    public let nextConditionAr: String
    public let nextRewardAr: String?
    public let tiers: [YabaMedalTierDefinition]

    enum CodingKeys: String, CodingKey {
        case medalCode = "medal_code"
        case role
        case sortOrder = "sort_order"
        case nameAr = "name_ar"
        case nameEn = "name_en"
        case subtitleAr = "subtitle_ar"
        case howItWorksAr = "how_it_works_ar"
        case metricType = "metric_type"
        case assetSlug = "asset_slug"
        case imageUrl = "image_url"
        case customTierImages = "custom_tier_images"
        case glowPrimaryHex = "glow_primary_hex"
        case glowSecondaryHex = "glow_secondary_hex"
        case soundEnabled = "sound_enabled"
        case animationEnabled = "animation_enabled"
        case currentValue = "current_value"
        case unlockedTier = "unlocked_tier"
        case isUnlocked = "is_unlocked"
        case isMaxed = "is_maxed"
        case currentTierTitleAr = "current_tier_title_ar"
        case currentTierBadgeAr = "current_tier_badge_ar"
        case currentRewardAr = "current_reward_ar"
        case nextThreshold = "next_threshold"
        case remainingToNext = "remaining_to_next"
        case progressPct = "progress_pct"
        case nextConditionAr = "next_condition_ar"
        case nextRewardAr = "next_reward_ar"
        case tiers
    }
}

public struct YabaMedalsDashboard: Codable, Sendable, Equatable {
    public let ok: Bool
    public let role: String
    public let platform: String?
    public let referralCode: String
    public let totalMedals: Int
    public let unlockedMedalsCount: Int
    public let totalTiers: Int
    public let totalTiersUnlocked: Int
    public let systemSettings: YabaMedalsSystemSettings?
    public let medals: [YabaMedalProgressItem]

    enum CodingKeys: String, CodingKey {
        case ok, role, platform
        case referralCode = "referral_code"
        case totalMedals = "total_medals"
        case unlockedMedalsCount = "unlocked_medals_count"
        case totalTiers = "total_tiers"
        case totalTiersUnlocked = "total_tiers_unlocked"
        case systemSettings = "system_settings"
        case medals
    }
}
