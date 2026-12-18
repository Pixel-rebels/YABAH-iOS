import SwiftUI

/// Primary CTA button matching Android `YabahPrimaryButton` (`YabahUiKit.kt`) and `YabaTurquoiseButton`
/// (`YabaThemeTokens.kt`): `54dp` height, `16dp` corner radius, spring press-scale (`0.975`), and trailing badge.
public struct YabaPrimaryButton: View {
    @Environment(\.yabaPalette) private var palette

    private let title: String
    private let trailingText: String?
    private let isLoading: Bool
    private let isEnabled: Bool
    private let backgroundColor: Color?
    private let height: CGFloat
    private let action: () -> Void

    public init(
        _ title: String,
        trailingText: String? = nil,
        isLoading: Bool = false,
        isEnabled: Bool = true,
        backgroundColor: Color? = nil,
        height: CGFloat = YabaMetrics.Height.primaryButton,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.trailingText = trailingText
        self.isLoading = isLoading
        self.isEnabled = isEnabled
        self.backgroundColor = backgroundColor
        self.height = height
        self.action = action
    }

    public var body: some View {
        let activeColor = backgroundColor ?? palette.primary
        let interactive = isEnabled && !isLoading

        Button(action: action) {
            HStack(spacing: YabaMetrics.Spacing.sm) {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(YabaColors.pureWhite)
                } else {
                    Text(title)
                        .font(YabaTypography.titleSmall)
                        .fontWeight(.heavy)
                        .lineLimit(1)

                    if let trailingText, !trailingText.isEmpty {
                        Spacer(minLength: YabaMetrics.Spacing.sm)
                        Text(trailingText)
                            .font(YabaTypography.titleSmall)
                            .fontWeight(.heavy)
                            .yabaTabularNumerals()
                            .lineLimit(1)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                RoundedRectangle(cornerRadius: YabaMetrics.Radius.plate, style: .continuous)
                                    .fill(YabaColors.pureWhite.opacity(0.16))
                            )
                    }
                }
            }
            .foregroundColor(YabaColors.pureWhite.opacity(interactive ? 1.0 : 0.85))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .padding(.horizontal, YabaMetrics.Spacing.sheetHorizontal)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.button, style: .continuous)
                    .fill(interactive ? activeColor : activeColor.opacity(0.42))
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
            .scaleEffect(configuration.isPressed && enabled ? 0.975 : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
