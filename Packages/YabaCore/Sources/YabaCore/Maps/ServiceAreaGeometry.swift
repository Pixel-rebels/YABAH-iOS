import Foundation

/// Service-area polygon & operational governorate boundary resolver,
/// matching Android `ServiceAreaGeometry.kt` & `BaghdadCatalog` canonical rules 1:1.
public struct ServiceAreaGeometry: Sendable {
    public struct Point2D: Sendable, Equatable {
        public let lng: Double
        public let lat: Double

        public init(lng: Double, lat: Double) {
            self.lng = lng
            self.lat = lat
        }
    }

    public static let empty = ServiceAreaGeometry(
        outlines: [:],
        baghdadExtendedRings: [],
        baghdadExtendedOutline: []
    )

    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var _cached: ServiceAreaGeometry?
    nonisolated(unsafe) private static var _preloadStarted = false

    /// Non-blocking shared geometry instance.
    /// Triggers off-main-thread decoding of `boundaries.json` and `baghdad_extended_zone.json`
    /// on first access (or via `preloadAsync()`), returning `.empty` until ready so `@MainActor`
    /// never blocks on ~114 KB synchronous JSON I/O.
    public static var shared: ServiceAreaGeometry {
        cacheLock.lock()
        let cached = _cached
        cacheLock.unlock()
        if let cached {
            return cached
        }
        preloadAsync()
        return .empty
    }

    /// Preloads service-area polygons on a background `Task.detached` executor.
    public static func preloadAsync(_ bundle: Bundle = .main) {
        cacheLock.lock()
        if _cached != nil || _preloadStarted {
            cacheLock.unlock()
            return
        }
        _preloadStarted = true
        cacheLock.unlock()

        Task.detached(priority: .userInitiated) {
            let loaded = loadFromBundle(bundle)
            cacheLock.lock()
            _cached = loaded
            cacheLock.unlock()
        }
    }

    private static func cachedGeometry() -> ServiceAreaGeometry? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        return _cached
    }

    private static func storeCachedGeometry(_ loaded: ServiceAreaGeometry) {
        cacheLock.lock()
        _cached = loaded
        _preloadStarted = true
        cacheLock.unlock()
    }

    /// Awaits off-main-thread loading of service-area polygons.
    public static func loadShared(_ bundle: Bundle = .main) async -> ServiceAreaGeometry {
        if let cached = cachedGeometry() {
            return cached
        }
        return await Task.detached(priority: .userInitiated) {
            let loaded = loadFromBundle(bundle)
            storeCachedGeometry(loaded)
            return loaded
        }.value
    }

    private let outlines: [String: [Point2D]]
    private let baghdadExtendedRings: [[Point2D]]
    private let baghdadExtendedOutline: [Point2D]

    public var isLoaded: Bool {
        !outlines.isEmpty || !baghdadExtendedRings.isEmpty
    }

    public init(
        outlines: [String: [Point2D]],
        baghdadExtendedRings: [[Point2D]],
        baghdadExtendedOutline: [Point2D]
    ) {
        self.outlines = outlines
        self.baghdadExtendedRings = baghdadExtendedRings
        self.baghdadExtendedOutline = baghdadExtendedOutline
    }

    // MARK: - Canonical Governorate Codes & Names

    private static let codeAliases: [String: String] = [
        "babil": "hilla",
        "babylon": "hilla",
        "hilla": "hilla",
        "nineveh": "mosul",
        "ninewa": "mosul",
        "ninawa": "mosul",
        "mosul": "mosul",
        "dhi_qar": "nasiriyah",
        "dhiqar": "nasiriyah",
        "thi_qar": "nasiriyah",
        "nasiriyah": "nasiriyah",
        "saladin": "salahaddin",
        "salah_al_din": "salahaddin",
        "salahaddin": "salahaddin",
        "al_qadisiyyah": "qadisiyah",
        "diwaniyah": "qadisiyah",
        "qadisiyah": "qadisiyah",
        "sulaimaniyah": "sulaymaniyah",
        "sulaymaniyah": "sulaymaniyah",
        "dohuk": "duhok",
        "duhok": "duhok"
    ]

    private static let governorateNamesAr: [String: String] = [
        "baghdad": "بغداد",
        "basra": "البصرة",
        "erbil": "أربيل",
        "sulaymaniyah": "السليمانية",
        "duhok": "دهوك",
        "halabja": "حلبجة",
        "mosul": "نينوى",
        "kirkuk": "كركوك",
        "anbar": "الأنبار",
        "salahaddin": "صلاح الدين",
        "diyala": "ديالى",
        "hilla": "بابل",
        "karbala": "كربلاء",
        "najaf": "النجف",
        "wasit": "واسط",
        "qadisiyah": "القادسية",
        "muthanna": "المثنى",
        "nasiriyah": "ذي قار",
        "maysan": "ميسان"
    ]

    public static func canonicalGovernorateCode(_ rawCode: String) -> String {
        let cleaned = rawCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return codeAliases[cleaned] ?? cleaned
    }

    public static func governorateNameAr(forCode code: String?) -> String? {
        guard let code, !code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let canonical = canonicalGovernorateCode(code)
        return governorateNamesAr[canonical]
    }

    // MARK: - Polygon Containment

    public func outline(forCode code: String) -> [Point2D]? {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = outlines[trimmed] {
            return exact
        }
        let canonical = Self.canonicalGovernorateCode(trimmed)
        if let canonRing = outlines[canonical] {
            return canonRing
        }
        // Reverse lookup through aliases so `"hilla"` matches `"babil"` in boundaries.json, etc.
        for (rawKey, ring) in outlines {
            if Self.canonicalGovernorateCode(rawKey) == canonical {
                return ring
            }
        }
        return nil
    }

    public func isInsideBaghdadExtendedZone(lat: Double, lng: Double) -> Bool {
        guard lat.isFinite, lng.isFinite else { return false }
        if !baghdadExtendedRings.isEmpty {
            if baghdadExtendedRings.contains(where: { inGovernorate(lat: lat, lng: lng, ring: $0) }) {
                return true
            }
        }
        if baghdadExtendedOutline.count >= 4, inGovernorate(lat: lat, lng: lng, ring: baghdadExtendedOutline) {
            return true
        }
        if let baghdadRing = outlines["baghdad"] {
            return inGovernorate(lat: lat, lng: lng, ring: baghdadRing)
        }
        return false
    }

    public func resolveAdministrativeGovernorateCode(lat: Double, lng: Double) -> String? {
        guard lat.isFinite, lng.isFinite else { return nil }
        if let baghdadRing = outlines["baghdad"], inGovernorate(lat: lat, lng: lng, ring: baghdadRing) {
            return "baghdad"
        }
        for (rawCode, ring) in outlines where rawCode != "baghdad" {
            if inGovernorate(lat: lat, lng: lng, ring: ring) {
                return Self.canonicalGovernorateCode(rawCode)
            }
        }
        return nil
    }

    public func resolveOperationalGovernorateCode(lat: Double, lng: Double) -> String? {
        guard lat.isFinite, lng.isFinite else { return nil }
        if isInsideBaghdadExtendedZone(lat: lat, lng: lng) {
            return "baghdad"
        }
        return resolveAdministrativeGovernorateCode(lat: lat, lng: lng)
    }

    /// True when the backend would accept `(lat, lng)` as inside `city`'s active operating zone.
    /// - For `baghdad`: uses the full `Baghdad Extended Operating Zone` custom geofence (falling back
    ///   to `max(city.serviceRadiusM, 65_000)` if JSON outlines are unavailable).
    /// - For all other governorates: requires both ADM1 polygon containment and `city.serviceRadiusM`.
    public func contains(city: IraqiCity, lat: Double, lng: Double) -> Bool {
        guard lat.isFinite, lng.isFinite, GeoMath.isPlausibleCoordinate(lat: lat, lng: lng) else {
            return false
        }
        let canonical = Self.canonicalGovernorateCode(city.code)
        if canonical == "baghdad" {
            if isLoaded {
                return isInsideBaghdadExtendedZone(lat: lat, lng: lng)
            }
            return GeoMath.distanceMeters(lat1: city.centerLat, lng1: city.centerLng, lat2: lat, lng2: lng)
                <= Double(max(city.serviceRadiusM, 65_000))
        }
        let withinRadius = GeoMath.distanceMeters(
            lat1: city.centerLat,
            lng1: city.centerLng,
            lat2: lat,
            lng2: lng
        ) <= Double(city.serviceRadiusM)
        if !isLoaded {
            return withinRadius
        }
        guard let ring = outline(forCode: canonical) else {
            return false
        }
        return withinRadius && inGovernorate(lat: lat, lng: lng, ring: ring)
    }

    public func inGovernorate(lat: Double, lng: Double, ring: [Point2D]) -> Bool {
        guard ring.count >= 3 else { return false }
        var inside = false
        for i in 1..<ring.count {
            let x = ring[i - 1].lng
            let y = ring[i - 1].lat
            let xx = ring[i].lng
            let yy = ring[i].lat
            if (y > lat) != (yy > lat),
               yy != y,
               lng < (xx - x) * (lat - y) / (yy - y) + x {
                inside.toggle()
            }
        }
        return inside
    }

    // MARK: - Loading

    public static func loadFromBundle(_ bundle: Bundle = .main) -> ServiceAreaGeometry {
        let boundariesUrl = bundle.url(forResource: "boundaries", withExtension: "json")
            ?? bundle.url(forResource: "boundaries", withExtension: "json", subdirectory: "regions")
        guard let boundariesUrl,
              let boundariesData = try? Data(contentsOf: boundariesUrl),
              let rawOutlines = parseOutlines(from: boundariesData) else {
            return .empty
        }

        let extendedUrl = bundle.url(forResource: "baghdad_extended_zone", withExtension: "json")
            ?? bundle.url(forResource: "baghdad_extended_zone", withExtension: "json", subdirectory: "regions")
        var extOutline: [Point2D] = []
        var extRings: [[Point2D]] = []
        if let extendedUrl,
           let extendedData = try? Data(contentsOf: extendedUrl),
           let root = try? JSONSerialization.jsonObject(with: extendedData) as? [String: Any] {
            extOutline = parseRing(root["outline"])
            if let ringsRaw = root["rings"] as? [Any] {
                for r in ringsRaw {
                    let parsed = parseRing(r)
                    if !parsed.isEmpty {
                        extRings.append(parsed)
                    }
                }
            }
        }

        return ServiceAreaGeometry(
            outlines: rawOutlines,
            baghdadExtendedRings: extRings,
            baghdadExtendedOutline: extOutline
        )
    }

    private static func parseOutlines(from data: Data) -> [String: [Point2D]]? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        var out: [String: [Point2D]] = [:]
        for (key, value) in root {
            let ring = parseRing(value)
            if !ring.isEmpty {
                out[key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = ring
            }
        }
        return out
    }

    private static func parseRing(_ raw: Any?) -> [Point2D] {
        guard let coords = raw as? [[Any]] else { return [] }
        var ring: [Point2D] = []
        ring.reserveCapacity(coords.count)
        for pair in coords {
            guard pair.count >= 2,
                  let lng = (pair[0] as? NSNumber)?.doubleValue,
                  let lat = (pair[1] as? NSNumber)?.doubleValue,
                  lng.isFinite, lat.isFinite else {
                continue
            }
            ring.append(Point2D(lng: lng, lat: lat))
        }
        return ring.count >= 4 ? ring : []
    }
}
