import AVFoundation
import Foundation
import YabaCore

/// Manages Captain sound cues, incoming-trip chime preview, and vibration preferences
/// while strictly respecting device silent mode and user toggles.
@MainActor
final class CaptainSoundManager: ObservableObject {
    static let shared = CaptainSoundManager()

    private enum Keys {
        static let interactive = "yaba_interactive_sounds"
        static let tripNotifications = "yaba_trip_notif_sounds"
        static let vibration = "yaba_vibration"
    }

    @Published var interactiveSoundsEnabled: Bool {
        didSet { UserDefaults.standard.set(interactiveSoundsEnabled, forKey: Keys.interactive) }
    }

    @Published var tripNotificationSoundsEnabled: Bool {
        didSet { UserDefaults.standard.set(tripNotificationSoundsEnabled, forKey: Keys.tripNotifications) }
    }

    @Published var vibrationEnabled: Bool {
        didSet { UserDefaults.standard.set(vibrationEnabled, forKey: Keys.vibration) }
    }

    private var player: AVAudioPlayer?
    private var lastCueAt: [String: Date] = [:]

    private init() {
        let d = UserDefaults.standard
        self.interactiveSoundsEnabled = d.object(forKey: Keys.interactive) as? Bool ?? true
        self.tripNotificationSoundsEnabled = d.object(forKey: Keys.tripNotifications) as? Bool ?? true
        self.vibrationEnabled = d.object(forKey: Keys.vibration) as? Bool ?? true
    }

    func playInteractiveTap() {
        YabaHaptics.impact(.light)
        guard interactiveSoundsEnabled else { return }
        playTones([(880, 0.055)], volume: 0.22, key: "tap", cooldown: 0.15)
    }

    func playOnlineReady() {
        YabaHaptics.notify(.success)
        guard interactiveSoundsEnabled else { return }
        playTones([(587.33, 0.09), (880.0, 0.16)], volume: 0.45, key: "online", cooldown: 0.6)
    }

    func playIncomingTripAlert(dedupTripId: String? = nil) {
        YabaHaptics.notify(.warning)
        guard tripNotificationSoundsEnabled else { return }
        let dedup = "incoming-\(dedupTripId ?? "live")"
        playTones([(659.25, 0.11), (880.0, 0.11), (1046.5, 0.22)], volume: 0.72, key: dedup, cooldown: 1.5)
    }

    /// Triggered explicitly by «معاينة صوت الطلب الجديد» regardless of dedup cooldown.
    func previewIncomingTripSound() {
        YabaHaptics.notify(.success)
        playTones([(659.25, 0.12), (880.0, 0.12), (1046.5, 0.25)], volume: 0.8, key: "preview-\(Date().timeIntervalSince1970)", cooldown: 0.0)
    }

    func playTripCompleted() {
        YabaHaptics.notify(.success)
        guard interactiveSoundsEnabled else { return }
        playTones([(523.25, 0.1), (659.25, 0.1), (783.99, 0.2)], volume: 0.55, key: "completed", cooldown: 1.0)
    }

    private func playTones(_ notes: [(freq: Double, duration: Double)], volume: Float, key: String, cooldown: TimeInterval) {
        let now = Date()
        if cooldown > 0, let prev = lastCueAt[key], now.timeIntervalSince(prev) < cooldown {
            return
        }
        lastCueAt[key] = now

        do {
            // `.ambient` automatically respects hardware silent switch & Do Not Disturb on iOS
            try AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try AVAudioSession.sharedInstance().setActive(true)
            let wavData = Self.buildWavData(notes: notes)
            let p = try AVAudioPlayer(data: wavData)
            p.volume = volume
            p.prepareToPlay()
            p.play()
            self.player = p
        } catch {
            // Non-fatal: silent fallback if OS audio session is occupied by phone call
        }
    }

    private static func buildWavData(notes: [(freq: Double, duration: Double)], sampleRate: Double = 22_050) -> Data {
        var samples: [Int16] = []
        for note in notes {
            let count = Int(note.duration * sampleRate)
            for i in 0..<count {
                let t = Double(i) / sampleRate
                let env: Double
                let progress = Double(i) / Double(max(1, count))
                if progress < 0.08 {
                    env = progress / 0.08
                } else {
                    env = max(0.0, 1.0 - (progress - 0.08) / 0.92)
                }
                let val = sin(2.0 * Double.pi * note.freq * t) * env * 0.65
                samples.append(Int16(max(-1.0, min(1.0, val)) * Double(Int16.max)))
            }
        }

        let byteCount = samples.count * 2
        var data = Data(capacity: 44 + byteCount)
        func appendLE<T: FixedWidthInteger>(_ value: T) {
            var v = value.littleEndian
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }
        data.append("RIFF".data(using: .ascii) ?? Data())
        appendLE(UInt32(36 + byteCount))
        data.append("WAVE".data(using: .ascii) ?? Data())
        data.append("fmt ".data(using: .ascii) ?? Data())
        appendLE(UInt32(16)) // PCM chunk size
        appendLE(UInt16(1))  // Linear PCM
        appendLE(UInt16(1))  // Mono
        appendLE(UInt32(sampleRate))
        appendLE(UInt32(sampleRate * 2))
        appendLE(UInt16(2))
        appendLE(UInt16(16))
        data.append("data".data(using: .ascii) ?? Data())
        appendLE(UInt32(byteCount))
        for s in samples {
            appendLE(s)
        }
        return data
    }
}
