import Foundation

// MARK: - Push Device Registration (`taxi-notifications`)

public struct RegisterPushDeviceRequest: Codable, Sendable {
    public let action: String
    public let deviceToken: String
    public let platform: String
    public let appType: String
    public let deviceLabel: String?
    public let appVersion: String?
    public let notificationsPermitted: Bool?

    enum CodingKeys: String, CodingKey {
        case action
        case deviceToken = "device_token"
        case platform
        case appType = "app_type"
        case deviceLabel = "device_label"
        case appVersion = "app_version"
        case notificationsPermitted = "notifications_permitted"
    }

    public init(
        deviceToken: String,
        appType: YabaAppTarget,
        deviceLabel: String? = nil,
        appVersion: String? = nil,
        notificationsPermitted: Bool? = nil
    ) {
        self.action = "register_device"
        self.deviceToken = deviceToken
        self.platform = "ios"
        self.appType = appType.rawValue
        self.deviceLabel = deviceLabel
        self.appVersion = appVersion
        self.notificationsPermitted = notificationsPermitted
    }
}

public struct RegisterPushDeviceResponse: Codable, Sendable {
    public let ok: Bool
    public let device: RegisteredDevice?

    public struct RegisteredDevice: Codable, Sendable {
        public let id: String
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? false
        self.device = try? c.decodeIfPresent(RegisteredDevice.self, forKey: .device)
    }
}

public struct DeactivatePushDeviceRequest: Codable, Sendable {
    public let action: String
    public let deviceId: String

    enum CodingKeys: String, CodingKey {
        case action
        case deviceId = "device_id"
    }

    public init(deviceId: String) {
        self.action = "deactivate_device"
        self.deviceId = deviceId
    }
}

// MARK: - Push Delivery Receipt (`rpc/ack_push_delivery`)

public struct AckPushDeliveryRequest: Codable, Sendable {
    public let notificationId: String
    public let deviceId: String?
    public let appState: String
    public let displayed: Bool
    public let opened: Bool

    enum CodingKeys: String, CodingKey {
        case notificationId = "p_notification_id"
        case deviceId = "p_device_id"
        case appState = "p_app_state"
        case displayed = "p_displayed"
        case opened = "p_opened"
    }

    public init(
        notificationId: String,
        deviceId: String?,
        appState: String,
        displayed: Bool,
        opened: Bool
    ) {
        self.notificationId = notificationId
        self.deviceId = deviceId
        self.appState = appState
        self.displayed = displayed
        self.opened = opened
    }
}

// MARK: - User Notifications (`rest/v1/user_notifications`)

public struct UserNotificationItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let titleAr: String
    public let bodyAr: String
    public let createdAt: String
    public let readAt: String?
    public let tripId: String?
    public let notificationType: String?

    public var isRead: Bool {
        readAt != nil
    }

    enum CodingKeys: String, CodingKey {
        case id
        case titleAr = "title_ar"
        case bodyAr = "body_ar"
        case createdAt = "created_at"
        case readAt = "read_at"
        case tripId = "trip_id"
        case notificationType = "notification_type"
        case data
    }

    private struct NestedData: Codable {
        let tripId: String?
        let targetAppType: String?
        let role: String?

        enum CodingKeys: String, CodingKey {
            case tripId = "trip_id"
            case targetAppType = "target_app_type"
            case role
        }
    }

    public let targetAppType: String?
    public let roleHint: String?

    enum ExtraCodingKeys: String, CodingKey {
        case isRead = "is_read"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let extra = try decoder.container(keyedBy: ExtraCodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.titleAr = c.decodeNonBlankStringIfPresent(forKey: .titleAr) ?? "إشعار يابه"
        self.bodyAr = c.decodeNonBlankStringIfPresent(forKey: .bodyAr) ?? ""
        self.createdAt = c.decodeNonBlankStringIfPresent(forKey: .createdAt) ?? ""
        let explicitReadAt = c.decodeNonBlankStringIfPresent(forKey: .readAt)
        let flagRead = extra.decodeFlexibleBoolIfPresent(forKey: .isRead) ?? false
        self.readAt = explicitReadAt ?? (flagRead ? self.createdAt : nil)
        let nested = try? c.decodeIfPresent(NestedData.self, forKey: .data)
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId) ?? nested?.tripId
        self.notificationType = c.decodeNonBlankStringIfPresent(forKey: .notificationType)
        self.targetAppType = nested?.targetAppType
        self.roleHint = nested?.role
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(titleAr, forKey: .titleAr)
        try c.encode(bodyAr, forKey: .bodyAr)
        try c.encode(createdAt, forKey: .createdAt)
        try c.encodeIfPresent(readAt, forKey: .readAt)
        try c.encodeIfPresent(tripId, forKey: .tripId)
        try c.encodeIfPresent(notificationType, forKey: .notificationType)
    }
}

public struct MarkNotificationReadPatch: Codable, Sendable {
    public let readAt: String

    enum CodingKeys: String, CodingKey {
        case readAt = "read_at"
    }

    public init(date: Date = Date()) {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        self.readAt = formatter.string(from: date)
    }
}
