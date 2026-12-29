import XCTest
@testable import YabaCore

final class MedalsTests: XCTestCase {
    func testAllTwelveMedalsHaveBundledTierAssetsAndSignatures() {
        XCTAssertEqual(YabaMedalsAssetCatalog.allPassengerMedalCodes.count, 6)
        XCTAssertEqual(YabaMedalsAssetCatalog.allCaptainMedalCodes.count, 6)
        XCTAssertEqual(YabaMedalsAssetCatalog.allMedalCodes.count, 12)

        for code in YabaMedalsAssetCatalog.allMedalCodes {
            let sig = YabaMedalsAssetCatalog.signature(for: code)
            XCTAssertFalse(sig.sfSymbol.isEmpty, "Missing SF Symbol fallback for \(code)")
            XCTAssertTrue(sig.primaryHex.hasPrefix("#"), "Invalid primary hex for \(code)")
            XCTAssertFalse(sig.chimeHz.isEmpty, "Missing chime notes for \(code)")
            for tier in 1...4 {
                XCTAssertNotNil(
                    YabaMedalsAssetCatalog.resourceURL(slugOrCode: code, tier: tier),
                    "Missing bundled WebP resource for \(code) tier \(tier)"
                )
            }
        }
    }

    func testDecodeMedalsDashboardAndReferralClaimResponse() throws {
        let json = """
        {
          "ok": true,
          "already_claimed": false,
          "message_ar": "تم ربط كود الدعوة بنجاح!",
          "medals_data": {
            "ok": true,
            "role": "passenger",
            "platform": "ios",
            "referral_code": "YABA123456P",
            "vip_level": 3,
            "vip_xp": 500,
            "total_medals": 1,
            "unlocked_medals_count": 0,
            "total_tiers": 4,
            "total_tiers_unlocked": 0,
            "system_settings": {
              "feature_enabled": true,
              "global_enabled": true,
              "animations_enabled": true,
              "sounds_enabled": true,
              "unlock_showcase_enabled": true,
              "packages_currently_active": false,
              "min_app_version_ios": null,
              "announcement_ar": null,
              "announcement_en": null
            },
            "active_perks": {
              "general_discount_pct": 0,
              "external_discount_pct": 0,
              "free_waiting_minutes": 3,
              "night_free_waiting_minutes": 3,
              "peak_price_locks_per_month": 0,
              "cancel_waivers_per_month": 0
            },
            "medals": [
              {
                "medal_code": "pax_raee_aldiwan",
                "role": "passenger",
                "sort_order": 1,
                "name_ar": "راعي الديوان",
                "name_en": "Diwan Patron",
                "subtitle_ar": "دعوة الأهل والأصدقاء",
                "how_it_works_ar": "شارك كود الدعوة",
                "metric_type": "qualified_referrals",
                "asset_slug": "medal_pax_raee_aldiwan",
                "current_value": 0,
                "unlocked_tier": 0,
                "is_unlocked": false,
                "is_maxed": false,
                "current_tier_title_ar": "مقفل",
                "current_tier_badge_ar": "غير مكتسب بعد",
                "next_threshold": 3,
                "remaining_to_next": 3,
                "progress_pct": 0,
                "next_condition_ar": "دعوة 3 أشخاص",
                "tiers": [
                  {
                    "tier": 1,
                    "tier_key": "bronze",
                    "tier_badge_ar": "برونزي",
                    "title_ar": "مِضيف",
                    "threshold": 3,
                    "condition_ar": "دعوة 3 أشخاص",
                    "reward_ar": "خصم دائم 1%"
                  }
                ]
              }
            ]
          }
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(YabaMedalReferralClaimResponse.self, from: json)
        XCTAssertTrue(decoded.ok)
        XCTAssertEqual(decoded.medalsData?.referralCode, "YABA123456P")
        XCTAssertEqual(decoded.medalsData?.vipLevel, 3)
        XCTAssertEqual(decoded.medalsData?.medals.first?.medalCode, "pax_raee_aldiwan")
    }
}
