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

public struct YabaActiveMedalPerks: Codable, Sendable, Equatable {
    public let generalDiscountPct: Double?
    public let externalDiscountPct: Double?
    public let freeWaitingMinutes: Int?
    public let nightFreeWaitingMinutes: Int?
    public let peakPriceLocksPerMonth: Int?
    public let cancelWaiversPerMonth: Int?
    public let destinationExtraDailyUses: Int?
    public let priorityHeadstartSeconds: Int?
    public let externalPrioritySeconds: Int?
    public let nightPrioritySeconds: Int?
    public let royalHighlight: Bool?
    public let badgesAr: [String]?

    enum CodingKeys: String, CodingKey {
        case generalDiscountPct = "general_discount_pct"
        case externalDiscountPct = "external_discount_pct"
        case freeWaitingMinutes = "free_waiting_minutes"
        case nightFreeWaitingMinutes = "night_free_waiting_minutes"
        case peakPriceLocksPerMonth = "peak_price_locks_per_month"
        case cancelWaiversPerMonth = "cancel_waivers_per_month"
        case destinationExtraDailyUses = "destination_extra_daily_uses"
        case priorityHeadstartSeconds = "priority_headstart_seconds"
        case externalPrioritySeconds = "external_priority_seconds"
        case nightPrioritySeconds = "night_priority_seconds"
        case royalHighlight = "royal_highlight"
        case badgesAr = "badges_ar"
    }
}

public struct YabaFuturePackagePerks: Codable, Sendable, Equatable {
    public let packagesCurrentlyActive: Bool?
    public let statusLabelAr: String?
    public let bankedSubscriptionDiscountPct: Double?
    public let bankedBonusRenewalDays: Int?

    enum CodingKeys: String, CodingKey {
        case packagesCurrentlyActive = "packages_currently_active"
        case statusLabelAr = "status_label_ar"
        case bankedSubscriptionDiscountPct = "banked_subscription_discount_pct"
        case bankedBonusRenewalDays = "banked_bonus_renewal_days"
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
    public let altNameAr: String?
    public let subtitleAr: String
    public let subtitleEn: String?
    public let howItWorksAr: String
    public let howItWorksEn: String?
    public let metricType: String
    public let unitSingularAr: String?
    public let unitPluralAr: String?
    public let assetSlug: String
    public let imageUrl: String?
    public let customTierImages: [String: String]?
    public let glowPrimaryHex: String?
    public let glowSecondaryHex: String?
    public let soundEnabled: Bool?
    public let animationEnabled: Bool?
    public let currentValue: Int
    public let auxiliaryCount: Int?
    public let auxiliaryRating: Double?
    public let unlockedTier: Int
    public let highestTierEver: Int?
    public let isUnlocked: Bool
    public let isMaxed: Bool
    public let currentTierTitleAr: String
    public let currentTierBadgeAr: String
    public let currentRewardAr: String?
    public let currentFutureRewardAr: String?
    public let nextTier: Int?
    public let nextTierTitleAr: String?
    public let nextTierBadgeAr: String?
    public let nextThreshold: Int
    public let remainingToNext: Int
    public let progressPct: Double
    public let nextConditionAr: String
    public let nextRewardAr: String?
    public let nextFutureRewardAr: String?
    public let tiers: [YabaMedalTierDefinition]

    enum CodingKeys: String, CodingKey {
        case medalCode = "medal_code"
        case role
        case sortOrder = "sort_order"
        case nameAr = "name_ar"
        case nameEn = "name_en"
        case altNameAr = "alt_name_ar"
        case subtitleAr = "subtitle_ar"
        case subtitleEn = "subtitle_en"
        case howItWorksAr = "how_it_works_ar"
        case howItWorksEn = "how_it_works_en"
        case metricType = "metric_type"
        case unitSingularAr = "unit_singular_ar"
        case unitPluralAr = "unit_plural_ar"
        case assetSlug = "asset_slug"
        case imageUrl = "image_url"
        case customTierImages = "custom_tier_images"
        case glowPrimaryHex = "glow_primary_hex"
        case glowSecondaryHex = "glow_secondary_hex"
        case soundEnabled = "sound_enabled"
        case animationEnabled = "animation_enabled"
        case currentValue = "current_value"
        case auxiliaryCount = "auxiliary_count"
        case auxiliaryRating = "auxiliary_rating"
        case unlockedTier = "unlocked_tier"
        case highestTierEver = "highest_tier_ever"
        case isUnlocked = "is_unlocked"
        case isMaxed = "is_maxed"
        case currentTierTitleAr = "current_tier_title_ar"
        case currentTierBadgeAr = "current_tier_badge_ar"
        case currentRewardAr = "current_reward_ar"
        case currentFutureRewardAr = "current_future_reward_ar"
        case nextTier = "next_tier"
        case nextTierTitleAr = "next_tier_title_ar"
        case nextTierBadgeAr = "next_tier_badge_ar"
        case nextThreshold = "next_threshold"
        case remainingToNext = "remaining_to_next"
        case progressPct = "progress_pct"
        case nextConditionAr = "next_condition_ar"
        case nextRewardAr = "next_reward_ar"
        case nextFutureRewardAr = "next_future_reward_ar"
        case tiers
    }
}

public struct YabaMedalsDashboard: Codable, Sendable, Equatable {
    public let ok: Bool
    public let role: String
    public let platform: String?
    public let referralCode: String
    public let vipLevel: Int?
    public let vipXp: Int?
    public let totalMedals: Int
    public let unlockedMedalsCount: Int
    public let totalTiers: Int
    public let totalTiersUnlocked: Int
    public let systemSettings: YabaMedalsSystemSettings?
    public let activePerks: YabaActiveMedalPerks?
    public let futurePackagePerks: YabaFuturePackagePerks?
    public let medals: [YabaMedalProgressItem]

    enum CodingKeys: String, CodingKey {
        case ok, role, platform
        case referralCode = "referral_code"
        case vipLevel = "vip_level"
        case vipXp = "vip_xp"
        case totalMedals = "total_medals"
        case unlockedMedalsCount = "unlocked_medals_count"
        case totalTiers = "total_tiers"
        case totalTiersUnlocked = "total_tiers_unlocked"
        case systemSettings = "system_settings"
        case activePerks = "active_perks"
        case futurePackagePerks = "future_package_perks"
        case medals
    }
}

public struct YabaMedalReferralClaimResponse: Codable, Sendable, Equatable {
    public let ok: Bool
    public let alreadyClaimed: Bool?
    public let messageAr: String?
    public let error: String?
    public let medalsData: YabaMedalsDashboard?

    enum CodingKeys: String, CodingKey {
        case ok
        case alreadyClaimed = "already_claimed"
        case messageAr = "message_ar"
        case error
        case medalsData = "medals_data"
    }
}
