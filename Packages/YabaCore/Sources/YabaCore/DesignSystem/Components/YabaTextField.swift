import SwiftUI

/// Styled RTL-aware input field matching Android `AuthFlowScreens.kt` and `PlanningSheet.kt`
/// (`InputSoft` / `navyCard` surface, `16dp` radius, optional `+964 🇮🇶` badge prefix, and turquoise focus border).
public struct YabaTextField: View {
    @Environment(\.yabaPalette) private var palette
    @FocusState private var isFocused: Bool

    private let title: String
    private let placeholder: String
    @Binding private var text: String
    private let keyboardType: UIKeyboardType
    private let textContentType: UITextContentType?
    private let systemImage: String?
    private let prefixBadge: String?
    private let cornerRadius: CGFloat
    private let errorMessage: String?

    public init(
        title: String,
        placeholder: String = "",
        text: Binding<String>,
        keyboardType: UIKeyboardType = .default,
        textContentType: UITextContentType? = nil,
        systemImage: String? = nil,
        prefixBadge: String? = nil,
        cornerRadius: CGFloat = YabaMetrics.Radius.button,
        errorMessage: String? = nil
    ) {
        self.title = title
        self.placeholder = placeholder
        self._text = text
        self.keyboardType = keyboardType
        self.textContentType = textContentType
        self.systemImage = systemImage
        self.prefixBadge = prefixBadge
        self.cornerRadius = cornerRadius
        self.errorMessage = errorMessage
    }

    public var body: some View {
        let hasError = errorMessage?.isEmpty == false
        let borderColor: Color = {
            if hasError { return palette.error }
            if isFocused { return palette.primary }
            return palette.outline
        }()

        VStack(alignment: .leading, spacing: 6) {
            if !title.isEmpty {
                Text(title)
                    .font(YabaTypography.labelMedium)
                    .foregroundColor(isFocused ? palette.accentText : palette.onSurfaceVariant)
            }

            HStack(spacing: 10) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .foregroundColor(palette.primary)
                        .font(.system(size: 16, weight: .semibold))
                }

                if let prefixBadge, !prefixBadge.isEmpty {
                    Text(prefixBadge)
                        .font(YabaTypography.labelLarge)
                        .fontWeight(.heavy)
                        .foregroundColor(palette.accentText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: YabaMetrics.Radius.plate, style: .continuous)
                                .fill(palette.accentBg)
                        )
                        .yabaTabularNumerals()
                }

                TextField(placeholder, text: $text)
                    .font(YabaTypography.bodyLarge)
                    .foregroundColor(palette.onSurface)
                    .keyboardType(keyboardType)
                    .textContentType(textContentType)
                    .focused($isFocused)
                    .yabaTabularNumerals()
            }
            .padding(.horizontal, 14)
            .frame(height: YabaMetrics.Height.textField)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(palette.surfaceVariant)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(borderColor, lineWidth: isFocused || hasError ? 1.5 : 1)
            )

            if let errorMessage, !errorMessage.isEmpty {
                Text(errorMessage)
                    .font(YabaTypography.bodySmall)
                    .fontWeight(.bold)
                    .foregroundColor(palette.error)
            }
        }
    }
}
