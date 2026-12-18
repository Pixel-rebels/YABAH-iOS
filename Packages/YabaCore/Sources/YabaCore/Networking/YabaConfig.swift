import Foundation

public enum YabaEnvironment: String, Sendable {
    case dev
    case prod
}

public enum YabaAppTarget: String, Sendable {
    case passenger = "passenger"
    case captain = "captain"
}

/// Central network & environment configuration mirroring Android `build.gradle.kts` (`dev` flavor).
public struct YabaConfig: Sendable {
    public let environment: YabaEnvironment
    public let appTarget: YabaAppTarget
    public let baseURL: URL
    public let publishableKey: String
    public let bundleIdentifier: String
    public let versionCode: Int

    public init(
        environment: YabaEnvironment = .dev,
        appTarget: YabaAppTarget,
        baseURL: URL? = nil,
        publishableKey: String? = nil,
        bundleIdentifier: String,
        versionCode: Int? = nil
    ) {
        self.environment = environment
        self.appTarget = appTarget
        self.baseURL = baseURL ?? Self.defaultBaseURL(for: environment)
        self.publishableKey = publishableKey ?? Self.defaultPublishableKey(for: environment)
        self.bundleIdentifier = bundleIdentifier
        if let versionCode {
            self.versionCode = versionCode
        } else if let buildStr = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
                  let parsed = Int(buildStr), parsed > 0 {
            self.versionCode = parsed
        } else {
            self.versionCode = appTarget == .passenger ? 23 : 20
        }
    }

    public static func defaultBaseURL(for environment: YabaEnvironment) -> URL {
        switch environment {
        case .dev:
            return URL(string: "https://api-dev.yaba.taxi")!
        case .prod:
            // Replace with production origin via Info.plist / xcconfig before App Store release.
            return URL(string: "https://api-dev.yaba.taxi")!
        }
    }

    public static func defaultPublishableKey(for environment: YabaEnvironment) -> String {
        switch environment {
        case .dev:
            return "yaba-aws-dev-public-client-token"
        case .prod:
            return ""
        }
    }

    /// Builds `wss://<origin>/realtime/v1/websocket?apikey=<key>&vsn=1.0.0` matching `TripRealtimeClient.websocketUrl`.
    public var realtimeWebSocketURL: URL? {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            return nil
        }
        guard components.scheme?.lowercased() == "https" else {
            return nil
        }
        components.scheme = "wss"
        components.path = "/realtime/v1/websocket"
        components.queryItems = [
            URLQueryItem(name: "apikey", value: publishableKey),
            URLQueryItem(name: "vsn", value: "1.0.0")
        ]
        return components.url
    }
}
