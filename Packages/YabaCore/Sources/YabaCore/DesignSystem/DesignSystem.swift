import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Single centralized entry point for YABA iOS Design System:
/// Uber-style layout precision, Refined Glassmorphism, Multi-Layer Realistic Shadows, and Haptics.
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

// MARK: - Glassmorphism, Specular Highlights & Multi-Layer Realistic Shadows

private struct YabaGlassCardModifier: ViewModifier {
    @Environment(\.yabaPalette) private var palette
    let cornerRadius: CGFloat
    let tintOpacity: Double?
    let prominent: Bool

    func body(content: Content) -> some View {
        let isDark = palette.isDark
        let resolvedOpacity = tintOpacity ?? (isDark ? 0.80 : 0.86)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        content
            .background(
                ZStack {
                    if prominent {
                        shape.fill(.regularMaterial)
                    } else {
                        shape.fill(.ultraThinMaterial)
                    }
                    shape.fill(
                        LinearGradient(
                            colors: isDark
                                ? [palette.surfaceElevated.opacity(resolvedOpacity + 0.04), palette.surface.opacity(resolvedOpacity)]
                                : [palette.surface.opacity(resolvedOpacity + 0.06), palette.surface.opacity(resolvedOpacity)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                }
            )
            .overlay(
                shape.stroke(
                    LinearGradient(
                        colors: [palette.glassTopHighlight, palette.glassBottomHighlight],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.22 : 0.04),
                radius: isDark ? 6 : 6,
                x: 0,
                y: 2
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.42 : 0.07),
                radius: isDark ? 26 : 24,
                x: 0,
                y: 10
            )
    }
}

private struct YabaElevatedCardDepthModifier: ViewModifier {
    let isDark: Bool
    let cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: isDark
                                ? [Color.white.opacity(0.16), Color.white.opacity(0.03)]
                                : [Color.white.opacity(0.82), Color.black.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                    .allowsHitTesting(false)
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.18 : 0.04),
                radius: 5,
                x: 0,
                y: 2
            )
            .shadow(
                color: Color.black.opacity(isDark ? 0.36 : 0.07),
                radius: isDark ? 22 : 20,
                x: 0,
                y: 9
            )
    }
}

public extension View {
    /// Applies true frosted Glassmorphism (`.ultraThinMaterial` / `.regularMaterial`), a `1pt` specular
    /// light-catch border, and dual-layer realistic shadows matching Figma's `GlassCard` & floating map UI.
    func yabaGlassCard(
        cornerRadius: CGFloat = YabaMetrics.Radius.card,
        tintOpacity: Double? = nil,
        prominent: Bool = false
    ) -> some View {
        modifier(YabaGlassCardModifier(cornerRadius: cornerRadius, tintOpacity: tintOpacity, prominent: prominent))
    }

    /// Lightweight 60fps sculpted card elevation (specular top highlight + dual-layer contact/ambient shadows)
    /// safe for cards inside scrolling lists without nested blur passes.
    func yabaSculptedElevation(isDark: Bool, cornerRadius: CGFloat = YabaMetrics.Radius.card) -> some View {
        modifier(YabaElevatedCardDepthModifier(isDark: isDark, cornerRadius: cornerRadius))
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
            .fill(palette.surfaceVariant.opacity(pulse ? 0.95 : 0.46))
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
                .yabaGlassCard(cornerRadius: YabaMetrics.Radius.smallCard)
            }
        }
    }
}
