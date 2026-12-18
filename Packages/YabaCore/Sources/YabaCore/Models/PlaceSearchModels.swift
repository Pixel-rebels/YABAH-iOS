import Foundation

// MARK: - Place Search RPCs (`search_places`, `log_search_gap`, `submit_missing_place`)

public struct SearchPlacesRequest: Codable, Sendable {
    public let query: String
    public let cityId: Int
    public let latitude: Double
    public let longitude: Double
    public let limit: Int

    enum CodingKeys: String, CodingKey {
        case query = "p_query"
        case cityId = "p_city_id"
        case latitude = "p_latitude"
        case longitude = "p_longitude"
        case limit = "p_limit"
    }

    public init(
        query: String,
        cityId: Int = 1,
        latitude: Double = GeoMath.baghdadCenter.lat,
        longitude: Double = GeoMath.baghdadCenter.lng,
        limit: Int = 20
    ) {
        self.query = query
        self.cityId = cityId
        self.latitude = latitude
        self.longitude = longitude
        self.limit = limit
    }
}

public struct PlaceSuggestion: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let nameAr: String
    public let nameEn: String?
    public let category: String
    public let areaAr: String?
    public let latitude: Double
    public let longitude: Double
    public let governorateCode: String
    public let governorateNameAr: String
    public let districtNameAr: String?
    public let serviceAvailable: Bool

    enum CodingKeys: String, CodingKey {
        case placeId = "place_id"
        case nameAr = "name_ar"
        case nameEn = "name_en"
        case category
        case areaAr = "area_ar"
        case latitude, longitude
        case governorateCode = "governorate_code"
        case governorateNameAr = "governorate_name_ar"
        case districtNameAr = "district_name_ar"
        case serviceAvailable = "service_available"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let lat = c.decodeFlexibleDoubleIfPresent(forKey: .latitude) ?? 0
        let lng = c.decodeFlexibleDoubleIfPresent(forKey: .longitude) ?? 0
        let rawId = c.decodeNonBlankStringIfPresent(forKey: .placeId)
            ?? c.decodeFlexibleIntIfPresent(forKey: .placeId).map(String.init)
            ?? "\(lat),\(lng)"
        self.id = "yabah:\(rawId)"
        let nameArVal = c.decodeNonBlankStringIfPresent(forKey: .nameAr)
        let nameEnVal = c.decodeNonBlankStringIfPresent(forKey: .nameEn)
        self.nameAr = nameArVal ?? nameEnVal ?? ""
        self.nameEn = nameEnVal
        self.category = c.decodeNonBlankStringIfPresent(forKey: .category) ?? "place"
        self.areaAr = c.decodeNonBlankStringIfPresent(forKey: .areaAr)
        self.latitude = lat
        self.longitude = lng
        self.governorateCode = c.decodeNonBlankStringIfPresent(forKey: .governorateCode) ?? "baghdad"
        self.governorateNameAr = c.decodeNonBlankStringIfPresent(forKey: .governorateNameAr) ?? "بغداد"
        self.districtNameAr = c.decodeNonBlankStringIfPresent(forKey: .districtNameAr)
        self.serviceAvailable = c.decodeFlexibleBoolIfPresent(forKey: .serviceAvailable) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .placeId)
        try c.encode(nameAr, forKey: .nameAr)
        try c.encodeIfPresent(nameEn, forKey: .nameEn)
        try c.encode(category, forKey: .category)
        try c.encodeIfPresent(areaAr, forKey: .areaAr)
        try c.encode(latitude, forKey: .latitude)
        try c.encode(longitude, forKey: .longitude)
        try c.encode(governorateCode, forKey: .governorateCode)
        try c.encode(governorateNameAr, forKey: .governorateNameAr)
        try c.encodeIfPresent(districtNameAr, forKey: .districtNameAr)
        try c.encode(serviceAvailable, forKey: .serviceAvailable)
    }
}

public struct LogSearchGapRequest: Codable, Sendable {
    public let query: String
    public let governorateCode: String

    enum CodingKeys: String, CodingKey {
        case query = "p_query"
        case governorateCode = "p_governorate_code"
    }

    public init(query: String, governorateCode: String = "baghdad") {
        self.query = String(query.prefix(120))
        self.governorateCode = governorateCode
    }
}

public struct SubmitMissingPlaceRequest: Codable, Sendable {
    public let nameAr: String
    public let category: String
    public let areaAr: String
    public let altName: String
    public let notes: String
    public let latitude: Double
    public let longitude: Double

    enum CodingKeys: String, CodingKey {
        case nameAr = "p_name_ar"
        case category = "p_category"
        case areaAr = "p_area_ar"
        case altName = "p_alt_name"
        case notes = "p_notes"
        case latitude = "p_latitude"
        case longitude = "p_longitude"
    }

    public init(
        nameAr: String,
        latitude: Double,
        longitude: Double,
        category: String = "landmark",
        areaAr: String = "",
        altName: String = "",
        notes: String = ""
    ) {
        self.nameAr = nameAr.trimmingCharacters(in: .whitespacesAndNewlines)
        self.category = category
        self.areaAr = areaAr.trimmingCharacters(in: .whitespacesAndNewlines)
        self.altName = altName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        self.latitude = latitude
        self.longitude = longitude
    }
}

// MARK: - Saved Places, Venue Gates & Map Runtime Config

public struct SavedPlaceItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let label: String
    public let category: String
    public let latitude: Double
    public let longitude: Double
    public let address: String
    public let gateLabel: String?
    public let landmarkNote: String?
    public let venueGateId: String?

    enum CodingKeys: String, CodingKey {
        case id, label, kind, category, latitude, longitude, address
        case gateLabel = "gate_label"
        case landmarkNote = "landmark_note"
        case venueGateId = "venue_gate_id"
    }

    public init(
        id: String,
        label: String,
        category: String = "other",
        latitude: Double,
        longitude: Double,
        address: String,
        gateLabel: String? = nil,
        landmarkNote: String? = nil,
        venueGateId: String? = nil
    ) {
        self.id = id
        self.label = label
        self.category = category
        self.latitude = latitude
        self.longitude = longitude
        self.address = address
        self.gateLabel = gateLabel
        self.landmarkNote = landmarkNote
        self.venueGateId = venueGateId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.label = c.decodeNonBlankStringIfPresent(forKey: .label) ?? "مكان محفوظ"
        self.category = c.decodeNonBlankStringIfPresent(forKey: .kind)
            ?? c.decodeNonBlankStringIfPresent(forKey: .category)
            ?? "favorite"
        self.latitude = c.decodeFlexibleDoubleIfPresent(forKey: .latitude) ?? GeoMath.baghdadCenter.lat
        self.longitude = c.decodeFlexibleDoubleIfPresent(forKey: .longitude) ?? GeoMath.baghdadCenter.lng
        self.address = c.decodeNonBlankStringIfPresent(forKey: .address) ?? "بغداد"
        self.gateLabel = c.decodeNonBlankStringIfPresent(forKey: .gateLabel)
        self.landmarkNote = c.decodeNonBlankStringIfPresent(forKey: .landmarkNote)
        self.venueGateId = c.decodeNonBlankStringIfPresent(forKey: .venueGateId)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(label, forKey: .label)
        try c.encode(category, forKey: .category)
        try c.encode(latitude, forKey: .latitude)
        try c.encode(longitude, forKey: .longitude)
        try c.encode(address, forKey: .address)
        try c.encodeIfPresent(gateLabel, forKey: .gateLabel)
        try c.encodeIfPresent(landmarkNote, forKey: .landmarkNote)
        try c.encodeIfPresent(venueGateId, forKey: .venueGateId)
    }
}

public struct VenueGateItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let venueNameAr: String
    public let gateLabelAr: String
    public let latitude: Double
    public let longitude: Double
    public let distanceMeters: Double?

    enum CodingKeys: String, CodingKey {
        case id
        case venueNameAr = "venue_name_ar"
        case gateLabelAr = "gate_label_ar"
        case labelAr = "label_ar"
        case latitude, longitude
        case distanceMeters = "distance_m"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.venueNameAr = c.decodeNonBlankStringIfPresent(forKey: .venueNameAr) ?? ""
        self.gateLabelAr = c.decodeNonBlankStringIfPresent(forKey: .gateLabelAr)
            ?? c.decodeNonBlankStringIfPresent(forKey: .labelAr)
            ?? ""
        self.latitude = c.decodeFlexibleDoubleIfPresent(forKey: .latitude) ?? 0
        self.longitude = c.decodeFlexibleDoubleIfPresent(forKey: .longitude) ?? 0
        self.distanceMeters = c.decodeFlexibleDoubleIfPresent(forKey: .distanceMeters)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(venueNameAr, forKey: .venueNameAr)
        try c.encode(gateLabelAr, forKey: .gateLabelAr)
        try c.encode(latitude, forKey: .latitude)
        try c.encode(longitude, forKey: .longitude)
        try c.encodeIfPresent(distanceMeters, forKey: .distanceMeters)
    }
}

public struct MapRuntimeConfig: Codable, Sendable, Equatable {
    public let publicToken: String
    public let enable3dVehicles: Bool
    public let vehicle3dAssetsVersion: String?

    enum CodingKeys: String, CodingKey {
        case token
        case publicToken = "public_token"
        case enable3dVehicles = "enable_3d_vehicles"
        case vehicle3dAssetsVersion = "vehicle_3d_assets_version"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.publicToken = c.decodeNonBlankStringIfPresent(forKey: .token)
            ?? c.decodeNonBlankStringIfPresent(forKey: .publicToken)
            ?? ""
        self.enable3dVehicles = c.decodeFlexibleBoolIfPresent(forKey: .enable3dVehicles) ?? false
        self.vehicle3dAssetsVersion = c.decodeNonBlankStringIfPresent(forKey: .vehicle3dAssetsVersion)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(publicToken, forKey: .publicToken)
        try c.encode(enable3dVehicles, forKey: .enable3dVehicles)
        try c.encodeIfPresent(vehicle3dAssetsVersion, forKey: .vehicle3dAssetsVersion)
    }
}
