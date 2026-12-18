import Foundation

// MARK: - Family Trip Share & Live Tracking (`taxi-trip-share`, `vc23`)

public enum FamilyTrackingStage: String, Codable, Sendable, CaseIterable {
    case requested = "requested"
    case accepted = "accepted"
    case enRouteToPickup = "en_route_to_pickup"
    case arrived = "arrived"
    case started = "started"
    case inProgress = "in_progress"
    case approachingDestination = "approaching_destination"
    case completed = "completed"
    case cancelled = "cancelled"

    public var isTerminal: Bool {
        self == .completed || self == .cancelled
    }

    public var stepIndex: Int {
        switch self {
        case .requested: return 0
        case .accepted: return 1
        case .enRouteToPickup: return 2
        case .arrived: return 3
        case .started, .inProgress: return 4
        case .approachingDestination: return 5
        case .completed, .cancelled: return 6
        }
    }

    public func localizedLabel(language: YabaAppLanguage) -> String {
        switch language {
        case .english:
            switch self {
            case .requested: return "Finding Captain"
            case .accepted: return "Captain Accepted"
            case .enRouteToPickup: return "Captain En Route to Pickup"
            case .arrived: return "Captain Arrived at Pickup"
            case .started: return "Trip Started"
            case .inProgress: return "In Progress"
            case .approachingDestination: return "Approaching Destination"
            case .completed: return "Trip Completed"
            case .cancelled: return "Trip Cancelled"
            }
        case .kurdish:
            switch self {
            case .requested: return "گەڕان بەدوای کاپتندا"
            case .accepted: return "کاپتن داواکارییەکەی قەبووڵ کرد"
            case .enRouteToPickup: return "کاپتن بەڕێوەیە بۆ خاڵی هەڵگرتن"
            case .arrived: return "کاپتن گەیشت"
            case .started: return "گەشت دەستی پێکرد"
            case .inProgress: return "گەشت بەردەوامە"
            case .approachingDestination: return "نزیک بووەتەوە لە مەبەست"
            case .completed: return "گەشت تەواو بوو"
            case .cancelled: return "گەشت هەڵوەشایەوە"
            }
        case .arabic:
            switch self {
            case .requested: return "جاري البحث عن كابتن"
            case .accepted: return "الكابتن قبل الطلب"
            case .enRouteToPickup: return "الكابتن بالطريق لنقطة الانطلاق"
            case .arrived: return "الكابتن وصل لنقطة الانطلاق"
            case .started: return "انطلقت الرحلة"
            case .inProgress: return "الرحلة جارية الآن"
            case .approachingDestination: return "قريب جداً من الوجهة"
            case .completed: return "وصلت الرحلة بالسلامة"
            case .cancelled: return "تم إلغاء الرحلة"
            }
        }
    }
}

public struct FamilyShareRecipientItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let recipientPhoneDisplay: String?
    public let recipientLabel: String?
    public let status: String
    public let joinedAt: String?
    public let inviteCode: String?

    enum CodingKeys: String, CodingKey {
        case id
        case recipientPhoneDisplay = "recipient_phone_display"
        case recipientPhone = "recipient_phone"
        case recipientLabel = "recipient_label"
        case status
        case joinedAt = "joined_at"
        case inviteCode = "invite_code"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.recipientPhoneDisplay = c.decodeNonBlankStringIfPresent(forKey: .recipientPhoneDisplay)
            ?? c.decodeNonBlankStringIfPresent(forKey: .recipientPhone)
        self.recipientLabel = c.decodeNonBlankStringIfPresent(forKey: .recipientLabel)
        self.status = c.decodeNonBlankStringIfPresent(forKey: .status) ?? "pending"
        self.joinedAt = c.decodeNonBlankStringIfPresent(forKey: .joinedAt)
        self.inviteCode = c.decodeNonBlankStringIfPresent(forKey: .inviteCode)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(recipientPhoneDisplay, forKey: .recipientPhoneDisplay)
        try c.encodeIfPresent(recipientLabel, forKey: .recipientLabel)
        try c.encode(status, forKey: .status)
        try c.encodeIfPresent(joinedAt, forKey: .joinedAt)
        try c.encodeIfPresent(inviteCode, forKey: .inviteCode)
    }
}

public struct FamilyShareOwnerStatusResult: Decodable, Sendable, Equatable {
    public let active: Bool
    public let sessionId: String?
    public let sessionStatus: String?
    public let ownerPhoneDisplay: String?
    public let expiresAt: String?
    public let activeFollowersCount: Int
    public let recipients: [FamilyShareRecipientItem]
    public let expiryPolicyAr: String?
    public let expiryPolicyEn: String?

    enum CodingKeys: String, CodingKey {
        case active
        case sessionId = "session_id"
        case sessionStatus = "session_status"
        case ownerPhoneDisplay = "owner_phone_display"
        case expiresAt = "expires_at"
        case activeFollowersCount = "active_followers_count"
        case recipients
        case expiryPolicyAr = "expiry_policy_ar"
        case expiryPolicyEn = "expiry_policy_en"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.active = c.decodeFlexibleBoolIfPresent(forKey: .active) ?? false
        self.sessionId = c.decodeNonBlankStringIfPresent(forKey: .sessionId)
        self.sessionStatus = c.decodeNonBlankStringIfPresent(forKey: .sessionStatus)
        self.ownerPhoneDisplay = c.decodeNonBlankStringIfPresent(forKey: .ownerPhoneDisplay)
        self.expiresAt = c.decodeNonBlankStringIfPresent(forKey: .expiresAt)
        self.activeFollowersCount = max(0, c.decodeFlexibleIntIfPresent(forKey: .activeFollowersCount) ?? 0)
        self.recipients = (try? c.decodeIfPresent([FamilyShareRecipientItem].self, forKey: .recipients)) ?? []
        self.expiryPolicyAr = c.decodeNonBlankStringIfPresent(forKey: .expiryPolicyAr)
        self.expiryPolicyEn = c.decodeNonBlankStringIfPresent(forKey: .expiryPolicyEn)
    }
}

public struct FamilyShareInviteResult: Decodable, Sendable, Equatable {
    public let sessionId: String
    public let tripId: String
    public let inviteCode: String
    public let ownerPhoneDisplay: String?
    public let expiresAt: String?
    public let recipientHasAccount: Bool
    public let recipients: [FamilyShareRecipientItem]

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case tripId = "trip_id"
        case inviteCode = "invite_code"
        case ownerPhoneDisplay = "owner_phone_display"
        case expiresAt = "expires_at"
        case recipientHasAccount = "recipient_has_account"
        case recipients
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.sessionId = c.decodeNonBlankStringIfPresent(forKey: .sessionId) ?? ""
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId) ?? ""
        self.inviteCode = c.decodeNonBlankStringIfPresent(forKey: .inviteCode) ?? ""
        self.ownerPhoneDisplay = c.decodeNonBlankStringIfPresent(forKey: .ownerPhoneDisplay)
        self.expiresAt = c.decodeNonBlankStringIfPresent(forKey: .expiresAt)
        self.recipientHasAccount = c.decodeFlexibleBoolIfPresent(forKey: .recipientHasAccount) ?? true
        self.recipients = (try? c.decodeIfPresent([FamilyShareRecipientItem].self, forKey: .recipients)) ?? []
    }
}

public struct FamilyTrackedLocation: Decodable, Sendable, Equatable {
    public let lat: Double
    public let lng: Double
    public let bearing: Double?
    public let speedMps: Double?
    public let updatedAtMs: Int64?

    enum CodingKeys: String, CodingKey {
        case lat, lng, latitude, longitude, bearing
        case speedMps = "speed_mps"
        case updatedAtMs = "updated_at_ms"
    }

    public init(lat: Double, lng: Double, bearing: Double? = nil, speedMps: Double? = nil, updatedAtMs: Int64? = nil) {
        self.lat = lat
        self.lng = lng
        self.bearing = bearing
        self.speedMps = speedMps
        self.updatedAtMs = updatedAtMs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.lat = c.decodeFlexibleDoubleIfPresent(forKey: .lat) ?? c.decodeFlexibleDoubleIfPresent(forKey: .latitude) ?? 0
        self.lng = c.decodeFlexibleDoubleIfPresent(forKey: .lng) ?? c.decodeFlexibleDoubleIfPresent(forKey: .longitude) ?? 0
        self.bearing = c.decodeFlexibleDoubleIfPresent(forKey: .bearing)
        self.speedMps = c.decodeFlexibleDoubleIfPresent(forKey: .speedMps)
        if let v = c.decodeFlexibleDoubleIfPresent(forKey: .updatedAtMs) {
            self.updatedAtMs = Int64(v)
        } else {
            self.updatedAtMs = nil
        }
    }
}

public struct FamilyTrackedTripSnapshot: Codable, Sendable, Equatable, Identifiable {
    public var id: String { sessionId }
    public let sessionId: String
    public let tripId: String
    public let stage: FamilyTrackingStage
    public let ownerFirstName: String?
    public let ownerPhoneMasked: String?
    public let pickup: LatLngPoint?
    public let dropoff: LatLngPoint?
    public let captainName: String?
    public let vehicleMakeModel: String?
    public let vehicleColor: String?
    public let plateNumber: String?
    public let vehicleClass: String?
    public let location: FamilyTrackedLocation?
    public let etaMinutes: Int?
    public let distanceRemainingM: Double?
    public let expiresAt: String?

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case tripId = "trip_id"
        case stageCode = "stage_code"
        case tripStatus = "trip_status"
        case ownerFirstName = "owner_first_name"
        case ownerPhoneMasked = "owner_phone_masked"
        case pickup, dropoff, location, captain
        case captainName = "captain_name"
        case vehicleMakeModel = "vehicle_model"
        case vehicleColor = "vehicle_color"
        case plateNumber = "plate_number"
        case vehicleClass = "vehicle_class"
        case etaMinutes = "eta_minutes"
        case distanceRemainingM = "distance_remaining_m"
        case expiresAt = "expires_at"
    }

    private struct NestedCaptain: Decodable {
        let fullName: String?
        let name: String?
        let vehicleModel: String?
        let vehicleColor: String?
        let plateNumber: String?
        let vehicleClass: String?

        enum CodingKeys: String, CodingKey {
            case fullName = "full_name"
            case name
            case vehicleModel = "vehicle_model"
            case vehicleColor = "vehicle_color"
            case plateNumber = "plate_number"
            case vehicleClass = "vehicle_class"
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.sessionId = c.decodeNonBlankStringIfPresent(forKey: .sessionId) ?? ""
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId) ?? ""
        let rawStage = (c.decodeNonBlankStringIfPresent(forKey: .stageCode)
            ?? c.decodeNonBlankStringIfPresent(forKey: .tripStatus)
            ?? "requested").lowercased()
        self.stage = FamilyTrackingStage(rawValue: rawStage) ?? .requested
        self.ownerFirstName = c.decodeNonBlankStringIfPresent(forKey: .ownerFirstName)
        self.ownerPhoneMasked = c.decodeNonBlankStringIfPresent(forKey: .ownerPhoneMasked)
        self.pickup = try? c.decodeIfPresent(LatLngPoint.self, forKey: .pickup)
        self.dropoff = try? c.decodeIfPresent(LatLngPoint.self, forKey: .dropoff)
        let cap = try? c.decodeIfPresent(NestedCaptain.self, forKey: .captain)
        self.captainName = c.decodeNonBlankStringIfPresent(forKey: .captainName) ?? cap?.fullName ?? cap?.name
        self.vehicleMakeModel = c.decodeNonBlankStringIfPresent(forKey: .vehicleMakeModel) ?? cap?.vehicleModel
        self.vehicleColor = c.decodeNonBlankStringIfPresent(forKey: .vehicleColor) ?? cap?.vehicleColor
        self.plateNumber = c.decodeNonBlankStringIfPresent(forKey: .plateNumber) ?? cap?.plateNumber
        self.vehicleClass = c.decodeNonBlankStringIfPresent(forKey: .vehicleClass) ?? cap?.vehicleClass
        self.location = try? c.decodeIfPresent(FamilyTrackedLocation.self, forKey: .location)
        self.etaMinutes = c.decodeFlexibleIntIfPresent(forKey: .etaMinutes)
        self.distanceRemainingM = c.decodeFlexibleDoubleIfPresent(forKey: .distanceRemainingM)
        self.expiresAt = c.decodeNonBlankStringIfPresent(forKey: .expiresAt)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(sessionId, forKey: .sessionId)
        try c.encode(tripId, forKey: .tripId)
        try c.encode(stage.rawValue, forKey: .stageCode)
        try c.encodeIfPresent(ownerFirstName, forKey: .ownerFirstName)
        try c.encodeIfPresent(ownerPhoneMasked, forKey: .ownerPhoneMasked)
        try c.encodeIfPresent(pickup, forKey: .pickup)
        try c.encodeIfPresent(dropoff, forKey: .dropoff)
        try c.encodeIfPresent(captainName, forKey: .captainName)
        try c.encodeIfPresent(vehicleMakeModel, forKey: .vehicleMakeModel)
        try c.encodeIfPresent(vehicleColor, forKey: .vehicleColor)
        try c.encodeIfPresent(plateNumber, forKey: .plateNumber)
        try c.encodeIfPresent(vehicleClass, forKey: .vehicleClass)
        try c.encodeIfPresent(etaMinutes, forKey: .etaMinutes)
        try c.encodeIfPresent(distanceRemainingM, forKey: .distanceRemainingM)
        try c.encodeIfPresent(expiresAt, forKey: .expiresAt)
    }
}

public struct FamilyTrackingEndedInfo: Codable, Sendable, Equatable {
    public let sessionId: String
    public let reason: String?
    public let stageCode: String?
    public let messageAr: String
    public let messageEn: String
    public let messageKu: String

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case reason
        case stageCode = "stage_code"
        case messageAr = "message_ar"
        case messageEn = "message_en"
        case messageKu = "message_ku"
    }

    public init(
        sessionId: String,
        reason: String? = nil,
        stageCode: String? = nil,
        messageAr: String = "انتهت جلسة المتابعة العائلية لهذه الرحلة.",
        messageEn: String = "Family tracking session has ended.",
        messageKu: String = "بەدواداچوونی خێزانی کۆتایی هات."
    ) {
        self.sessionId = sessionId
        self.reason = reason
        self.stageCode = stageCode
        self.messageAr = messageAr
        self.messageEn = messageEn
        self.messageKu = messageKu
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.sessionId = c.decodeNonBlankStringIfPresent(forKey: .sessionId) ?? ""
        self.reason = c.decodeNonBlankStringIfPresent(forKey: .reason)
        self.stageCode = c.decodeNonBlankStringIfPresent(forKey: .stageCode)
        self.messageAr = c.decodeNonBlankStringIfPresent(forKey: .messageAr) ?? "انتهت جلسة المتابعة العائلية لهذه الرحلة."
        self.messageEn = c.decodeNonBlankStringIfPresent(forKey: .messageEn) ?? "Family tracking session has ended."
        self.messageKu = c.decodeNonBlankStringIfPresent(forKey: .messageKu) ?? "بەدواداچوونی خێزانی کۆتایی هات."
    }
}

public enum FamilySnapshotResult: Sendable, Equatable {
    case active(FamilyTrackedTripSnapshot)
    case ended(FamilyTrackingEndedInfo)
}

public struct FollowedTripSummary: Decodable, Sendable, Equatable, Identifiable {
    public var id: String { sessionId }
    public let sessionId: String
    public let ownerFirstName: String
    public let ownerPhoneMasked: String
    public let stage: FamilyTrackingStage
    public let pickupArea: String?
    public let dropoffArea: String?
    public let captainName: String?
    public let plateNumber: String?
    public let expiresAt: String?

    enum CodingKeys: String, CodingKey {
        case sessionId = "session_id"
        case ownerFirstName = "owner_first_name"
        case ownerPhoneMasked = "owner_phone_masked"
        case stageCode = "stage_code"
        case pickupArea = "pickup_area"
        case dropoffArea = "dropoff_area"
        case captainName = "captain_name"
        case plateNumber = "plate_number"
        case expiresAt = "expires_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.sessionId = c.decodeNonBlankStringIfPresent(forKey: .sessionId) ?? ""
        self.ownerFirstName = c.decodeNonBlankStringIfPresent(forKey: .ownerFirstName) ?? "راكب يابه"
        self.ownerPhoneMasked = c.decodeNonBlankStringIfPresent(forKey: .ownerPhoneMasked) ?? ""
        let rawStage = c.decodeNonBlankStringIfPresent(forKey: .stageCode)?.lowercased() ?? "requested"
        self.stage = FamilyTrackingStage(rawValue: rawStage) ?? .requested
        self.pickupArea = c.decodeNonBlankStringIfPresent(forKey: .pickupArea)
        self.dropoffArea = c.decodeNonBlankStringIfPresent(forKey: .dropoffArea)
        self.captainName = c.decodeNonBlankStringIfPresent(forKey: .captainName)
        self.plateNumber = c.decodeNonBlankStringIfPresent(forKey: .plateNumber)
        self.expiresAt = c.decodeNonBlankStringIfPresent(forKey: .expiresAt)
    }
}

// MARK: - Scheduled Rides (`taxi-trips` `vc23`)

public struct ScheduledRideItem: Decodable, Sendable, Equatable, Identifiable {
    public let id: String
    public let pickupAddress: String
    public let dropoffAddress: String
    public let pickupLatitude: Double
    public let pickupLongitude: Double
    public let dropoffLatitude: Double
    public let dropoffLongitude: Double
    public let targetTimeAt: String
    public let status: String
    public let primaryVehicleClass: String
    public let estimatedFareIqd: Int?
    public let pendingFareIqd: Int?
    public let notes: String?

    enum CodingKeys: String, CodingKey {
        case id
        case pickupAddress = "pickup_address"
        case dropoffAddress = "dropoff_address"
        case pickupLatitude = "pickup_latitude"
        case pickupLongitude = "pickup_longitude"
        case dropoffLatitude = "dropoff_latitude"
        case dropoffLongitude = "dropoff_longitude"
        case targetTimeAt = "target_time_at"
        case status
        case primaryVehicleClass = "primary_vehicle_class"
        case estimatedFareIqd = "estimated_fare_iqd"
        case pendingFareIqd = "pending_fare_iqd"
        case notes
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.pickupAddress = c.decodeNonBlankStringIfPresent(forKey: .pickupAddress) ?? ""
        self.dropoffAddress = c.decodeNonBlankStringIfPresent(forKey: .dropoffAddress) ?? ""
        self.pickupLatitude = c.decodeFlexibleDoubleIfPresent(forKey: .pickupLatitude) ?? 0
        self.pickupLongitude = c.decodeFlexibleDoubleIfPresent(forKey: .pickupLongitude) ?? 0
        self.dropoffLatitude = c.decodeFlexibleDoubleIfPresent(forKey: .dropoffLatitude) ?? 0
        self.dropoffLongitude = c.decodeFlexibleDoubleIfPresent(forKey: .dropoffLongitude) ?? 0
        self.targetTimeAt = c.decodeNonBlankStringIfPresent(forKey: .targetTimeAt) ?? ""
        self.status = c.decodeNonBlankStringIfPresent(forKey: .status) ?? "scheduled"
        self.primaryVehicleClass = c.decodeNonBlankStringIfPresent(forKey: .primaryVehicleClass) ?? "taxi"
        self.estimatedFareIqd = c.decodeFlexibleIntIfPresent(forKey: .estimatedFareIqd)
        self.pendingFareIqd = c.decodeFlexibleIntIfPresent(forKey: .pendingFareIqd)
        self.notes = c.decodeNonBlankStringIfPresent(forKey: .notes)
    }
}

public struct CreateScheduledRideRequest: Codable, Sendable {
    public let action: String
    public let pickupLatitude: Double
    public let pickupLongitude: Double
    public let pickupAddress: String
    public let dropoffLatitude: Double
    public let dropoffLongitude: Double
    public let dropoffAddress: String
    public let targetTimeAt: String
    public let timeMode: String
    public let primaryVehicleClass: String
    public let notes: String?
    public let uniqueScheduleKey: String

    enum CodingKeys: String, CodingKey {
        case action
        case pickupLatitude = "pickup_latitude"
        case pickupLongitude = "pickup_longitude"
        case pickupAddress = "pickup_address"
        case dropoffLatitude = "dropoff_latitude"
        case dropoffLongitude = "dropoff_longitude"
        case dropoffAddress = "dropoff_address"
        case targetTimeAt = "target_time_at"
        case timeMode = "time_mode"
        case primaryVehicleClass = "primary_vehicle_class"
        case notes
        case uniqueScheduleKey = "unique_schedule_key"
    }

    public init(
        pickup: LatLngPoint,
        dropoff: LatLngPoint,
        targetTimeIso: String,
        primaryVehicleClass: String = "taxi",
        notes: String? = nil,
        uniqueScheduleKey: String = UUID().uuidString
    ) {
        self.action = YabaEndpoints.Trips.Action.createScheduledRide.rawValue
        self.pickupLatitude = pickup.lat
        self.pickupLongitude = pickup.lng
        self.pickupAddress = pickup.addressAr.isEmpty ? pickup.addressEn : pickup.addressAr
        self.dropoffLatitude = dropoff.lat
        self.dropoffLongitude = dropoff.lng
        self.dropoffAddress = dropoff.addressAr.isEmpty ? dropoff.addressEn : dropoff.addressAr
        self.targetTimeAt = targetTimeIso
        self.timeMode = "pickup_at"
        self.primaryVehicleClass = primaryVehicleClass
        self.notes = notes
        self.uniqueScheduleKey = uniqueScheduleKey
    }
}

// MARK: - Favorite Captains & Share Link (`vc23`)

public struct FavoriteCaptainItem: Decodable, Sendable, Equatable, Identifiable {
    public var id: String { captainId }
    public let captainId: String
    public let captainName: String
    public let ratingAvg: Double?
    public let ratingCount: Int?
    public let vehicleModel: String?
    public let vehicleColor: String?
    public let plateNumber: String?
    public let vehicleClassAr: String?

    enum CodingKeys: String, CodingKey {
        case captainId = "captain_id"
        case captainName = "captain_name"
        case ratingAvg = "rating_avg"
        case ratingCount = "rating_count"
        case vehicleModel = "vehicle_model"
        case vehicleColor = "vehicle_color"
        case plateNumber = "plate_number"
        case vehicleClassAr = "vehicle_class_ar"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.captainId = c.decodeNonBlankStringIfPresent(forKey: .captainId) ?? ""
        self.captainName = c.decodeNonBlankStringIfPresent(forKey: .captainName) ?? "كابتن يابه"
        self.ratingAvg = c.decodeFlexibleDoubleIfPresent(forKey: .ratingAvg)
        self.ratingCount = c.decodeFlexibleIntIfPresent(forKey: .ratingCount)
        self.vehicleModel = c.decodeNonBlankStringIfPresent(forKey: .vehicleModel)
        self.vehicleColor = c.decodeNonBlankStringIfPresent(forKey: .vehicleColor)
        self.plateNumber = c.decodeNonBlankStringIfPresent(forKey: .plateNumber)
        self.vehicleClassAr = c.decodeNonBlankStringIfPresent(forKey: .vehicleClassAr)
    }
}

public struct TripShareLinkResult: Decodable, Sendable, Equatable {
    public let url: String
    public let token: String?
    public let expiresAt: String?
    public let shareTextAr: String?

    enum CodingKeys: String, CodingKey {
        case url
        case shareUrl = "share_url"
        case token
        case expiresAt = "expires_at"
        case shareTextAr = "share_text_ar"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.url = c.decodeNonBlankStringIfPresent(forKey: .url)
            ?? c.decodeNonBlankStringIfPresent(forKey: .shareUrl)
            ?? ""
        self.token = c.decodeNonBlankStringIfPresent(forKey: .token)
        self.expiresAt = c.decodeNonBlankStringIfPresent(forKey: .expiresAt)
        self.shareTextAr = c.decodeNonBlankStringIfPresent(forKey: .shareTextAr)
    }
}

// MARK: - 3D Vehicle Sprite Resolver (`Vehicle3dSpriteAtlas.kt` parity)

public enum Vehicle3dSpriteResolver {
    public static func atlasFileBaseName(
        vehicleClass: String?,
        bodyStyle: String?,
        colorCode: String?,
        colorAr: String?
    ) -> String {
        let vc = (vehicleClass ?? "").lowercased()
        let style = (bodyStyle ?? "").lowercased()
        let color = normalizeColorKey(colorCode: colorCode, colorAr: colorAr)

        if vc == "taxi" && (color.isEmpty || color == "yellow") {
            return "taxi_yellow_3d"
        }
        if vc == "family" || style == "suv" || style == "van" {
            let darkSet: Set<String> = ["black", "charcoal", "blue", "green", "red"]
            return darkSet.contains(color) ? "family_charcoal_3d" : "family_white_3d"
        }
        switch color {
        case "black", "blue", "champagne", "charcoal", "green", "red", "silver", "white", "yellow":
            return "sedan_\(color)_3d"
        default:
            return "sedan_white_3d"
        }
    }

    /// Computes index `[0..35]` inside the 6x6 WebP sprite grid (`10°` azimuth step).
    public static func frameIndex(relativeBearingDegrees: Double) -> Int {
        var norm = relativeBearingDegrees.truncatingRemainder(dividingBy: 360.0)
        if norm < 0 { norm += 360.0 }
        return Int((norm / 10.0).rounded()) % 36
    }

    private static func normalizeColorKey(colorCode: String?, colorAr: String?) -> String {
        let raw = "\(colorCode ?? "") \(colorAr ?? "")".lowercased()
        if raw.contains("black") || raw.contains("اسود") || raw.contains("أسود") { return "black" }
        if raw.contains("silver") || raw.contains("grey") || raw.contains("gray") || raw.contains("سلفر") || raw.contains("فضي") || raw.contains("رصاص") {
            return raw.contains("charcoal") || raw.contains("dark") || raw.contains("فحمي") ? "charcoal" : "silver"
        }
        if raw.contains("blue") || raw.contains("ازرق") || raw.contains("أزرق") || raw.contains("سمائ") { return "blue" }
        if raw.contains("red") || raw.contains("احمر") || raw.contains("أحمر") || raw.contains("عناب") { return "red" }
        if raw.contains("green") || raw.contains("اخضر") || raw.contains("أخضر") { return "green" }
        if raw.contains("yellow") || raw.contains("اصفر") || raw.contains("أصفر") { return "yellow" }
        if raw.contains("champagne") || raw.contains("gold") || raw.contains("beige") || raw.contains("ذهبي") || raw.contains("شامبين") { return "champagne" }
        if raw.contains("white") || raw.contains("ابيض") || raw.contains("أبيض") || raw.contains("لؤلؤ") { return "white" }
        return (colorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
