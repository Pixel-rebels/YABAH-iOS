import SwiftUI
import UIKit
import YabaCore

enum PassengerDestinationRoute: String, Identifiable {
    case homeMap
    case familyTracking
    case tripsAndPlaces
    case wallet
    case promos
    case vipHub
    case medals
    case savedPlaces
    case notifications
    case support
    case profile

    var id: String { rawValue }
}

/// 1:1 SwiftUI parity with `YabaNavigationDrawerContent` (`YabaNavigationDrawer.kt` vc23)
/// styled in `#03 Baghdad Green on Sand Beige` (`#0F4D3F -> #072B23`, Cream canvas `#FAF8F4`).
struct YabaNavigationDrawerView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language

    let session: UserSession?
    let completedTripsCount: Int
    let savedPlacesCount: Int
    let followedTripsCount: Int
    let unreadNotificationsCount: Int
    let activeCityLabel: String?
    var avatarUrl: String? = nil
    var uiFeatures: MobileUiFeaturesConfig = MobileUiFeaturesConfig()
    var vipEnabled: Bool = true
    let onSelectRoute: (PassengerDestinationRoute) -> Void
    let onSignOut: () -> Void

    var body: some View {
        let isRTL = language.isRTL
        let rawName = session?.fullName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let displayName = rawName.isEmpty
            ? language.tr("مستخدم يابة", "YABA Passenger")
            : rawName
        let rawPhone = session?.phoneE164 ?? ""
        let displayPhone = rawPhone.isEmpty
            ? language.tr("حساب يابة الرسمي", "Official YABA Account")
            : rawPhone
        let initials = Self.makeInitials(displayName, isRTL: isRTL)

        VStack(spacing: 0) {
            // Official #0F4D3F -> #072B23 Baghdad Green Brand Header
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    YabaBrandWordmark(
                        lightOnDark: true,
                        isEnglish: language == .english,
                        width: 74,
                        height: 30
                    )

                    Spacer()

                    if session?.isPhoneVerified == true {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.seal.fill")
                                .font(.system(size: 12, weight: .bold))
                            Text(language.tr("موثّق", "Verified"))
                                .font(YabaTypography.labelSmallBold)
                        }
                        .foregroundColor(YabaColors.sandBeigeLight)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(YabaColors.sandBeige.opacity(0.22)))
                        .overlay(Capsule().stroke(YabaColors.sandBeige.opacity(0.55), lineWidth: 1))
                    }
                }

                HStack(spacing: 12) {
                    Group {
                        if let avatarUrl, let url = URL(string: avatarUrl) {
                            AsyncImage(url: url) { phase in
                                switch phase {
                                case .success(let img):
                                    img.resizable().scaledToFill()
                                default:
                                    Circle()
                                        .fill(YabaColors.sandBeige)
                                        .overlay(
                                            Text(initials)
                                                .font(YabaTypography.titleMediumExtraBold)
                                                .foregroundColor(YabaColors.baghdadGreenDeep)
                                        )
                                }
                            }
                        } else {
                            Circle()
                                .fill(YabaColors.sandBeige)
                                .overlay(
                                    Text(initials)
                                        .font(YabaTypography.titleMediumExtraBold)
                                        .foregroundColor(YabaColors.baghdadGreenDeep)
                                )
                        }
                    }
                    .frame(width: YabaMetrics.Size.avatarRing, height: YabaMetrics.Size.avatarRing)
                    .clipShape(Circle())
                    .overlay(Circle().stroke(YabaColors.sandBeigeLight, lineWidth: 2))

                    VStack(alignment: .leading, spacing: 2) {
                        Text(displayName)
                            .font(YabaTypography.titleMediumExtraBold)
                            .foregroundColor(YabaColors.pureWhite)
                            .lineLimit(1)

                        Text(displayPhone)
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(YabaColors.sandBeigeLight.opacity(0.9))
                            .environment(\.layoutDirection, .leftToRight)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)
                }

                //Activity Summary Strip (Labels above counts matching `YabaNavigationDrawer.kt:238-280`)
                HStack(spacing: 0) {
                    VStack(alignment: .center, spacing: 2) {
                        Text(language.tr("الرحلات المكتملة", "Completed trips"))
                            .font(YabaTypography.labelSmall)
                            .foregroundColor(YabaColors.sandBeigeLight.opacity(0.92))
                            .lineLimit(1)
                        Text("\(completedTripsCount)")
                            .font(YabaTypography.titleMediumExtraBold)
                            .yabaTabularNumerals()
                            .foregroundColor(YabaColors.pureWhite)
                    }
                    .frame(maxWidth: .infinity)

                    Rectangle()
                        .fill(YabaColors.sandBeige.opacity(0.32))
                        .frame(width: 1, height: 28)

                    VStack(alignment: .center, spacing: 2) {
                        Text(language.tr("الأماكن المحفوظة", "Saved places"))
                            .font(YabaTypography.labelSmall)
                            .foregroundColor(YabaColors.sandBeigeLight.opacity(0.92))
                            .lineLimit(1)
                        Text("\(savedPlacesCount)")
                            .font(YabaTypography.titleMediumExtraBold)
                            .yabaTabularNumerals()
                            .foregroundColor(YabaColors.sandBeigeLight)
                    }
                    .frame(maxWidth: .infinity)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.tile, style: .continuous)
                        .fill(YabaColors.pureWhite.opacity(0.11))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: YabaMetrics.Radius.tile, style: .continuous)
                        .stroke(YabaColors.sandBeige.opacity(0.28), lineWidth: 1)
                )
            }
            .padding(.horizontal, 20)
            .padding(.top, 52)
            .padding(.bottom, 20)
            .background(
                LinearGradient(
                    colors: [YabaColors.baghdadGreen, YabaColors.baghdadGreenDeep],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            // 6 Exact vc23 Navigation Menu Items
            ScrollView {
                VStack(spacing: 4) {
                    drawerItem(
                        icon: "map.fill",
                        label: language.tr("الخريطة الرئيسية", "Main Map"),
                        isSelected: true
                    ) {
                        onSelectRoute(.homeMap)
                    }

                    drawerItem(
                        icon: "figure.2.and.child.holdinghands",
                        label: language.tr("متابعة رحلة عائلية", "Follow Family Trip"),
                        badgeCount: followedTripsCount
                    ) {
                        onSelectRoute(.familyTracking)
                    }

                    drawerItem(
                        icon: "clock.arrow.circlepath",
                        label: language.tr("رحلاتي والأماكن المحفوظة", "My Trips & Saved Places")
                    ) {
                        onSelectRoute(.tripsAndPlaces)
                    }

                    if uiFeatures.walletEnabled {
                        drawerItem(
                            icon: "wallet.pass.fill",
                            label: language.tr("المحفظة والرصيد", "Wallet & Balance")
                        ) {
                            onSelectRoute(.wallet)
                        }
                    }

                    if uiFeatures.offersEnabled {
                        drawerItem(
                            icon: "tag.fill",
                            label: language.tr("العروض وأكواد الخصم", "Promos & VIP Discounts")
                        ) {
                            onSelectRoute(.promos)
                        }
                    }

                    if uiFeatures.vipCenterEnabled {
                        drawerItem(
                            icon: "crown.fill",
                            label: language.tr("مركز VIP والأوسمة", "VIP Hub & Medals", "ناوەندی VIP و مەدالیاکان")
                        ) {
                            onSelectRoute(.vipHub)
                        }
                    }

                    drawerItem(
                        icon: "medal.fill",
                        label: language.tr("ميداليات وأوسمة يابه", "YABA Medals", "مەدالیاکانی یابە")
                    ) {
                        onSelectRoute(.medals)
                    }

                    if vipEnabled && uiFeatures.vipCenterEnabled {
                        drawerItem(
                            icon: "crown.fill",
                            label: language.tr("مركز VIP والأوسمة", "VIP Hub & Medals", "ناوەندی VIP و مەدالیاکان")
                        ) {
                            onSelectRoute(.vipHub)
                        }
                    }

                    drawerItem(
                        icon: "bell.fill",
                        label: language.tr("الإشعارات", "Notifications"),
                        badgeCount: unreadNotificationsCount
                    ) {
                        onSelectRoute(.notifications)
                    }

                    drawerItem(
                        icon: "headphones",
                        label: language.tr("الدعم والمساعدة", "Support & Help")
                    ) {
                        onSelectRoute(.support)
                    }

                    drawerItem(
                        icon: "person.fill",
                        label: language.tr("الملف الشخصي والإعدادات", "Profile & Settings")
                    ) {
                        onSelectRoute(.profile)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 12)
            }

            Spacer(minLength: 0)

            if let activeCityLabel, !activeCityLabel.isEmpty {
                Text("\(language.tr("المدينة النشطة:", "Active city:")) \(activeCityLabel)")
                .font(YabaTypography.labelSmall)
                .foregroundColor(palette.onSurfaceVariant)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 4)
            }

            HStack {
                YabaThemeQuickPill()
                Spacer()
            }
            .padding(.horizontal, 18)
            .padding(.top, 4)

            Divider()
                .padding(.horizontal, 16)
                .padding(.vertical, 8)

            Button(action: onSignOut) {
                HStack(spacing: 12) {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(YabaColors.dangerRed)
                    Text(language.tr("تسجيل الخروج", "Sign out"))
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(YabaColors.dangerRed)
                    Spacer()
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.clear)
                )
            }
            .buttonStyle(.plain)
            .padding(.bottom, 22)
        }
        .frame(maxHeight: .infinity)
        .background(
            ZStack {
                Rectangle().fill(.regularMaterial)
                palette.background.opacity(palette.isDark ? 0.92 : 0.95)
            }
            .ignoresSafeArea()
        )
        .clipShape(DrawerEndRoundedShape(radius: 28, isRTL: isRTL))
        .shadow(color: Color.black.opacity(palette.isDark ? 0.45 : 0.14), radius: 22, x: isRTL ? -6 : 6, y: 0)
    }

    @ViewBuilder
    private func drawerItem(
        icon: String,
        label: String,
        badgeCount: Int = 0,
        isSelected: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? YabaColors.baghdadGreen : palette.surfaceVariant)
                    .frame(width: 36, height: 36)
                    .overlay(
                        Image(systemName: icon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(isSelected ? YabaColors.pureWhite : palette.accentText)
                    )

                Text(label)
                    .font(isSelected ? YabaTypography.titleSmallExtraBold : YabaTypography.titleSmallBold)
                    .foregroundColor(isSelected ? palette.accentText : palette.onSurface)
                    .lineLimit(1)

                Spacer()

                if badgeCount > 0 {
                    Text(badgeCount > 9 ? "9+" : "\(badgeCount)")
                        .font(YabaTypography.labelSmallExtraBold)
                        .yabaTabularNumerals()
                        .foregroundColor(YabaColors.pureWhite)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(YabaColors.dangerRed))
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.tile, style: .continuous)
                    .fill(isSelected ? palette.accentBg : Color.clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: YabaMetrics.Radius.tile, style: .continuous)
                    .stroke(isSelected ? YabaColors.baghdadGreen.opacity(0.25) : Color.clear, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private static func makeInitials(_ name: String, isRTL: Bool) -> String {
        let words = name.split(whereSeparator: { $0.isWhitespace }).prefix(2)
        let chars = words.compactMap { $0.first }.map(String.init).joined()
        return chars.isEmpty ? (isRTL ? "ي" : "Y") : chars
    }
}

private struct DrawerEndRoundedShape: Shape {
    let radius: CGFloat
    let isRTL: Bool

    func path(in rect: CGRect) -> Path {
        guard rect.width > 0, rect.height > 0 else { return Path() }
        let corners: UIRectCorner = isRTL ? [.topLeft, .bottomLeft] : [.topRight, .bottomRight]
        let bezier = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(bezier.cgPath)
    }
}
