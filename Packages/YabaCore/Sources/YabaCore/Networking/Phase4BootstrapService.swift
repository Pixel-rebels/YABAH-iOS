import Foundation

// MARK: - Phase 4 Bootstrap & Remote-Control Models

public struct Phase4WheelSegment: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let labelAr: String
    public let labelKu: String?
    public let labelEn: String?
    public let rewardKey: String
    public let probabilityPct: Int

    enum CodingKeys: String, CodingKey {
        case id
        case labelAr = "label_ar"
        case labelKu = "label_ku"
        case labelEn = "label_en"
        case rewardKey = "reward_key"
        case probabilityPct = "probability_pct"
    }

    public init(
        id: String = "",
        labelAr: String = "",
        labelKu: String? = nil,
        labelEn: String? = nil,
        rewardKey: String = "",
        probabilityPct: Int = 0
    ) {
        self.id = id
        self.labelAr = labelAr
        self.labelKu = labelKu
        self.labelEn = labelEn
        self.rewardKey = rewardKey
        self.probabilityPct = probabilityPct
    }
}

public struct Phase4WheelConfig: Codable, Sendable, Equatable {
    public let isEnabled: Bool
    public let eligibilityTripsRequired: Int
    public let maxSpinsPerWeek: Int
    public let segments: [Phase4WheelSegment]

    enum CodingKeys: String, CodingKey {
        case isEnabled = "is_enabled"
        case eligibilityTripsRequired = "eligibility_trips_required"
        case maxSpinsPerWeek = "max_spins_per_week"
        case segments
    }

    public init(
        isEnabled: Bool = true,
        eligibilityTripsRequired: Int = 5,
        maxSpinsPerWeek: Int = 3,
        segments: [Phase4WheelSegment] = []
    ) {
        self.isEnabled = isEnabled
        self.eligibilityTripsRequired = eligibilityTripsRequired
        self.maxSpinsPerWeek = maxSpinsPerWeek
        self.segments = segments
    }
}

public struct Phase4MedalCatalogItem: Codable, Sendable, Identifiable, Equatable {
    public var id: String { code }
    public let levelNumber: Int
    public let code: String
    public let nameAr: String
    public let nameKu: String?
    public let nameEn: String?
    public let minTrips: Int
    public let minXp: Int
    public let iconUrl: String?

    enum CodingKeys: String, CodingKey {
        case levelNumber = "level_number"
        case code
        case nameAr = "name_ar"
        case nameKu = "name_ku"
        case nameEn = "name_en"
        case minTrips = "min_trips"
        case minXp = "min_xp"
        case iconUrl = "icon_url"
    }
}

public struct Phase4VehicleClassItem: Codable, Sendable, Identifiable, Equatable {
    public var id: String { code }
    public let code: String
    public let nameAr: String
    public let nameKu: String?
    public let nameEn: String?
    public let iconUrl: String?

    enum CodingKeys: String, CodingKey {
        case code
        case nameAr = "name_ar"
        case nameKu = "name_ku"
        case nameEn = "name_en"
        case iconUrl = "icon_url"
    }

    public init(
        code: String,
        nameAr: String,
        nameKu: String?,
        nameEn: String?,
        iconUrl: String?
    ) {
        self.code = code
        self.nameAr = nameAr
        self.nameKu = nameKu
        self.nameEn = nameEn
        self.iconUrl = iconUrl
    }

    public func localizedName(for language: YabaAppLanguage) -> String {
        switch language {
        case .arabic:
            return nameAr.isEmpty ? (nameEn ?? code) : nameAr
        case .kurdish:
            if let ku = nameKu, !ku.isEmpty { return ku }
            return nameAr.isEmpty ? (nameEn ?? code) : nameAr
        case .english:
            if let en = nameEn, !en.isEmpty { return en }
            return nameAr.isEmpty ? code : nameAr
        }
    }
}

public struct Phase4TransferMethod: Codable, Sendable, Identifiable, Equatable {
    public let id: String
    public let provider: String
    public let accountNumber: String
    public let accountHolderName: String

    enum CodingKeys: String, CodingKey {
        case id, provider
        case accountNumber = "account_number"
        case accountHolderName = "account_holder_name"
    }
}

public struct Phase4BootstrapState: Sendable, Equatable {
    public let appScope: String
    public let walletEnabled: Bool
    public let onlinePaymentGatewaysEnabled: Bool
    public let maintenanceMode: Bool
    public let maintenanceMessageAr: String?
    public let updateRequired: Bool
    public let updateMode: String
    public let vipEnabled: Bool
    public let vipGoalTrips: Int
    public let vipGoalLabel: String?
    public let referralsEnabled: Bool
    public let wheel: Phase4WheelConfig
    public let vehicleClasses: [Phase4VehicleClassItem]
    public let medals: [Phase4MedalCatalogItem]
    public let paymentTransferMethods: [Phase4TransferMethod]

    public init(
        appScope: String = "passenger",
        walletEnabled: Bool = false,
        onlinePaymentGatewaysEnabled: Bool = false,
        maintenanceMode: Bool = false,
        maintenanceMessageAr: String? = nil,
        updateRequired: Bool = false,
        updateMode: String = "none",
        vipEnabled: Bool = true,
        vipGoalTrips: Int = 10,
        vipGoalLabel: String? = nil,
        referralsEnabled: Bool = true,
        wheel: Phase4WheelConfig = Phase4WheelConfig(),
        vehicleClasses: [Phase4VehicleClassItem] = [],
        medals: [Phase4MedalCatalogItem] = [],
        paymentTransferMethods: [Phase4TransferMethod] = []
    ) {
        self.appScope = appScope
        self.walletEnabled = walletEnabled
        self.onlinePaymentGatewaysEnabled = onlinePaymentGatewaysEnabled
        self.maintenanceMode = maintenanceMode
        self.maintenanceMessageAr = maintenanceMessageAr
        self.updateRequired = updateRequired
        self.updateMode = updateMode
        self.vipEnabled = vipEnabled
        self.vipGoalTrips = max(1, vipGoalTrips)
        self.vipGoalLabel = vipGoalLabel
        self.referralsEnabled = referralsEnabled
        self.wheel = wheel
        self.vehicleClasses = vehicleClasses
        self.medals = medals
        self.paymentTransferMethods = paymentTransferMethods
    }
}

public struct Phase4WheelSpinResult: Sendable, Equatable {
    public let rewardKey: String
    public let titleAr: String
    public let titleKu: String?
    public let titleEn: String?
    public let winningSegmentId: String?
    public let segmentIndex: Int?
}

// MARK: - Raw Bootstrap Wire Payload

private struct BootstrapWirePayload: Decodable {
    struct ConfigObj: Decodable {
        let walletEnabled: Bool?
        let onlinePaymentGatewaysEnabled: Bool?
        enum CodingKeys: String, CodingKey {
            case walletEnabled = "wallet_enabled"
            case onlinePaymentGatewaysEnabled = "online_payment_gateways_enabled"
        }
    }
    struct OpsObj: Decodable {
        let maintenanceMode: Bool?
        let maintenanceMessageAr: String?
        let vipEnabled: Bool?
        let vipGoalTrips: Int?
        let vipGoalLabel: String?
        enum CodingKeys: String, CodingKey {
            case maintenanceMode = "maintenance_mode"
            case maintenanceMessageAr = "maintenance_message_ar"
            case vipEnabled = "vip_enabled"
            case vipGoalTrips = "vip_goal_trips"
            case vipGoalLabel = "vip_goal_label"
        }
    }

    let appScope: String?
    let config: ConfigObj?
    let ops: OpsObj?
    let onlinePaymentGatewaysEnabled: Bool?
    let updateRequired: Bool?
    let updateMode: String?
    let vipEnabled: Bool?
    let vipGoalTrips: Int?
    let vipGoalLabel: String?
    let referralsEnabled: Bool?
    let wheel: Phase4WheelConfig?
    let vehicleClasses: [Phase4VehicleClassItem]?
    let medals: [Phase4MedalCatalogItem]?
    let paymentTransferMethods: [Phase4TransferMethod]?

    enum CodingKeys: String, CodingKey {
        case appScope = "app_scope"
        case config, ops, wheel, medals
        case onlinePaymentGatewaysEnabled = "online_payment_gateways_enabled"
        case updateRequired = "update_required"
        case updateMode = "update_mode"
        case vipEnabled = "vip_enabled"
        case vipGoalTrips = "vip_goal_trips"
        case vipGoalLabel = "vip_goal_label"
        case referralsEnabled = "referrals_enabled"
        case vehicleClasses = "vehicle_classes"
        case paymentTransferMethods = "payment_transfer_methods"
    }

    func toState(defaultScope: String) -> Phase4BootstrapState {
        Phase4BootstrapState(
            appScope: appScope ?? defaultScope,
            walletEnabled: config?.walletEnabled ?? false,
            onlinePaymentGatewaysEnabled: onlinePaymentGatewaysEnabled ?? config?.onlinePaymentGatewaysEnabled ?? false,
            maintenanceMode: ops?.maintenanceMode ?? false,
            maintenanceMessageAr: ops?.maintenanceMessageAr,
            updateRequired: updateRequired ?? false,
            updateMode: updateMode ?? "none",
            vipEnabled: vipEnabled ?? ops?.vipEnabled ?? true,
            vipGoalTrips: max(1, vipGoalTrips ?? ops?.vipGoalTrips ?? 10),
            vipGoalLabel: vipGoalLabel ?? ops?.vipGoalLabel,
            referralsEnabled: referralsEnabled ?? true,
            wheel: wheel ?? Phase4WheelConfig(),
            vehicleClasses: vehicleClasses ?? [],
            medals: (medals ?? []).map {
                Phase4MedalCatalogItem(
                    levelNumber: $0.levelNumber,
                    code: $0.code,
                    nameAr: $0.nameAr,
                    nameKu: $0.nameKu,
                    nameEn: $0.nameEn,
                    minTrips: $0.minTrips,
                    minXp: $0.minXp,
                    iconUrl: Self.sanitizeHttps($0.iconUrl)
                )
            },
            paymentTransferMethods: paymentTransferMethods ?? []
        )
    }

    private static func sanitizeHttps(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty,
              let url = URL(string: raw),
              url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased(),
              host != "localhost",
              host != "127.0.0.1" else {
            return nil
        }
        return raw
    }
}

// MARK: - ApiClient P0 Remote-Control, Wheel, OTP Phone Change & Avatar Extensions

public extension ApiClient {
    func fetchPhase4Bootstrap(appScope: String) async -> Phase4BootstrapState? {
        let etagKey = "yaba_bootstrap_etag_\(appScope)"
        let dataKey = "yaba_bootstrap_json_\(appScope)"
        let path = YabaEndpoints.Parity.appBootstrap(appScope: appScope)
        let cleanPath = path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: cleanPath, relativeTo: config.baseURL)?.absoluteURL else {
            return nil
        }

        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.timeoutInterval = 12
        if let cachedEtag = UserDefaults.standard.string(forKey: etagKey), !cachedEtag.isEmpty {
            req.setValue(cachedEtag, forHTTPHeaderField: "If-None-Match")
        }

        do {
            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse else { return nil }
            if http.statusCode == 304,
               let cachedData = UserDefaults.standard.data(forKey: dataKey),
               let decoded = try? JSONDecoder().decode(BootstrapWirePayload.self, from: cachedData) {
                return decoded.toState(defaultScope: appScope)
            }
            if (200..<300).contains(http.statusCode),
               let decoded = try? JSONDecoder().decode(BootstrapWirePayload.self, from: data) {
                UserDefaults.standard.set(data, forKey: dataKey)
                if let newEtag = http.value(forHTTPHeaderField: "ETag"), !newEtag.isEmpty {
                    UserDefaults.standard.set(newEtag, forKey: etagKey)
                }
                return decoded.toState(defaultScope: appScope)
            }
        } catch {
            if let cachedData = UserDefaults.standard.data(forKey: dataKey),
               let decoded = try? JSONDecoder().decode(BootstrapWirePayload.self, from: cachedData) {
                return decoded.toState(defaultScope: appScope)
            }
        }
        return nil
    }

    func spinWheelV1(appScope: String) async throws -> Phase4WheelSpinResult {
        struct SpinReq: Encodable {
            let appScope: String
            let idempotencyKey: String
            enum CodingKeys: String, CodingKey {
                case appScope = "app_scope"
                case idempotencyKey = "idempotency_key"
            }
        }
        struct SpinResp: Decodable {
            let rewardKey: String?
            let winningSegmentId: String?
            let segmentIndex: Int?
            let segment: Phase4WheelSegment?
            enum CodingKeys: String, CodingKey {
                case rewardKey = "reward_key"
                case winningSegmentId = "winning_segment_id"
                case segmentIndex = "segment_index"
                case segment
            }
        }
        let resp: SpinResp = try await send(
            path: YabaEndpoints.Parity.wheelSpin,
            method: "POST",
            body: SpinReq(appScope: appScope, idempotencyKey: UUID().uuidString),
            requireUserToken: true
        )
        return Phase4WheelSpinResult(
            rewardKey: resp.segment?.rewardKey ?? resp.rewardKey ?? "",
            titleAr: resp.segment?.labelAr ?? "",
            titleKu: resp.segment?.labelKu,
            titleEn: resp.segment?.labelEn,
            winningSegmentId: resp.winningSegmentId ?? resp.segment?.id,
            segmentIndex: resp.segmentIndex
        )
    }

    func requestPhoneChangeOtp(newPhone: String) async throws -> Int {
        struct Req: Encodable {
            let newPhone: String
            enum CodingKeys: String, CodingKey { case newPhone = "new_phone" }
        }
        struct Resp: Decodable {
            let resendCooldownSeconds: Int?
            enum CodingKeys: String, CodingKey { case resendCooldownSeconds = "resend_cooldown_seconds" }
        }
        let resp: Resp = try await send(
            path: YabaEndpoints.Parity.phoneChangeRequest,
            method: "POST",
            body: Req(newPhone: newPhone),
            requireUserToken: true
        )
        return max(15, resp.resendCooldownSeconds ?? 60)
    }

    func verifyPhoneChangeOtp(newPhone: String, otpCode: String) async throws -> String {
        struct Req: Encodable {
            let newPhone: String
            let otpCode: String
            enum CodingKeys: String, CodingKey {
                case newPhone = "new_phone"
                case otpCode = "otp_code"
            }
        }
        struct Resp: Decodable {
            let phone: String?
        }
        let resp: Resp = try await send(
            path: YabaEndpoints.Parity.phoneChangeVerify,
            method: "POST",
            body: Req(newPhone: newPhone, otpCode: otpCode),
            requireUserToken: true
        )
        return resp.phone ?? newPhone
    }

    func uploadAvatarPresigned(imageData: Data, mimeType: String = "image/jpeg") async throws -> String {
        struct PresignReq: Encodable {
            let contentType: String
            let sizeBytes: Int
            enum CodingKeys: String, CodingKey {
                case contentType = "content_type"
                case sizeBytes = "size_bytes"
            }
        }
        struct PresignResp: Decodable {
            let uploadUrl: String?
            let objectKey: String?
            let publicUrl: String?
            enum CodingKeys: String, CodingKey {
                case uploadUrl = "upload_url"
                case objectKey = "object_key"
                case publicUrl = "public_url"
            }
        }
        struct ConfirmReq: Encodable {
            let objectKey: String
            enum CodingKeys: String, CodingKey { case objectKey = "object_key" }
        }
        struct ConfirmResp: Decodable {
            let avatarUrl: String?
            enum CodingKeys: String, CodingKey { case avatarUrl = "avatar_url" }
        }

        let presign: PresignResp = try await send(
            path: YabaEndpoints.Parity.presignAvatar,
            method: "POST",
            body: PresignReq(contentType: mimeType, sizeBytes: imageData.count),
            requireUserToken: true
        )
        guard let uploadStr = presign.uploadUrl,
              let uploadUrl = URL(string: uploadStr),
              uploadUrl.scheme?.lowercased() == "https",
              let objectKey = presign.objectKey else {
            throw ApiError.invalidURL
        }

        var putReq = URLRequest(url: uploadUrl)
        putReq.httpMethod = "PUT"
        putReq.setValue(mimeType, forHTTPHeaderField: "Content-Type")
        putReq.httpBody = imageData
        let (_, putResp) = try await URLSession.shared.data(for: putReq)
        guard let http = putResp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ApiError.serverError(
                statusCode: (putResp as? HTTPURLResponse)?.statusCode ?? 500,
                messageAr: "فشل رفع الصورة",
                messageEn: "Failed to upload photo"
            )
        }

        let confirmed: ConfirmResp = try await send(
            path: YabaEndpoints.Parity.confirmAvatar,
            method: "POST",
            body: ConfirmReq(objectKey: objectKey),
            requireUserToken: true
        )
        return confirmed.avatarUrl ?? presign.publicUrl ?? ""
    }
}
