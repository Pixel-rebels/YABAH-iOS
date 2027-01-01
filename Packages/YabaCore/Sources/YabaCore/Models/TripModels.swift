import Foundation

/// Trip lifecycle stages matching Android `TripLifecycleStage`.
public enum TripLifecycleStage: String, Codable, Sendable, CaseIterable {
    case requested = "requested"
    case accepted = "accepted"
    case arrived = "arrived"
    case inProgress = "in_progress"
    case completed = "completed"
    case cancelled = "cancelled"
    case noDriver = "no_driver"

    public var isProtectedActiveTrip: Bool {
        switch self {
        case .requested, .accepted, .arrived, .inProgress, .completed:
            return true
        case .cancelled, .noDriver:
            return false
        }
    }

    public var isActive: Bool {
        switch self {
        case .requested, .accepted, .arrived, .inProgress:
            return true
        case .completed, .cancelled, .noDriver:
            return false
        }
    }

    public var isInProgress: Bool {
        self == .inProgress
    }

    public var isTerminal: Bool {
        switch self {
        case .completed, .cancelled, .noDriver:
            return true
        case .requested, .accepted, .arrived, .inProgress:
            return false
        }
    }

    public var isCommunicationActive: Bool {
        switch self {
        case .accepted, .arrived, .inProgress:
            return true
        default:
            return false
        }
    }

    public func localizedTitle(isArabic: Bool) -> String {
        localizedTitle(for: isArabic ? .arabic : .english)
    }

    public func localizedTitle(for language: YabaAppLanguage) -> String {
        switch self {
        case .requested:
            return language.tr("ندوّر لك على كابتن", "Searching for captain")
        case .accepted:
            return language.tr("الكابتن بالطريق إليك", "Captain is on the way")
        case .arrived:
            return language.tr("الكابتن بانتظارك الآن", "Captain arrived at pickup")
        case .inProgress:
            return language.tr("أنت في الرحلة • تتبع مباشر", "Trip in progress • Live")
        case .completed:
            return language.tr("وصلت بالسلامة!", "Arrived safely!")
        case .cancelled:
            return language.tr("تم إلغاء المشوار", "Trip cancelled")
        case .noDriver:
            return language.tr("لم يتم العثور على كابتن متاح حالياً", "No captain available right now")
        }
    }
}

public struct ClassFareOption: Codable, Sendable, Equatable, Identifiable {
    public var id: String { vehicleClass }
    public let vehicleClass: String
    public let nameAr: String
    public let nameEn: String
    public let maxPassengers: Int
    public let fareIqd: Int
    public let originalFareIqd: Int?
    public let vipDiscountIqd: Int?
    public let outboundFareIqd: Int?
    public let returnFareIqd: Int?
    public let freeWaitingMinutes: Int?

    public init(
        vehicleClass: String,
        nameAr: String,
        nameEn: String,
        maxPassengers: Int,
        fareIqd: Int,
        originalFareIqd: Int? = nil,
        vipDiscountIqd: Int? = nil,
        outboundFareIqd: Int? = nil,
        returnFareIqd: Int? = nil,
        freeWaitingMinutes: Int? = nil
    ) {
        self.vehicleClass = vehicleClass
        self.nameAr = nameAr
        self.nameEn = nameEn
        self.maxPassengers = maxPassengers
        self.fareIqd = fareIqd
        self.originalFareIqd = originalFareIqd
        self.vipDiscountIqd = vipDiscountIqd
        self.outboundFareIqd = outboundFareIqd
        self.returnFareIqd = returnFareIqd
        self.freeWaitingMinutes = freeWaitingMinutes
    }

    public func localizedName(for language: YabaAppLanguage) -> String {
        language.tr(nameAr, nameEn)
    }

    enum CodingKeys: String, CodingKey {
        case vehicleClass = "vehicle_class"
        case nameAr = "name_ar"
        case nameEn = "name_en"
        case maxPassengers = "max_passengers"
        case fareIqd = "fare_iqd"
        case finalFareIqd = "final_fare_iqd"
        case originalFareIqd = "original_fare_iqd"
        case vipDiscountIqd = "vip_discount_iqd"
        case outboundFareIqd = "outbound_fare_iqd"
        case returnFareIqd = "return_fare_iqd"
        case freeWaitingMinutes = "free_waiting_minutes"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let cls = c.decodeNonBlankStringIfPresent(forKey: .vehicleClass) ?? "taxi"
        self.vehicleClass = cls
        self.nameAr = c.decodeNonBlankStringIfPresent(forKey: .nameAr) ?? cls
        self.nameEn = c.decodeNonBlankStringIfPresent(forKey: .nameEn) ?? cls
        self.maxPassengers = c.decodeFlexibleIntIfPresent(forKey: .maxPassengers) ?? 4
        self.fareIqd = c.decodeFlexibleIntIfPresent(forKey: .fareIqd)
            ?? c.decodeFlexibleIntIfPresent(forKey: .finalFareIqd)
            ?? 0
        self.originalFareIqd = c.decodeFlexibleIntIfPresent(forKey: .originalFareIqd)
        self.vipDiscountIqd = c.decodeFlexibleIntIfPresent(forKey: .vipDiscountIqd)
        self.outboundFareIqd = c.decodeFlexibleIntIfPresent(forKey: .outboundFareIqd)
        self.returnFareIqd = c.decodeFlexibleIntIfPresent(forKey: .returnFareIqd)
        self.freeWaitingMinutes = c.decodeFlexibleIntIfPresent(forKey: .freeWaitingMinutes)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(vehicleClass, forKey: .vehicleClass)
        try c.encode(nameAr, forKey: .nameAr)
        try c.encode(nameEn, forKey: .nameEn)
        try c.encode(maxPassengers, forKey: .maxPassengers)
        try c.encode(fareIqd, forKey: .fareIqd)
        try c.encodeIfPresent(originalFareIqd, forKey: .originalFareIqd)
        try c.encodeIfPresent(vipDiscountIqd, forKey: .vipDiscountIqd)
        try c.encodeIfPresent(outboundFareIqd, forKey: .outboundFareIqd)
        try c.encodeIfPresent(returnFareIqd, forKey: .returnFareIqd)
        try c.encodeIfPresent(freeWaitingMinutes, forKey: .freeWaitingMinutes)
    }
}

public struct AssignedCaptainSummary: Codable, Sendable, Equatable {
    public let captainId: String
    public let fullName: String
    public let phoneMasked: String
    public let vehicleMakeModel: String
    public let plateNumber: String
    public let vehicleColorAr: String
    public let rating: Double
    public let ratingCount: Int
    public let photoPath: String?
    public let classification: String?
    public let tierCode: String?
    public let tierNameAr: String?
    public let lastLocationLat: Double?
    public let lastLocationLng: Double?
    public let locationUpdatedSecondsAgo: Int?
    public let vehicleBodyStyle: String?
    public let vehicleColorCode: String?
    public let vehicleMarkerIcon: String?
    public let badges: [String]?

    public init(
        captainId: String,
        fullName: String,
        phoneMasked: String = "",
        vehicleMakeModel: String = "",
        plateNumber: String = "",
        vehicleColorAr: String = "",
        rating: Double = 0,
        ratingCount: Int = 0,
        photoPath: String? = nil,
        classification: String? = nil,
        tierCode: String? = nil,
        tierNameAr: String? = nil,
        lastLocationLat: Double? = nil,
        lastLocationLng: Double? = nil,
        locationUpdatedSecondsAgo: Int? = nil,
        vehicleBodyStyle: String? = nil,
        vehicleColorCode: String? = nil,
        vehicleMarkerIcon: String? = nil,
        badges: [String]? = nil
    ) {
        self.captainId = captainId
        self.fullName = fullName
        self.phoneMasked = phoneMasked
        self.vehicleMakeModel = vehicleMakeModel
        self.plateNumber = plateNumber
        self.vehicleColorAr = vehicleColorAr
        self.rating = rating
        self.ratingCount = ratingCount
        self.photoPath = photoPath
        self.classification = classification
        self.tierCode = tierCode
        self.tierNameAr = tierNameAr
        self.lastLocationLat = lastLocationLat
        self.lastLocationLng = lastLocationLng
        self.locationUpdatedSecondsAgo = locationUpdatedSecondsAgo
        self.vehicleBodyStyle = vehicleBodyStyle
        self.vehicleColorCode = vehicleColorCode
        self.vehicleMarkerIcon = vehicleMarkerIcon
        self.badges = badges
    }

    enum CodingKeys: String, CodingKey {
        case id
        case captainId = "captain_id"
        case fullName = "full_name"
        case phone, phoneE164 = "phone_e164"
        case vehicleMakeModel = "vehicle_make_model"
        case vehicleSummary = "vehicle_summary"
        case plateNumber = "plate_number"
        case vehicleColorAr = "vehicle_color_ar"
        case vehicleColor = "vehicle_color"
        case rating
        case ratingAvg = "rating_avg"
        case ratingCount = "rating_count"
        case photoPath = "photo_path"
        case avatarPath = "avatar_path"
        case classification
        case tierCode = "tier_code"
        case tierNameAr = "tier_name_ar"
        case lat, lng, locationAgeS = "location_age_s"
        case vehicleBodyStyle = "vehicle_body_style"
        case vehicleColorCode = "vehicle_color_code"
        case vehicleMarkerIcon = "vehicle_marker_icon"
        case badges
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.captainId = c.decodeNonBlankStringIfPresent(forKey: .captainId)
            ?? c.decodeNonBlankStringIfPresent(forKey: .id)
            ?? ""
        self.fullName = c.decodeNonBlankStringIfPresent(forKey: .fullName) ?? "كابتن يابة"
        self.phoneMasked = c.decodeNonBlankStringIfPresent(forKey: .phoneE164)
            ?? c.decodeNonBlankStringIfPresent(forKey: .phone)
            ?? ""
        self.vehicleMakeModel = c.decodeNonBlankStringIfPresent(forKey: .vehicleMakeModel)
            ?? c.decodeNonBlankStringIfPresent(forKey: .vehicleSummary)
            ?? ""
        self.plateNumber = c.decodeNonBlankStringIfPresent(forKey: .plateNumber) ?? ""
        self.vehicleColorAr = c.decodeNonBlankStringIfPresent(forKey: .vehicleColorAr)
            ?? c.decodeNonBlankStringIfPresent(forKey: .vehicleColor)
            ?? ""
        let count = max(0, c.decodeFlexibleIntIfPresent(forKey: .ratingCount) ?? 0)
        self.ratingCount = count
        if let directRating = c.decodeFlexibleDoubleIfPresent(forKey: .rating) {
            self.rating = directRating
        } else if count > 0, let avg = c.decodeFlexibleDoubleIfPresent(forKey: .ratingAvg) {
            self.rating = avg
        } else {
            self.rating = 0
        }
        self.photoPath = c.decodeNonBlankStringIfPresent(forKey: .photoPath)
            ?? c.decodeNonBlankStringIfPresent(forKey: .avatarPath)
        self.classification = c.decodeNonBlankStringIfPresent(forKey: .classification)
        self.tierCode = c.decodeNonBlankStringIfPresent(forKey: .tierCode)?.lowercased()
        self.tierNameAr = c.decodeNonBlankStringIfPresent(forKey: .tierNameAr)
        self.lastLocationLat = c.decodeFlexibleDoubleIfPresent(forKey: .lat)
        self.lastLocationLng = c.decodeFlexibleDoubleIfPresent(forKey: .lng)
        self.locationUpdatedSecondsAgo = c.decodeFlexibleIntIfPresent(forKey: .locationAgeS)
        self.vehicleBodyStyle = c.decodeNonBlankStringIfPresent(forKey: .vehicleBodyStyle)
        self.vehicleColorCode = c.decodeNonBlankStringIfPresent(forKey: .vehicleColorCode)
        self.vehicleMarkerIcon = c.decodeNonBlankStringIfPresent(forKey: .vehicleMarkerIcon)
        self.badges = try? c.decodeIfPresent([String].self, forKey: .badges)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(captainId, forKey: .captainId)
        try c.encode(fullName, forKey: .fullName)
        try c.encode(phoneMasked, forKey: .phoneE164)
        try c.encode(vehicleMakeModel, forKey: .vehicleMakeModel)
        try c.encode(plateNumber, forKey: .plateNumber)
        try c.encode(vehicleColorAr, forKey: .vehicleColorAr)
        try c.encode(rating, forKey: .rating)
        try c.encode(ratingCount, forKey: .ratingCount)
        try c.encodeIfPresent(photoPath, forKey: .photoPath)
        try c.encodeIfPresent(classification, forKey: .classification)
        try c.encodeIfPresent(tierCode, forKey: .tierCode)
        try c.encodeIfPresent(tierNameAr, forKey: .tierNameAr)
    }

    public var isLocationStale: Bool {
        guard let age = locationUpdatedSecondsAgo else { return false }
        return age > 120
    }
}

public enum RouteStopRole: String, Codable, Sendable {
    case pickup = "pickup"
    case stop = "stop"
    case destination = "destination"
    case `return` = "return"

    public static func fromWire(_ raw: String?) -> RouteStopRole {
        switch (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "pickup", "anchor", "start", "current_stop": return .pickup
        case "stop", "stop_1", "waypoint": return .stop
        case "destination", "dropoff", "stop_2", "turnaround": return .destination
        case "return", "return_endpoint", "return_pickup", "return_stop": return .return
        default: return .stop
        }
    }
}

public struct RouteStop: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(order)-\(role.rawValue)-\(point.lat)-\(point.lng)" }
    public let order: Int
    public let role: RouteStopRole
    public let point: LatLngPoint
    public let isFinal: Bool

    enum CodingKeys: String, CodingKey {
        case order, role, latitude, longitude, address, point
        case isFinal = "is_final"
    }

    public init(order: Int, role: RouteStopRole, point: LatLngPoint, isFinal: Bool = false) {
        self.order = order
        self.role = role
        self.point = point
        self.isFinal = isFinal
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.order = c.decodeFlexibleIntIfPresent(forKey: .order) ?? 1
        let rawRole = c.decodeNonBlankStringIfPresent(forKey: .role)
        self.role = RouteStopRole.fromWire(rawRole)
        if let nested = try? c.decodeIfPresent(LatLngPoint.self, forKey: .point) {
            self.point = nested
        } else {
            let lat = c.decodeFlexibleDoubleIfPresent(forKey: .latitude) ?? 0
            let lng = c.decodeFlexibleDoubleIfPresent(forKey: .longitude) ?? 0
            let addr = c.decodeNonBlankStringIfPresent(forKey: .address) ?? ""
            self.point = LatLngPoint(lat: lat, lng: lng, addressAr: addr, addressEn: addr)
        }
        self.isFinal = c.decodeFlexibleBoolIfPresent(forKey: .isFinal) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(order, forKey: .order)
        try c.encode(role.rawValue, forKey: .role)
        try c.encode(point.lat, forKey: .latitude)
        try c.encode(point.lng, forKey: .longitude)
        try c.encode(point.addressAr, forKey: .address)
        try c.encode(isFinal, forKey: .isFinal)
    }
}

public struct TripMeetingInfo: Codable, Sendable, Equatable {
    public let pickupGateLabel: String?
    public let pickupLandmarkNote: String?
    public let pickupSpotVersion: Int
    public let pickupSpotLocked: Bool
    public let spotSummaryAr: String?
    public let bookingForOther: Bool
    public let bookerRiding: Bool
    public let familyRide: Bool
    public let riderDisplayName: String?
    public let contactPreference: String
    public let contactLabelAr: String?
    public let contactPhoneE164: String?
    public let meetingBannerAr: String?

    enum CodingKeys: String, CodingKey {
        case pickupGateLabel = "pickup_gate_label"
        case pickupLandmarkNote = "pickup_landmark_note"
        case pickupSpotVersion = "pickup_spot_version"
        case pickupSpotLocked = "pickup_spot_locked"
        case spotSummaryAr = "spot_summary_ar"
        case bookingForOther = "booking_for_other"
        case bookerRiding = "booker_riding"
        case familyRide = "family_ride"
        case riderDisplayName = "rider_display_name"
        case contactPreference = "contact_preference"
        case contactLabelAr = "contact_label_ar"
        case contactPhoneE164 = "contact_phone_e164"
        case meetingBannerAr = "meeting_banner_ar"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.pickupGateLabel = c.decodeNonBlankStringIfPresent(forKey: .pickupGateLabel)
        self.pickupLandmarkNote = c.decodeNonBlankStringIfPresent(forKey: .pickupLandmarkNote)
        self.pickupSpotVersion = max(1, c.decodeFlexibleIntIfPresent(forKey: .pickupSpotVersion) ?? 1)
        self.pickupSpotLocked = c.decodeFlexibleBoolIfPresent(forKey: .pickupSpotLocked) ?? false
        self.spotSummaryAr = c.decodeNonBlankStringIfPresent(forKey: .spotSummaryAr)
        self.bookingForOther = c.decodeFlexibleBoolIfPresent(forKey: .bookingForOther) ?? false
        self.bookerRiding = c.decodeFlexibleBoolIfPresent(forKey: .bookerRiding) ?? true
        self.familyRide = c.decodeFlexibleBoolIfPresent(forKey: .familyRide) ?? false
        self.riderDisplayName = c.decodeNonBlankStringIfPresent(forKey: .riderDisplayName)
        self.contactPreference = c.decodeNonBlankStringIfPresent(forKey: .contactPreference)?.lowercased() ?? "booker"
        self.contactLabelAr = c.decodeNonBlankStringIfPresent(forKey: .contactLabelAr)
        self.contactPhoneE164 = c.decodeNonBlankStringIfPresent(forKey: .contactPhoneE164)
        self.meetingBannerAr = c.decodeNonBlankStringIfPresent(forKey: .meetingBannerAr)
    }
}

public struct TripFareBreakdownSegment: Codable, Sendable, Equatable, Identifiable {
    public var id: Int { segmentIndex }
    public let segmentIndex: Int
    public let labelAr: String
    public let labelEn: String
    public let fromAddress: String
    public let toAddress: String
    public let distanceM: Double?
    public let durationS: Double?
    public let fareIqd: Int
    public let kind: String?

    enum CodingKeys: String, CodingKey {
        case segmentIndex = "segment_index"
        case order
        case labelAr = "label_ar"
        case label
        case labelEn = "label_en"
        case fromAddress = "from_address"
        case toAddress = "to_address"
        case distanceM = "distance_m"
        case durationS = "duration_s"
        case fareIqd = "fare_iqd"
        case kind, type
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let idx = c.decodeFlexibleIntIfPresent(forKey: .segmentIndex)
            ?? c.decodeFlexibleIntIfPresent(forKey: .order)
            ?? 1
        self.segmentIndex = idx
        let lAr = c.decodeNonBlankStringIfPresent(forKey: .labelAr)
            ?? c.decodeNonBlankStringIfPresent(forKey: .label)
            ?? "مقطع \(idx)"
        self.labelAr = lAr
        self.labelEn = c.decodeNonBlankStringIfPresent(forKey: .labelEn) ?? lAr
        self.fromAddress = c.decodeNonBlankStringIfPresent(forKey: .fromAddress) ?? ""
        self.toAddress = c.decodeNonBlankStringIfPresent(forKey: .toAddress) ?? ""
        self.distanceM = c.decodeFlexibleDoubleIfPresent(forKey: .distanceM)
        self.durationS = c.decodeFlexibleDoubleIfPresent(forKey: .durationS)
        self.fareIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .fareIqd) ?? 0)
        self.kind = c.decodeNonBlankStringIfPresent(forKey: .kind)
            ?? c.decodeNonBlankStringIfPresent(forKey: .type)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(segmentIndex, forKey: .segmentIndex)
        try c.encode(labelAr, forKey: .labelAr)
        try c.encode(labelEn, forKey: .labelEn)
        try c.encode(fromAddress, forKey: .fromAddress)
        try c.encode(toAddress, forKey: .toAddress)
        try c.encodeIfPresent(distanceM, forKey: .distanceM)
        try c.encodeIfPresent(durationS, forKey: .durationS)
        try c.encode(fareIqd, forKey: .fareIqd)
        try c.encodeIfPresent(kind, forKey: .kind)
    }
}

public struct TripFareBreakdown: Codable, Sendable, Equatable {
    public let hasDestinationChanges: Bool
    public let changeCount: Int
    public let originalFareIqd: Int
    public let traveledFareIqd: Int
    public let newRouteFareIqd: Int
    public let minFareAdjustmentIqd: Int
    public let discountIqd: Int
    public let totalFareIqd: Int
    public let passengerPaysIqd: Int
    public let segments: [TripFareBreakdownSegment]
    // Round-trip & turnaround waiting (`vc23`)
    public let tripMode: String
    public let originalTripMode: String
    public let isRoundTripBreakdown: Bool
    public let convertedToOneWay: Bool
    public let outboundFareIqd: Int
    public let returnFareIqd: Int
    public let freeWaitingMinutes: Int
    public let waitingMinutes: Int
    public let waitingElapsedSeconds: Int
    public let extraWaitingMinutes: Int
    public let extraWaitingFeeIqd: Int
    public let turnaroundArrivedAt: String?
    public let turnaroundDepartedAt: String?

    enum CodingKeys: String, CodingKey {
        case hasDestinationChanges = "has_destination_changes"
        case changeCount = "change_count"
        case destinationChangeCount = "destination_change_count"
        case fareRevisionCount = "fare_revision_count"
        case originalFareIqd = "original_fare_iqd"
        case traveledFareIqd = "traveled_fare_iqd"
        case newRouteFareIqd = "new_route_fare_iqd"
        case minFareAdjustmentIqd = "min_fare_adjustment_iqd"
        case discountIqd = "discount_iqd"
        case totalFareIqd = "total_fare_iqd"
        case newTotalFareIqd = "new_total_fare_iqd"
        case finalFareIqd = "final_fare_iqd"
        case passengerPaysIqd = "passenger_pays_iqd"
        case segments
        case tripMode = "trip_mode"
        case originalTripMode = "original_trip_mode"
        case isRoundTripBreakdown = "is_round_trip_breakdown"
        case convertedToOneWay = "converted_to_one_way"
        case outboundFareIqd = "outbound_fare_iqd"
        case returnFareIqd = "return_fare_iqd"
        case freeWaitingMinutes = "free_waiting_minutes"
        case waitingMinutes = "waiting_minutes"
        case waitingElapsedSeconds = "waiting_elapsed_seconds"
        case extraWaitingMinutes = "extra_waiting_minutes"
        case extraWaitingFeeIqd = "extra_waiting_fee_iqd"
        case waitingFeeIqd = "waiting_fee_iqd"
        case turnaroundArrivedAt = "turnaround_arrived_at"
        case turnaroundDepartedAt = "turnaround_departed_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let segs = (try? c.decodeIfPresent([TripFareBreakdownSegment].self, forKey: .segments)) ?? []
        let count = max(
            0,
            c.decodeFlexibleIntIfPresent(forKey: .changeCount)
                ?? c.decodeFlexibleIntIfPresent(forKey: .destinationChangeCount)
                ?? c.decodeFlexibleIntIfPresent(forKey: .fareRevisionCount)
                ?? 0
        )
        let total = max(
            0,
            c.decodeFlexibleIntIfPresent(forKey: .totalFareIqd)
                ?? c.decodeFlexibleIntIfPresent(forKey: .newTotalFareIqd)
                ?? c.decodeFlexibleIntIfPresent(forKey: .finalFareIqd)
                ?? 0
        )
        self.segments = segs
        self.changeCount = count
        self.hasDestinationChanges = c.decodeFlexibleBoolIfPresent(forKey: .hasDestinationChanges)
            ?? (count > 0 || segs.count > 1)
        self.originalFareIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .originalFareIqd) ?? 0)
        self.traveledFareIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .traveledFareIqd) ?? 0)
        self.newRouteFareIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .newRouteFareIqd) ?? 0)
        self.minFareAdjustmentIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .minFareAdjustmentIqd) ?? 0)
        self.discountIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .discountIqd) ?? 0)
        self.totalFareIqd = total
        self.passengerPaysIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .passengerPaysIqd) ?? total)

        let mode = c.decodeNonBlankStringIfPresent(forKey: .tripMode) ?? "one_way"
        let origMode = c.decodeNonBlankStringIfPresent(forKey: .originalTripMode) ?? mode
        self.tripMode = mode
        self.originalTripMode = origMode
        self.isRoundTripBreakdown = c.decodeFlexibleBoolIfPresent(forKey: .isRoundTripBreakdown)
            ?? (mode == "round_trip" || origMode == "round_trip")
        self.convertedToOneWay = c.decodeFlexibleBoolIfPresent(forKey: .convertedToOneWay) ?? false
        self.outboundFareIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .outboundFareIqd) ?? 0)
        self.returnFareIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .returnFareIqd) ?? 0)
        self.freeWaitingMinutes = max(0, c.decodeFlexibleIntIfPresent(forKey: .freeWaitingMinutes) ?? 5)
        self.waitingMinutes = max(0, c.decodeFlexibleIntIfPresent(forKey: .waitingMinutes) ?? 0)
        self.waitingElapsedSeconds = max(0, c.decodeFlexibleIntIfPresent(forKey: .waitingElapsedSeconds) ?? 0)
        self.extraWaitingMinutes = max(0, c.decodeFlexibleIntIfPresent(forKey: .extraWaitingMinutes) ?? 0)
        self.extraWaitingFeeIqd = max(
            0,
            c.decodeFlexibleIntIfPresent(forKey: .extraWaitingFeeIqd)
                ?? c.decodeFlexibleIntIfPresent(forKey: .waitingFeeIqd)
                ?? 0
        )
        self.turnaroundArrivedAt = c.decodeNonBlankStringIfPresent(forKey: .turnaroundArrivedAt)
        self.turnaroundDepartedAt = c.decodeNonBlankStringIfPresent(forKey: .turnaroundDepartedAt)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(hasDestinationChanges, forKey: .hasDestinationChanges)
        try c.encode(changeCount, forKey: .changeCount)
        try c.encode(originalFareIqd, forKey: .originalFareIqd)
        try c.encode(traveledFareIqd, forKey: .traveledFareIqd)
        try c.encode(newRouteFareIqd, forKey: .newRouteFareIqd)
        try c.encode(minFareAdjustmentIqd, forKey: .minFareAdjustmentIqd)
        try c.encode(discountIqd, forKey: .discountIqd)
        try c.encode(totalFareIqd, forKey: .totalFareIqd)
        try c.encode(passengerPaysIqd, forKey: .passengerPaysIqd)
        try c.encode(segments, forKey: .segments)
        try c.encode(tripMode, forKey: .tripMode)
        try c.encode(originalTripMode, forKey: .originalTripMode)
        try c.encode(outboundFareIqd, forKey: .outboundFareIqd)
        try c.encode(returnFareIqd, forKey: .returnFareIqd)
        try c.encode(extraWaitingFeeIqd, forKey: .extraWaitingFeeIqd)
    }
}

public struct DestinationChangeAnchor: Codable, Sendable, Equatable {
    public let latitude: Double
    public let longitude: Double
    public let address: String
    public let source: String
    public let capturedAtIso: String?
    public let odoTotalMeters: Double?

    enum CodingKeys: String, CodingKey {
        case latitude, longitude, lat, lng, address, source
        case capturedAtIso = "captured_at"
        case odoTotalMeters = "odo_total_m"
    }

    public init(
        latitude: Double,
        longitude: Double,
        address: String = "ننطلق من هنا",
        source: String = "gps",
        capturedAtIso: String? = nil,
        odoTotalMeters: Double? = nil
    ) {
        self.latitude = latitude
        self.longitude = longitude
        self.address = address
        self.source = source
        self.capturedAtIso = capturedAtIso
        self.odoTotalMeters = odoTotalMeters
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.latitude = c.decodeFlexibleDoubleIfPresent(forKey: .latitude)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .lat)
            ?? 0
        self.longitude = c.decodeFlexibleDoubleIfPresent(forKey: .longitude)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .lng)
            ?? 0
        self.address = c.decodeNonBlankStringIfPresent(forKey: .address) ?? "ننطلق من هنا"
        self.source = c.decodeNonBlankStringIfPresent(forKey: .source) ?? "gps"
        self.capturedAtIso = c.decodeNonBlankStringIfPresent(forKey: .capturedAtIso)
        self.odoTotalMeters = c.decodeFlexibleDoubleIfPresent(forKey: .odoTotalMeters)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(latitude, forKey: .latitude)
        try c.encode(longitude, forKey: .longitude)
        try c.encode(address, forKey: .address)
        try c.encode(source, forKey: .source)
        try c.encodeIfPresent(capturedAtIso, forKey: .capturedAtIso)
        try c.encodeIfPresent(odoTotalMeters, forKey: .odoTotalMeters)
    }
}

public struct TripDestinationChangeRecord: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tripId: String
    public let status: String
    public let tripMode: String
    public let isReturnToPickupShortcut: Bool
    public let returnEndpointType: String?
    public let anchor: DestinationChangeAnchor?
    public let dropoff: LatLngPoint?
    public let secondStop: LatLngPoint?
    public let returnEndpoint: LatLngPoint?
    public let proposedStops: [RouteStop]
    public let oldFareIqd: Int
    public let traveledFareIqd: Int
    public let newRouteFareIqd: Int
    public let minFareAdjustmentIqd: Int
    public let newTotalFareIqd: Int
    public let differenceIqd: Int
    public let expiresAtIso: String?
    public let declineReason: String?

    enum CodingKeys: String, CodingKey {
        case id, status, anchor, dropoff
        case tripId = "trip_id"
        case tripMode = "trip_mode"
        case newTripMode = "new_trip_mode"
        case isReturnToPickupShortcut = "is_return_to_pickup_shortcut"
        case returnEndpointType = "return_endpoint_type"
        case newDropoff = "new_dropoff"
        case secondStop = "second_stop"
        case returnEndpoint = "return_endpoint"
        case proposedStops = "proposed_stops"
        case anchorLat = "anchor_latitude"
        case anchorLng = "anchor_longitude"
        case anchorAddress = "anchor_address"
        case newDropoffLat = "new_dropoff_latitude"
        case newDropoffLng = "new_dropoff_longitude"
        case newDropoffAddress = "new_dropoff_address"
        case oldFareIqd = "old_fare_iqd"
        case traveledFareIqd = "traveled_fare_iqd"
        case newRouteFareIqd = "new_route_fare_iqd"
        case minFareAdjustmentIqd = "min_fare_adjustment_iqd"
        case newTotalFareIqd = "new_total_fare_iqd"
        case newFareIqd = "new_fare_iqd"
        case differenceIqd = "difference_iqd"
        case expiresAtIso = "expires_at"
        case declineReason = "decline_reason"
        case reason
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? ""
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId) ?? ""
        self.status = c.decodeNonBlankStringIfPresent(forKey: .status) ?? "pending"
        self.tripMode = c.decodeNonBlankStringIfPresent(forKey: .tripMode)
            ?? c.decodeNonBlankStringIfPresent(forKey: .newTripMode)
            ?? "one_way"
        self.isReturnToPickupShortcut = c.decodeFlexibleBoolIfPresent(forKey: .isReturnToPickupShortcut) ?? false
        self.returnEndpointType = c.decodeNonBlankStringIfPresent(forKey: .returnEndpointType)

        if let a = try? c.decodeIfPresent(DestinationChangeAnchor.self, forKey: .anchor) {
            self.anchor = a
        } else if let lat = c.decodeFlexibleDoubleIfPresent(forKey: .anchorLat),
                  let lng = c.decodeFlexibleDoubleIfPresent(forKey: .anchorLng) {
            self.anchor = DestinationChangeAnchor(
                latitude: lat,
                longitude: lng,
                address: c.decodeNonBlankStringIfPresent(forKey: .anchorAddress) ?? "ننطلق من هنا"
            )
        } else {
            self.anchor = nil
        }

        if let d = (try? c.decodeIfPresent(LatLngPoint.self, forKey: .dropoff))
            ?? (try? c.decodeIfPresent(LatLngPoint.self, forKey: .newDropoff)) {
            self.dropoff = d
        } else if let lat = c.decodeFlexibleDoubleIfPresent(forKey: .newDropoffLat),
                  let lng = c.decodeFlexibleDoubleIfPresent(forKey: .newDropoffLng) {
            let addr = c.decodeNonBlankStringIfPresent(forKey: .newDropoffAddress) ?? ""
            self.dropoff = LatLngPoint(lat: lat, lng: lng, addressAr: addr, addressEn: addr)
        } else {
            self.dropoff = nil
        }

        self.secondStop = try? c.decodeIfPresent(LatLngPoint.self, forKey: .secondStop)
        self.returnEndpoint = try? c.decodeIfPresent(LatLngPoint.self, forKey: .returnEndpoint)
        self.proposedStops = (try? c.decodeIfPresent([RouteStop].self, forKey: .proposedStops)) ?? []

        let old = max(0, c.decodeFlexibleIntIfPresent(forKey: .oldFareIqd) ?? 0)
        let newTotal = max(
            0,
            c.decodeFlexibleIntIfPresent(forKey: .newTotalFareIqd)
                ?? c.decodeFlexibleIntIfPresent(forKey: .newFareIqd)
                ?? 0
        )
        self.oldFareIqd = old
        self.traveledFareIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .traveledFareIqd) ?? 0)
        self.newRouteFareIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .newRouteFareIqd) ?? 0)
        self.minFareAdjustmentIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .minFareAdjustmentIqd) ?? 0)
        self.newTotalFareIqd = newTotal
        self.differenceIqd = c.decodeFlexibleIntIfPresent(forKey: .differenceIqd) ?? (newTotal - old)
        self.expiresAtIso = c.decodeNonBlankStringIfPresent(forKey: .expiresAtIso)
        self.declineReason = c.decodeNonBlankStringIfPresent(forKey: .declineReason)
            ?? c.decodeNonBlankStringIfPresent(forKey: .reason)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(tripId, forKey: .tripId)
        try c.encode(status, forKey: .status)
        try c.encode(tripMode, forKey: .tripMode)
        try c.encode(isReturnToPickupShortcut, forKey: .isReturnToPickupShortcut)
        try c.encodeIfPresent(returnEndpointType, forKey: .returnEndpointType)
        try c.encodeIfPresent(anchor, forKey: .anchor)
        try c.encodeIfPresent(dropoff, forKey: .dropoff)
        try c.encodeIfPresent(secondStop, forKey: .secondStop)
        try c.encodeIfPresent(returnEndpoint, forKey: .returnEndpoint)
        try c.encode(oldFareIqd, forKey: .oldFareIqd)
        try c.encode(newTotalFareIqd, forKey: .newTotalFareIqd)
        try c.encode(differenceIqd, forKey: .differenceIqd)
        try c.encodeIfPresent(expiresAtIso, forKey: .expiresAtIso)
    }
}

public struct ActiveTripSummary: Codable, Sendable, Equatable, Identifiable {
    public var id: String { tripId }
    public let tripId: String
    public let stage: TripLifecycleStage
    public let pickup: LatLngPoint
    public let dropoff: LatLngPoint
    public let fareIqd: Int
    public let discountIqd: Int
    public let vehicleClass: String
    public let paymentMethod: String
    public let captain: AssignedCaptainSummary?
    public let createdAtFormatted: String
    public let createdAtIso: String
    public let acceptedAtIso: String?
    public let arrivedAtIso: String?
    public let startedAtIso: String?
    public let completedAtIso: String?
    public let ratingSubmitted: Bool
    public let availableCaptainsCount: Int?
    public let cashCollectionStatus: String?
    public let cashCollectedIqd: Int?
    public let cashDisputeReason: String?
    public let dropoffOutcome: String?
    public let dropoffReason: String?
    public let dropoffConfirmedAt: String?
    public let earlyEndRequestedBy: String?
    public let earlyEndStatus: String?
    public let earlyEndReason: String?
    public let fareRevisionCount: Int
    public let tripMode: String
    public let routeStops: [RouteStop]
    public let meetingInfo: TripMeetingInfo?
    public let pendingDestinationChange: TripDestinationChangeRecord?
    public let latestDestinationChange: TripDestinationChangeRecord?
    public let fareBreakdown: TripFareBreakdown?
    public let originalTripMode: String
    public let outboundFareIqd: Int?
    public let returnFareIqd: Int?
    public let freeWaitingMinutes: Int
    public let waitingMinutes: Int
    public let extraWaitingMinutes: Int
    public let waitingFeeIqd: Int
    public let turnaroundArrivedAt: String?
    public let turnaroundDepartedAt: String?
    public let convertedToOneWayAt: String?

    public init(
        tripId: String,
        stage: TripLifecycleStage,
        pickup: LatLngPoint,
        dropoff: LatLngPoint,
        fareIqd: Int,
        discountIqd: Int = 0,
        vehicleClass: String = "taxi",
        paymentMethod: String = "cash",
        captain: AssignedCaptainSummary? = nil,
        createdAtFormatted: String = "",
        createdAtIso: String = "",
        acceptedAtIso: String? = nil,
        arrivedAtIso: String? = nil,
        startedAtIso: String? = nil,
        completedAtIso: String? = nil,
        ratingSubmitted: Bool = false,
        availableCaptainsCount: Int? = nil,
        cashCollectionStatus: String? = nil,
        cashCollectedIqd: Int? = nil,
        cashDisputeReason: String? = nil,
        dropoffOutcome: String? = nil,
        dropoffReason: String? = nil,
        dropoffConfirmedAt: String? = nil,
        earlyEndRequestedBy: String? = nil,
        earlyEndStatus: String? = nil,
        earlyEndReason: String? = nil,
        fareRevisionCount: Int = 0,
        tripMode: String = "one_way",
        routeStops: [RouteStop] = [],
        meetingInfo: TripMeetingInfo? = nil,
        pendingDestinationChange: TripDestinationChangeRecord? = nil,
        latestDestinationChange: TripDestinationChangeRecord? = nil,
        fareBreakdown: TripFareBreakdown? = nil,
        originalTripMode: String = "one_way",
        outboundFareIqd: Int? = nil,
        returnFareIqd: Int? = nil,
        freeWaitingMinutes: Int = 5,
        waitingMinutes: Int = 0,
        extraWaitingMinutes: Int = 0,
        waitingFeeIqd: Int = 0,
        turnaroundArrivedAt: String? = nil,
        turnaroundDepartedAt: String? = nil,
        convertedToOneWayAt: String? = nil
    ) {
        self.tripId = tripId
        self.stage = stage
        self.pickup = pickup
        self.dropoff = dropoff
        self.fareIqd = fareIqd
        self.discountIqd = discountIqd
        self.vehicleClass = vehicleClass
        self.paymentMethod = paymentMethod
        self.captain = captain
        self.createdAtFormatted = createdAtFormatted
        self.createdAtIso = createdAtIso
        self.acceptedAtIso = acceptedAtIso
        self.arrivedAtIso = arrivedAtIso
        self.startedAtIso = startedAtIso
        self.completedAtIso = completedAtIso
        self.ratingSubmitted = ratingSubmitted
        self.availableCaptainsCount = availableCaptainsCount
        self.cashCollectionStatus = cashCollectionStatus
        self.cashCollectedIqd = cashCollectedIqd
        self.cashDisputeReason = cashDisputeReason
        self.dropoffOutcome = dropoffOutcome
        self.dropoffReason = dropoffReason
        self.dropoffConfirmedAt = dropoffConfirmedAt
        self.earlyEndRequestedBy = earlyEndRequestedBy
        self.earlyEndStatus = earlyEndStatus
        self.earlyEndReason = earlyEndReason
        self.fareRevisionCount = fareRevisionCount
        self.tripMode = tripMode
        self.routeStops = routeStops
        self.meetingInfo = meetingInfo
        self.pendingDestinationChange = pendingDestinationChange
        self.latestDestinationChange = latestDestinationChange
        self.fareBreakdown = fareBreakdown
        self.originalTripMode = originalTripMode
        self.outboundFareIqd = outboundFareIqd
        self.returnFareIqd = returnFareIqd
        self.freeWaitingMinutes = freeWaitingMinutes
        self.waitingMinutes = waitingMinutes
        self.extraWaitingMinutes = extraWaitingMinutes
        self.waitingFeeIqd = waitingFeeIqd
        self.turnaroundArrivedAt = turnaroundArrivedAt
        self.turnaroundDepartedAt = turnaroundDepartedAt
        self.convertedToOneWayAt = convertedToOneWayAt
    }

    private enum CodingKeys: String, CodingKey {
        // Wrapper keys when decoding `get_trip_details` directly
        case trip, captain, vehicle
        case captainLocation = "captain_location"
        case vehicleClassObj = "vehicle_class"
        case availableCaptainsCount = "available_captains_count"
        case myRatingSubmitted = "my_rating_submitted"
        case meetingInfo = "meeting_info"
        case pendingDestinationChange = "pending_destination_change"
        case latestDestinationChange = "latest_destination_change"
        case fareBreakdown = "fare_breakdown"
        case fareRevisionCount = "fare_revision_count"
        case tripMode = "trip_mode"
        case tripDirectionMode = "trip_direction_mode"
        case originalTripMode = "original_trip_mode"
        case outboundFareIqd = "outbound_fare_iqd"
        case returnFareIqd = "return_fare_iqd"
        case freeWaitingMinutes = "free_waiting_minutes"
        case waitingMinutes = "waiting_minutes"
        case extraWaitingMinutes = "extra_waiting_minutes"
        case waitingFeeIqd = "waiting_fee_iqd"
        case turnaroundArrivedAt = "turnaround_arrived_at"
        case turnaroundDepartedAt = "turnaround_departed_at"
        case convertedToOneWayAt = "converted_to_one_way_at"
        case routeStops = "route_stops"

        // Flat trip row keys
        case id
        case tripId = "trip_id"
        case status
        case pickup
        case dropoff
        case pickupLatitude = "pickup_latitude"
        case pickupLongitude = "pickup_longitude"
        case pickupAddress = "pickup_address"
        case dropoffLatitude = "dropoff_latitude"
        case dropoffLongitude = "dropoff_longitude"
        case dropoffAddress = "dropoff_address"
        case finalFareIqd = "final_fare_iqd"
        case passengerPaysIqd = "passenger_pays_iqd"
        case estimatedFareIqd = "estimated_fare_iqd"
        case fareIqd = "fare_iqd"
        case discountIqd = "discount_iqd"
        case paymentMethod = "payment_method"
        case requestedAt = "requested_at"
        case createdAt = "created_at"
        case acceptedAt = "accepted_at"
        case arrivedAt = "arrived_at"
        case startedAt = "started_at"
        case completedAt = "completed_at"
        case cashCollectionStatus = "cash_collection_status"
        case cashCollectedIqd = "cash_collected_iqd"
        case cashDisputeReason = "cash_dispute_reason"
        case dropoffOutcome = "dropoff_outcome"
        case dropoffReason = "dropoff_reason"
        case dropoffConfirmedAt = "dropoff_confirmed_at"
        case earlyEndRequestedBy = "early_end_requested_by"
        case earlyEndStatus = "early_end_status"
        case earlyEndReason = "early_end_reason"
        case code
    }

    private struct NestedVehicleRow: Decodable {
        let make: String?
        let model: String?
        let color: String?
        let colorAr: String?
        let plateNumber: String?
        let verifiedBodyStyle: String?
        let verifiedColorCode: String?
        let markerIcon: String?

        enum CodingKeys: String, CodingKey {
            case make, model, color
            case colorAr = "color_ar"
            case plateNumber = "plate_number"
            case verifiedBodyStyle = "verified_body_style"
            case verifiedColorCode = "verified_color_code"
            case markerIcon = "marker_icon"
        }
    }

    private struct NestedCaptainLocationRow: Decodable {
        let latitude: Double?
        let longitude: Double?
        let updatedAt: String?

        enum CodingKeys: String, CodingKey {
            case latitude, longitude
            case updatedAt = "updated_at"
        }
    }

    private struct NestedVehicleClassCode: Decodable {
        let code: String?
    }

    public init(from decoder: Decoder) throws {
        let root = try decoder.container(keyedBy: CodingKeys.self)

        // If decoding `get_trip_details` shape (`{ "trip": {...}, "captain": {...}, "vehicle": {...} }`),
        // pull fields from nested `trip` container while enriching captain/vehicle/location/breakdown from root.
        let hasNestedTrip = root.contains(.trip)
        let tripContainer: KeyedDecodingContainer<CodingKeys>
        if hasNestedTrip, let nested = try? root.nestedContainer(keyedBy: CodingKeys.self, forKey: .trip) {
            tripContainer = nested
        } else {
            tripContainer = root
        }

        let resolvedId = tripContainer.decodeNonBlankStringIfPresent(forKey: .id)
            ?? tripContainer.decodeNonBlankStringIfPresent(forKey: .tripId)
            ?? root.decodeNonBlankStringIfPresent(forKey: .tripId)
            ?? ""
        let rawStatus = (tripContainer.decodeNonBlankStringIfPresent(forKey: .status)
            ?? root.decodeNonBlankStringIfPresent(forKey: .status)
            ?? "requested").lowercased()

        let pickupPoint: LatLngPoint = {
            if let p = try? tripContainer.decodeIfPresent(LatLngPoint.self, forKey: .pickup) {
                return p
            }
            let lat = tripContainer.decodeFlexibleDoubleIfPresent(forKey: .pickupLatitude) ?? GeoMath.baghdadCenter.lat
            let lng = tripContainer.decodeFlexibleDoubleIfPresent(forKey: .pickupLongitude) ?? GeoMath.baghdadCenter.lng
            let addr = tripContainer.decodeNonBlankStringIfPresent(forKey: .pickupAddress) ?? "بغداد"
            return LatLngPoint(lat: lat, lng: lng, addressAr: addr, addressEn: addr)
        }()

        let dropoffPoint: LatLngPoint = {
            if let d = try? tripContainer.decodeIfPresent(LatLngPoint.self, forKey: .dropoff) {
                return d
            }
            let lat = tripContainer.decodeFlexibleDoubleIfPresent(forKey: .dropoffLatitude) ?? 33.3024
            let lng = tripContainer.decodeFlexibleDoubleIfPresent(forKey: .dropoffLongitude) ?? 44.4258
            let addr = tripContainer.decodeNonBlankStringIfPresent(forKey: .dropoffAddress) ?? "بغداد"
            return LatLngPoint(lat: lat, lng: lng, addressAr: addr, addressEn: addr)
        }()

        let fare = max(
            0,
            tripContainer.decodeFlexibleIntIfPresent(forKey: .finalFareIqd)
                ?? tripContainer.decodeFlexibleIntIfPresent(forKey: .passengerPaysIqd)
                ?? tripContainer.decodeFlexibleIntIfPresent(forKey: .estimatedFareIqd)
                ?? tripContainer.decodeFlexibleIntIfPresent(forKey: .fareIqd)
                ?? 0
        )

        let rawVehicleClass: String = {
            if let vcObj = try? root.decodeIfPresent(NestedVehicleClassCode.self, forKey: .vehicleClassObj),
               let code = vcObj.code, !code.isEmpty {
                return code
            }
            if let direct = tripContainer.decodeNonBlankStringIfPresent(forKey: .vehicleClassObj) {
                return direct
            }
            return "taxi"
        }()

        let resolvedCaptain: AssignedCaptainSummary? = {
            let capSummary = (try? root.decodeIfPresent(AssignedCaptainSummary.self, forKey: .captain))
                ?? (try? tripContainer.decodeIfPresent(AssignedCaptainSummary.self, forKey: .captain))
            guard let capSummary else { return nil }
            let vehicleRow = try? root.decodeIfPresent(NestedVehicleRow.self, forKey: .vehicle)
            let locationRow = try? root.decodeIfPresent(NestedCaptainLocationRow.self, forKey: .captainLocation)

            let combinedVehicle = [vehicleRow?.make, vehicleRow?.model]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")

            let ageSeconds: Int? = {
                guard let rawUpdated = locationRow?.updatedAt,
                      let date = YabaDateParser.parseISO8601(rawUpdated) else {
                    return capSummary.locationUpdatedSecondsAgo
                }
                return max(0, Int(Date().timeIntervalSince(date)))
            }()

            return AssignedCaptainSummary(
                captainId: capSummary.captainId,
                fullName: capSummary.fullName,
                phoneMasked: capSummary.phoneMasked,
                vehicleMakeModel: combinedVehicle.isEmpty ? capSummary.vehicleMakeModel : combinedVehicle,
                plateNumber: vehicleRow?.plateNumber ?? capSummary.plateNumber,
                vehicleColorAr: vehicleRow?.colorAr ?? vehicleRow?.color ?? capSummary.vehicleColorAr,
                rating: capSummary.rating,
                ratingCount: capSummary.ratingCount,
                photoPath: capSummary.photoPath,
                classification: capSummary.classification,
                tierCode: capSummary.tierCode,
                tierNameAr: capSummary.tierNameAr,
                lastLocationLat: locationRow?.latitude ?? capSummary.lastLocationLat,
                lastLocationLng: locationRow?.longitude ?? capSummary.lastLocationLng,
                locationUpdatedSecondsAgo: ageSeconds,
                vehicleBodyStyle: vehicleRow?.verifiedBodyStyle ?? capSummary.vehicleBodyStyle,
                vehicleColorCode: vehicleRow?.verifiedColorCode ?? capSummary.vehicleColorCode,
                vehicleMarkerIcon: vehicleRow?.markerIcon ?? capSummary.vehicleMarkerIcon
            )
        }()

        let rawCreated = tripContainer.decodeNonBlankStringIfPresent(forKey: .requestedAt)
            ?? tripContainer.decodeNonBlankStringIfPresent(forKey: .createdAt)
            ?? ""

        self.tripId = resolvedId
        self.stage = TripLifecycleStage(rawValue: rawStatus) ?? .requested
        self.pickup = pickupPoint
        self.dropoff = dropoffPoint
        self.fareIqd = fare
        self.discountIqd = max(0, tripContainer.decodeFlexibleIntIfPresent(forKey: .discountIqd) ?? 0)
        self.vehicleClass = rawVehicleClass
        self.paymentMethod = tripContainer.decodeNonBlankStringIfPresent(forKey: .paymentMethod) ?? "cash"
        self.captain = resolvedCaptain
        self.createdAtIso = rawCreated
        self.createdAtFormatted = YabaDateParser.formatLocalDateTime(rawCreated)
        self.acceptedAtIso = tripContainer.decodeNonBlankStringIfPresent(forKey: .acceptedAt)
        self.arrivedAtIso = tripContainer.decodeNonBlankStringIfPresent(forKey: .arrivedAt)
        self.startedAtIso = tripContainer.decodeNonBlankStringIfPresent(forKey: .startedAt)
        self.completedAtIso = tripContainer.decodeNonBlankStringIfPresent(forKey: .completedAt)
        self.ratingSubmitted = root.decodeFlexibleBoolIfPresent(forKey: .myRatingSubmitted) ?? false
        self.availableCaptainsCount = root.decodeFlexibleIntIfPresent(forKey: .availableCaptainsCount)
        self.cashCollectionStatus = tripContainer.decodeNonBlankStringIfPresent(forKey: .cashCollectionStatus)
        self.cashCollectedIqd = tripContainer.decodeFlexibleIntIfPresent(forKey: .cashCollectedIqd)
        self.cashDisputeReason = tripContainer.decodeNonBlankStringIfPresent(forKey: .cashDisputeReason)
        self.dropoffOutcome = tripContainer.decodeNonBlankStringIfPresent(forKey: .dropoffOutcome)
        self.dropoffReason = tripContainer.decodeNonBlankStringIfPresent(forKey: .dropoffReason)
        self.dropoffConfirmedAt = tripContainer.decodeNonBlankStringIfPresent(forKey: .dropoffConfirmedAt)
        self.earlyEndRequestedBy = tripContainer.decodeNonBlankStringIfPresent(forKey: .earlyEndRequestedBy)
        self.earlyEndStatus = tripContainer.decodeNonBlankStringIfPresent(forKey: .earlyEndStatus)
        self.earlyEndReason = tripContainer.decodeNonBlankStringIfPresent(forKey: .earlyEndReason)
        self.fareRevisionCount = max(
            0,
            root.decodeFlexibleIntIfPresent(forKey: .fareRevisionCount)
                ?? tripContainer.decodeFlexibleIntIfPresent(forKey: .fareRevisionCount)
                ?? 0
        )
        let resolvedMode = root.decodeNonBlankStringIfPresent(forKey: .tripDirectionMode)
            ?? root.decodeNonBlankStringIfPresent(forKey: .tripMode)
            ?? tripContainer.decodeNonBlankStringIfPresent(forKey: .tripDirectionMode)
            ?? tripContainer.decodeNonBlankStringIfPresent(forKey: .tripMode)
            ?? "one_way"
        self.tripMode = resolvedMode
        self.originalTripMode = tripContainer.decodeNonBlankStringIfPresent(forKey: .originalTripMode)
            ?? root.decodeNonBlankStringIfPresent(forKey: .originalTripMode)
            ?? resolvedMode
        self.outboundFareIqd = tripContainer.decodeFlexibleIntIfPresent(forKey: .outboundFareIqd)
            ?? root.decodeFlexibleIntIfPresent(forKey: .outboundFareIqd)
        self.returnFareIqd = tripContainer.decodeFlexibleIntIfPresent(forKey: .returnFareIqd)
            ?? root.decodeFlexibleIntIfPresent(forKey: .returnFareIqd)
        self.freeWaitingMinutes = max(
            0,
            tripContainer.decodeFlexibleIntIfPresent(forKey: .freeWaitingMinutes)
                ?? root.decodeFlexibleIntIfPresent(forKey: .freeWaitingMinutes)
                ?? 5
        )
        self.waitingMinutes = max(
            0,
            tripContainer.decodeFlexibleIntIfPresent(forKey: .waitingMinutes)
                ?? root.decodeFlexibleIntIfPresent(forKey: .waitingMinutes)
                ?? 0
        )
        self.extraWaitingMinutes = max(
            0,
            tripContainer.decodeFlexibleIntIfPresent(forKey: .extraWaitingMinutes)
                ?? root.decodeFlexibleIntIfPresent(forKey: .extraWaitingMinutes)
                ?? 0
        )
        self.waitingFeeIqd = max(
            0,
            tripContainer.decodeFlexibleIntIfPresent(forKey: .waitingFeeIqd)
                ?? root.decodeFlexibleIntIfPresent(forKey: .waitingFeeIqd)
                ?? 0
        )
        self.turnaroundArrivedAt = tripContainer.decodeNonBlankStringIfPresent(forKey: .turnaroundArrivedAt)
            ?? root.decodeNonBlankStringIfPresent(forKey: .turnaroundArrivedAt)
        self.turnaroundDepartedAt = tripContainer.decodeNonBlankStringIfPresent(forKey: .turnaroundDepartedAt)
            ?? root.decodeNonBlankStringIfPresent(forKey: .turnaroundDepartedAt)
        self.convertedToOneWayAt = tripContainer.decodeNonBlankStringIfPresent(forKey: .convertedToOneWayAt)
            ?? root.decodeNonBlankStringIfPresent(forKey: .convertedToOneWayAt)
        self.routeStops = (try? root.decodeIfPresent([RouteStop].self, forKey: .routeStops)) ?? []
        self.meetingInfo = try? root.decodeIfPresent(TripMeetingInfo.self, forKey: .meetingInfo)
        self.pendingDestinationChange = (try? root.decodeIfPresent(TripDestinationChangeRecord.self, forKey: .pendingDestinationChange))
            ?? (try? tripContainer.decodeIfPresent(TripDestinationChangeRecord.self, forKey: .pendingDestinationChange))
        self.latestDestinationChange = (try? root.decodeIfPresent(TripDestinationChangeRecord.self, forKey: .latestDestinationChange))
            ?? (try? tripContainer.decodeIfPresent(TripDestinationChangeRecord.self, forKey: .latestDestinationChange))
        self.fareBreakdown = (try? root.decodeIfPresent(TripFareBreakdown.self, forKey: .fareBreakdown))
            ?? (try? tripContainer.decodeIfPresent(TripFareBreakdown.self, forKey: .fareBreakdown))
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(tripId, forKey: .id)
        try c.encode(stage.rawValue, forKey: .status)
        try c.encode(pickup, forKey: .pickup)
        try c.encode(dropoff, forKey: .dropoff)
        try c.encode(fareIqd, forKey: .finalFareIqd)
        try c.encode(discountIqd, forKey: .discountIqd)
        try c.encode(vehicleClass, forKey: .vehicleClassObj)
        try c.encode(paymentMethod, forKey: .paymentMethod)
        try c.encodeIfPresent(captain, forKey: .captain)
        try c.encode(ratingSubmitted, forKey: .myRatingSubmitted)
    }
}

public enum YabaDateParser {
    public static func parseISO8601(_ raw: String?) -> Date? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = fractional.date(from: raw) { return d }

        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        if let d = standard.date(from: raw) { return d }

        let fallbackFormats = ["yyyy-MM-dd HH:mm", "yyyy-MM-dd HH:mm:ss"]
        for pattern in fallbackFormats {
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.timeZone = TimeZone(secondsFromGMT: 0)
            df.dateFormat = pattern
            if let d = df.date(from: raw) { return d }
        }
        return nil
    }

    /// Formats a server UTC ISO-8601 timestamp into local device `HH:mm`.
    public static func formatLocalTimeHHMM(_ raw: String?) -> String {
        guard let date = parseISO8601(raw) else {
            return String((raw ?? "").dropFirst(11).prefix(5))
        }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = .current
        df.dateFormat = "HH:mm"
        return df.string(from: date)
    }

    /// Formats a server UTC ISO-8601 timestamp into local device `yyyy-MM-dd · HH:mm`.
    public static func formatLocalDateTime(_ raw: String?) -> String {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return "" }
        guard let date = parseISO8601(trimmed) else {
            return String(trimmed.prefix(16)).replacingOccurrences(of: "T", with: " · ")
        }
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.timeZone = .current
        df.dateFormat = "yyyy-MM-dd · HH:mm"
        return df.string(from: date)
    }
}
