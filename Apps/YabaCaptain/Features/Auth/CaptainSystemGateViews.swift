import SwiftUI
import YabaCore

struct CaptainSplashScreen: View {
    @Environment(\.yabaLanguage) private var language
    @Environment(\.colorScheme) private var colorScheme
    @State private var glideProgress: CGFloat = 0

    var body: some View {
        let isDark = (colorScheme == .dark)
        ZStack {
            LinearGradient(
                colors: [CaptainColors.bgDeep, CaptainColors.surface, CaptainColors.bgDeep],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            // Single subtle overhead radial glow (zero decorative background patterns)
            GeometryReader { geo in
                RadialGradient(
                    colors: [
                        (isDark ? Color(hex: 0xF2E6D0) : Color(hex: 0xB88A4B)).opacity(isDark ? 0.14 : 0.16),
                        Color.clear
                    ],
                    center: .center,
                    startRadius: 4,
                    endRadius: 220
                )
                .frame(width: 360, height: 360)
                .position(x: geo.size.width * 0.5, y: geo.size.height * 0.42)
            }
            .ignoresSafeArea()

            VStack(spacing: 22) {
                Spacer(minLength: 40)

                // Sculpted Frosted Glass Captain Emblem Card matching official Dark/Cream & Daylight/Charcoal logo
                VStack(spacing: 12) {
                    YabaBrandWordmark(
                        lightOnDark: isDark,
                        isEnglish: language == .english,
                        width: 196,
                        height: 96,
                        customColor: CaptainColors.brandWordmarkTint
                    )

                    HStack(spacing: 8) {
                        Circle()
                            .fill(CaptainColors.greenBright)
                            .frame(width: 6, height: 6)
                        Text(language.tr("كابتن يابه • TACTICAL COCKPIT", "YABA CAPTAIN • TACTICAL COCKPIT", "شۆفێری یابە • TACTICAL COCKPIT"))
                            .font(YabaTypography.labelSmallExtraBold)
                            .foregroundColor(CaptainColors.textSecondary)
                    }
                }
                .padding(.horizontal, 30)
                .padding(.vertical, 26)
                .background(
                    ZStack {
                        RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.regularMaterial)
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .fill(CaptainColors.surface.opacity(isDark ? 0.84 : 0.88))
                    }
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 28, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [CaptainColors.glassTopHighlight, CaptainColors.cardBorder],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                )
                .shadow(color: Color.black.opacity(isDark ? 0.45 : 0.08), radius: 26, y: 10)

                VStack(spacing: 6) {
                    Text(language.tr("كابتن يابه", "YABA Captain", "شۆفێری یابە"))
                        .font(YabaTypography.headlineMediumExtraBold)
                        .foregroundColor(CaptainColors.textPrimary)
                    Text(language.tr("شريك القيادة الذكي • صفر عمولة رحلات", "Smart Captain Cockpit • Zero Ride Commission", "شۆفێری زیرەک • بێ عمولە"))
                        .font(YabaTypography.bodyMedium)
                        .foregroundColor(CaptainColors.textMuted)
                }

                Spacer()

                // Sleek tactile glide progress bar
                GeometryReader { _ in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(CaptainColors.cardBorder)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [CaptainColors.greenOnline, CaptainColors.cream],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: 64)
                            .offset(x: glideProgress * 80)
                    }
                }
                .frame(width: 144, height: 4)
                .padding(.bottom, 46)
            }
            .padding(.horizontal, 24)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
                glideProgress = 1.0
            }
        }
    }
}

struct CaptainGateActionScreen: View {
    @Environment(\.yabaLanguage) private var language
    @Environment(\.colorScheme) private var colorScheme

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
        let isDark = (colorScheme == .dark)
        ZStack {
            CaptainColors.bgDeep.ignoresSafeArea()

            VStack(spacing: 20) {
                Spacer()

                ZStack {
                    Circle()
                        .fill(iconColor.opacity(0.14))
                        .frame(width: 92, height: 92)
                    Circle()
                        .stroke(iconColor.opacity(0.32), lineWidth: 1)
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
                    CaptainDarkCard(background: CaptainColors.surface, borderColor: CaptainColors.cardBorder, cornerRadius: 16, padding: 14) {
                        Text(detail)
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(CaptainColors.amberGold)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                    }
                }

                Spacer()

                VStack(spacing: 10) {
                    if let primaryTitle, let primaryAction {
                        Button(action: primaryAction) {
                            Text(primaryTitle)
                                .font(YabaTypography.titleMediumExtraBold)
                                .foregroundColor(CaptainColors.creamDarkInk)
                                .frame(maxWidth: .infinity)
                                .frame(height: 54)
                                .background(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .fill(CaptainColors.cream)
                                )
                                .shadow(color: Color.black.opacity(isDark ? 0.35 : 0.14), radius: 14, y: 6)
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
                                        .fill(CaptainColors.redBg.opacity(0.6))
                                )
                                .overlay(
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
