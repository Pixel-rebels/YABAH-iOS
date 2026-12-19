import Compression
import Foundation
import YabaCore

/// Normalized place match returned by `BaghdadPlacesSearchService` (local TSV index + optional server merge).
public struct BaghdadPlaceResult: Identifiable, Sendable, Equatable {
    public let id: String
    public let nameAr: String
    public let nameEn: String?
    public let secondaryText: String
    public let category: String
    public let latitude: Double
    public let longitude: Double
    public let governorateCode: String
    public let governorateNameAr: String
    public let serviceAvailable: Bool

    public func toLatLngPoint() -> LatLngPoint {
        let arabicName = nameAr.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = arabicName.isEmpty ? (nameEn ?? "") : arabicName
        return LatLngPoint(
            lat: latitude,
            lng: longitude,
            addressAr: resolvedName,
            addressEn: resolvedName,
            neighborhoodAr: secondaryText.isEmpty ? nil : secondaryText
        )
    }
}

/// Pure Swift Arabic text normalizer matching Android `ArabicText.kt`.
public enum ArabicTextNormalizer {
    private static let diacriticsSet: Set<Unicode.Scalar> = {
        var set = Set<Unicode.Scalar>()
        for code in 0x0610...0x061A { if let s = Unicode.Scalar(code) { set.insert(s) } }
        for code in 0x064B...0x065F { if let s = Unicode.Scalar(code) { set.insert(s) } }
        for code in 0x06D6...0x06ED { if let s = Unicode.Scalar(code) { set.insert(s) } }
        if let alefSup = Unicode.Scalar(0x0670) { set.insert(alefSup) }
        if let tatweel = Unicode.Scalar(0x0640) { set.insert(tatweel) }
        return set
    }()

    private static let placePrefixes: Set<String> = [
        "حي", "منطقه", "شارع", "ساحه", "مجمع", "قضاء", "ناحيه", "محله", "مقاطعه", "مدينه", "محافظه",
        "الحي", "المنطقه", "الشارع", "الساحه", "المجمع", "القضاء", "الناحيه", "المحله", "المقاطعه", "المدينه", "المحافظه"
    ]

    public static func normalizeForSearch(_ input: String) -> String {
        var output = String()
        output.reserveCapacity(input.count)
        var lastWasSpace = true

        for scalar in input.unicodeScalars {
            if diacriticsSet.contains(scalar) { continue }

            let mapped: Character?
            switch scalar.value {
            case 0x0623, 0x0625, 0x0622, 0x0671: mapped = "ا" // أ إ آ ٱ -> ا
            case 0x0649, 0x0626, 0x06CC: mapped = "ي"         // ى ئ ی -> ي
            case 0x0629: mapped = "ه"                         // ة -> ه
            case 0x0624: mapped = "و"                         // ؤ -> و
            case 0x06A9: mapped = "ك"                         // ک -> ك
            case 0x0660...0x0669:
                mapped = UnicodeScalar(scalar.value - 0x0660 + 0x0030).map(Character.init)
            case 0x06F0...0x06F9:
                mapped = UnicodeScalar(scalar.value - 0x06F0 + 0x0030).map(Character.init)
            default:
                if CharacterSet.letters.contains(scalar) || CharacterSet.decimalDigits.contains(scalar) {
                    let lower = String(scalar).lowercased()
                    if let first = lower.first {
                        mapped = first
                    } else {
                        mapped = nil
                    }
                } else {
                    mapped = " "
                }
            }

            if let ch = mapped {
                if ch == " " {
                    if !lastWasSpace {
                        output.append(" ")
                        lastWasSpace = true
                    }
                } else {
                    output.append(ch)
                    lastWasSpace = false
                }
            }
        }
        return output.trimmingCharacters(in: .whitespaces)
    }

    public static func stripDefiniteArticle(_ normalized: String) -> String {
        guard !normalized.isEmpty else { return "" }
        return normalized
            .split(separator: " ")
            .map { word in
                if word.hasPrefix("ال") && word.count > 2 {
                    return String(word.dropFirst(2))
                }
                return String(word)
            }
            .joined(separator: " ")
    }

    public static func stripPlacePrefixes(_ normalized: String) -> String {
        guard !normalized.isEmpty else { return "" }
        let filtered = normalized
            .split(separator: " ")
            .filter { !placePrefixes.contains(String($0)) }
            .joined(separator: " ")
        let bare = stripDefiniteArticle(filtered)
        return bare.isEmpty ? filtered : bare
    }
}

/// Thread-safe on-device search engine over `baghdad_places.tsv.gz` (mirrors Android `BundledPlacesIndex.kt`).
public actor BaghdadPlacesSearchService {
    private struct Entry: Sendable {
        let placeId: Int64
        let cityId: Int
        let nameAr: String?
        let nameEn: String?
        let category: String
        let areaAr: String?
        let lat: Double
        let lng: Double
        let rankWeight: Int
        let normAr: String
        let normEn: String
        let searchNames: [String]
        let searchText: String
        let governorateCode: String
        let governorateNameAr: String
        let districtNameAr: String?
        let serviceAvailable: Bool
    }

    private var entries: [Entry]?
    private let bundle: Bundle

    public init(bundle: Bundle = .main) {
        self.bundle = bundle
    }

    public func preload() {
        _ = loadEntriesIfNeeded()
    }

    public func nearestPlace(lat: Double, lng: Double, maxDistanceMeters: Double = 700) -> BaghdadPlaceResult? {
        let all = loadEntriesIfNeeded()
        guard !all.isEmpty else { return nil }
        var best: (entry: Entry, dist: Double)?
        for entry in all {
            let d = GeoMath.distanceMeters(lat1: lat, lng1: lng, lat2: entry.lat, lng2: entry.lng)
            if d <= maxDistanceMeters {
                if let current = best {
                    if d < current.dist { best = (entry, d) }
                } else {
                    best = (entry, d)
                }
            }
        }
        guard let matched = best?.entry else { return nil }
        let primary = matched.nameAr ?? matched.nameEn ?? ""
        var parts: [String] = []
        if let area = matched.areaAr, area != primary { parts.append(area) }
        if let dist = matched.districtNameAr, dist != primary, dist != matched.areaAr { parts.append(dist) }
        return BaghdadPlaceResult(
            id: "yabah:\(matched.placeId)",
            nameAr: primary,
            nameEn: matched.nameEn,
            secondaryText: parts.joined(separator: " · "),
            category: matched.category,
            latitude: matched.lat,
            longitude: matched.lng,
            governorateCode: matched.governorateCode,
            governorateNameAr: matched.governorateNameAr,
            serviceAvailable: matched.serviceAvailable
        )
    }

    public func search(
        query: String,
        cityId: Int = 1,
        biasLat: Double = GeoMath.baghdadCenter.lat,
        biasLng: Double = GeoMath.baghdadCenter.lng,
        limit: Int = 10,
        includeAllIraq: Bool = true
    ) -> [BaghdadPlaceResult] {
        let all = loadEntriesIfNeeded()
        guard !all.isEmpty else { return [] }

        let vQ = ArabicTextNormalizer.normalizeForSearch(String(query.prefix(120)))
        guard vQ.count >= 2 else { return [] }

        let vBare = ArabicTextNormalizer.stripDefiniteArticle(vQ)
        let vStripped = ArabicTextNormalizer.stripPlacePrefixes(vQ)
        let baseTokens = (vStripped.isEmpty ? (vBare.isEmpty ? vQ : vBare) : vStripped)
        let vWords = baseTokens.split(separator: " ").map(String.init).filter { $0.count >= 2 }
        let maxResults = min(20, max(1, limit))

        var scored: [(entry: Entry, matchRank: Int, sameCityRank: Int, distanceM: Double)] = []
        scored.reserveCapacity(32)

        for entry in all {
            if !includeAllIraq && entry.cityId != cityId { continue }

            let hasQ = entry.searchText.contains(vQ)
            let hasBare = !vBare.isEmpty && entry.searchText.contains(vBare)
            let hasStripped = !vStripped.isEmpty && entry.searchText.contains(vStripped)
            let hasAllWords = !vWords.isEmpty && vWords.allSatisfy { entry.searchText.contains($0) }
            guard hasQ || hasBare || hasStripped || hasAllWords else { continue }

            let rank: Int
            if entry.normAr == vQ || entry.normEn == vQ
                || (!vStripped.isEmpty && entry.normAr == vStripped)
                || entry.searchNames.contains(where: {
                    $0 == vQ || (!vBare.isEmpty && $0 == vBare) || (!vStripped.isEmpty && $0 == vStripped)
                }) {
                rank = 0
            } else if (!entry.normAr.isEmpty && entry.normAr.hasPrefix(vQ))
                        || (!entry.normEn.isEmpty && entry.normEn.hasPrefix(vQ))
                        || entry.searchNames.contains(where: {
                            $0.hasPrefix(vQ)
                                || (!vBare.isEmpty && $0.hasPrefix(vBare))
                                || (!vStripped.isEmpty && $0.hasPrefix(vStripped))
                        }) {
                rank = 1
            } else if Self.containsWordPrefix(entry.normAr, vQ, vBare, vStripped)
                        || Self.containsWordPrefix(entry.normEn, vQ, vBare, vStripped)
                        || entry.searchNames.contains(where: { Self.containsWordPrefix($0, vQ, vBare, vStripped) }) {
                rank = 2
            } else if hasQ || hasBare || hasStripped {
                rank = 3
            } else {
                rank = 4
            }

            let dist = (biasLat.isFinite && biasLng.isFinite)
                ? GeoMath.distanceMeters(lat1: biasLat, lng1: biasLng, lat2: entry.lat, lng2: entry.lng)
                : 0
            let sameCityRank = (entry.cityId == cityId) ? 0 : 1
            scored.append((entry, rank, sameCityRank, dist))
        }

        scored.sort { a, b in
            if a.matchRank != b.matchRank { return a.matchRank < b.matchRank }
            if a.sameCityRank != b.sameCityRank { return a.sameCityRank < b.sameCityRank }
            if a.entry.rankWeight != b.entry.rankWeight { return a.entry.rankWeight > b.entry.rankWeight }
            if a.distanceM != b.distanceM { return a.distanceM < b.distanceM }
            return a.entry.placeId < b.entry.placeId
        }

        return scored.prefix(maxResults).map { item in
            let e = item.entry
            let primary = e.nameAr ?? e.nameEn ?? ""
            var parts: [String] = []
            if let area = e.areaAr, area != primary { parts.append(area) }
            if let dist = e.districtNameAr, dist != primary, dist != e.areaAr { parts.append(dist) }
            if e.governorateNameAr != primary, e.governorateNameAr != e.areaAr, e.governorateNameAr != e.districtNameAr {
                parts.append(e.governorateNameAr)
            }

            return BaghdadPlaceResult(
                id: "yabah:\(e.placeId)",
                nameAr: primary,
                nameEn: e.nameEn,
                secondaryText: parts.joined(separator: " · "),
                category: e.category,
                latitude: e.lat,
                longitude: e.lng,
                governorateCode: e.governorateCode,
                governorateNameAr: e.governorateNameAr,
                serviceAvailable: e.serviceAvailable
            )
        }
    }

    // MARK: - Private Loader & Gzip Decompression

    private static func containsWordPrefix(_ norm: String, _ vQ: String, _ vBare: String, _ vStripped: String) -> Bool {
        guard !norm.isEmpty else { return false }
        let padded = " \(norm)"
        if padded.contains(" \(vQ)") { return true }
        if !vBare.isEmpty && padded.contains(" \(vBare)") { return true }
        if !vStripped.isEmpty && padded.contains(" \(vStripped)") { return true }
        return false
    }

    private func loadEntriesIfNeeded() -> [Entry] {
        if let entries {
            return entries
        }
        guard let url = bundle.url(forResource: "baghdad_places.tsv", withExtension: "gz")
            ?? bundle.url(forResource: "baghdad_places", withExtension: "tsv.gz")
            ?? bundle.url(forResource: "baghdad_places", withExtension: "tsv"),
              let fileData = try? Data(contentsOf: url) else {
            entries = []
            return []
        }

        let tsvData: Data
        if url.pathExtension == "gz" {
            guard let decompressed = Self.decompressGzip(fileData) else {
                entries = []
                return []
            }
            tsvData = decompressed
        } else {
            tsvData = fileData
        }

        guard let text = String(data: tsvData, encoding: .utf8) else {
            entries = []
            return []
        }

        var parsed: [Entry] = []
        parsed.reserveCapacity(12_000)

        text.enumerateLines { line, _ in
            guard !line.isEmpty else { return }
            let cols = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
            guard cols.count >= 10,
                  let placeId = Int64(cols[0]),
                  let cityId = Int(cols[1]),
                  let lat = Double(cols[6]),
                  let lng = Double(cols[7]) else {
                return
            }

            let nameAr = cols[2].isEmpty ? nil : cols[2]
            let nameEn = cols[3].isEmpty ? nil : cols[3]
            guard nameAr != nil || nameEn != nil else { return }

            let category = cols[4].isEmpty ? "place" : cols[4]
            let areaAr = cols[5].isEmpty ? nil : cols[5]
            let rankWeight = Int(cols[8]) ?? 30
            let searchNames = cols[9]
                .split(separator: "|")
                .map { ArabicTextNormalizer.normalizeForSearch(String($0)) }
                .filter { !$0.isEmpty }
            let govCode = (cols.count > 10 && !cols[10].isEmpty) ? cols[10] : "baghdad"
            let govAr = (cols.count > 11 && !cols[11].isEmpty) ? cols[11] : "بغداد"
            let distAr = (cols.count > 12 && !cols[12].isEmpty) ? cols[12] : nil
            let serviceAvailable = (cols.count > 13)
                ? (cols[13] == "1" || cols[13].lowercased() == "true")
                : (cityId == 1)

            let normAr = nameAr.map(ArabicTextNormalizer.normalizeForSearch) ?? ""
            let normEn = nameEn.map(ArabicTextNormalizer.normalizeForSearch) ?? ""
            let normArea = areaAr.map(ArabicTextNormalizer.normalizeForSearch) ?? ""
            let normGov = ArabicTextNormalizer.normalizeForSearch(govAr)
            let normDist = distAr.map(ArabicTextNormalizer.normalizeForSearch) ?? ""

            var combinedParts: [String] = []
            if !normAr.isEmpty { combinedParts.append(normAr) }
            if !normEn.isEmpty { combinedParts.append(normEn) }
            if !normArea.isEmpty { combinedParts.append(normArea) }
            if !normGov.isEmpty { combinedParts.append(normGov) }
            if !normDist.isEmpty { combinedParts.append(normDist) }
            combinedParts.append(contentsOf: searchNames)

            parsed.append(Entry(
                placeId: placeId,
                cityId: cityId,
                nameAr: nameAr,
                nameEn: nameEn,
                category: category,
                areaAr: areaAr,
                lat: lat,
                lng: lng,
                rankWeight: rankWeight,
                normAr: normAr,
                normEn: normEn,
                searchNames: searchNames,
                searchText: combinedParts.joined(separator: " "),
                governorateCode: govCode,
                governorateNameAr: govAr,
                districtNameAr: distAr,
                serviceAvailable: serviceAvailable
            ))
        }

        entries = parsed
        return parsed
    }

    /// Parses RFC 1952 GZIP header + trailer and inflates the raw DEFLATE stream via Apple `Compression`.
    private static func decompressGzip(_ data: Data) -> Data? {
        guard data.count > 18, data[0] == 0x1F, data[1] == 0x8B, data[2] == 0x08 else {
            return nil
        }
        let flags = data[3]
        var offset = 10

        // FEXTRA
        if (flags & 0x04) != 0 {
            guard offset + 2 <= data.count else { return nil }
            let extraLen = Int(data[offset]) | (Int(data[offset + 1]) << 8)
            offset += 2 + extraLen
        }
        // FNAME
        if (flags & 0x08) != 0 {
            while offset < data.count && data[offset] != 0 { offset += 1 }
            offset += 1
        }
        // FCOMMENT
        if (flags & 0x10) != 0 {
            while offset < data.count && data[offset] != 0 { offset += 1 }
            offset += 1
        }
        // FHCRC
        if (flags & 0x02) != 0 {
            offset += 2
        }

        guard offset < data.count - 8 else { return nil }
        let rawDeflate = data.subdata(in: offset..<(data.count - 8))
        return try? (rawDeflate as NSData).decompressed(using: .zlib) as Data
    }
}
