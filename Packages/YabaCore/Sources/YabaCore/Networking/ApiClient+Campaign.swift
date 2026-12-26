import Foundation

public extension ApiClient {
    func fetchCampaignTime() async -> CampaignTimeResponse? {
        try? await send(
            path: YabaEndpoints.Parity.campaignTime,
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
    }

    func fetchCampaignConfig() async -> CampaignConfigResponse? {
        let appType = config.appTarget == .captain ? "CAPTAIN" : "PASSENGER"
        return try? await send(
            path: YabaEndpoints.Parity.campaignConfig(appType: appType),
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
    }

    func authorizeCampaignPlayback(campaignId: String) async -> CampaignAuthorizationResponse? {
        struct Req: Encodable {
            let campaignId: String
            let appType: String
            enum CodingKeys: String, CodingKey {
                case campaignId = "campaign_id"
                case appType = "app_type"
            }
        }
        let appType = config.appTarget == .captain ? "CAPTAIN" : "PASSENGER"
        return try? await send(
            path: YabaEndpoints.Parity.campaignAuthorize,
            method: "POST",
            body: Req(campaignId: campaignId, appType: appType),
            requireUserToken: true
        )
    }

    func reportCampaignEvent(_ event: String, campaignId: String, sessionId: String? = nil) async {
        struct Req: Encodable {
            let campaignId: String
            let sessionId: String?
            enum CodingKeys: String, CodingKey {
                case campaignId = "campaign_id"
                case sessionId = "session_id"
            }
        }
        let _: EmptyCodable? = try? await send(
            path: YabaEndpoints.Parity.campaignEvent(event),
            method: "POST",
            body: Req(campaignId: campaignId, sessionId: sessionId),
            requireUserToken: true
        )
    }
}
