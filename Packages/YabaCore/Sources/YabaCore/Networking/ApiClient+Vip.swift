import Foundation

public extension ApiClient {
    func fetchVipStatus(role: String? = nil) async throws -> UserVipStatus {
        struct Req: Encodable {
            let action = "get_status"
            let role: String
        }
        let targetRole = role ?? config.appTarget.rawValue
        let env: VipStatusEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiVip,
            method: "POST",
            body: Req(role: targetRole),
            requireUserToken: true
        )
        return env.vip ?? UserVipStatus(role: targetRole)
    }

    func claimVipReferral(code: String) async throws -> Bool {
        struct Req: Encodable {
            let action = "claim_referral"
            let referralCode: String
            enum CodingKeys: String, CodingKey {
                case action
                case referralCode = "referral_code"
            }
        }
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard trimmed.count >= 5 else { return false }
        let env: VipActionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiVip,
            method: "POST",
            body: Req(referralCode: trimmed),
            requireUserToken: true
        )
        return env.ok
    }

    func addTrustedCaptain(captainId: String) async throws {
        struct Req: Encodable {
            let action = "add_trusted_captain"
            let captainId: String
            enum CodingKeys: String, CodingKey {
                case action
                case captainId = "captain_id"
            }
        }
        guard UUID(uuidString: captainId) != nil else {
            throw ApiError.invalidURL
        }
        let _: VipActionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiVip,
            method: "POST",
            body: Req(captainId: captainId),
            requireUserToken: true
        )
    }

    func fetchBadges(role: String? = nil) async throws -> [YabaBadgeItem] {
        struct Req: Encodable {
            let action = "get_badges"
            let role: String
        }
        let targetRole = role ?? config.appTarget.rawValue
        let env: YabaBadgesEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiVip,
            method: "POST",
            body: Req(role: targetRole),
            requireUserToken: true
        )
        return env.badges ?? []
    }

    /// Server-authoritative Spin & Win wheel (`unredeemed_spins` decremented strictly on server).
    func spinVipWheel(role: String? = nil) async throws -> SpinWheelReward? {
        struct Req: Encodable {
            let action = "spin_wheel"
            let role: String
        }
        let targetRole = role ?? config.appTarget.rawValue
        let env: SpinWheelEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiVip,
            method: "POST",
            body: Req(role: targetRole),
            requireUserToken: true
        )
        return env.reward
    }

    func fetchDistrictKings(role: String? = nil) async throws -> [DistrictKingEntry] {
        struct Req: Encodable {
            let action = "get_zone_kings"
            let role: String
        }
        let targetRole = role ?? config.appTarget.rawValue
        let env: DistrictKingsEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiVip,
            method: "POST",
            body: Req(role: targetRole),
            requireUserToken: true
        )
        return env.kings ?? []
    }
}
