import SwiftUI
import YabaCore
#if canImport(MapboxMaps)
import MapboxMaps
#endif

@main
struct YabaPassengerApp: App {
    @StateObject private var sessionStore = PassengerSessionStore()

    init() {
        YabaTypography.registerBundledFontsIfNeeded()
        Self.configureMapboxTokenFromEnvironmentOrPlist()
    }

    var body: some Scene {
        WindowGroup {
            YabaTheme(language: sessionStore.language) {
                Group {
                    if sessionStore.currentSession != nil {
                        PassengerHomeView()
                            .environmentObject(sessionStore)
                    } else {
                        PassengerAuthView()
                            .environmentObject(sessionStore)
                    }
                }
                .task {
                    await sessionStore.restoreSession()
                    await sessionStore.refreshRemoteMapTokenIfMissing()
                }
            }
        }
    }

    /// Reads `MBXAccessToken` safely from `Bundle.main` (`Info.plist`) or environment without hardcoding secrets.
    private static func configureMapboxTokenFromEnvironmentOrPlist() {
        let plistToken = (Bundle.main.object(forInfoDictionaryKey: "MBXAccessToken") as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let envToken = (ProcessInfo.processInfo.environment["MAPBOX_ACCESS_TOKEN"]
            ?? ProcessInfo.processInfo.environment["MBXAccessToken"])?
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let resolved = [plistToken, envToken]
            .compactMap { $0 }
            .first { token in
                !token.isEmpty
                    && !token.contains("$(")
                    && !token.contains("YOUR_")
                    && !token.contains("REPLACE_WITH")
            }

        #if canImport(MapboxMaps)
        if let resolved {
            MapboxOptions.accessToken = resolved
        }
        #endif
    }
}

@MainActor
final class PassengerSessionStore: ObservableObject {
    @Published var currentSession: UserSession?
    @Published var language: YabaAppLanguage = .arabic

    let config: YabaConfig
    let apiClient: ApiClient
    let realtimeClient: PhoenixWebSocketClient
    let placesSearchService = BaghdadPlacesSearchService()

    init() {
        let cfg = YabaConfig(
            environment: .dev,
            appTarget: .passenger,
            bundleIdentifier: "yaba.taxi"
        )
        let client = ApiClient(config: cfg)
        self.config = cfg
        self.apiClient = client
        self.realtimeClient = PhoenixWebSocketClient(
            config: cfg,
            authInterceptor: client.authInterceptor
        )
    }

    func restoreSession() async {
        currentSession = await apiClient.currentSession()
    }

    /// Falls back to backend `taxi-map-config` public token when `MBXAccessToken` is not injected at build time.
    func refreshRemoteMapTokenIfMissing() async {
        #if canImport(MapboxMaps)
        guard MapboxOptions.accessToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return
        }
        if let cfg = try? await apiClient.fetchMapConfig(), !cfg.publicToken.isEmpty {
            MapboxOptions.accessToken = cfg.publicToken
        }
        #endif
    }

    func signOut() async {
        try? await apiClient.signOut()
        await realtimeClient.stop()
        currentSession = nil
    }
}
