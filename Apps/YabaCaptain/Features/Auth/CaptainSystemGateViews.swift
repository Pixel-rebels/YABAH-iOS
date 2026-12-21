import SwiftUI
import YabaCore

struct CaptainSplashScreen: View {
    @Environment(\.yabaLanguage) private var language

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [CaptainColors.bgDeep, CaptainColors.surface],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            VStack(spacing: 18) {
                ZStack {
                    Circle()
                        .fill(CaptainColors.cream.opacity(0.08))
                        .frame(width: 112, height: 112)
                    Circle()
                        .stroke(CaptainColors.cream.opacity(0.35), lineWidth: 1.5)
                        .frame(width: 112, height: 112)
                    Image(systemName: "steeringwheel")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundColor(CaptainColors.cream)
                }

                VStack(spacing: 6) {
                    Text(language.tr("كابتن يابه", "YABA Captain"))
                        .font(YabaTypography.headlineLarge)
                        .foregroundColor(CaptainColors.textPrimary)
                    Text(language.tr("شريك القيادة الذكي • بغداد والعراق", "Smart Captain Cockpit • Baghdad & Iraq"))
                        .font(YabaTypography.bodyMedium)
                        .foregroundColor(CaptainColors.cream)
                }

                ProgressView()
                    .tint(CaptainColors.cream)
                    .padding(.top, 12)
            }
        }
    }
}

struct CaptainGateActionScreen: View {
    @Environment(\.yabaLanguage) private var language

    let icon: String
    let iconColor: Color
    let title: String
    let message: String
    var detail: String? = nil
    var primaryTitle: String? = nil
    var primaryAction: (() -> Void)? = nil
    var secondaryTitle: String? = nil
    var secondaryAction: (() -> Void)? = nil

    var body: some View {
        ZStack {
            CaptainColors.bgDeep.ignoresSafeArea()

            VStack(spacing: 20) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(iconColor.opacity(0.14))
                        .frame(width: 92, height: 92)
                    Image(systemName: icon)
                        .font(.system(size: 38, weight: .bold))
                        .foregroundColor(iconColor)
                }

                Text(title)
                    .font(YabaTypography.headlineMedium)
                    .foregroundColor(CaptainColors.textPrimary)
                    .multilineTextAlignment(.center)

                Text(message)
                    .font(YabaTypography.bodyLarge)
                    .foregroundColor(CaptainColors.textMuted)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)

                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(CaptainColors.amberGold)
                        .multilineTextAlignment(.center)
                        .padding(14)
                        .frame(maxWidth: .infinity)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(CaptainColors.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(CaptainColors.cardBorder, lineWidth: 1)
                        )
                }

                Spacer()

                VStack(spacing: 10) {
                    if let primaryTitle, let primaryAction {
                        Button(action: primaryAction) {
                            Text(primaryTitle)
                                .font(YabaTypography.titleMediumExtraBold)
                                .foregroundColor(CaptainColors.creamDarkInk)
                                .frame(maxWidth: .infinity)
                                .frame(height: 52)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(CaptainColors.cream)
                                )
                        }
                    }

                    if let secondaryTitle, let secondaryAction {
                        Button(action: secondaryAction) {
                            Text(secondaryTitle)
                                .font(YabaTypography.labelLargeBold)
                                .foregroundColor(CaptainColors.redSoftInk)
                                .frame(maxWidth: .infinity)
                                .frame(height: 48)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(CaptainColors.redDanger.opacity(0.6), lineWidth: 1.2)
                                )
                        }
                    }
                }
            }
            .padding(24)
        }
    }
}
