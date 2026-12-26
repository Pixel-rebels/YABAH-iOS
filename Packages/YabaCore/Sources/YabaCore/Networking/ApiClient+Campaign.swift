import Foundation

/// Thread-safe client synchronizing New Year 2027 campaign clock & playback across Android and iOS (`/campaign/*`).
public actor NewYearCampaignClient {
    private let apiClient: ApiClient

    public init(apiClient: ApiClient) {
        self.apiClient = apiClient
    }

    public func fetchServerTimeOffsetMs() async -> Int64 {
        let beforeMs = Int64(Date().timeIntervalSince1970 * 1000)
        guard let t = await apiClient.fetchCampaignTime() else { return 0 }
        let afterMs = Int64(Date().timeIntervalSince1970 * 1000)
        return t.serverTimeEpochMs - ((beforeMs + afterMs) / 2)
    }

    public func fetchConfig() async -> CampaignConfigResponse? {
        await apiClient.fetchCampaignConfig()
    }

    public func authorizePlayback(campaignId: String) async -> CampaignAuthorizationResponse? {
        await apiClient.authorizeCampaignPlayback(campaignId: campaignId)
    }

    public func reportEvent(_ event: String, campaignId: String, sessionId: String? = nil) async {
        await apiClient.reportCampaignEvent(event, campaignId: campaignId, sessionId: sessionId)
    }
}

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
