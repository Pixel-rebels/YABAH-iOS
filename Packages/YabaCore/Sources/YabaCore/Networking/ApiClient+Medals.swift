import Foundation

/// iOS client extension consuming the Admin-controlled YABA Medals backend (`platform = "ios"`).
public extension ApiClient {
    struct MedalsRequestPayload: Encodable, Sendable {
        public let action: String
        public let role: String
        public let platform: String
        public let referral_code: String?
    }

    func fetchMedalsConfig(role: String? = nil) async throws -> YabaMedalsSystemSettings {
        let rawRole = (role ?? config.appTarget.rawValue).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let effectiveRole = rawRole == "captain" ? "captain" : "passenger"
        return try await send(
            path: "api/v1/medals/config?role=\(effectiveRole)&platform=ios",
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: false
        )
    }

    func fetchMedals(role: String? = nil) async throws -> YabaMedalsDashboard {
        let rawRole = (role ?? config.appTarget.rawValue).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let effectiveRole = rawRole == "captain" ? "captain" : "passenger"
        return try await send(
            path: "functions/v1/taxi-medals",
            method: "POST",
            body: MedalsRequestPayload(
                action: "get_medals",
                role: effectiveRole,
                platform: "ios",
                referral_code: nil
            ),
            requireUserToken: true
        )
    }

    func claimMedalReferral(code: String, role: String? = nil) async throws -> YabaMedalReferralClaimResponse {
        let rawRole = (role ?? config.appTarget.rawValue).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let effectiveRole = rawRole == "captain" ? "captain" : "passenger"
        return try await send(
            path: "functions/v1/taxi-medals",
            method: "POST",
            body: MedalsRequestPayload(
                action: "claim_referral",
                role: effectiveRole,
                platform: "ios",
                referral_code: code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            ),
            requireUserToken: true
        )
    }
}
