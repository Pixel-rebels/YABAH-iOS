import CoreLocation
import Foundation

/// Geospatial & Iraqi phone normalization helpers mirroring Android `GeoMath` & `BaghdadCatalog`.
public enum GeoMath {
    private static let earthRadiusMeters: Double = 6_371_000.0

    /// Default map center (Tahrir Square, Baghdad).
    public static let baghdadCenter = LatLngPoint(
        lat: 33.3152,
        lng: 44.3661,
        addressAr: "ساحة التحرير، بغداد",
        addressEn: "Tahrir Square, Baghdad"
    )

    public static func distanceMeters(
        lat1: Double,
        lng1: Double,
        lat2: Double,
        lng2: Double
    ) -> Double {
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLng = (lng2 - lng1) * .pi / 180.0
        let rLat1 = lat1 * .pi / 180.0
        let rLat2 = lat2 * .pi / 180.0

        let a = sin(dLat / 2) * sin(dLat / 2) +
            cos(rLat1) * cos(rLat2) * sin(dLng / 2) * sin(dLng / 2)
        return 2 * earthRadiusMeters * atan2(sqrt(a), sqrt(max(0.0, 1.0 - a)))
    }

    public static func distanceMeters(from: LatLngPoint, to: LatLngPoint) -> Double {
        distanceMeters(lat1: from.lat, lng1: from.lng, lat2: to.lat, lng2: to.lng)
    }

    /// Initial bearing from point 1 to point 2 in degrees (0...360 clockwise from North).
    public static func bearingDegrees(
        lat1: Double,
        lng1: Double,
        lat2: Double,
        lng2: Double
    ) -> Double {
        let p1 = lat1 * .pi / 180.0
        let p2 = lat2 * .pi / 180.0
        let dl = (lng2 - lng1) * .pi / 180.0
        let y = sin(dl) * cos(p2)
        let x = cos(p1) * sin(p2) - sin(p1) * cos(p2) * cos(dl)
        let deg = atan2(y, x) * 180.0 / .pi
        return (deg + 360.0).truncatingRemainder(dividingBy: 360.0)
    }

    public static func isPlausibleCoordinate(lat: Double, lng: Double) -> Bool {
        (-90.0...90.0).contains(lat) && (-180.0...180.0).contains(lng) && !(lat == 0.0 && lng == 0.0)
    }

    public static func isWithinCityServiceRadius(city: IraqiCity, lat: Double, lng: Double) -> Bool {
        guard lat.isFinite, lng.isFinite else { return false }
        return distanceMeters(lat1: city.centerLat, lng1: city.centerLng, lat2: lat, lng2: lng) <= Double(city.serviceRadiusM)
    }

    /// Normalizes Iraqi mobile numbers (`0770...`, `770...`, `+964770...`, `00964770...`) to `+9647[3-9]xxxxxxxx`.
    public static func normalizeIraqiPhone(_ raw: String?) -> String? {
        guard let raw, !raw.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowedChars = CharacterSet(charactersIn: "0123456789٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹+ -()")
        guard trimmed.unicodeScalars.allSatisfy({ allowedChars.contains($0) }) else {
            return nil
        }

        let asciiDigits = String(trimmed.compactMap { ch -> Character? in
            if let scalar = ch.unicodeScalars.first {
                switch scalar.value {
                case 0x0030...0x0039: return ch
                case 0x0660...0x0669:
                    return UnicodeScalar(scalar.value - 0x0660 + 0x0030).map(Character.init)
                case 0x06F0...0x06F9:
                    return UnicodeScalar(scalar.value - 0x06F0 + 0x0030).map(Character.init)
                default: return nil
                }
            }
            return nil
        })

        if trimmed.hasPrefix("+") && !asciiDigits.hasPrefix("964") { return nil }
        if asciiDigits.hasPrefix("00") && !asciiDigits.hasPrefix("00964") { return nil }

        var local = asciiDigits
        if local.hasPrefix("00964") {
            local = String(local.dropFirst(5))
        } else if local.hasPrefix("964") {
            local = String(local.dropFirst(3))
        }
        // Always strip any leading zeros (`0790...`, `+9640790...`) before prepending `+964`.
        while local.hasPrefix("0") {
            local = String(local.dropFirst(1))
        }

        guard local.count == 10 else { return nil }
        let chars = Array(local)
        guard chars[0] == "7", ("3"..."9").contains(String(chars[1])) else {
            return nil
        }
        let normalized = "+964\(local)"
        return isValidNormalizedIraqiPhone(normalized) ? normalized : nil
    }

    private static let iraqiPhoneRegex = try? NSRegularExpression(pattern: #"^\+9647[3-9][0-9]{8}$"#)

    /// Strict Regex verification matching `+9647XXXXXXXXX` (`+9647[3-9]` + 8 digits).
    public static func isValidNormalizedIraqiPhone(_ phone: String?) -> Bool {
        guard let phone, !phone.isEmpty, let regex = iraqiPhoneRegex else {
            return false
        }
        let range = NSRange(phone.startIndex..<phone.endIndex, in: phone)
        return regex.firstMatch(in: phone, options: [], range: range) != nil
    }
}
