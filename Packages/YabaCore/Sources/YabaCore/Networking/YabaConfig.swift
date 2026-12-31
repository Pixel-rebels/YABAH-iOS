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
        environment: YabaEnvironment = Self.resolvedBuildEnvironment(),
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
            self.versionCode = appTarget == .passenger ? 36 : 23
        }
    }

    /// Resolves active environment from `Info.plist` (`YABA_ENVIRONMENT = prod|dev`) with a safe default.
    public static func resolvedEnvironment(default fallback: YabaEnvironment = .dev) -> YabaEnvironment {
        if let raw = Bundle.main.object(forInfoDictionaryKey: "YABA_ENVIRONMENT") as? String {
            let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if normalized == "prod" || normalized == "production" {
                return .prod
            }
            if normalized == "dev" || normalized == "staging" {
                return .dev
            }
        }
        return fallback
    }

    /// Build-aware environment: `DEBUG` builds default to `.dev`; `Release` builds default to `.prod`
    /// unless explicitly overridden at build time via `Info.plist` (`YABA_ENVIRONMENT`).
    public static func resolvedBuildEnvironment() -> YabaEnvironment {
        #if DEBUG
        return resolvedEnvironment(default: .dev)
        #else
        return resolvedEnvironment(default: .prod)
        #endif
    }

    public static func defaultBaseURL(for environment: YabaEnvironment) -> URL {
        var components = URLComponents()
        components.scheme = "https"
        if let plistURL = configuredInfoPlistHTTPSURL(forKey: "YABA_API_BASE_URL"),
           let host = plistURL.host?.lowercased(),
           (environment == .dev || !host.contains("api-dev.")),
           !host.contains("localhost"),
           !host.contains("127.0.0.1") {
            return plistURL
        }
        switch environment {
        case .dev:
            components.host = "api-dev.yaba.taxi"
        case .prod:
            components.host = "api.yaba.taxi"
        }
        return components.url ?? URL(fileURLWithPath: "/")
    }

    /// Cloudflare Worker secure document upload gateway (`uploads-dev.yaba.taxi` / `uploads.yaba.taxi`).
    public var uploadGatewayBaseURL: URL {
        if let plistURL = Self.configuredInfoPlistHTTPSURL(forKey: "YABA_UPLOAD_GATEWAY_URL"),
           let host = plistURL.host?.lowercased(),
           !host.contains("localhost"),
           !host.contains("127.0.0.1") {
            return plistURL
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = environment == .dev ? "uploads-dev.yaba.taxi" : "uploads.yaba.taxi"
        return components.url ?? URL(string: "https://uploads.yaba.taxi")!
    }

    public static func defaultPublishableKey(for environment: YabaEnvironment) -> String {
        switch environment {
        case .dev, .prod:
            if let key = configuredInfoPlistString(forKey: "YABA_PUBLISHABLE_KEY") {
                return key
            }
            return ""
        }
    }

    private static func configuredInfoPlistString(forKey key: String) -> String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: key) as? String else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.hasPrefix("$("),
              !trimmed.contains("REPLACE_WITH_") else {
            return nil
        }
        return trimmed
    }

    private static func configuredInfoPlistHTTPSURL(forKey key: String) -> URL? {
        guard let raw = configuredInfoPlistString(forKey: key),
              let url = URL(string: raw),
              url.scheme?.lowercased() == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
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
