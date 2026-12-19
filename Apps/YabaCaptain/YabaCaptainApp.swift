import SwiftUI
import YabaCore

@main
struct YabaCaptainApp: App {
    @StateObject private var sessionStore = CaptainSessionStore()

    init() {
        YabaTypography.registerBundledFontsIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            YabaTheme(language: sessionStore.language) {
                Group {
                    if sessionStore.currentSession != nil {
                        CaptainHomeView()
                            .environmentObject(sessionStore)
                    } else {
                        CaptainAuthView()
                            .environmentObject(sessionStore)
                    }
                }
                .task {
                    await sessionStore.restoreSession()
                }
            }
        }
    }
}

@MainActor
final class CaptainSessionStore: ObservableObject {
    @Published var currentSession: UserSession?
    @Published var language: YabaAppLanguage = .arabic

    let config: YabaConfig
    let apiClient: ApiClient
    let realtimeClient: PhoenixWebSocketClient

    init() {
        let cfg = YabaConfig(
            environment: .dev,
            appTarget: .captain,
            bundleIdentifier: "Captain.Yaba.Taxi"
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

    func signOut() async {
        try? await apiClient.signOut()
        await realtimeClient.stop()
        currentSession = nil
    }
}
