import SwiftUI

/// Primary CTA button matching Figma `GlassButton`:
/// `54pt` height, `16pt` corner radius, spring press-scale (`0.97`), `1pt` top specular shine,
/// brand ambient drop shadow, and contrast-safe foreground across Light & Dark modes.
public struct YabaPrimaryButton: View {
    @Environment(\.yabaPalette) private var palette

    private let title: String
    private let trailingText: String?
    private let isLoading: Bool
    private let isEnabled: Bool
    private let backgroundColor: Color?
    private let foregroundOverride: Color?
    private let height: CGFloat
    private let action: () -> Void

    public init(
        _ title: String,
        trailingText: String? = nil,
        isLoading: Bool = false,
        isEnabled: Bool = true,
        backgroundColor: Color? = nil,
        foregroundColor: Color? = nil,
        height: CGFloat = YabaMetrics.Height.primaryButton,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.trailingText = trailingText
        self.isLoading = isLoading
        self.isEnabled = isEnabled
        self.backgroundColor = backgroundColor
        self.foregroundOverride = foregroundColor
        self.height = height
        self.action = action
    }

    public var body: some View {
        let activeColor = backgroundColor ?? (palette.isDark ? YabaColors.baghdadGreenBright : palette.primary)
        let resolvedFg = foregroundOverride ?? YabaColors.pureWhite
        let interactive = isEnabled && !isLoading

        Button {
            YabaHaptics.impact(.light)
            action()
        } label: {
            HStack(spacing: YabaMetrics.Spacing.sm) {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(resolvedFg)
                } else {
                    Text(title)
                        .font(YabaTypography.titleSmallExtraBold)
                        .lineLimit(1)

                    if let trailingText, !trailingText.isEmpty {
                        Spacer(minLength: YabaMetrics.Spacing.sm)
                        Text(trailingText)
                            .font(YabaTypography.titleSmallExtraBold)
                            .yabaTabularNumerals()
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: YabaMetrics.Radius.plate, style: .continuous)
                                    .fill(resolvedFg.opacity(0.16))
                            )
                    }
                }
            }
            .foregroundColor(resolvedFg.opacity(interactive ? 1.0 : 0.82))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .padding(.horizontal, YabaMetrics.Spacing.sheetHorizontal)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: interactive
                                ? [activeColor.opacity(0.95), activeColor]
                                : [activeColor.opacity(0.42), activeColor.opacity(0.38)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(interactive ? 0.28 : 0.10), Color.clear],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: interactive ? activeColor.opacity(palette.isDark ? 0.34 : 0.24) : Color.clear,
                radius: 16,
                x: 0,
                y: 7
            )
        }
        .buttonStyle(YabaBounceButtonStyle(enabled: interactive))
        .disabled(!interactive)
    }
}

private struct YabaBounceButtonStyle: ButtonStyle {
    let enabled: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && enabled ? 0.972 : 1.0)
            .animation(.spring(response: 0.24, dampingFraction: 0.72), value: configuration.isPressed)
    }
}
