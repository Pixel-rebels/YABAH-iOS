import CoreLocation
import Foundation

public struct LatLngPoint: Codable, Sendable, Equatable {
    public let lat: Double
    public let lng: Double
    public let addressAr: String
    public let addressEn: String
    public let neighborhoodAr: String?

    public init(
        lat: Double,
        lng: Double,
        addressAr: String = "",
        addressEn: String = "",
        neighborhoodAr: String? = nil
    ) {
        self.lat = lat
        self.lng = lng
        self.addressAr = addressAr
        self.addressEn = addressEn
        self.neighborhoodAr = neighborhoodAr
    }

    public var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: lat, longitude: lng)
    }

    enum CodingKeys: String, CodingKey {
        case lat, lng
        case latitude, longitude
        case address
        case addressAr = "address_ar"
        case addressEn = "address_en"
        case neighborhoodAr = "neighborhood_ar"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.lat = c.decodeFlexibleDoubleIfPresent(forKey: .lat)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .latitude)
            ?? 0
        self.lng = c.decodeFlexibleDoubleIfPresent(forKey: .lng)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .longitude)
            ?? 0
        let rawAddr = c.decodeNonBlankStringIfPresent(forKey: .addressAr)
            ?? c.decodeNonBlankStringIfPresent(forKey: .address)
            ?? ""
        self.addressAr = rawAddr
        self.addressEn = c.decodeNonBlankStringIfPresent(forKey: .addressEn) ?? rawAddr
        self.neighborhoodAr = c.decodeNonBlankStringIfPresent(forKey: .neighborhoodAr)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(lat, forKey: .lat)
        try c.encode(lng, forKey: .lng)
        try c.encode(addressAr, forKey: .addressAr)
        try c.encode(addressEn, forKey: .addressEn)
        try c.encodeIfPresent(neighborhoodAr, forKey: .neighborhoodAr)
    }
}

public struct IraqiCity: Codable, Sendable, Equatable, Identifiable {
    public let id: Int
    public let code: String
    public let nameAr: String
    public let nameEn: String
    public let isActive: Bool
    public let ridesEnabled: Bool
    public let centerLat: Double
    public let centerLng: Double
    public let serviceRadiusM: Int

    enum CodingKeys: String, CodingKey {
        case id, code
        case nameAr = "name_ar"
        case nameEn = "name_en"
        case isActive = "is_active"
        case ridesEnabled = "rides_enabled"
        case centerLatitude = "center_latitude"
        case centerLongitude = "center_longitude"
        case centerLat = "center_lat"
        case centerLng = "center_lng"
        case serviceRadiusM = "service_radius_m"
    }

    public init(
        id: Int,
        code: String,
        nameAr: String,
        nameEn: String,
        isActive: Bool,
        ridesEnabled: Bool,
        centerLat: Double,
        centerLng: Double,
        serviceRadiusM: Int
    ) {
        self.id = id
        self.code = code
        self.nameAr = nameAr
        self.nameEn = nameEn
        self.isActive = isActive
        self.ridesEnabled = ridesEnabled
        self.centerLat = centerLat
        self.centerLng = centerLng
        self.serviceRadiusM = serviceRadiusM
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeFlexibleIntIfPresent(forKey: .id) ?? 1
        self.code = c.decodeNonBlankStringIfPresent(forKey: .code) ?? "baghdad"
        self.nameAr = c.decodeNonBlankStringIfPresent(forKey: .nameAr) ?? "بغداد"
        self.nameEn = c.decodeNonBlankStringIfPresent(forKey: .nameEn) ?? "Baghdad"
        self.isActive = c.decodeFlexibleBoolIfPresent(forKey: .isActive) ?? true
        self.ridesEnabled = c.decodeFlexibleBoolIfPresent(forKey: .ridesEnabled) ?? true
        self.centerLat = c.decodeFlexibleDoubleIfPresent(forKey: .centerLatitude)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .centerLat)
            ?? 33.3152
        self.centerLng = c.decodeFlexibleDoubleIfPresent(forKey: .centerLongitude)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .centerLng)
            ?? 44.3661
        self.serviceRadiusM = c.decodeFlexibleIntIfPresent(forKey: .serviceRadiusM) ?? 45_000
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(code, forKey: .code)
        try c.encode(nameAr, forKey: .nameAr)
        try c.encode(nameEn, forKey: .nameEn)
        try c.encode(isActive, forKey: .isActive)
        try c.encode(ridesEnabled, forKey: .ridesEnabled)
        try c.encode(centerLat, forKey: .centerLatitude)
        try c.encode(centerLng, forKey: .centerLongitude)
        try c.encode(serviceRadiusM, forKey: .serviceRadiusM)
    }
}

public struct NearbyCaptainMarker: Codable, Sendable, Equatable, Identifiable {
    public var id: String { captainId }
    public let captainId: String
    public let lat: Double
    public let lng: Double
    public let bearing: Double?
    public let vehicleClass: String?
    public let verifiedColorCode: String?

    enum CodingKeys: String, CodingKey {
        case captainId = "captain_id"
        case id
        case lat, lng
        case latitude, longitude
        case bearing, heading
        case vehicleClass = "vehicle_class"
        case verifiedColorCode = "verified_color_code"
    }

    public init(
        captainId: String,
        lat: Double,
        lng: Double,
        bearing: Double? = nil,
        vehicleClass: String? = nil,
        verifiedColorCode: String? = nil
    ) {
        self.captainId = captainId
        self.lat = lat
        self.lng = lng
        self.bearing = bearing
        self.vehicleClass = vehicleClass
        self.verifiedColorCode = verifiedColorCode
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.captainId = c.decodeNonBlankStringIfPresent(forKey: .captainId)
            ?? c.decodeNonBlankStringIfPresent(forKey: .id)
            ?? UUID().uuidString
        self.lat = c.decodeFlexibleDoubleIfPresent(forKey: .lat)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .latitude)
            ?? 0
        self.lng = c.decodeFlexibleDoubleIfPresent(forKey: .lng)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .longitude)
            ?? 0
        self.bearing = c.decodeFlexibleDoubleIfPresent(forKey: .bearing)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .heading)
        self.vehicleClass = c.decodeNonBlankStringIfPresent(forKey: .vehicleClass)
        self.verifiedColorCode = c.decodeNonBlankStringIfPresent(forKey: .verifiedColorCode)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(captainId, forKey: .captainId)
        try c.encode(lat, forKey: .lat)
        try c.encode(lng, forKey: .lng)
        try c.encodeIfPresent(bearing, forKey: .bearing)
        try c.encodeIfPresent(vehicleClass, forKey: .vehicleClass)
        try c.encodeIfPresent(verifiedColorCode, forKey: .verifiedColorCode)
    }
}

/// Wire payment methods accepted by `taxi-trips` (`["cash", "wallet"]`).
public enum TripPaymentMethod: String, CaseIterable, Codable, Sendable, Identifiable {
    case cash = "cash"
    case wallet = "wallet"

    public var id: String { rawValue }

    public func title(isArabic: Bool) -> String {
        title(for: isArabic ? .arabic : .english)
    }

    public func title(for language: YabaAppLanguage) -> String {
        switch self {
        case .cash: return language.tr("نقداً (Cash)", "Cash")
        case .wallet: return language.tr("محفظة يابا", "Yaba Wallet")
        }
    }

    public func subtitle(walletBalanceIqd: Int, isArabic: Bool) -> String {
        subtitle(walletBalanceIqd: walletBalanceIqd, for: isArabic ? .arabic : .english)
    }

    public func subtitle(walletBalanceIqd: Int, for language: YabaAppLanguage) -> String {
        switch self {
        case .cash:
            return language.tr("الدفع مباشرة للكابتن", "Pay directly to captain")
        case .wallet:
            return language.tr(
                "الرصيد: \(walletBalanceIqd) د.ع",
                "Balance: \(walletBalanceIqd) IQD",
                "باڵانس: \(walletBalanceIqd) د.ع"
            )
        }
    }
}

public struct GeoResolveRequest: Encodable, Sendable {
    public let latitude: Double
    public let longitude: Double
    public let appType: String
    public let accuracyM: Double?
    public let isMock: Bool

    enum CodingKeys: String, CodingKey {
        case latitude, longitude
        case appType = "app_type"
        case accuracyM = "accuracy_m"
        case isMock = "is_mock"
    }

    public init(latitude: Double, longitude: Double, appType: String = "passenger", accuracyM: Double? = nil, isMock: Bool = false) {
        self.latitude = latitude
        self.longitude = longitude
        self.appType = appType
        self.accuracyM = accuracyM
        self.isMock = isMock
    }
}

public struct GeoResolvedGovernorate: Decodable, Sendable, Equatable {
    public let code: String?
    public let cityId: Int?
    public let nameAr: String?
    public let nameEn: String?
    public let status: String?

    enum CodingKeys: String, CodingKey {
        case code, status
        case cityId = "city_id"
        case nameAr = "name_ar"
        case nameEn = "name_en"
    }
}

public struct GeoResolveResponse: Decodable, Sendable, Equatable {
    public let governorate: GeoResolvedGovernorate?
    public let serviceAvailable: Bool
    public let outsideIraq: Bool
    public let messageAr: String?
    public let messageEn: String?

    enum CodingKeys: String, CodingKey {
        case governorate
        case serviceAvailable = "service_available"
        case outsideIraq = "outside_iraq"
        case messageAr = "message_ar"
        case messageEn = "message_en"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.governorate = try c.decodeIfPresent(GeoResolvedGovernorate.self, forKey: .governorate)
        self.serviceAvailable = c.decodeFlexibleBoolIfPresent(forKey: .serviceAvailable) ?? false
        self.outsideIraq = c.decodeFlexibleBoolIfPresent(forKey: .outsideIraq) ?? false
        self.messageAr = c.decodeNonBlankStringIfPresent(forKey: .messageAr)
        self.messageEn = c.decodeNonBlankStringIfPresent(forKey: .messageEn)
    }
}
