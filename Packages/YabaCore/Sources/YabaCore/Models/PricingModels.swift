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
}

// MARK: - Route Preview (`taxi-passenger-route`)

public enum TripBookingMode: String, Codable, Sendable {
    case oneWay = "one_way"
    case multiStop = "multi_stop"
    case roundTrip = "round_trip"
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
        let label = [point.addressAr, point.addressEn].first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? "توقف إضافي"
        self.address = String(label.prefix(500))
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
    public let sortOrder: Int

    enum CodingKeys: String, CodingKey {
        case vehicleClass = "vehicle_class"
        case nameAr = "name_ar"
        case nameEn = "name_en"
        case maxPassengers = "max_passengers"
        case fareIqd = "fare_iqd"
        case finalFareIqd = "final_fare_iqd"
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
        self.sortOrder = c.decodeFlexibleIntIfPresent(forKey: .sortOrder) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(vehicleClass, forKey: .vehicleClass)
        try c.encodeIfPresent(nameAr, forKey: .nameAr)
        try c.encodeIfPresent(nameEn, forKey: .nameEn)
        try c.encodeIfPresent(maxPassengers, forKey: .maxPassengers)
        try c.encode(finalFareIqd, forKey: .finalFareIqd)
        try c.encode(sortOrder, forKey: .sortOrder)
    }

    public func asClassFareOption() -> ClassFareOption? {
        guard finalFareIqd > 0 else { return nil }
        return ClassFareOption(
            vehicleClass: vehicleClass,
            nameAr: nameAr ?? vehicleClass,
            nameEn: nameEn ?? vehicleClass,
            maxPassengers: maxPassengers ?? 4,
            fareIqd: finalFareIqd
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
    public let routeGeometry: RouteGeoJsonGeometry?
    public let options: [InlineQuoteClassOption]

    enum CodingKeys: String, CodingKey {
        case id
        case fareQuoteId = "fare_quote_id"
        case quoteId = "quote_id"
        case estimatedFareIqd = "estimated_fare_iqd"
        case fareIqd = "fare_iqd"
        case totalFareIqd = "total_fare_iqd"
        case finalFareIqd = "final_fare_iqd"
        case expiresAtIso = "expires_at"
        case distanceMeters = "distance_m"
        case durationSeconds = "duration_s"
        case staticDurationSeconds = "static_duration_s"
        case typicalDurationSeconds = "typical_duration_s"
        case trafficAvailable = "traffic_available"
        case trafficBaselineAvailable = "traffic_baseline_available"
        case tripMode = "trip_mode"
        case routeGeometry = "route_geometry"
        case options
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
        if let rawMode = c.decodeNonBlankStringIfPresent(forKey: .tripMode),
           let mode = TripBookingMode(rawValue: rawMode) {
            self.tripMode = mode
        } else {
            self.tripMode = .oneWay
        }
        self.routeGeometry = try? c.decodeIfPresent(RouteGeoJsonGeometry.self, forKey: .routeGeometry)
        self.options = (try? c.decodeIfPresent([InlineQuoteClassOption].self, forKey: .options)) ?? []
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
        try c.encodeIfPresent(routeGeometry, forKey: .routeGeometry)
        try c.encode(options, forKey: .options)
    }
}

public struct FareQuoteEnvelope: Codable, Sendable {
    public let ok: Bool
    public let error: String?
    public let quote: ServerFareQuote?

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? true
        self.error = c.decodeNonBlankStringIfPresent(forKey: .error)
        self.quote = try? c.decodeIfPresent(ServerFareQuote.self, forKey: .quote)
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
        case newDropoffAddress = "new_dropoff_address"
        case newDropoffLat = "new_dropoff_latitude"
        case newDropoffLng = "new_dropoff_longitude"
        case expiresAtIso = "expires_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? ""
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId) ?? ""
        self.oldFareIqd = c.decodeFlexibleIntIfPresent(forKey: .oldFareIqd) ?? 0
        self.newFareIqd = c.decodeFlexibleIntIfPresent(forKey: .newFareIqd) ?? 0
        self.differenceIqd = c.decodeFlexibleIntIfPresent(forKey: .differenceIqd) ?? 0
        self.newDropoffAddress = c.decodeNonBlankStringIfPresent(forKey: .newDropoffAddress) ?? ""
        self.newDropoffLat = c.decodeFlexibleDoubleIfPresent(forKey: .newDropoffLat) ?? 0
        self.newDropoffLng = c.decodeFlexibleDoubleIfPresent(forKey: .newDropoffLng) ?? 0
        self.expiresAtIso = c.decodeNonBlankStringIfPresent(forKey: .expiresAtIso)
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

public struct DestinationChangeAnchor: Codable, Sendable, Equatable {
    public let latitude: Double
    public let longitude: Double
    public let address: String
    public let source: String
    public let capturedAtIso: String?
    public let odoTotalMeters: Double?

    enum CodingKeys: String, CodingKey {
        case latitude, longitude, address, source
        case capturedAtIso = "captured_at"
        case odoTotalMeters = "odo_total_m"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.latitude = c.decodeFlexibleDoubleIfPresent(forKey: .latitude) ?? 0
        self.longitude = c.decodeFlexibleDoubleIfPresent(forKey: .longitude) ?? 0
        self.address = c.decodeNonBlankStringIfPresent(forKey: .address) ?? "ننطلق من هنا"
        self.source = c.decodeNonBlankStringIfPresent(forKey: .source) ?? "gps"
        self.capturedAtIso = c.decodeNonBlankStringIfPresent(forKey: .capturedAtIso)
        self.odoTotalMeters = c.decodeFlexibleDoubleIfPresent(forKey: .odoTotalMeters)
    }
}

public struct DestinationChangePreview: Codable, Sendable, Equatable {
    public let ok: Bool
    public let anchor: DestinationChangeAnchor?
    public let oldFareIqd: Int
    public let newTotalFareIqd: Int
    public let differenceIqd: Int
    public let newRouteDistanceMeters: Double
    public let newRouteDurationSeconds: Double

    enum CodingKeys: String, CodingKey {
        case ok, anchor
        case oldFareIqd = "old_fare_iqd"
        case newTotalFareIqd = "new_total_fare_iqd"
        case differenceIqd = "difference_iqd"
        case newRouteDistanceMeters = "new_route_distance_m"
        case newRouteDurationSeconds = "new_route_duration_s"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? true
        self.anchor = try? c.decodeIfPresent(DestinationChangeAnchor.self, forKey: .anchor)
        self.oldFareIqd = c.decodeFlexibleIntIfPresent(forKey: .oldFareIqd) ?? 0
        self.newTotalFareIqd = c.decodeFlexibleIntIfPresent(forKey: .newTotalFareIqd) ?? 0
        self.differenceIqd = c.decodeFlexibleIntIfPresent(forKey: .differenceIqd) ?? 0
        self.newRouteDistanceMeters = c.decodeFlexibleDoubleIfPresent(forKey: .newRouteDistanceMeters) ?? 0
        self.newRouteDurationSeconds = c.decodeFlexibleDoubleIfPresent(forKey: .newRouteDurationSeconds) ?? 0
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
        self.paymentMethod = "cash"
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
    public let trip: ActiveTripSummary?
    public let trips: [ActiveTripSummary]?

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? true
        self.error = c.decodeNonBlankStringIfPresent(forKey: .error)
        self.trip = try? c.decodeIfPresent(ActiveTripSummary.self, forKey: .trip)
        self.trips = try? c.decodeIfPresent([ActiveTripSummary].self, forKey: .trips)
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

    enum CodingKeys: String, CodingKey {
        case action
        case tripId = "trip_id"
        case stars
        case comment
    }

    public init(tripId: String, stars: Int, comment: String? = nil) {
        self.action = YabaEndpoints.Trips.Action.rateTrip.rawValue
        self.tripId = tripId
        self.stars = stars
        self.comment = comment
    }
}
