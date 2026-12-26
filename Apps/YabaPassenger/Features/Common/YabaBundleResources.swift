import Foundation
import ImageIO
import SwiftUI
import UIKit
import YabaCore

/// Shared helper to load bundled WebP assets (`yaba_splash_3d_paper_map_compass.webp` & `markers_3d/*.webp`)
/// and slice 6x6 (36 azimuth frame) 3D vehicle sprite sheets matching `Vehicle3dSpriteAtlas.kt`.
@MainActor
enum YabaBundleResources {
    private static var cachedSplashImage: UIImage?
    private static var cachedAtlases: [String: UIImage] = [:]
    private static var cachedFrames: [String: UIImage] = [:]

    static func preloadCommonAssetsAsync() {
        Task.detached(priority: .utility) {
            let splashUrl = Bundle.main.url(forResource: "yaba_splash_3d_paper_map_compass", withExtension: "webp")
            let decodedSplash = splashUrl.flatMap { Self.decodeWebP(at: $0) }
            await MainActor.run {
                if let decodedSplash, cachedSplashImage == nil {
                    cachedSplashImage = decodedSplash
                }
            }
        }
    }

    static func splashCompassImage() -> UIImage? {
        if let cached = cachedSplashImage { return cached }
        guard let url = Bundle.main.url(forResource: "yaba_splash_3d_paper_map_compass", withExtension: "webp"),
              let img = decodeWebP(at: url) else {
            return nil
        }
        cachedSplashImage = img
        return img
    }

    /// Resolves studio 3D vehicle tier artwork (`Assets.xcassets/tier_car_*`) with fallback to
    /// the bundled 36-angle `.webp` 3D sprite sheet (`markers_3d/*.webp` at a 3/4 showroom angle).
    static func tierShowcaseCarImage(for vehicleClass: String?) -> UIImage? {
        let code = (vehicleClass ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let assetName: String = {
            if code.contains("taxi") { return "tier_car_taxi" }
            if code.contains("family") || code.contains("super") || code.contains("xl") || code.contains("van") {
                return "tier_car_family"
            }
            if code.contains("comfort") || code.contains("plus") || code.contains("vip") || code.contains("prime") {
                return "tier_car_comfort"
            }
            if code.contains("captain") || code.contains("hero") {
                return "tier_car_captain"
            }
            return "tier_car_saver"
        }()

        if let studioAsset = UIImage(named: assetName) {
            return studioAsset
        }
        return vehicle3dFrameImage(
            vehicleClass: vehicleClass,
            bodyStyle: nil,
            colorCode: nil,
            colorAr: nil,
            relativeBearingDegrees: 50
        )
    }

    static func vehicle3dFrameImage(
        vehicleClass: String?,
        bodyStyle: String?,
        colorCode: String?,
        colorAr: String?,
        relativeBearingDegrees: Double
    ) -> UIImage? {
        let baseName = Vehicle3dSpriteResolver.atlasFileBaseName(
            vehicleClass: vehicleClass,
            bodyStyle: bodyStyle,
            colorCode: colorCode,
            colorAr: colorAr
        )
        let frameIndex = Vehicle3dSpriteResolver.frameIndex(relativeBearingDegrees: relativeBearingDegrees)
        let cacheKey = "\(baseName)#\(frameIndex)"
        if let hit = cachedFrames[cacheKey] { return hit }

        let atlas: UIImage?
        if let existing = cachedAtlases[baseName] {
            atlas = existing
        } else if let url = Bundle.main.url(forResource: baseName, withExtension: "webp", subdirectory: "markers_3d")
            ?? Bundle.main.url(forResource: baseName, withExtension: "webp"),
                  let loaded = decodeWebP(at: url) {
            cachedAtlases[baseName] = loaded
            atlas = loaded
        } else {
            atlas = nil
        }

        guard let atlas, let cgAtlas = atlas.cgImage else { return nil }
        let cols = 6
        let rows = 6
        let cellW = cgAtlas.width / cols
        let cellH = cgAtlas.height / rows
        guard cellW > 0, cellH > 0 else { return nil }

        let col = frameIndex % cols
        let row = frameIndex / cols
        let cropRect = CGRect(x: col * cellW, y: row * cellH, width: cellW, height: cellH)
        guard let cropped = cgAtlas.cropping(to: cropRect) else { return nil }

        // Render cleanly at 56pt icon size
        let targetSize = CGSize(width: 56, height: 56)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in
            UIImage(cgImage: cropped).draw(in: CGRect(origin: .zero, size: targetSize))
        }
        if cachedFrames.count > 120 { cachedFrames.removeAll() }
        cachedFrames[cacheKey] = resized
        return resized
    }

    nonisolated private static func decodeWebP(at url: URL) -> UIImage? {
        if let direct = UIImage(contentsOfFile: url.path) {
            return direct
        }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}
