import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Single centralized entry point for YABA iOS Design System & the 5% iOS customization surface.
/// Adjust brand tokens, typography, corner radii, spacing, motion springs, or haptics from this file
/// while preserving 100% compatibility with existing `YabaColors`, `YabaTypography`, and `YabaMetrics`.
public enum DesignSystem {
    public typealias Colors = YabaColors
    public typealias Typography = YabaTypography
    public typealias Radius = YabaMetrics.Radius
    public typealias Spacing = YabaMetrics.Spacing
    public typealias Sizes = YabaMetrics.Size
    public typealias Heights = YabaMetrics.Height

    public enum Motion {
        public static let sheetSpring = Animation.spring(response: 0.32, dampingFraction: 0.84)
        public static let quickSpring = Animation.spring(response: 0.25, dampingFraction: 0.72)
        public static let standardEase = Animation.easeInOut(duration: 0.22)
    }

    public enum Network {
        public static let requestTimeoutSeconds: TimeInterval = 20
        public static let resourceTimeoutSeconds: TimeInterval = 45
        public static let memoryCacheBytes: Int = 32 * 1024 * 1024
        public static let diskCacheBytes: Int = 128 * 1024 * 1024
    }
}

/// Safe Main-Thread Haptics controller honoring user `yaba_vibration` preference.
public enum YabaHaptics {
    public enum ImpactStyle: Sendable {
        case light
        case medium
        case heavy
    }

    public enum NotifyType: Sendable {
        case success
        case warning
        case error
    }

    private static var isEnabled: Bool {
        if let stored = UserDefaults.standard.object(forKey: "yaba_vibration") as? Bool {
            return stored
        }
        return true
    }

    public static func impact(_ style: ImpactStyle = .light) {
        guard isEnabled else { return }
        #if canImport(UIKit)
        DispatchQueue.main.async {
            let feedbackStyle: UIImpactFeedbackGenerator.FeedbackStyle
            switch style {
            case .light: feedbackStyle = .light
            case .medium: feedbackStyle = .medium
            case .heavy: feedbackStyle = .heavy
            }
            let generator = UIImpactFeedbackGenerator(style: feedbackStyle)
            generator.prepare()
            generator.impactOccurred()
        }
        #endif
    }

    public static func notify(_ type: NotifyType) {
        guard isEnabled else { return }
        #if canImport(UIKit)
        DispatchQueue.main.async {
            let feedbackType: UINotificationFeedbackGenerator.FeedbackType
            switch type {
            case .success: feedbackType = .success
            case .warning: feedbackType = .warning
            case .error: feedbackType = .error
            }
            let generator = UINotificationFeedbackGenerator()
            generator.prepare()
            generator.notificationOccurred(feedbackType)
        }
        #endif
    }
}

/// Lightweight animated skeleton placeholder block replacing blank loading views.
public struct YabaSkeletonBlock: View {
    @Environment(\.yabaPalette) private var palette
    @State private var pulse = false

    private let height: CGFloat
    private let cornerRadius: CGFloat

    public init(height: CGFloat = 16, cornerRadius: CGFloat = 10) {
        self.height = height
        self.cornerRadius = cornerRadius
    }

    public var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(palette.surfaceVariant.opacity(pulse ? 0.95 : 0.48))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .onAppear {
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
    }
}

/// Card skeleton list for trips, places, wallet, and history screens while fetching.
public struct YabaSkeletonListView: View {
    @Environment(\.yabaPalette) private var palette
    private let count: Int

    public init(count: Int = 4) {
        self.count = max(1, count)
    }

    public var body: some View {
        VStack(spacing: 12) {
            ForEach(0..<count, id: \.self) { _ in
                VStack(alignment: .leading, spacing: 10) {
                    YabaSkeletonBlock(height: 16, cornerRadius: 8)
                    YabaSkeletonBlock(height: 12, cornerRadius: 6)
                        .padding(.trailing, 56)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard).fill(palette.surface))
                .overlay(RoundedRectangle(cornerRadius: YabaMetrics.Radius.smallCard).stroke(palette.border.opacity(0.6), lineWidth: 1))
            }
        }
    }
}
