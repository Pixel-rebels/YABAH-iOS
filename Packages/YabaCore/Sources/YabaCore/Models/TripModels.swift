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

    public func localizedTitle(isArabic: Bool) -> String {
        switch self {
        case .requested:
            return isArabic ? "جاري البحث عن كابتن قريب..." : "Searching for a nearby captain..."
        case .accepted:
            return isArabic ? "الكابتن في طريقه إليك" : "Captain is on the way"
        case .arrived:
            return isArabic ? "الكابتن وصل إلى نقطة الانطلاق" : "Captain arrived at pickup"
        case .inProgress:
            return isArabic ? "المشوار جاري الآن" : "Trip in progress"
        case .completed:
            return isArabic ? "تم الوصول بالسلامة" : "Trip completed safely"
        case .cancelled:
            return isArabic ? "تم إلغاء المشوار" : "Trip cancelled"
        case .noDriver:
            return isArabic ? "لم يتم العثور على كابتن متاح حالياً" : "No captain available right now"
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

    enum CodingKeys: String, CodingKey {
        case vehicleClass = "vehicle_class"
        case nameAr = "name_ar"
        case nameEn = "name_en"
        case maxPassengers = "max_passengers"
        case fareIqd = "fare_iqd"
    }
}

public struct AssignedCaptainSummary: Codable, Sendable, Equatable {
    public let captainId: String
    public let fullName: String
    public let vehicleMakeModel: String
    public let plateNumber: String
    public let vehicleColorAr: String
    public let rating: Double

    enum CodingKeys: String, CodingKey {
        case captainId = "captain_id"
        case fullName = "full_name"
        case vehicleMakeModel = "vehicle_make_model"
        case plateNumber = "plate_number"
        case vehicleColorAr = "vehicle_color_ar"
        case rating
    }
}

public struct ActiveTripSummary: Codable, Sendable, Equatable, Identifiable {
    public var id: String { tripId }
    public let tripId: String
    public let stage: TripLifecycleStage
    public let pickup: LatLngPoint
    public let dropoff: LatLngPoint
    public let fareIqd: Int
    public let vehicleClass: String
    public let paymentMethod: String
    public let captain: AssignedCaptainSummary?

    enum CodingKeys: String, CodingKey {
        case tripId = "trip_id"
        case stage = "status"
        case pickup
        case dropoff
        case fareIqd = "fare_iqd"
        case vehicleClass = "vehicle_class"
        case paymentMethod = "payment_method"
        case captain
    }
}
