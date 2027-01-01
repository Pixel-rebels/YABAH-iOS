import SwiftUI

/// Mandatory 36pt circular `X` close button matching Android V2 modals & bottom sheets.
public struct YabaV2CloseButton: View {
    @Environment(\.yabaPalette) private var palette
    private let action: () -> Void

    public init(action: @escaping () -> Void) {
        self.action = action
    }

    public var body: some View {
        Button(action: {
            YabaHaptics.impact(.light)
            action()
        }) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundColor(palette.onSurface)
                .frame(width: 36, height: 36)
                .background(Circle().fill(palette.surfaceVariant))
                .overlay(Circle().stroke(palette.outline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Mandatory 36pt circular RTL-aware Back button (`رجوع`) matching Android V2 booking & sheet headers.
public struct YabaV2BackButton: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    private let action: () -> Void

    public init(action: @escaping () -> Void) {
        self.action = action
    }

    public var body: some View {
        Button(action: {
            YabaHaptics.impact(.light)
            action()
        }) {
            Image(systemName: language.isRTL ? "arrow.right" : "arrow.left")
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(palette.onSurface)
                .frame(width: 36, height: 36)
                .background(Circle().fill(palette.surfaceVariant))
                .overlay(Circle().stroke(palette.outline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

/// Standard V2 Sheet / Dialog Header with optional circular Back button, centered/leading title, and mandatory circular `X` close button.
public struct YabaV2SheetHeader: View {
    @Environment(\.yabaPalette) private var palette

    private let title: String
    private let subtitle: String?
    private let onBack: (() -> Void)?
    private let onClose: () -> Void

    public init(
        title: String,
        subtitle: String? = nil,
        onBack: (() -> Void)? = nil,
        onClose: @escaping () -> Void
    ) {
        self.title = title
        self.subtitle = subtitle
        self.onBack = onBack
        self.onClose = onClose
    }

    public var body: some View {
        HStack(spacing: 12) {
            if let onBack {
                YabaV2BackButton(action: onBack)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(palette.onSurface)
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(YabaTypography.labelMedium)
                        .foregroundColor(palette.onSurfaceVariant)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            YabaV2CloseButton(action: onClose)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .background(palette.surface)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.outline)
                .frame(height: 1)
        }
    }
}

/// V2 Zero-Beige elevated surface card (`#111915` Dark / `#FFFFFF` Light, `1pt` hairline border).
public struct YabaV2Card<Content: View>: View {
    @Environment(\.yabaPalette) private var palette

    private let cornerRadius: CGFloat
    private let padding: CGFloat
    private let backgroundColor: Color?
    private let borderColor: Color?
    private let content: () -> Content

    public init(
        cornerRadius: CGFloat = 20,
        padding: CGFloat = 16,
        backgroundColor: Color? = nil,
        borderColor: Color? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.cornerRadius = cornerRadius
        self.padding = padding
        self.backgroundColor = backgroundColor
        self.borderColor = borderColor
        self.content = content
    }

    public var body: some View {
        content()
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(backgroundColor ?? palette.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(borderColor ?? palette.outline, lineWidth: 1)
            )
    }
}

/// Compact V2 status pill badge.
public struct YabaV2BadgePill: View {
    private let text: String
    private let foreground: Color
    private let background: Color
    private let border: Color?

    public init(
        text: String,
        foreground: Color,
        background: Color,
        border: Color? = nil
    ) {
        self.text = text
        self.foreground = foreground
        self.background = background
        self.border = border
    }

    public var body: some View {
        Text(text)
            .font(YabaTypography.labelSmallExtraBold)
            .foregroundColor(foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(background))
            .overlay(
                Capsule().stroke(border ?? foreground.opacity(0.25), lineWidth: 1)
            )
    }
}

/// Strict LTR Iraqi license plate badge matching Android V2.
public struct YabaV2PlateBadge: View {
    @Environment(\.yabaPalette) private var palette
    private let plate: String

    public init(plate: String) {
        self.plate = plate
    }

    public var body: some View {
        Text(plate)
            .font(YabaTypography.labelMediumExtraBold)
            .yabaTabularNumerals()
            .foregroundColor(palette.onSurface)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(palette.surfaceVariant)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(palette.outline, lineWidth: 1)
            )
            .environment(\.layoutDirection, .leftToRight)
    }
}
