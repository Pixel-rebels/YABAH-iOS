import AVFoundation
import Foundation
import ImageIO
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Complete cross-platform visual, color, SF Symbol fallback, and sound signature mapping
/// for all 12 official YABA Medals (6 Passenger + 6 Captain × 4 tiers = 48 bundled WebP emblems).
public enum YabaMedalsAssetCatalog {
    public struct Signature: Sendable, Equatable {
        public let primaryHex: String
        public let secondaryHex: String
        public let sfSymbol: String
        public let chimeHz: [Double]

        public init(primaryHex: String, secondaryHex: String, sfSymbol: String, chimeHz: [Double]) {
            self.primaryHex = primaryHex
            self.secondaryHex = secondaryHex
            self.sfSymbol = sfSymbol
            self.chimeHz = chimeHz
        }
    }

    public static let allPassengerMedalCodes: [String] = [
        "pax_raee_aldiwan",
        "pax_nukhbat_yaba",
        "pax_sindbad_yaba",
        "pax_althawq_alrafee",
        "pax_raeeha",
        "pax_najm_allayl",
    ]

    public static let allCaptainMedalCodes: [String] = [
        "cap_ameed_yaba",
        "cap_theeb_alshaware",
        "cap_saqr_alkhutoot",
        "cap_wajh_alkhair",
        "cap_raeeha",
        "cap_rafeeq_alsahara",
    ]

    public static var allMedalCodes: [String] {
        allPassengerMedalCodes + allCaptainMedalCodes
    }

    public static func normalizedSlug(for slugOrCode: String) -> String {
        let s = slugOrCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.hasPrefix("medal_") { return s }
        return "medal_\(s)"
    }

    public static func tierResourceName(slugOrCode: String, tier: Int) -> String {
        let safeTier = min(4, max(1, tier))
        return "\(normalizedSlug(for: slugOrCode))_t\(safeTier)"
    }

    public static func signature(for slugOrCode: String) -> Signature {
        switch normalizedSlug(for: slugOrCode) {
        case "medal_pax_raee_aldiwan":
            return Signature(primaryHex: "#D98428", secondaryHex: "#F9D58B", sfSymbol: "person.2.badge.key.fill", chimeHz: [523.25, 659.25, 783.99])
        case "medal_pax_nukhbat_yaba":
            return Signature(primaryHex: "#C9961A", secondaryHex: "#7DD3FC", sfSymbol: "crown.fill", chimeHz: [587.33, 739.99, 880.0])
        case "medal_pax_sindbad_yaba":
            return Signature(primaryHex: "#1497B0", secondaryHex: "#F1C76B", sfSymbol: "safari.fill", chimeHz: [493.88, 659.25, 987.77])
        case "medal_pax_althawq_alrafee":
            return Signature(primaryHex: "#536CE8", secondaryHex: "#93C5FD", sfSymbol: "sparkles", chimeHz: [659.25, 783.99, 1046.5])
        case "medal_pax_raeeha":
            return Signature(primaryHex: "#0E9368", secondaryHex: "#F4CE70", sfSymbol: "checkmark.seal.fill", chimeHz: [440.0, 554.37, 659.25])
        case "medal_pax_najm_allayl":
            return Signature(primaryHex: "#6B4CE6", secondaryHex: "#FCD280", sfSymbol: "moon.stars.fill", chimeHz: [392.0, 523.25, 783.99])
        case "medal_cap_ameed_yaba":
            return Signature(primaryHex: "#E4B947", secondaryHex: "#FFF0B3", sfSymbol: "shield.lefthalf.filled", chimeHz: [523.25, 659.25, 1046.5])
        case "medal_cap_theeb_alshaware":
            return Signature(primaryHex: "#EA6E36", secondaryHex: "#FED7AA", sfSymbol: "bolt.car.fill", chimeHz: [440.0, 587.33, 880.0])
        case "medal_cap_saqr_alkhutoot":
            return Signature(primaryHex: "#33B9EB", secondaryHex: "#BAE6FD", sfSymbol: "road.lanes", chimeHz: [493.88, 659.25, 987.77])
        case "medal_cap_wajh_alkhair":
            return Signature(primaryHex: "#E7AF38", secondaryHex: "#FEF08A", sfSymbol: "sun.max.fill", chimeHz: [587.33, 739.99, 987.77])
        case "medal_cap_raeeha":
            return Signature(primaryHex: "#9C72F8", secondaryHex: "#F7D782", sfSymbol: "hourglass", chimeHz: [440.0, 554.37, 880.0])
        case "medal_cap_rafeeq_alsahara":
            return Signature(primaryHex: "#38C7D6", secondaryHex: "#FDE68A", sfSymbol: "moon.fill", chimeHz: [392.0, 493.88, 783.99])
        default:
            return Signature(primaryHex: "#0E5F47", secondaryHex: "#E7D7B1", sfSymbol: "rosette", chimeHz: [523.25, 659.25, 783.99])
        }
    }

    public static func resourceURL(slugOrCode: String, tier: Int) -> URL? {
        let name = tierResourceName(slugOrCode: slugOrCode, tier: tier)
        return Bundle.module.url(forResource: name, withExtension: "webp", subdirectory: "Medals")
            ?? Bundle.module.url(forResource: name, withExtension: "webp")
    }

    #if canImport(UIKit)
    public static func loadWebPImage(slugOrCode: String, tier: Int) -> UIImage? {
        guard let url = resourceURL(slugOrCode: slugOrCode, tier: tier),
              let data = try? Data(contentsOf: url),
              let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return nil
        }
        return UIImage(cgImage: cg)
    }
    #endif

    public static func color(fromHex hex: String?, fallback: Color) -> Color {
        guard let raw = hex?.trimmingCharacters(in: .whitespacesAndNewlines),
              raw.count == 7, raw.hasPrefix("#"),
              let value = UInt32(raw.dropFirst(), radix: 16) else {
            return fallback
        }
        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}

/// Safe, silent-mode-respecting harmonic chime + haptic feedback player for medal previews.
@MainActor
final class YabaMedalSoundController {
    static let shared = YabaMedalSoundController()
    private var engine: AVAudioEngine?
    private var playerNode: AVAudioPlayerNode?

    private init() {}

    func triggerImpact(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .medium) {
        #if canImport(UIKit)
        let gen = UIImpactFeedbackGenerator(style: style)
        gen.prepare()
        gen.impactOccurred()
        #endif
    }

    func playChime(for slugOrCode: String, enabled: Bool) {
        triggerImpact(.medium)
        guard enabled else { return }
        let notes = YabaMedalsAssetCatalog.signature(for: slugOrCode).chimeHz
        #if canImport(AVFoundation)
        do {
            try AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            let sampleRate: Double = 44100
            let noteDuration = 0.085
            let totalFrames = AVAudioFrameCount(sampleRate * noteDuration * Double(notes.count))
            guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1),
                  let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: totalFrames),
                  let channel = buffer.floatChannelData?[0] else { return }

            buffer.frameLength = totalFrames
            let framesPerNote = Int(sampleRate * noteDuration)
            for (idx, freq) in notes.enumerated() {
                let start = idx * framesPerNote
                for i in 0..<framesPerNote where (start + i) < Int(totalFrames) {
                    let t = Double(i) / sampleRate
                    let env = sin(.pi * Double(i) / Double(framesPerNote))
                    channel[start + i] = Float(sin(2.0 * .pi * freq * t) * env * 0.16)
                }
            }

            let eng = engine ?? AVAudioEngine()
            let node = playerNode ?? AVAudioPlayerNode()
            if node.engine == nil {
                eng.attach(node)
                eng.connect(node, to: eng.mainMixerNode, format: format)
            }
            engine = eng
            playerNode = node
            if !eng.isRunning {
                try eng.start()
            }
            node.stop()
            node.scheduleBuffer(buffer, at: nil, options: [], completionHandler: nil)
            node.play()
        } catch {
            // Best-effort ambient audio; never crash or block UI
        }
        #endif
    }
}
