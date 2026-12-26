import SwiftUI
#if canImport(AVKit)
import AVKit
#endif

public struct NewYearCampaignBannerView: View {
    @Environment(\.yabaLanguage) private var language
    @Environment(\.openURL) private var openURL

    public let apiClient: ApiClient
    public let refreshKey: String

    @State private var campaign: CampaignConfigResponse?
    @State private var serverOffsetMs: Int64 = 0
    @State private var dismissed: Bool = false
    @State private var isLoadingPlayback: Bool = false
    @State private var playbackAuth: CampaignAuthorizationResponse?
    @State private var showPlayerSheet: Bool = false

    public init(apiClient: ApiClient, refreshKey: String = "default") {
        self.apiClient = apiClient
        self.refreshKey = refreshKey
    }

    public var body: some View {
        Group {
            if !dismissed, let campaign, campaign.enabled {
                let title = (language == .english && !campaign.titleEn.isEmpty) ? campaign.titleEn : campaign.titleAr
                let staticSubtitle = (language == .english ? campaign.subtitleEn : campaign.subtitleAr)

                HStack(spacing: 10) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundColor(YabaColors.historicGold)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(YabaTypography.labelLargeExtraBold)
                            .foregroundColor(.white)
                            .lineLimit(1)
                        if let staticSubtitle, !staticSubtitle.isEmpty {
                            Text(staticSubtitle)
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(YabaColors.sandBeigeLight)
                                .lineLimit(1)
                        } else if let targetMs = campaign.targetEpochMs {
                            CampaignServerCountdownText(targetEpochMs: targetMs, serverOffsetMs: serverOffsetMs)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    if campaign.playbackReady {
                        Button {
                            Task { await launchPlayback(campaignId: campaign.campaignId) }
                        } label: {
                            Text(isLoadingPlayback ? "..." : language.tr("شاهد", "Watch"))
                                .font(YabaTypography.labelSmallExtraBold)
                                .foregroundColor(.black)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(YabaColors.historicGold))
                        }
                        .buttonStyle(.plain)
                        .disabled(isLoadingPlayback)
                    }

                    Button {
                        dismissed = true
                        Task {
                            await apiClient.reportCampaignEvent("dismissed", campaignId: campaign.campaignId)
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white.opacity(0.8))
                            .padding(4)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(YabaColors.baghdadGreenDeep.opacity(0.95))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(YabaColors.historicGold.opacity(0.65), lineWidth: 1)
                )
            }
        }
        .task(id: refreshKey) {
            await loadCampaign()
        }
        .sheet(isPresented: $showPlayerSheet) {
            if let urlStr = playbackAuth?.playbackUrl, let url = URL(string: urlStr) {
                #if canImport(AVKit)
                NavigationStack {
                    VideoPlayer(player: AVPlayer(url: url))
                        .ignoresSafeArea(edges: .bottom)
                        .navigationTitle(campaign?.titleAr ?? "YABA 2027")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .cancellationAction) {
                                Button(language.tr("إغلاق", "Close")) {
                                    showPlayerSheet = false
                                    if let cId = playbackAuth?.campaignId {
                                        Task { await apiClient.reportCampaignEvent("complete", campaignId: cId, sessionId: playbackAuth?.sessionId) }
                                    }
                                }
                            }
                        }
                }
                #else
                Color.clear.onAppear {
                    openURL(url)
                    showPlayerSheet = false
                }
                #endif
            }
        }
    }

    private func loadCampaign() async {
        let client = NewYearCampaignClient(apiClient: apiClient)
        serverOffsetMs = await client.fetchServerTimeOffsetMs()
        if let cfg = await client.fetchConfig() {
            campaign = cfg
        }
    }

    private func launchPlayback(campaignId: String) async {
        isLoadingPlayback = true
        defer { isLoadingPlayback = false }
        let client = NewYearCampaignClient(apiClient: apiClient)
        if let auth = await client.authorizePlayback(campaignId: campaignId) {
            playbackAuth = auth
            await client.reportEvent("started", campaignId: auth.campaignId, sessionId: auth.sessionId)
            showPlayerSheet = true
        }
    }
}

private struct CampaignServerCountdownText: View {
    @Environment(\.yabaLanguage) private var language
    let targetEpochMs: Int64
    let serverOffsetMs: Int64

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let nowMs = Int64(context.date.timeIntervalSince1970 * 1000) + serverOffsetMs
            let diffSec = max(0, (targetEpochMs - nowMs) / 1000)
            if diffSec > 0 {
                let days = diffSec / 86_400
                let hours = (diffSec % 86_400) / 3_600
                let mins = (diffSec % 3_600) / 60
                let secs = diffSec % 60
                let hms = String(format: "%02d:%02d:%02d", hours, mins, secs)
                Text(language.tr("باقي \(days) يوم • \(hms)", "\(days)d • \(hms) remaining"))
                    .font(YabaTypography.labelSmall)
                    .foregroundColor(YabaColors.sandBeigeLight)
                    .yabaTabularNumerals()
                    .lineLimit(1)
            }
        }
    }
}
