import SwiftUI

public struct YabaBroadcastBannerView: View {
    @Environment(\.yabaLanguage) private var language

    public let banner: InAppBroadcastBanner?
    public let onAction: (String) -> Void
    public let onDismiss: () -> Void

    public init(
        banner: InAppBroadcastBanner?,
        onAction: @escaping (String) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.banner = banner
        self.onAction = onAction
        self.onDismiss = onDismiss
    }

    public var body: some View {
        if let banner, banner.enabled {
            let fallbackText = !banner.textAr.isEmpty ? banner.textAr : banner.message
            let text = (language == .english && !banner.textEn.isEmpty) ? banner.textEn : fallbackText
            let title = banner.title?.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty || (title?.isEmpty == false) {
                HStack(spacing: 8) {
                    Image(systemName: iconName(for: banner.level))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(accentColor(for: banner.level))

                    VStack(alignment: .leading, spacing: 2) {
                        if let title, !title.isEmpty {
                            Text(title)
                                .font(YabaTypography.labelMediumBold)
                                .foregroundColor(accentColor(for: banner.level))
                                .lineLimit(1)
                        }
                        if !text.isEmpty {
                            Text(text)
                                .font(YabaTypography.bodySmallBold)
                                .foregroundColor(.white)
                                .lineLimit(2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.white.opacity(0.85))
                            .padding(4)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(backgroundColor(for: banner.level))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(accentColor(for: banner.level).opacity(0.55), lineWidth: 1)
                )
                .contentShape(Rectangle())
                .onTapGesture {
                    if let route = banner.actionRoute?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !route.isEmpty {
                        onAction(route)
                    }
                }
            }
        }
    }

    private func iconName(for level: String) -> String {
        switch level.lowercased() {
        case "urgent", "warning": return "exclamationmark.triangle.fill"
        case "promo": return "tag.fill"
        default: return "megaphone.fill"
        }
    }

    private func backgroundColor(for level: String) -> Color {
        switch level.lowercased() {
        case "urgent": return Color(red: 0.60, green: 0.11, blue: 0.11).opacity(0.96)
        case "warning": return Color(red: 0.57, green: 0.25, blue: 0.05).opacity(0.96)
        case "promo": return YabaColors.baghdadGreen.opacity(0.96)
        default: return Color(red: 0.12, green: 0.23, blue: 0.37).opacity(0.96)
        }
    }

    private func accentColor(for level: String) -> Color {
        switch level.lowercased() {
        case "urgent": return Color(red: 0.99, green: 0.65, blue: 0.65)
        case "warning": return Color(red: 0.99, green: 0.83, blue: 0.30)
        case "promo": return YabaColors.historicGold
        default: return Color(red: 0.58, green: 0.77, blue: 0.99)
        }
    }
}
