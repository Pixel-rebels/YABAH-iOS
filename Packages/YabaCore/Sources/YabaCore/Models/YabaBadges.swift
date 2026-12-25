import Foundation
import SwiftUI

// MARK: - Server-Authoritative Badges & Medals (Algorithmic Priority & Trust Only)

public enum YabaBadgeRole: String, Codable, Sendable {
    case captain
    case passenger
}

public enum YabaBadgeTier: String, Codable, Sendable {
    case diamond
    case gold
    case emerald
    case midnight

    public var accentHex: UInt32 {
        switch self {
        case .diamond: return 0x67E8F9
        case .gold: return 0xF5D061
        case .emerald: return 0x10B981
        case .midnight: return 0x818CF8
        }
    }
}

public struct YabaBadgeDefinition: Identifiable, Sendable {
    public let id: String
    public let role: YabaBadgeRole
    public let tier: YabaBadgeTier
    public let icon: String
    public let titleAr: String
    public let titleCkb: String
    public let titleEn: String
    public let criteriaAr: String
    public let criteriaCkb: String
    public let criteriaEn: String
    public let perkAr: String
    public let perkCkb: String
    public let perkEn: String

    public func title(for language: YabaAppLanguage) -> String {
        switch language {
        case .arabic: return titleAr
        case .kurdish: return titleCkb
        case .english: return titleEn
        }
    }

    public func criteria(for language: YabaAppLanguage) -> String {
        switch language {
        case .arabic: return criteriaAr
        case .kurdish: return criteriaCkb
        case .english: return criteriaEn
        }
    }

    public func perk(for language: YabaAppLanguage) -> String {
        switch language {
        case .arabic: return perkAr
        case .kurdish: return perkCkb
        case .english: return perkEn
        }
    }

    public static let captainBadges: [YabaBadgeDefinition] = [
        YabaBadgeDefinition(
            id: "captain_elite",
            role: .captain,
            tier: .diamond,
            icon: "diamond.fill",
            titleAr: "كابتن النخبة",
            titleCkb: "کاپتنی بژاردە",
            titleEn: "Elite Captain",
            criteriaAr: "تقييم 4.9+ لمدة 3 أشهر متواصلة",
            criteriaCkb: "هەڵسەنگاندنی ٤.٩+ بۆ ماوەی ٣ مانگ",
            criteriaEn: "4.9+ rating for 3 consecutive months",
            perkAr: "شارة ماسية متألقة + أولوية الظهور كـ «كابتن موثوق»",
            perkCkb: "نیشانەی ئەڵماسی + پێشینە وەک «کاپتنی متمانەپێکراو»",
            perkEn: "Shimmering diamond badge + Trusted Captain priority"
        ),
        YabaBadgeDefinition(
            id: "road_lion",
            role: .captain,
            tier: .gold,
            icon: "bolt.shield.fill",
            titleAr: "أسد الطريق",
            titleCkb: "شێری ڕێگا",
            titleEn: "Road Lion",
            criteriaAr: "إلغاء صفر وسرعة وصول عالية",
            criteriaCkb: "بێ هەڵوەشاندنەوە و گەیشتنی خێرا",
            criteriaEn: "Zero cancellations & fast pickup arrival",
            perkAr: "أولوية بالرادار (ثانيتين قبل غيره) على الطلبات القريبة",
            perkCkb: "پێشینەی ڕادار (٢ چرکە پێش ئەوانی تر) بۆ داواکاری نزیک",
            perkEn: "2-second radar head-start on nearby ride requests"
        ),
        YabaBadgeDefinition(
            id: "showroom_car",
            role: .captain,
            tier: .emerald,
            icon: "sparkles",
            titleAr: "سيارة الوكالة",
            titleCkb: "ئۆتۆمبێلی وەکالەت",
            titleEn: "Showroom Car",
            criteriaAr: "إشادات مستمرة بنظافة وأناقة المركبة",
            criteriaCkb: "ستایشی بەردەوام بۆ پاکوخاوێنی ئۆتۆمبێل",
            criteriaEn: "Consistent vehicle cleanliness compliments",
            perkAr: "أولوية استلام طلبات الفئات الأعلى",
            perkCkb: "پێشینەی وەرگرتنی داواکاری ئاستە بەرزەکان",
            perkEn: "Priority matching for higher-tier ride requests"
        ),
        YabaBadgeDefinition(
            id: "trustworthy_al_ameen",
            role: .captain,
            tier: .gold,
            icon: "checkmark.seal.fill",
            titleAr: "الأمين",
            titleCkb: "ئەمین",
            titleEn: "The Trustworthy",
            criteriaAr: "إرجاع غرض مفقود عبر نظام المفقودات",
            criteriaCkb: "گەڕاندنەوەی شتی ونبوو لە ڕێگەی سیستەمی ونبووەکان",
            criteriaEn: "Returned a lost item via YABA Lost & Found",
            perkAr: "شارة ذهبية دائمة + الظهور في لوحة الشرف",
            perkCkb: "نیشانەی زێڕینی هەمیشەیی + تابلۆی شانازی",
            perkEn: "Permanent gold trust seal + Honor Board listing"
        ),
        YabaBadgeDefinition(
            id: "rain_knight",
            role: .captain,
            tier: .midnight,
            icon: "cloud.rain.fill",
            titleAr: "فارس المطر",
            titleCkb: "سواری باران",
            titleEn: "Rain Knight",
            criteriaAr: "إكمال رحلات نشطة في أوقات المطر",
            criteriaCkb: "تەواوکردنی گەشت لە کاتی باراندا",
            criteriaEn: "Completing trips during rainy weather",
            perkAr: "فتح محاولة إضافية يومياً لميزة «اتجاهي للبيت»",
            perkCkb: "کردنەوەی هەوڵێکی زیادەی ڕۆژانە بۆ «ئاڕاستەم بۆ ماڵەوە»",
            perkEn: "Unlocks +1 daily use for Heading Home filter"
        ),
        YabaBadgeDefinition(
            id: "highway_ambassador",
            role: .captain,
            tier: .emerald,
            icon: "map.fill",
            titleAr: "سفير الخطوط",
            titleCkb: "باڵیۆزی ڕێگاکان",
            titleEn: "Highway Ambassador",
            criteriaAr: "رحلات ناجحة بين المحافظات",
            criteriaCkb: "گەشتی سەرکەوتوو لە نێوان پارێزگاکان",
            criteriaEn: "Completed inter-governorate trips",
            perkAr: "درع السفر المعتمد للطرق الخارجية",
            perkCkb: "قەڵغانی گەشتی پەسەندکراو بۆ ڕێگا دەرەکییەکان",
            perkEn: "Verified inter-city travel shield"
        )
    ]

    public static let passengerBadges: [YabaBadgeDefinition] = [
        YabaBadgeDefinition(
            id: "royal_crown_vip",
            role: .passenger,
            tier: .gold,
            icon: "crown.fill",
            titleAr: "التاج الملكي (VIP)",
            titleCkb: "تاجی شاهانە (VIP)",
            titleEn: "Royal Crown (VIP)",
            criteriaAr: "عدد رحلات عالي ومستمر مع يابه",
            criteriaCkb: "ژمارەی بەرزی گەشتە بەردەوامەکان لەگەڵ یابە",
            criteriaEn: "High and consistent ride count",
            perkAr: "إطار ذهبي + أولوية ربط مع أعلى الكباتن تقييماً",
            perkCkb: "چوارچێوەی زێڕین + پێشینەی بەستنەوە بە باشترین کاپتنەکان",
            perkEn: "Gold frame + priority matching with top-rated captains"
        ),
        YabaBadgeDefinition(
            id: "abu_al_karam",
            role: .passenger,
            tier: .gold,
            icon: "heart.circle.fill",
            titleAr: "أبو الكرم",
            titleCkb: "بەخشندە",
            titleEn: "Generous Rider",
            criteriaAr: "تقييم 5 نجوم أو إكرامية مستمرة للكباتن",
            criteriaCkb: "هەڵسەنگاندنی ٥ ئەستێرە یان بەخشیشی بەردەوام",
            criteriaEn: "Consistent 5-star ratings or captain tips",
            perkAr: "تظهر للكابتن ببطاقة الطلب لتسريع القبول",
            perkCkb: "لە کارتی داواکاریدا بۆ کاپتن دەردەکەوێت بۆ خێراکردنی قەبووڵکردن",
            perkEn: "Shown on captain radar card for faster acceptance"
        ),
        YabaBadgeDefinition(
            id: "night_owl",
            role: .passenger,
            tier: .midnight,
            icon: "moon.stars.fill",
            titleAr: "ساهر الليل",
            titleCkb: "شەوبێدار",
            titleEn: "Night Owl",
            criteriaAr: "رحلات متكررة بعد منتصف الليل",
            criteriaCkb: "گەشتی دووبارە دوای نیوەشەو",
            criteriaEn: "Frequent rides after midnight",
            perkAr: "إطار ليلي خاص للبروفايل + بطاقة مشاركة ستوري",
            perkCkb: "چوارچێوەی شەوانەی تایبەت + کارتی هاوبەشکردنی ستۆری",
            perkEn: "Exclusive night profile frame + story share card"
        ),
        YabaBadgeDefinition(
            id: "morning_star",
            role: .passenger,
            tier: .emerald,
            icon: "sun.max.fill",
            titleAr: "نجمة الصباح",
            titleCkb: "ئەستێرەی بەیانی",
            titleEn: "Morning Star",
            criteriaAr: "رحلات صباحية منتظمة",
            criteriaCkb: "گەشتی بەیانیانی ڕێکوپێک",
            criteriaEn: "Regular morning commutes",
            perkAr: "حفظ أماكن مفضلة أكثر لتسريع الحجز الصباحي",
            perkCkb: "پاشەکەوتکردنی شوێنی دڵخوازی زیاتر بۆ خێراکردنی گەشت",
            perkEn: "Extra saved favorite places for faster booking"
        ),
        YabaBadgeDefinition(
            id: "iraq_explorer",
            role: .passenger,
            tier: .diamond,
            icon: "globe.europe.africa.fill",
            titleAr: "ابن المحافظات",
            titleCkb: "گەڕیدەی پارێزگاکان",
            titleEn: "Governorates Explorer",
            criteriaAr: "استخدام التطبيق في أكثر من محافظة",
            criteriaCkb: "بەکارهێنانی بەرنامەکە لە زیاتر لە پارێزگایەک",
            criteriaEn: "Riding across multiple Iraqi governorates",
            perkAr: "خريطة العراق مصغرة مع عدّاد المحافظات",
            perkCkb: "نەخشەی بچووکی عێراق لەگەڵ ژمێرەری پارێزگاکان",
            perkEn: "Mini Iraq map badge with governorates counter"
        ),
        YabaBadgeDefinition(
            id: "loyal_companion",
            role: .passenger,
            tier: .gold,
            icon: "shield.checkered",
            titleAr: "الضلع الوفي",
            titleCkb: "هاوڕێی دڵسۆز",
            titleEn: "Loyal Companion",
            criteriaAr: "إتمام سنة كاملة مع يابه",
            criteriaCkb: "تەواوکردنی یەک ساڵی تەواو لەگەڵ یابە",
            criteriaEn: "1 full year riding with YABA",
            perkAr: "شارة دائمة + أولوية استجابة الدعم الفني",
            perkCkb: "نیشانەی هەمیشەیی + پێشینەی وەڵامدانەوەی پشتگیری",
            perkEn: "Permanent badge + priority support response"
        )
    ]

    public static func all(for role: YabaBadgeRole) -> [YabaBadgeDefinition] {
        role == .captain ? captainBadges : passengerBadges
    }

    public static func definition(idOrTitle raw: String, role: YabaBadgeRole? = nil) -> YabaBadgeDefinition? {
        let key = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let pool = role.map(all(for:)) ?? (captainBadges + passengerBadges)
        return pool.first {
            $0.id.lowercased() == key
                || $0.titleAr.lowercased() == key
                || $0.titleEn.lowercased() == key
        }
    }
}

public struct YabaBadgeItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let earned: Bool
    public let progressText: String?
    public let earnedAt: String?

    enum CodingKeys: String, CodingKey {
        case id
        case badgeId = "badge_id"
        case earned
        case progressText = "progress_text"
        case earnedAt = "earned_at"
    }

    public init(id: String, earned: Bool, progressText: String? = nil, earnedAt: String? = nil) {
        self.id = id
        self.earned = earned
        self.progressText = progressText
        self.earnedAt = earnedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id)
            ?? c.decodeNonBlankStringIfPresent(forKey: .badgeId)
            ?? ""
        self.earned = c.decodeFlexibleBoolIfPresent(forKey: .earned) ?? false
        self.progressText = c.decodeNonBlankStringIfPresent(forKey: .progressText)
        self.earnedAt = c.decodeNonBlankStringIfPresent(forKey: .earnedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(earned, forKey: .earned)
        try c.encodeIfPresent(progressText, forKey: .progressText)
        try c.encodeIfPresent(earnedAt, forKey: .earnedAt)
    }
}

public struct YabaBadgesEnvelope: Decodable, Sendable {
    public let ok: Bool
    public let badges: [YabaBadgeItem]?
}

public struct SpinWheelReward: Decodable, Sendable, Equatable {
    public let rewardKey: String
    public let titleAr: String
    public let titleEn: String
    public let remainingSpins: Int

    enum CodingKeys: String, CodingKey {
        case rewardKey = "reward_key"
        case titleAr = "title_ar"
        case titleEn = "title_en"
        case remainingSpins = "remaining_spins"
    }

    public init(rewardKey: String, titleAr: String, titleEn: String, remainingSpins: Int) {
        self.rewardKey = rewardKey
        self.titleAr = titleAr
        self.titleEn = titleEn
        self.remainingSpins = remainingSpins
    }
}

public struct SpinWheelEnvelope: Decodable, Sendable {
    public let ok: Bool
    public let reward: SpinWheelReward?
}

public struct DistrictKingEntry: Decodable, Sendable, Equatable, Identifiable {
    public var id: String { "\(zoneNameAr)_\(rank)" }
    public let rank: Int
    public let zoneNameAr: String
    public let holderName: String
    public let tripsCount: Int
    public let isCurrentUser: Bool

    enum CodingKeys: String, CodingKey {
        case rank
        case zoneNameAr = "zone_name_ar"
        case holderName = "holder_name"
        case tripsCount = "trips_count"
        case isCurrentUser = "is_current_user"
    }
}

public struct DistrictKingsEnvelope: Decodable, Sendable {
    public let ok: Bool
    public let kings: [DistrictKingEntry]?
}

// MARK: - Mutual Badge Pill (with optional Shimmer)

public struct YabaBadgePillView: View {
    @Environment(\.yabaLanguage) private var language
    let badge: YabaBadgeDefinition
    var compact: Bool = true
    var shimmer: Bool = false

    @State private var shimmerPhase: CGFloat = -0.8

    public init(badge: YabaBadgeDefinition, compact: Bool = true, shimmer: Bool = false) {
        self.badge = badge
        self.compact = compact
        self.shimmer = shimmer
    }

    public var body: some View {
        let accent = Color(hex: badge.tier.accentHex)
        HStack(spacing: 4) {
            Image(systemName: badge.icon)
                .font(.system(size: compact ? 10 : 12, weight: .bold))
                .foregroundColor(accent)
            Text(badge.title(for: language))
                .font(compact ? YabaTypography.labelSmallBold : YabaTypography.labelMediumBold)
                .foregroundColor(accent)
                .lineLimit(1)
        }
        .padding(.horizontal, compact ? 7 : 10)
        .padding(.vertical, compact ? 3 : 5)
        .background(Capsule().fill(accent.opacity(0.14)))
        .overlay(
            Capsule()
                .stroke(accent.opacity(0.42), lineWidth: 1)
        )
        .overlay {
            if shimmer {
                GeometryReader { geo in
                    LinearGradient(
                        colors: [.clear, .white.opacity(0.45), .clear],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .frame(width: max(24, geo.size.width * 0.45))
                    .offset(x: shimmerPhase * geo.size.width)
                }
                .clipShape(Capsule())
                .allowsHitTesting(false)
                .onAppear {
                    withAnimation(.linear(duration: 2.2).repeatForever(autoreverses: false)) {
                        shimmerPhase = 1.4
                    }
                }
            }
        }
    }
}

// MARK: - Shareable Story Card for Earned Badges / VIP

public struct YabaBadgeShareCardView: View {
    @Environment(\.yabaLanguage) private var language
    let holderName: String
    let role: YabaBadgeRole
    let vipLevel: Int
    let earnedBadges: [YabaBadgeDefinition]

    public init(holderName: String, role: YabaBadgeRole, vipLevel: Int, earnedBadges: [YabaBadgeDefinition]) {
        self.holderName = holderName
        self.role = role
        self.vipLevel = vipLevel
        self.earnedBadges = earnedBadges
    }

    public var body: some View {
        VStack(spacing: 14) {
            HStack {
                YabaBrandWordmark(lightOnDark: true, isEnglish: language == .english, width: 84, height: 34, customColor: Color(hex: 0xF5D061))
                Spacer()
                Text("VIP \(vipLevel)")
                    .font(YabaTypography.labelLargeExtraBold)
                    .foregroundColor(Color(hex: 0x111111))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xF5D061), Color(hex: 0xC89B3C)], startPoint: .topLeading, endPoint: .bottomTrailing)))
            }

            Image(systemName: role == .captain ? "shield.lefthalf.filled.badge.checkmark" : "crown.fill")
                .font(.system(size: 42, weight: .bold))
                .foregroundColor(Color(hex: 0xF5D061))

            Text(holderName.isEmpty ? language.tr("بطل يابه", "YABA Champion") : holderName)
                .font(YabaTypography.headlineSmall)
                .foregroundColor(.white)
                .lineLimit(1)

            Text(
                role == .captain
                    ? language.tr("أوسمة الثقة والتميز • كابتن يابه", "Trust & Excellence Medals • YABA Captain")
                    : language.tr("أوسمة التميز والأولوية • راكب يابه", "Priority & Prestige Medals • YABA Rider")
            )
            .font(YabaTypography.labelMedium)
            .foregroundColor(Color(hex: 0xCBD5E1))

            FlowBadgesWrap(badges: earnedBadges)
        }
        .padding(20)
        .frame(width: 300)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex: 0x0B0E14), Color(hex: 0x162421), Color(hex: 0x0B0E14)], startPoint: .topLeading, endPoint: .bottomTrailing))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(LinearGradient(colors: [Color(hex: 0xF5D061), Color(hex: 0x00B4A6).opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
        )
    }
}

private struct FlowBadgesWrap: View {
    let badges: [YabaBadgeDefinition]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 115), spacing: 6)], spacing: 6) {
            ForEach(badges.prefix(6)) { badge in
                YabaBadgePillView(badge: badge, compact: true, shimmer: false)
            }
        }
    }
}
