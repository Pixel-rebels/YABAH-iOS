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

/// Shared Smart App Update Overlay wired to `POST /api/v1/app/update-check` & `app_update_policies`.
public struct YabaSmartUpdateOverlayView: View {
    @Environment(\.yabaLanguage) private var language
    @Environment(\.yabaPalette) private var palette
    @Environment(\.openURL) private var openURL

    public let policy: SmartUpdatePolicyState?
    @State private var dismissedOptionalVersion: Int = 0
    @State private var dismissedDeferred: Bool = false

    public init(policy: SmartUpdatePolicyState?) {
        self.policy = policy
    }

    public var body: some View {
        if let policy {
            switch policy.decision {
            case .noUpdate:
                EmptyView()

            case .requiredUpdate:
                ZStack {
                    Color.black.opacity(0.65).ignoresSafeArea()
                    VStack(spacing: 14) {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 44, weight: .bold))
                            .foregroundColor(palette.accentText)
                        Text(language.tr("تحديث إلزامي للتطبيق", "Required App Update"))
                            .font(YabaTypography.titleLargeExtraBold)
                            .foregroundColor(palette.onSurface)
                        let notes = (language == .english && !policy.releaseNotesEn.isEmpty) ? policy.releaseNotesEn : policy.releaseNotesAr
                        if !notes.isEmpty {
                            Text(notes)
                                .font(YabaTypography.bodySmall)
                                .foregroundColor(palette.onSurfaceVariant)
                                .multilineTextAlignment(.center)
                        }
                        if let raw = policy.storeUrl, let url = URL(string: raw) {
                            Button {
                                openURL(url)
                            } label: {
                                Text(language.tr("تحديث الآن", "Update Now"))
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .foregroundColor(.white)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 46)
                                    .background(RoundedRectangle(cornerRadius: 14).fill(YabaColors.baghdadGreen))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(22)
                    .background(RoundedRectangle(cornerRadius: 22).fill(palette.surface))
                    .overlay(RoundedRectangle(cornerRadius: 22).stroke(palette.outline, lineWidth: 1))
                    .padding(24)
                }

            case .deferredUpdate:
                if !dismissedDeferred {
                    let msg = policy.deferredBannerAr.isEmpty
                        ? language.tr("يتوفر تحديث إلزامي وسيُطلب بعد انتهاء رحلتك الحالية.", "A required update is ready and will apply after your active trip.")
                        : policy.deferredBannerAr
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.triangle.2.circlepath.circle.fill")
                            .foregroundColor(YabaColors.vipGoldBright)
                        Text(msg)
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(.white)
                            .lineLimit(2)
                        Spacer(minLength: 4)
                        Button {
                            dismissedDeferred = true
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 12).fill(YabaColors.baghdadGreenDeep.opacity(0.95)))
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                }

            case .optionalUpdate:
                if dismissedOptionalVersion != policy.latestVersionCode {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .foregroundColor(YabaColors.vipGoldBright)
                        Text(
                            language.tr(
                                "يتوفر تحديث جديد (\(policy.latestVersionName.isEmpty ? "v\(policy.latestVersionCode)" : policy.latestVersionName))",
                                "New update available (\(policy.latestVersionName.isEmpty ? "v\(policy.latestVersionCode)" : policy.latestVersionName))"
                            )
                        )
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(.white)
                        .lineLimit(1)
                        Spacer(minLength: 4)
                        if let raw = policy.storeUrl, let url = URL(string: raw) {
                            Button {
                                openURL(url)
                            } label: {
                                Text(language.tr("تحديث", "Update"))
                                    .font(YabaTypography.labelSmallExtraBold)
                                    .foregroundColor(YabaColors.baghdadGreenDeep)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(YabaColors.sandBeige))
                            }
                            .buttonStyle(.plain)
                        }
                        Button {
                            dismissedOptionalVersion = policy.latestVersionCode
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white.opacity(0.85))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 12).fill(YabaColors.baghdadGreen.opacity(0.96)))
                    .padding(.horizontal, 12)
                    .padding(.top, 6)
                }
            }
        }
    }
}
