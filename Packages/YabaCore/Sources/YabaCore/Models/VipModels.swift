import Foundation

/// Server-authoritative Permanent VIP 1–10 status (never mutates XP/level on client).
public struct UserVipStatus: Codable, Sendable, Equatable {
    public let userId: String
    public let role: String
    public let currentXp: Int
    public let currentLevel: Int
    public let isFrozen: Bool
    public let lastCompletedTripAt: String?
    public let referralCode: String
    public let insideCityPct: Double
    public let insideCityMaxCapIqd: Int
    public let outsideCityPct: Double
    public let captainSubDiscountPct: Int
    public let captainBonusDays: Int
    public let captainFreezeDays: Int
    public let perksAr: String
    public let perksEn: String
    public let nextLevel: Int
    public let nextLevelRequiredXp: Int
    public let monthlyCaptainInvites: Int
    public let unredeemedSpins: Int

    public init(
        userId: String = "",
        role: String = "passenger",
        currentXp: Int = 0,
        currentLevel: Int = 1,
        isFrozen: Bool = false,
        lastCompletedTripAt: String? = nil,
        referralCode: String = "",
        insideCityPct: Double = 0,
        insideCityMaxCapIqd: Int = 0,
        outsideCityPct: Double = 0,
        captainSubDiscountPct: Int = 0,
        captainBonusDays: Int = 0,
        captainFreezeDays: Int = 0,
        perksAr: String = "",
        perksEn: String = "",
        nextLevel: Int = 2,
        nextLevelRequiredXp: Int = 500,
        monthlyCaptainInvites: Int = 0,
        unredeemedSpins: Int = 0
    ) {
        self.userId = userId
        self.role = role
        self.currentXp = currentXp
        self.currentLevel = max(1, min(10, currentLevel))
        self.isFrozen = isFrozen
        self.lastCompletedTripAt = lastCompletedTripAt
        self.referralCode = referralCode
        self.insideCityPct = insideCityPct
        self.insideCityMaxCapIqd = insideCityMaxCapIqd
        self.outsideCityPct = outsideCityPct
        self.captainSubDiscountPct = captainSubDiscountPct
        self.captainBonusDays = captainBonusDays
        self.captainFreezeDays = captainFreezeDays
        self.perksAr = perksAr
        self.perksEn = perksEn
        self.nextLevel = nextLevel
        self.nextLevelRequiredXp = max(1, nextLevelRequiredXp)
        self.monthlyCaptainInvites = monthlyCaptainInvites
        self.unredeemedSpins = unredeemedSpins
    }

    public var xpProgressRatio: Double {
        if currentLevel >= 10 { return 1.0 }
        let floorXp = Self.xpThreshold(forLevel: currentLevel)
        let ceilXp = max(floorXp + 1, nextLevelRequiredXp)
        return min(1.0, max(0.0, Double(currentXp - floorXp) / Double(ceilXp - floorXp)))
    }

    public static func xpThreshold(forLevel level: Int) -> Int {
        switch level {
        case ...1: return 0
        case 2: return 500
        case 3: return 1500
        case 4: return 3000
        case 5: return 5500
        case 6: return 9000
        case 7: return 14000
        case 8: return 20000
        case 9: return 28000
        default: return 40000
        }
    }

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case role
        case currentXp = "current_xp"
        case currentLevel = "current_level"
        case isFrozen = "is_frozen"
        case lastCompletedTripAt = "last_completed_trip_at"
        case referralCode = "referral_code"
        case insideCityPct = "inside_city_pct"
        case insideCityMaxCapIqd = "inside_city_max_cap_iqd"
        case outsideCityPct = "outside_city_pct"
        case captainSubDiscountPct = "captain_sub_discount_pct"
        case captainBonusDays = "captain_bonus_days"
        case captainFreezeDays = "captain_freeze_days"
        case perksAr = "perks_ar"
        case perksEn = "perks_en"
        case nextLevel = "next_level"
        case nextLevelRequiredXp = "next_level_required_xp"
        case monthlyCaptainInvites = "monthly_captain_invites"
        case unredeemedSpins = "unredeemed_spins"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.userId = c.decodeNonBlankStringIfPresent(forKey: .userId) ?? ""
        self.role = c.decodeNonBlankStringIfPresent(forKey: .role) ?? "passenger"
        self.currentXp = max(0, c.decodeFlexibleIntIfPresent(forKey: .currentXp) ?? 0)
        self.currentLevel = max(1, min(10, c.decodeFlexibleIntIfPresent(forKey: .currentLevel) ?? 1))
        self.isFrozen = c.decodeFlexibleBoolIfPresent(forKey: .isFrozen) ?? false
        self.lastCompletedTripAt = c.decodeNonBlankStringIfPresent(forKey: .lastCompletedTripAt)
        self.referralCode = c.decodeNonBlankStringIfPresent(forKey: .referralCode) ?? ""
        self.insideCityPct = c.decodeFlexibleDoubleIfPresent(forKey: .insideCityPct) ?? 0
        self.insideCityMaxCapIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .insideCityMaxCapIqd) ?? 0)
        self.outsideCityPct = c.decodeFlexibleDoubleIfPresent(forKey: .outsideCityPct) ?? 0
        self.captainSubDiscountPct = max(0, c.decodeFlexibleIntIfPresent(forKey: .captainSubDiscountPct) ?? 0)
        self.captainBonusDays = max(0, c.decodeFlexibleIntIfPresent(forKey: .captainBonusDays) ?? 0)
        self.captainFreezeDays = max(0, c.decodeFlexibleIntIfPresent(forKey: .captainFreezeDays) ?? 0)
        self.perksAr = c.decodeNonBlankStringIfPresent(forKey: .perksAr) ?? ""
        self.perksEn = c.decodeNonBlankStringIfPresent(forKey: .perksEn) ?? ""
        self.nextLevel = max(1, min(10, c.decodeFlexibleIntIfPresent(forKey: .nextLevel) ?? min(10, self.currentLevel + 1)))
        self.nextLevelRequiredXp = max(1, c.decodeFlexibleIntIfPresent(forKey: .nextLevelRequiredXp) ?? Self.xpThreshold(forLevel: self.nextLevel))
        self.monthlyCaptainInvites = max(0, c.decodeFlexibleIntIfPresent(forKey: .monthlyCaptainInvites) ?? 0)
        self.unredeemedSpins = max(0, c.decodeFlexibleIntIfPresent(forKey: .unredeemedSpins) ?? 0)
    }
}

public struct VipStatusEnvelope: Decodable, Sendable {
    public let ok: Bool
    public let vip: UserVipStatus?
}

public struct VipActionEnvelope: Decodable, Sendable {
    public let ok: Bool
    public let alreadyClaimed: Bool?

    enum CodingKeys: String, CodingKey {
        case ok
        case alreadyClaimed = "already_claimed"
    }
}
