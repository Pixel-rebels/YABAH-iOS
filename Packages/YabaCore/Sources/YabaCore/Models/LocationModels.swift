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
        case lat
        case lng
        case addressAr = "address_ar"
        case addressEn = "address_en"
        case neighborhoodAr = "neighborhood_ar"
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
        case id
        case code
        case nameAr = "name_ar"
        case nameEn = "name_en"
        case isActive = "is_active"
        case ridesEnabled = "rides_enabled"
        case centerLat = "center_lat"
        case centerLng = "center_lng"
        case serviceRadiusM = "service_radius_m"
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
        case lat
        case lng
        case bearing
        case vehicleClass = "vehicle_class"
        case verifiedColorCode = "verified_color_code"
    }
}
