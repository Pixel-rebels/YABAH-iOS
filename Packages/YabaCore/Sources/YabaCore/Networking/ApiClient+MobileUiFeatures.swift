import Foundation

/// CEO-controlled global mobile UI visibility flags (`GET /api/v1/app/ui-features`).
public struct MobileUiFeaturesConfig: Codable, Equatable, Sendable {
    public let walletEnabled: Bool
    public let vipCenterEnabled: Bool
    public let offersEnabled: Bool

    public init(
        walletEnabled: Bool = true,
        vipCenterEnabled: Bool = true,
        offersEnabled: Bool = true
    ) {
        self.walletEnabled = walletEnabled
        self.vipCenterEnabled = vipCenterEnabled
        self.offersEnabled = offersEnabled
    }

    enum CodingKeys: String, CodingKey {
        case walletEnabled = "wallet_enabled"
        case vipCenterEnabled = "vip_center_enabled"
        case offersEnabled = "offers_enabled"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.walletEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .walletEnabled)) ?? true
        self.vipCenterEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .vipCenterEnabled)) ?? true
        self.offersEnabled = (try? c.decodeIfPresent(Bool.self, forKey: .offersEnabled)) ?? true
    }

    private static func cacheKey(role: String, field: String) -> String {
        let cleanRole = role.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "captain"
            ? "captain"
            : "passenger"
        return "yaba_ceo_ui_feat_\(cleanRole)_\(field)"
    }

    public static func loadCached(role: String) -> MobileUiFeaturesConfig {
        let d = UserDefaults.standard
        let wKey = cacheKey(role: role, field: "wallet")
        let vKey = cacheKey(role: role, field: "vip_center")
        let oKey = cacheKey(role: role, field: "offers")
        return MobileUiFeaturesConfig(
            walletEnabled: d.object(forKey: wKey) == nil ? true : d.bool(forKey: wKey),
            vipCenterEnabled: d.object(forKey: vKey) == nil ? true : d.bool(forKey: vKey),
            offersEnabled: d.object(forKey: oKey) == nil ? true : d.bool(forKey: oKey)
        )
    }

    public func saveCached(role: String) {
        let d = UserDefaults.standard
        d.set(walletEnabled, forKey: Self.cacheKey(role: role, field: "wallet"))
        d.set(vipCenterEnabled, forKey: Self.cacheKey(role: role, field: "vip_center"))
        d.set(offersEnabled, forKey: Self.cacheKey(role: role, field: "offers"))
    }
}

public struct MobileUiFeaturesEnvelope: Decodable, Sendable {
    public let ok: Bool?
    public let features: MobileUiFeaturesConfig?
}

public extension ApiClient {
    func fetchMobileUiFeatures(role: String? = nil) async -> MobileUiFeaturesConfig? {
        let rawRole = (role ?? config.appTarget.rawValue)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
        let effectiveRole = rawRole == "captain" ? "captain" : "passenger"
        do {
            let env: MobileUiFeaturesEnvelope = try await send(
                path: "api/v1/app/ui-features?role=\(effectiveRole)&platform=ios",
                method: "GET",
                body: Optional<EmptyCodable>.none,
                requireUserToken: false
            )
            if let cfg = env.features {
                cfg.saveCached(role: effectiveRole)
                return cfg
            }
            return nil
        } catch {
            return nil
        }
    }
}
