import Foundation

// MARK: - Vehicle Classes

public struct VehicleClassOption: Codable, Sendable, Equatable, Identifiable {
    public var id: String { code }
    public let code: String
    public let nameAr: String
    public let nameEn: String
    public let descriptionAr: String
    public let capacity: Int
    public let isEnabledOnServer: Bool
    public let sortOrder: Int

    enum CodingKeys: String, CodingKey {
        case code
        case nameAr = "name_ar"
        case nameEn = "name_en"
        case descriptionAr = "description_ar"
        case capacity = "max_passengers"
        case isEnabledOnServer = "is_active"
        case sortOrder = "sort_order"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let resolvedCode = c.decodeNonBlankStringIfPresent(forKey: .code) ?? "taxi"
        self.code = resolvedCode
        self.nameAr = c.decodeNonBlankStringIfPresent(forKey: .nameAr) ?? resolvedCode
        self.nameEn = c.decodeNonBlankStringIfPresent(forKey: .nameEn) ?? resolvedCode.uppercased()
        self.descriptionAr = c.decodeNonBlankStringIfPresent(forKey: .descriptionAr) ?? "فئة معتمدة"
        self.capacity = c.decodeFlexibleIntIfPresent(forKey: .capacity) ?? 4
        self.isEnabledOnServer = c.decodeFlexibleBoolIfPresent(forKey: .isEnabledOnServer) ?? true
        self.sortOrder = c.decodeFlexibleIntIfPresent(forKey: .sortOrder) ?? 0
    }

    public func localizedName(for language: YabaAppLanguage) -> String {
        language.tr(nameAr, nameEn)
    }

    public func localizedDescription(for language: YabaAppLanguage) -> String {
        language.tr(descriptionAr, nameEn)
    }
}

// MARK: - Route Preview (`taxi-passenger-route`)

public enum TripBookingMode: String, Codable, Sendable {
    case oneWay = "one_way"
    case twoStops = "two_stops"
    case roundTrip = "round_trip"

    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let raw = (try? c.decode(String.self))?.lowercased() ?? "one_way"
        switch raw {
        case "two_stops", "multi_stop": self = .twoStops
        case "round_trip": self = .roundTrip
        default: self = .oneWay
        }
    }
}

public struct RouteCoordinateInput: Codable, Sendable {
    public let lat: Double
    public let lng: Double

    public init(lat: Double, lng: Double) {
        self.lat = lat
        self.lng = lng
    }
}

public struct PassengerRouteRequest: Codable, Sendable {
    public let pickup: RouteCoordinateInput
    public let dropoff: RouteCoordinateInput
    public let cityId: Int
    public let purpose: String
    public let tripMode: String?
    public let waypoints: [RouteCoordinateInput]?

    enum CodingKeys: String, CodingKey {
        case pickup, dropoff
        case cityId = "city_id"
        case purpose
        case tripMode = "trip_mode"
        case waypoints
    }

    public init(
        pickup: LatLngPoint,
        dropoff: LatLngPoint,
        cityId: Int = 1,
        purpose: String = "route_preview",
        tripMode: TripBookingMode = .oneWay,
        waypoints: [LatLngPoint] = []
    ) {
        self.pickup = RouteCoordinateInput(lat: pickup.lat, lng: pickup.lng)
        self.dropoff = RouteCoordinateInput(lat: dropoff.lat, lng: dropoff.lng)
        self.cityId = cityId
        self.purpose = purpose
        self.tripMode = tripMode == .oneWay ? nil : tripMode.rawValue
        self.waypoints = waypoints.isEmpty ? nil : waypoints.map { RouteCoordinateInput(lat: $0.lat, lng: $0.lng) }
    }
}

public struct RouteGeoJsonGeometry: Codable, Sendable, Equatable {
    public let type: String?
    /// GeoJSON coordinate pairs `[lng, lat]`.
    public let coordinates: [[Double]]

    public init(type: String? = "LineString", coordinates: [[Double]] = []) {
        self.type = type
        self.coordinates = coordinates
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.type = c.decodeNonBlankStringIfPresent(forKey: .type)
        self.coordinates = (try? c.decodeIfPresent([[Double]].self, forKey: .coordinates)) ?? []
    }
}

public struct SpeedReadingInterval: Codable, Sendable, Equatable {
    public let startIndex: Int
    public let endIndex: Int
    public let speed: String

    enum CodingKeys: String, CodingKey {
        case startPolylinePointIndex
        case endPolylinePointIndex
        case startIndex = "start_index"
        case endIndex = "end_index"
        case speed
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.startIndex = c.decodeFlexibleIntIfPresent(forKey: .startPolylinePointIndex)
            ?? c.decodeFlexibleIntIfPresent(forKey: .startIndex)
            ?? 0
        self.endIndex = c.decodeFlexibleIntIfPresent(forKey: .endPolylinePointIndex)
            ?? c.decodeFlexibleIntIfPresent(forKey: .endIndex)
            ?? 0
        self.speed = c.decodeNonBlankStringIfPresent(forKey: .speed) ?? "UNKNOWN"
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(startIndex, forKey: .startIndex)
        try c.encode(endIndex, forKey: .endIndex)
        try c.encode(speed, forKey: .speed)
    }
}

public struct VerifiedRoutePayload: Codable, Sendable, Equatable {
    public let distanceMeters: Double
    public let durationSeconds: Double
    public let staticDurationSeconds: Double?
    public let trafficAvailable: Bool
    public let geometry: RouteGeoJsonGeometry?
    public let speedIntervals: [SpeedReadingInterval]

    enum CodingKeys: String, CodingKey {
        case distanceMeters = "distance_m"
        case durationSeconds = "duration_s"
        case staticDurationSeconds = "static_duration_s"
        case typicalDurationSeconds = "typical_duration_s"
        case trafficAvailable = "traffic_available"
        case trafficBaselineAvailable = "traffic_baseline_available"
        case geometry
        case routeGeometry = "route_geometry"
        case speedIntervals = "speed_reading_intervals"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.distanceMeters = c.decodeFlexibleDoubleIfPresent(forKey: .distanceMeters) ?? 0
        self.durationSeconds = c.decodeFlexibleDoubleIfPresent(forKey: .durationSeconds) ?? 0
        self.staticDurationSeconds = c.decodeFlexibleDoubleIfPresent(forKey: .staticDurationSeconds)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .typicalDurationSeconds)
        self.trafficAvailable = c.decodeFlexibleBoolIfPresent(forKey: .trafficAvailable)
            ?? c.decodeFlexibleBoolIfPresent(forKey: .trafficBaselineAvailable)
            ?? false
        self.geometry = (try? c.decodeIfPresent(RouteGeoJsonGeometry.self, forKey: .geometry))
            ?? (try? c.decodeIfPresent(RouteGeoJsonGeometry.self, forKey: .routeGeometry))
        self.speedIntervals = (try? c.decodeIfPresent([SpeedReadingInterval].self, forKey: .speedIntervals)) ?? []
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(distanceMeters, forKey: .distanceMeters)
        try c.encode(durationSeconds, forKey: .durationSeconds)
        try c.encodeIfPresent(staticDurationSeconds, forKey: .staticDurationSeconds)
        try c.encode(trafficAvailable, forKey: .trafficAvailable)
        try c.encodeIfPresent(geometry, forKey: .geometry)
        try c.encode(speedIntervals, forKey: .speedIntervals)
    }
}

public struct PassengerRouteEnvelope: Codable, Sendable {
    public let ok: Bool
    public let error: String?
    public let route: VerifiedRoutePayload?

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? true
        self.error = c.decodeNonBlankStringIfPresent(forKey: .error)
        self.route = try? c.decodeIfPresent(VerifiedRoutePayload.self, forKey: .route)
    }
}

// MARK: - Fare Quote (`taxi-pricing` & `rpc/quote_class_fares`)

public struct QuoteWaypointInput: Codable, Sendable {
    public let address: String
    public let latitude: Double
    public let longitude: Double

    public init(point: LatLngPoint) {
        let candidate = [point.addressAr, point.addressEn, point.neighborhoodAr ?? ""]
            .first { $0.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3 }
            ?? String(format: "%.5f, %.5f", point.lat, point.lng)
        self.address = String(candidate.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        self.latitude = point.lat
        self.longitude = point.lng
    }
}

public struct QuoteFareRequest: Codable, Sendable {
    public let action: String
    public let pickupAddress: String
    public let dropoffAddress: String
    public let pickupLatitude: Double
    public let pickupLongitude: Double
    public let dropoffLatitude: Double
    public let dropoffLongitude: Double
    public let cityId: Int
    public let includeGeometry: Bool
    public let tripMode: String?
    public let tripDirectionMode: String?
    public let waypoints: [QuoteWaypointInput]?

    enum CodingKeys: String, CodingKey {
        case action
        case pickupAddress = "pickup_address"
        case dropoffAddress = "dropoff_address"
        case pickupLatitude = "pickup_latitude"
        case pickupLongitude = "pickup_longitude"
        case dropoffLatitude = "dropoff_latitude"
        case dropoffLongitude = "dropoff_longitude"
        case cityId = "city_id"
        case includeGeometry = "include_geometry"
        case tripMode = "trip_mode"
        case tripDirectionMode = "trip_direction_mode"
        case waypoints
    }

    public init(
        pickup: LatLngPoint,
        dropoff: LatLngPoint,
        cityId: Int = 1,
        tripMode: TripBookingMode = .oneWay,
        waypoints: [LatLngPoint] = [],
        includeGeometry: Bool = true
    ) {
        self.action = YabaEndpoints.Trips.PricingAction.quoteFare.rawValue
        self.pickupAddress = Self.safeAddress(pickup)
        self.dropoffAddress = Self.safeAddress(dropoff)
        self.pickupLatitude = pickup.lat
        self.pickupLongitude = pickup.lng
        self.dropoffLatitude = dropoff.lat
        self.dropoffLongitude = dropoff.lng
        self.cityId = cityId
        self.includeGeometry = includeGeometry
        self.tripMode = tripMode == .oneWay ? nil : tripMode.rawValue
        self.tripDirectionMode = tripMode == .roundTrip ? "round_trip" : "one_way"
        self.waypoints = waypoints.isEmpty ? nil : waypoints.map(QuoteWaypointInput.init(point:))
    }

    private static func safeAddress(_ point: LatLngPoint) -> String {
        let candidate = [point.addressAr, point.addressEn, point.neighborhoodAr ?? ""]
            .first { $0.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3 }
        if let candidate {
            return String(candidate.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        }
        return String(format: "%.5f, %.5f", point.lat, point.lng)
    }
}

public struct InlineQuoteClassOption: Codable, Sendable, Equatable {
    public let vehicleClass: String
    public let nameAr: String?
    public let nameEn: String?
    public let maxPassengers: Int?
    public let finalFareIqd: Int
    public let originalFareIqd: Int?
    public let vipDiscountIqd: Int?
    public let outboundFareIqd: Int?
    public let returnFareIqd: Int?
    public let freeWaitingMinutes: Int?
    public let sortOrder: Int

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
        case sortOrder = "sort_order"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.vehicleClass = c.decodeNonBlankStringIfPresent(forKey: .vehicleClass) ?? "taxi"
        self.nameAr = c.decodeNonBlankStringIfPresent(forKey: .nameAr)
        self.nameEn = c.decodeNonBlankStringIfPresent(forKey: .nameEn)
        self.maxPassengers = c.decodeFlexibleIntIfPresent(forKey: .maxPassengers)
        self.finalFareIqd = c.decodeFlexibleIntIfPresent(forKey: .fareIqd)
            ?? c.decodeFlexibleIntIfPresent(forKey: .finalFareIqd)
            ?? 0
        self.originalFareIqd = c.decodeFlexibleIntIfPresent(forKey: .originalFareIqd)
        self.vipDiscountIqd = c.decodeFlexibleIntIfPresent(forKey: .vipDiscountIqd)
        self.outboundFareIqd = c.decodeFlexibleIntIfPresent(forKey: .outboundFareIqd)
        self.returnFareIqd = c.decodeFlexibleIntIfPresent(forKey: .returnFareIqd)
        self.freeWaitingMinutes = c.decodeFlexibleIntIfPresent(forKey: .freeWaitingMinutes)
        self.sortOrder = c.decodeFlexibleIntIfPresent(forKey: .sortOrder) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(vehicleClass, forKey: .vehicleClass)
        try c.encodeIfPresent(nameAr, forKey: .nameAr)
        try c.encodeIfPresent(nameEn, forKey: .nameEn)
        try c.encodeIfPresent(maxPassengers, forKey: .maxPassengers)
        try c.encode(finalFareIqd, forKey: .finalFareIqd)
        try c.encodeIfPresent(originalFareIqd, forKey: .originalFareIqd)
        try c.encodeIfPresent(vipDiscountIqd, forKey: .vipDiscountIqd)
        try c.encodeIfPresent(outboundFareIqd, forKey: .outboundFareIqd)
        try c.encodeIfPresent(returnFareIqd, forKey: .returnFareIqd)
        try c.encodeIfPresent(freeWaitingMinutes, forKey: .freeWaitingMinutes)
        try c.encode(sortOrder, forKey: .sortOrder)
    }

    public func asClassFareOption() -> ClassFareOption? {
        guard finalFareIqd > 0 else { return nil }
        return ClassFareOption(
            vehicleClass: vehicleClass,
            nameAr: nameAr ?? vehicleClass,
            nameEn: nameEn ?? vehicleClass,
            maxPassengers: maxPassengers ?? 4,
            fareIqd: finalFareIqd,
            originalFareIqd: originalFareIqd,
            vipDiscountIqd: vipDiscountIqd,
            outboundFareIqd: outboundFareIqd,
            returnFareIqd: returnFareIqd,
            freeWaitingMinutes: freeWaitingMinutes
        )
    }
}

public struct ServerFareQuote: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let estimatedFareIqd: Int
    public let expiresAtIso: String?
    public let distanceMeters: Double?
    public let durationSeconds: Double?
    public let staticDurationSeconds: Double?
    public let trafficAvailable: Bool
    public let tripMode: TripBookingMode
    public let outboundFareIqd: Int?
    public let returnFareIqd: Int?
    public let freeWaitingMinutes: Int
    public let peakTrafficAddonIqd: Int
    public let routeGeometry: RouteGeoJsonGeometry?
    public let speedIntervals: [SpeedReadingInterval]
    public let options: [InlineQuoteClassOption]
    public let originalFareIqd: Int?
    public let appliedDiscountType: String?
    public let discountIqd: Int?
    public let vipLevel: Int?
    public let isFrozen: Bool
    public let nextLevelHint: String?

    enum CodingKeys: String, CodingKey {
        case id
        case fareQuoteId = "fare_quote_id"
        case quoteId = "quote_id"
        case estimatedFareIqd = "estimated_fare_iqd"
        case fareIqd = "fare_iqd"
        case totalFareIqd = "total_fare_iqd"
        case finalFareIqd = "final_fare_iqd"
        case originalFareIqd = "original_fare_iqd"
        case appliedDiscountType = "applied_discount_type"
        case discountIqd = "discount_iqd"
        case vipLevel = "vip_level"
        case isFrozen = "is_frozen"
        case nextLevelHint = "next_level_hint"
        case expiresAtIso = "expires_at"
        case distanceMeters = "distance_m"
        case durationSeconds = "duration_s"
        case staticDurationSeconds = "static_duration_s"
        case typicalDurationSeconds = "typical_duration_s"
        case trafficAvailable = "traffic_available"
        case trafficBaselineAvailable = "traffic_baseline_available"
        case tripMode = "trip_mode"
        case tripDirectionMode = "trip_direction_mode"
        case outboundFareIqd = "outbound_fare_iqd"
        case returnFareIqd = "return_fare_iqd"
        case freeWaitingMinutes = "free_waiting_minutes"
        case routeGeometry = "route_geometry"
        case speedIntervals = "speed_reading_intervals"
        case fareComponents = "fare_components"
        case options
    }

    private struct FareComponents: Decodable {
        let outboundFareIqd: Int?
        let returnFareIqd: Int?
        let freeWaitingMinutes: Int?
        let peakTrafficAddonIqd: Int?

        enum CodingKeys: String, CodingKey {
            case outboundFareIqd = "outbound_fare_iqd"
            case returnFareIqd = "return_fare_iqd"
            case freeWaitingMinutes = "free_waiting_minutes"
            case peakTrafficAddonIqd = "peak_traffic_addon_iqd"
        }
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id)
            ?? c.decodeNonBlankStringIfPresent(forKey: .fareQuoteId)
            ?? c.decodeNonBlankStringIfPresent(forKey: .quoteId)
            ?? ""
        self.estimatedFareIqd = c.decodeFlexibleIntIfPresent(forKey: .estimatedFareIqd)
            ?? c.decodeFlexibleIntIfPresent(forKey: .fareIqd)
            ?? c.decodeFlexibleIntIfPresent(forKey: .totalFareIqd)
            ?? c.decodeFlexibleIntIfPresent(forKey: .finalFareIqd)
            ?? 0
        self.expiresAtIso = c.decodeNonBlankStringIfPresent(forKey: .expiresAtIso)
        self.distanceMeters = c.decodeFlexibleDoubleIfPresent(forKey: .distanceMeters)
        self.durationSeconds = c.decodeFlexibleDoubleIfPresent(forKey: .durationSeconds)
        self.staticDurationSeconds = c.decodeFlexibleDoubleIfPresent(forKey: .staticDurationSeconds)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .typicalDurationSeconds)
        self.trafficAvailable = c.decodeFlexibleBoolIfPresent(forKey: .trafficAvailable)
            ?? c.decodeFlexibleBoolIfPresent(forKey: .trafficBaselineAvailable)
            ?? false
        if let rawMode = (c.decodeNonBlankStringIfPresent(forKey: .tripDirectionMode)
            ?? c.decodeNonBlankStringIfPresent(forKey: .tripMode))?.lowercased() {
            switch rawMode {
            case "two_stops", "multi_stop": self.tripMode = .twoStops
            case "round_trip": self.tripMode = .roundTrip
            default: self.tripMode = .oneWay
            }
        } else {
            self.tripMode = .oneWay
        }
        let comp = try? c.decodeIfPresent(FareComponents.self, forKey: .fareComponents)
        self.outboundFareIqd = c.decodeFlexibleIntIfPresent(forKey: .outboundFareIqd) ?? comp?.outboundFareIqd
        self.returnFareIqd = c.decodeFlexibleIntIfPresent(forKey: .returnFareIqd) ?? comp?.returnFareIqd
        self.freeWaitingMinutes = max(0, c.decodeFlexibleIntIfPresent(forKey: .freeWaitingMinutes) ?? comp?.freeWaitingMinutes ?? 5)
        self.peakTrafficAddonIqd = max(0, comp?.peakTrafficAddonIqd ?? 0)
        self.routeGeometry = try? c.decodeIfPresent(RouteGeoJsonGeometry.self, forKey: .routeGeometry)
        self.speedIntervals = (try? c.decodeIfPresent([SpeedReadingInterval].self, forKey: .speedIntervals)) ?? []
        self.options = (try? c.decodeIfPresent([InlineQuoteClassOption].self, forKey: .options)) ?? []
        self.originalFareIqd = c.decodeFlexibleIntIfPresent(forKey: .originalFareIqd)
        self.appliedDiscountType = c.decodeNonBlankStringIfPresent(forKey: .appliedDiscountType)
        self.discountIqd = c.decodeFlexibleIntIfPresent(forKey: .discountIqd)
        self.vipLevel = c.decodeFlexibleIntIfPresent(forKey: .vipLevel)
        self.isFrozen = c.decodeFlexibleBoolIfPresent(forKey: .isFrozen) ?? false
        self.nextLevelHint = c.decodeNonBlankStringIfPresent(forKey: .nextLevelHint)
    }

    public func withFallbackSpeedIntervals(_ intervals: [SpeedReadingInterval]) -> ServerFareQuote {
        guard speedIntervals.isEmpty, !intervals.isEmpty else { return self }
        return ServerFareQuote(
            id: id,
            estimatedFareIqd: estimatedFareIqd,
            expiresAtIso: expiresAtIso,
            distanceMeters: distanceMeters,
            durationSeconds: durationSeconds,
            staticDurationSeconds: staticDurationSeconds,
            trafficAvailable: trafficAvailable,
            tripMode: tripMode,
            outboundFareIqd: outboundFareIqd,
            returnFareIqd: returnFareIqd,
            freeWaitingMinutes: freeWaitingMinutes,
            peakTrafficAddonIqd: peakTrafficAddonIqd,
            routeGeometry: routeGeometry,
            speedIntervals: intervals,
            options: options,
            originalFareIqd: originalFareIqd,
            appliedDiscountType: appliedDiscountType,
            discountIqd: discountIqd,
            vipLevel: vipLevel,
            isFrozen: isFrozen,
            nextLevelHint: nextLevelHint
        )
    }

    private init(
        id: String,
        estimatedFareIqd: Int,
        expiresAtIso: String?,
        distanceMeters: Double?,
        durationSeconds: Double?,
        staticDurationSeconds: Double?,
        trafficAvailable: Bool,
        tripMode: TripBookingMode,
        outboundFareIqd: Int?,
        returnFareIqd: Int?,
        freeWaitingMinutes: Int,
        peakTrafficAddonIqd: Int,
        routeGeometry: RouteGeoJsonGeometry?,
        speedIntervals: [SpeedReadingInterval],
        options: [InlineQuoteClassOption],
        originalFareIqd: Int? = nil,
        appliedDiscountType: String? = nil,
        discountIqd: Int? = nil,
        vipLevel: Int? = nil,
        isFrozen: Bool = false,
        nextLevelHint: String? = nil
    ) {
        self.id = id
        self.estimatedFareIqd = estimatedFareIqd
        self.expiresAtIso = expiresAtIso
        self.distanceMeters = distanceMeters
        self.durationSeconds = durationSeconds
        self.staticDurationSeconds = staticDurationSeconds
        self.trafficAvailable = trafficAvailable
        self.tripMode = tripMode
        self.outboundFareIqd = outboundFareIqd
        self.returnFareIqd = returnFareIqd
        self.freeWaitingMinutes = freeWaitingMinutes
        self.peakTrafficAddonIqd = peakTrafficAddonIqd
        self.routeGeometry = routeGeometry
        self.speedIntervals = speedIntervals
        self.options = options
        self.originalFareIqd = originalFareIqd
        self.appliedDiscountType = appliedDiscountType
        self.discountIqd = discountIqd
        self.vipLevel = vipLevel
        self.isFrozen = isFrozen
        self.nextLevelHint = nextLevelHint
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(estimatedFareIqd, forKey: .estimatedFareIqd)
        try c.encodeIfPresent(expiresAtIso, forKey: .expiresAtIso)
        try c.encodeIfPresent(distanceMeters, forKey: .distanceMeters)
        try c.encodeIfPresent(durationSeconds, forKey: .durationSeconds)
        try c.encodeIfPresent(staticDurationSeconds, forKey: .staticDurationSeconds)
        try c.encode(trafficAvailable, forKey: .trafficAvailable)
        try c.encode(tripMode.rawValue, forKey: .tripMode)
        try c.encodeIfPresent(outboundFareIqd, forKey: .outboundFareIqd)
        try c.encodeIfPresent(returnFareIqd, forKey: .returnFareIqd)
        try c.encode(freeWaitingMinutes, forKey: .freeWaitingMinutes)
        try c.encodeIfPresent(routeGeometry, forKey: .routeGeometry)
        try c.encode(speedIntervals, forKey: .speedIntervals)
        try c.encode(options, forKey: .options)
    }
}

public struct FareQuoteEnvelope: Codable, Sendable {
    public let ok: Bool
    public let error: String?
    public let quote: ServerFareQuote?

    enum CodingKeys: String, CodingKey {
        case ok
        case error
        case quote
        case speedIntervals = "speed_reading_intervals"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? true
        self.error = c.decodeNonBlankStringIfPresent(forKey: .error)
        let decodedQuote = try? c.decodeIfPresent(ServerFareQuote.self, forKey: .quote)
        let rootIntervals = (try? c.decodeIfPresent([SpeedReadingInterval].self, forKey: .speedIntervals)) ?? []
        self.quote = decodedQuote?.withFallbackSpeedIntervals(rootIntervals)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ok, forKey: .ok)
        try c.encodeIfPresent(error, forKey: .error)
        try c.encodeIfPresent(quote, forKey: .quote)
    }
}

public struct QuoteClassFaresRequest: Codable, Sendable {
    public let quoteId: String

    enum CodingKeys: String, CodingKey {
        case quoteId = "p_quote_id"
    }

    public init(quoteId: String) {
        self.quoteId = quoteId
    }
}

// MARK: - Mid-Trip Destination Change («غيّر وجهتي»)

public struct QuoteDestinationChangeRequest: Codable, Sendable {
    public let action: String
    public let tripId: String
    public let dropoffLatitude: Double
    public let dropoffLongitude: Double
    public let dropoffAddress: String

    enum CodingKeys: String, CodingKey {
        case action
        case tripId = "trip_id"
        case dropoffLatitude = "dropoff_latitude"
        case dropoffLongitude = "dropoff_longitude"
        case dropoffAddress = "dropoff_address"
    }

    public init(tripId: String, dropoff: LatLngPoint) {
        self.action = YabaEndpoints.Trips.PricingAction.quoteDestinationChange.rawValue
        self.tripId = tripId
        self.dropoffLatitude = dropoff.lat
        self.dropoffLongitude = dropoff.lng
        self.dropoffAddress = dropoff.addressAr.isEmpty ? dropoff.addressEn : dropoff.addressAr
    }
}

public struct FareRevision: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tripId: String
    public let oldFareIqd: Int
    public let newFareIqd: Int
    public let differenceIqd: Int
    public let newDropoffAddress: String
    public let newDropoffLat: Double
    public let newDropoffLng: Double
    public let expiresAtIso: String?

    enum CodingKeys: String, CodingKey {
        case id
        case tripId = "trip_id"
        case oldFareIqd = "old_fare_iqd"
        case newFareIqd = "new_fare_iqd"
        case differenceIqd = "difference_iqd"
        case newDropoff = "new_dropoff"
        case newDropoffAddress = "new_dropoff_address"
        case newDropoffLat = "new_dropoff_latitude"
        case newDropoffLng = "new_dropoff_longitude"
        case expiresAtIso = "expires_at"
    }

    private struct NestedNewDropoff: Decodable {
        let address: String?
        let latitude: Double?
        let longitude: Double?
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? ""
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId) ?? ""
        let old = c.decodeFlexibleIntIfPresent(forKey: .oldFareIqd) ?? 0
        let new = c.decodeFlexibleIntIfPresent(forKey: .newFareIqd) ?? 0
        self.oldFareIqd = old
        self.newFareIqd = new
        self.differenceIqd = c.decodeFlexibleIntIfPresent(forKey: .differenceIqd) ?? (new - old)
        if let nested = try? c.decodeIfPresent(NestedNewDropoff.self, forKey: .newDropoff) {
            self.newDropoffAddress = nested.address ?? c.decodeNonBlankStringIfPresent(forKey: .newDropoffAddress) ?? ""
            self.newDropoffLat = nested.latitude ?? c.decodeFlexibleDoubleIfPresent(forKey: .newDropoffLat) ?? 0
            self.newDropoffLng = nested.longitude ?? c.decodeFlexibleDoubleIfPresent(forKey: .newDropoffLng) ?? 0
        } else {
            self.newDropoffAddress = c.decodeNonBlankStringIfPresent(forKey: .newDropoffAddress) ?? ""
            self.newDropoffLat = c.decodeFlexibleDoubleIfPresent(forKey: .newDropoffLat) ?? 0
            self.newDropoffLng = c.decodeFlexibleDoubleIfPresent(forKey: .newDropoffLng) ?? 0
        }
        self.expiresAtIso = c.decodeNonBlankStringIfPresent(forKey: .expiresAtIso)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(tripId, forKey: .tripId)
        try c.encode(oldFareIqd, forKey: .oldFareIqd)
        try c.encode(newFareIqd, forKey: .newFareIqd)
        try c.encode(differenceIqd, forKey: .differenceIqd)
        try c.encode(newDropoffAddress, forKey: .newDropoffAddress)
        try c.encode(newDropoffLat, forKey: .newDropoffLat)
        try c.encode(newDropoffLng, forKey: .newDropoffLng)
        try c.encodeIfPresent(expiresAtIso, forKey: .expiresAtIso)
    }
}

public struct FareRevisionEnvelope: Codable, Sendable {
    public let ok: Bool
    public let revision: FareRevision?

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? true
        self.revision = try? c.decodeIfPresent(FareRevision.self, forKey: .revision)
    }
}

public struct DestinationChangePreview: Codable, Sendable, Equatable {
    public let ok: Bool
    public let anchor: DestinationChangeAnchor?
    public let tripMode: TripBookingMode
    public let isReturnToPickupShortcut: Bool
    public let returnEndpointType: String?
    public let returnEndpoint: LatLngPoint?
    public let proposedStops: [RouteStop]
    public let routeGeometry: [[Double]]
    public let oldFareIqd: Int
    public let traveledFareIqd: Int
    public let newRouteFareIqd: Int
    public let minFareAdjustmentIqd: Int
    public let newTotalFareIqd: Int
    public let differenceIqd: Int
    public let newRouteDistanceMeters: Double
    public let newRouteDurationSeconds: Double

    enum CodingKeys: String, CodingKey {
        case ok, anchor
        case tripMode = "trip_mode"
        case isReturnToPickupShortcut = "is_return_to_pickup_shortcut"
        case returnEndpointType = "return_endpoint_type"
        case returnEndpoint = "return_endpoint"
        case proposedStops = "proposed_stops"
        case routeGeometry = "route_geometry"
        case oldFareIqd = "old_fare_iqd"
        case traveledFareIqd = "traveled_fare_iqd"
        case newRouteFareIqd = "new_route_fare_iqd"
        case minFareAdjustmentIqd = "min_fare_adjustment_iqd"
        case newTotalFareIqd = "new_total_fare_iqd"
        case differenceIqd = "difference_iqd"
        case newRouteDistanceMeters = "new_route_distance_m"
        case newRouteDurationSeconds = "new_route_duration_s"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? true
        self.anchor = try? c.decodeIfPresent(DestinationChangeAnchor.self, forKey: .anchor)
        let rawMode = c.decodeNonBlankStringIfPresent(forKey: .tripMode)?.lowercased() ?? "one_way"
        self.tripMode = (rawMode == "two_stops" || rawMode == "multi_stop") ? .twoStops : (rawMode == "round_trip" ? .roundTrip : .oneWay)
        self.isReturnToPickupShortcut = c.decodeFlexibleBoolIfPresent(forKey: .isReturnToPickupShortcut) ?? false
        self.returnEndpointType = c.decodeNonBlankStringIfPresent(forKey: .returnEndpointType)
        self.returnEndpoint = try? c.decodeIfPresent(LatLngPoint.self, forKey: .returnEndpoint)
        self.proposedStops = (try? c.decodeIfPresent([RouteStop].self, forKey: .proposedStops)) ?? []
        if let coords = try? c.decodeIfPresent([[Double]].self, forKey: .routeGeometry) {
            self.routeGeometry = coords
        } else if let geo = try? c.decodeIfPresent(RouteGeoJsonGeometry.self, forKey: .routeGeometry) {
            self.routeGeometry = geo.coordinates
        } else {
            self.routeGeometry = []
        }
        self.oldFareIqd = c.decodeFlexibleIntIfPresent(forKey: .oldFareIqd) ?? 0
        self.traveledFareIqd = c.decodeFlexibleIntIfPresent(forKey: .traveledFareIqd) ?? 0
        self.newRouteFareIqd = c.decodeFlexibleIntIfPresent(forKey: .newRouteFareIqd) ?? 0
        self.minFareAdjustmentIqd = c.decodeFlexibleIntIfPresent(forKey: .minFareAdjustmentIqd) ?? 0
        self.newTotalFareIqd = c.decodeFlexibleIntIfPresent(forKey: .newTotalFareIqd) ?? 0
        self.differenceIqd = c.decodeFlexibleIntIfPresent(forKey: .differenceIqd) ?? 0
        self.newRouteDistanceMeters = c.decodeFlexibleDoubleIfPresent(forKey: .newRouteDistanceMeters) ?? 0
        self.newRouteDurationSeconds = c.decodeFlexibleDoubleIfPresent(forKey: .newRouteDurationSeconds) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ok, forKey: .ok)
        try c.encodeIfPresent(anchor, forKey: .anchor)
        try c.encode(tripMode.rawValue, forKey: .tripMode)
        try c.encode(isReturnToPickupShortcut, forKey: .isReturnToPickupShortcut)
        try c.encodeIfPresent(returnEndpointType, forKey: .returnEndpointType)
        try c.encode(oldFareIqd, forKey: .oldFareIqd)
        try c.encode(traveledFareIqd, forKey: .traveledFareIqd)
        try c.encode(newRouteFareIqd, forKey: .newRouteFareIqd)
        try c.encode(minFareAdjustmentIqd, forKey: .minFareAdjustmentIqd)
        try c.encode(newTotalFareIqd, forKey: .newTotalFareIqd)
        try c.encode(differenceIqd, forKey: .differenceIqd)
        try c.encode(newRouteDistanceMeters, forKey: .newRouteDistanceMeters)
        try c.encode(newRouteDurationSeconds, forKey: .newRouteDurationSeconds)
    }
}

public struct DestinationChangeInitData: Codable, Sendable, Equatable {
    public let anchor: DestinationChangeAnchor?
    public let originalPickup: LatLngPoint?
    public let currentFareIqd: Int
    public let originalFareIqd: Int
    public let fareRevisionCount: Int
    public let pendingChange: TripDestinationChangeRecord?
    public let fareBreakdown: TripFareBreakdown?

    enum CodingKeys: String, CodingKey {
        case anchor
        case originalPickup = "original_pickup"
        case currentFareIqd = "current_fare_iqd"
        case originalFareIqd = "original_fare_iqd"
        case fareRevisionCount = "fare_revision_count"
        case pendingChange = "pending_change"
        case fareBreakdown = "fare_breakdown"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.anchor = try? c.decodeIfPresent(DestinationChangeAnchor.self, forKey: .anchor)
        self.originalPickup = try? c.decodeIfPresent(LatLngPoint.self, forKey: .originalPickup)
        let current = max(0, c.decodeFlexibleIntIfPresent(forKey: .currentFareIqd) ?? 0)
        self.currentFareIqd = current
        self.originalFareIqd = max(0, c.decodeFlexibleIntIfPresent(forKey: .originalFareIqd) ?? current)
        self.fareRevisionCount = max(0, c.decodeFlexibleIntIfPresent(forKey: .fareRevisionCount) ?? 0)
        self.pendingChange = try? c.decodeIfPresent(TripDestinationChangeRecord.self, forKey: .pendingChange)
        self.fareBreakdown = try? c.decodeIfPresent(TripFareBreakdown.self, forKey: .fareBreakdown)
    }
}

public struct DestinationChangeStateSnapshot: Codable, Sendable, Equatable {
    public let pendingChange: TripDestinationChangeRecord?
    public let latestChange: TripDestinationChangeRecord?
    public let changes: [TripDestinationChangeRecord]
    public let fareBreakdown: TripFareBreakdown?

    enum CodingKeys: String, CodingKey {
        case pendingChange = "pending_change"
        case latestChange = "latest_change"
        case changes
        case fareBreakdown = "fare_breakdown"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.pendingChange = try? c.decodeIfPresent(TripDestinationChangeRecord.self, forKey: .pendingChange)
        self.latestChange = try? c.decodeIfPresent(TripDestinationChangeRecord.self, forKey: .latestChange)
        self.changes = (try? c.decodeIfPresent([TripDestinationChangeRecord].self, forKey: .changes)) ?? []
        self.fareBreakdown = try? c.decodeIfPresent(TripFareBreakdown.self, forKey: .fareBreakdown)
    }
}

public struct PromoPreviewResult: Codable, Sendable, Equatable {
    public let ok: Bool
    public let valid: Bool
    public let code: String
    public let discountIqd: Int
    public let finalAmountIqd: Int?
    public let reasonAr: String?

    enum CodingKeys: String, CodingKey {
        case ok, valid, code
        case promoCode = "promo_code"
        case discountIqd = "discount_iqd"
        case finalAmountIqd = "final_amount_iqd"
        case reasonAr = "reason_ar"
        case error
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let okVal = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? true
        let discount = max(0, c.decodeFlexibleIntIfPresent(forKey: .discountIqd) ?? 0)
        self.ok = okVal
        self.valid = c.decodeFlexibleBoolIfPresent(forKey: .valid) ?? (okVal && discount > 0)
        self.code = c.decodeNonBlankStringIfPresent(forKey: .code)
            ?? c.decodeNonBlankStringIfPresent(forKey: .promoCode)
            ?? ""
        self.discountIqd = discount
        self.finalAmountIqd = c.decodeFlexibleIntIfPresent(forKey: .finalAmountIqd)
        self.reasonAr = c.decodeNonBlankStringIfPresent(forKey: .reasonAr)
            ?? c.decodeNonBlankStringIfPresent(forKey: .error)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ok, forKey: .ok)
        try c.encode(valid, forKey: .valid)
        try c.encode(code, forKey: .code)
        try c.encode(discountIqd, forKey: .discountIqd)
        try c.encodeIfPresent(finalAmountIqd, forKey: .finalAmountIqd)
        try c.encodeIfPresent(reasonAr, forKey: .reasonAr)
    }
}

public struct RecentDestinationItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let dropoffAddress: String
    public let dropoffLatitude: Double
    public let dropoffLongitude: Double

    enum CodingKeys: String, CodingKey {
        case id
        case dropoffAddress = "dropoff_address"
        case dropoffLatitude = "dropoff_latitude"
        case dropoffLongitude = "dropoff_longitude"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.dropoffAddress = c.decodeNonBlankStringIfPresent(forKey: .dropoffAddress) ?? "بغداد"
        self.dropoffLatitude = c.decodeFlexibleDoubleIfPresent(forKey: .dropoffLatitude) ?? 0
        self.dropoffLongitude = c.decodeFlexibleDoubleIfPresent(forKey: .dropoffLongitude) ?? 0
    }
}

public struct SavedCommuteItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let label: String
    public let pickupAddress: String
    public let pickupLatitude: Double
    public let pickupLongitude: Double
    public let dropoffAddress: String
    public let dropoffLatitude: Double
    public let dropoffLongitude: Double
    public let preferredVehicleClass: String
    public let useCount: Int

    enum CodingKeys: String, CodingKey {
        case id, label
        case pickupAddress = "pickup_address"
        case pickupLatitude = "pickup_latitude"
        case pickupLongitude = "pickup_longitude"
        case dropoffAddress = "dropoff_address"
        case dropoffLatitude = "dropoff_latitude"
        case dropoffLongitude = "dropoff_longitude"
        case preferredVehicleClass = "preferred_vehicle_class"
        case useCount = "use_count"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.label = c.decodeNonBlankStringIfPresent(forKey: .label) ?? "مشوار معتاد"
        self.pickupAddress = c.decodeNonBlankStringIfPresent(forKey: .pickupAddress) ?? "نقطة الانطلاق"
        self.pickupLatitude = c.decodeFlexibleDoubleIfPresent(forKey: .pickupLatitude) ?? GeoMath.baghdadCenter.lat
        self.pickupLongitude = c.decodeFlexibleDoubleIfPresent(forKey: .pickupLongitude) ?? GeoMath.baghdadCenter.lng
        self.dropoffAddress = c.decodeNonBlankStringIfPresent(forKey: .dropoffAddress) ?? "الوجهة"
        self.dropoffLatitude = c.decodeFlexibleDoubleIfPresent(forKey: .dropoffLatitude) ?? 33.3024
        self.dropoffLongitude = c.decodeFlexibleDoubleIfPresent(forKey: .dropoffLongitude) ?? 44.4258
        self.preferredVehicleClass = c.decodeNonBlankStringIfPresent(forKey: .preferredVehicleClass) ?? "taxi"
        self.useCount = max(0, c.decodeFlexibleIntIfPresent(forKey: .useCount) ?? 0)
    }
}

// MARK: - Trip Requests & Transitions (`taxi-trips`)

public struct RequestTripPayload: Codable, Sendable {
    public let action: String
    public let fareQuoteId: String
    public let vehicleClass: String
    public let paymentMethod: String
    public let passengerCount: Int
    public let preferredCaptainGender: String
    public let passengerNote: String?
    public let promoCode: String?
    public let pickupVenueGateId: String?
    public let pickupGateLabel: String?
    public let pickupLandmarkNote: String?
    public let bookerRiding: Bool
    public let bookingForOther: Bool
    public let familyRide: Bool
    public let riderDisplayName: String?
    public let contactPreference: String
    public let riderContactPhone: String?

    enum CodingKeys: String, CodingKey {
        case action
        case fareQuoteId = "fare_quote_id"
        case vehicleClass = "vehicle_class"
        case paymentMethod = "payment_method"
        case passengerCount = "passenger_count"
        case preferredCaptainGender = "preferred_captain_gender"
        case passengerNote = "passenger_note"
        case promoCode = "promo_code"
        case pickupVenueGateId = "pickup_venue_gate_id"
        case pickupGateLabel = "pickup_gate_label"
        case pickupLandmarkNote = "pickup_landmark_note"
        case bookerRiding = "booker_riding"
        case bookingForOther = "booking_for_other"
        case familyRide = "family_ride"
        case riderDisplayName = "rider_display_name"
        case contactPreference = "contact_preference"
        case riderContactPhone = "rider_contact_phone"
    }

    public init(
        fareQuoteId: String,
        vehicleClass: String,
        paymentMethod: String = "cash",
        passengerCount: Int = 1,
        preferredCaptainGender: String = "any",
        passengerNote: String? = nil,
        promoCode: String? = nil,
        pickupVenueGateId: String? = nil,
        pickupGateLabel: String? = nil,
        pickupLandmarkNote: String? = nil,
        bookerRiding: Bool = true,
        bookingForOther: Bool = false,
        familyRide: Bool = false,
        riderDisplayName: String? = nil,
        contactPreference: String = "booker",
        riderContactPhone: String? = nil
    ) {
        self.action = YabaEndpoints.Trips.Action.requestTrip.rawValue
        self.fareQuoteId = fareQuoteId
        self.vehicleClass = vehicleClass
        let normalizedPayment = paymentMethod.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.paymentMethod = (normalizedPayment == "wallet") ? "wallet" : "cash"
        self.passengerCount = passengerCount
        self.preferredCaptainGender = preferredCaptainGender
        self.passengerNote = passengerNote
        self.promoCode = promoCode
        self.pickupVenueGateId = pickupVenueGateId
        self.pickupGateLabel = pickupGateLabel
        self.pickupLandmarkNote = pickupLandmarkNote
        self.bookerRiding = bookerRiding
        self.bookingForOther = bookingForOther
        self.familyRide = familyRide
        self.riderDisplayName = riderDisplayName
        self.contactPreference = contactPreference
        self.riderContactPhone = riderContactPhone
    }
}

public struct TripActionEnvelope: Codable, Sendable {
    public let ok: Bool
    public let error: String?
    public let details: ActiveTripSummary?
    public let trip: ActiveTripSummary?
    public let trips: [ActiveTripSummary]?

    enum CodingKeys: String, CodingKey {
        case ok, error, details, trip, trips
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? true
        self.error = c.decodeNonBlankStringIfPresent(forKey: .error)
        self.details = try? c.decodeIfPresent(ActiveTripSummary.self, forKey: .details)
        self.trip = try? c.decodeIfPresent(ActiveTripSummary.self, forKey: .trip)
        self.trips = try? c.decodeIfPresent([ActiveTripSummary].self, forKey: .trips)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ok, forKey: .ok)
        try c.encodeIfPresent(error, forKey: .error)
        try c.encodeIfPresent(details, forKey: .details)
        try c.encodeIfPresent(trip, forKey: .trip)
        try c.encodeIfPresent(trips, forKey: .trips)
    }
}

public struct TransitionTripRequest: Codable, Sendable {
    public let action: String
    public let tripId: String
    public let tripAction: String
    public let reason: String?
    public let reasonCode: String?
    public let reasonNote: String?
    public let idempotencyKey: String?

    enum CodingKeys: String, CodingKey {
        case action
        case tripId = "trip_id"
        case tripAction = "trip_action"
        case reason
        case reasonCode = "reason_code"
        case reasonNote = "reason_note"
        case idempotencyKey = "idempotency_key"
    }

    public init(
        tripId: String,
        tripAction: String,
        reason: String? = nil,
        reasonCode: String? = nil,
        reasonNote: String? = nil,
        idempotencyKey: String? = nil
    ) {
        self.action = YabaEndpoints.Trips.Action.transitionTrip.rawValue
        self.tripId = tripId
        self.tripAction = tripAction
        self.reason = reason
        self.reasonCode = reasonCode
        self.reasonNote = reasonNote
        self.idempotencyKey = idempotencyKey
    }
}

public struct RateTripRequest: Codable, Sendable {
    public let action: String
    public let tripId: String
    public let stars: Int
    public let comment: String?
    public let tags: [String]?
    public let tipIqd: Int?
    public let addFavorite: Bool?

    enum CodingKeys: String, CodingKey {
        case action
        case tripId = "trip_id"
        case stars
        case comment
        case tags
        case tipIqd = "tip_iqd"
        case addFavorite = "add_favorite"
    }

    public init(tripId: String, stars: Int, comment: String? = nil, tags: [String]? = nil, tipIqd: Int? = nil, addFavorite: Bool? = nil) {
        self.action = YabaEndpoints.Trips.Action.rateTrip.rawValue
        self.tripId = tripId
        self.stars = stars
        self.comment = comment
        self.tags = (tags?.isEmpty == false) ? tags : nil
        self.tipIqd = (tipIqd ?? 0) > 0 ? tipIqd : nil
        self.addFavorite = (stars == 5 && addFavorite == true) ? true : nil
    }
}
