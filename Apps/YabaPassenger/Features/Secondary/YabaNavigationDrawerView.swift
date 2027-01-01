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

/// 1:1 SwiftUI parity with `PassengerSideDrawerV2.kt` (`Yaba-Passenger` Android V2).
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
    var vipLevel: Int = 1
    var vipSpinsCount: Int = 0
    var referralsEnabled: Bool = true
    var onlinePaymentGatewaysEnabled: Bool = false
    var onCloseDrawer: (() -> Void)? = nil
    let onSelectRoute: (PassengerDestinationRoute) -> Void
    let onSignOut: () -> Void

    var body: some View {
        let isRTL = language.isRTL
        let rawName = session?.fullName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let displayName = rawName.isEmpty
            ? language.tr("مستخدم يابة", "YABA Passenger", "سەرنشینی یابە")
            : rawName
        let rawPhone = session?.phoneE164 ?? ""
        let displayPhone = rawPhone.isEmpty
            ? language.tr("حساب يابة الرسمي", "Official YABA Account", "هەژماری فەرمی یابە")
            : rawPhone
        let initials = Self.makeInitials(displayName, isRTL: isRTL)
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.3.22"

        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // 1. V2 Header: Theme Toggle Pill, Title, Circular Close Button
                    HStack(spacing: 8) {
                        YabaThemeQuickPill()

                        Spacer(minLength: 4)

                        Text(language.tr("القائمة الجانبية", "Passenger Menu", "لیستی سەرنشین"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(palette.onSurface)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        YabaV2CloseButton {
                            if let onCloseDrawer {
                                onCloseDrawer()
                            } else {
                                onSelectRoute(.homeMap)
                            }
                        }
                    }

                    // 2. V2 Elevated Profile Card: Gold-ring Avatar, Name, LTR Phone, Edit Pencil, Divider, Rank + Gold VIP Pill
                    YabaV2Card(
                        cornerRadius: 20,
                        padding: 14,
                        backgroundColor: palette.surfaceElevated,
                        borderColor: palette.outline
                    ) {
                        VStack(spacing: 12) {
                            HStack(spacing: 10) {
                                Group {
                                    if let avatarUrl, let url = URL(string: avatarUrl) {
                                        AsyncImage(url: url) { phase in
                                            switch phase {
                                            case .success(let img):
                                                img.resizable().scaledToFill()
                                            default:
                                                Circle()
                                                    .fill(palette.primary)
                                                    .overlay(
                                                        Text(initials)
                                                            .font(YabaTypography.titleMediumExtraBold)
                                                            .foregroundColor(palette.onPrimary)
                                                    )
                                            }
                                        }
                                    } else {
                                        Circle()
                                            .fill(palette.primary)
                                            .overlay(
                                                Text(initials)
                                                    .font(YabaTypography.titleMediumExtraBold)
                                                    .foregroundColor(palette.onPrimary)
                                            )
                                    }
                                }
                                .frame(width: 48, height: 48)
                                .clipShape(Circle())
                                .overlay(Circle().stroke(YabaColors.vipGoldBright, lineWidth: 2))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(displayName)
                                        .font(YabaTypography.titleMediumExtraBold)
                                        .foregroundColor(palette.onSurface)
                                        .lineLimit(1)

                                    Text(displayPhone)
                                        .font(YabaTypography.labelSmall)
                                        .foregroundColor(palette.onSurfaceVariant)
                                        .yabaTabularNumerals()
                                        .environment(\.layoutDirection, .leftToRight)
                                        .lineLimit(1)
                                }

                                Spacer(minLength: 4)

                                Button {
                                    onSelectRoute(.profile)
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 15, weight: .bold))
                                        .foregroundColor(palette.accentText)
                                        .frame(width: 36, height: 36)
                                        .background(Circle().fill(palette.surface))
                                        .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }

                            Rectangle()
                                .fill(palette.outline)
                                .frame(height: 1)

                            HStack {
                                Text(
                                    language.tr(
                                        "راكب يابة • \(completedTripsCount) رحلة",
                                        "YABA Rider • \(completedTripsCount) trips",
                                        "سەرنشینی یابە • \(completedTripsCount) گەشت"
                                    )
                                )
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(palette.onSurfaceVariant)
                                .yabaTabularNumerals()

                                Spacer()

                                YabaV2BadgePill(
                                    text: "VIP \(max(1, vipLevel))",
                                    foreground: palette.isDark ? YabaColors.vipGoldBright : YabaColors.historicGold,
                                    background: palette.isDark ? YabaColors.darkWarnBg : YabaColors.lightWarnBg,
                                    border: (palette.isDark ? YabaColors.vipGoldBright : YabaColors.historicGold).opacity(0.35)
                                )
                            }
                        }
                    }

                    // 3. Unified Menu List Card (ONE elevated rounded card, clean 5pt spacing, ZERO dividers)
                    YabaV2Card(
                        cornerRadius: 20,
                        padding: 8,
                        backgroundColor: palette.surfaceElevated,
                        borderColor: palette.outline
                    ) {
                        VStack(spacing: 5) {
                            v2MenuItem(
                                icon: "map.fill",
                                label: language.tr("الخريطة الرئيسية", "Main Map", "نەخشەی سەرەکی"),
                                selected: true
                            ) {
                                onSelectRoute(.homeMap)
                            }

                            if vipEnabled && uiFeatures.vipCenterEnabled {
                                v2MenuItem(
                                    icon: "crown.fill",
                                    label: language.tr("VIP وعجلة الحظ", "VIP & Lucky Wheel", "VIP و چەرخی بەخت"),
                                    badgeText: language.tr("\(vipSpinsCount) لفة", "\(vipSpinsCount) Spins", "\(vipSpinsCount) خول"),
                                    iconTint: palette.isDark ? YabaColors.vipGoldBright : YabaColors.historicGold
                                ) {
                                    onSelectRoute(.vipHub)
                                }
                            }

                            if uiFeatures.walletEnabled {
                                v2MenuItem(
                                    icon: "wallet.pass.fill",
                                    label: language.tr("محفظة يابة", "YABA Wallet", "جزدان یابە"),
                                    badgeText: !onlinePaymentGatewaysEnabled
                                        ? language.tr("قريباً", "Soon", "بەم زووانە")
                                        : nil
                                ) {
                                    onSelectRoute(.wallet)
                                }
                            }

                            v2MenuItem(
                                icon: "medal.fill",
                                label: language.tr("ميداليات وأوسمة يابة", "YABA Medals", "مەدالیاکانی یابە")
                            ) {
                                onSelectRoute(.medals)
                            }

                            v2MenuItem(
                                icon: "clock.arrow.circlepath",
                                label: language.tr("رحلاتي والأماكن المحفوظة", "My Trips & Saved Places", "گەشتەکانم و شوێنەکان")
                            ) {
                                onSelectRoute(.tripsAndPlaces)
                            }

                            v2MenuItem(
                                icon: "figure.2.and.child.holdinghands",
                                label: language.tr("متابعة رحلة عائلية", "Follow Family Trip", "گەشتی خێزانی"),
                                badgeText: followedTripsCount > 0 ? "\(followedTripsCount)" : nil
                            ) {
                                onSelectRoute(.familyTracking)
                            }

                            if uiFeatures.offersEnabled {
                                v2MenuItem(
                                    icon: "tag.fill",
                                    label: language.tr("العروض وأكواد الخصم", "Offers & Promos", "داشکاندنەکان")
                                ) {
                                    onSelectRoute(.promos)
                                }
                            }

                            v2MenuItem(
                                icon: "bell.fill",
                                label: language.tr("الإشعارات", "Notifications", "ئاگادارکردنەوەکان"),
                                badgeText: unreadNotificationsCount > 0 ? (unreadNotificationsCount > 9 ? "9+" : "\(unreadNotificationsCount)") : nil,
                                badgeIsDanger: unreadNotificationsCount > 0
                            ) {
                                onSelectRoute(.notifications)
                            }

                            v2MenuItem(
                                icon: "headphones",
                                label: language.tr("الدعم والمساعدة", "Support & Help", "پشتگیری و یارمەتی")
                            ) {
                                onSelectRoute(.support)
                            }

                            v2MenuItem(
                                icon: "gearshape.fill",
                                label: language.tr("الملف الشخصي والإعدادات", "Profile & Settings", "پرۆفایل و ڕێکخستنەکان")
                            ) {
                                onSelectRoute(.profile)
                            }
                        }
                    }

                    if let activeCityLabel, !activeCityLabel.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "location.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(palette.accentText)
                            Text("\(language.tr("المدينة النشطة:", "Active city:", "شاری چالاک:")) \(activeCityLabel)")
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(palette.onSurfaceVariant)
                            Spacer()
                        }
                        .padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 54)
                .padding(.bottom, 16)
            }

            Rectangle()
                .fill(palette.outline)
                .frame(height: 1)

            // 4. Footer: Sign Out + Version
            HStack {
                Button(action: onSignOut) {
                    HStack(spacing: 6) {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .font(.system(size: 15, weight: .bold))
                        Text(language.tr("تسجيل الخروج", "Sign Out", "چوونەدەرەوە"))
                            .font(YabaTypography.labelLargeBold)
                    }
                    .foregroundColor(YabaColors.dangerRed)
                    .padding(.vertical, 10)
                }
                .buttonStyle(.plain)

                Spacer()

                Text("v\(appVersion)")
                    .font(YabaTypography.labelSmall)
                    .foregroundColor(palette.onSurfaceVariant)
                    .yabaTabularNumerals()
                    .environment(\.layoutDirection, .leftToRight)
            }
            .padding(.horizontal, 18)
            .padding(.top, 6)
            .padding(.bottom, 22)
        }
        .frame(maxHeight: .infinity)
        .background(palette.surface.ignoresSafeArea())
        .clipShape(DrawerEndRoundedShape(radius: 28, isRTL: isRTL))
        .shadow(color: Color.black.opacity(palette.isDark ? 0.45 : 0.14), radius: 22, x: isRTL ? -6 : 6, y: 0)
    }

    @ViewBuilder
    private func v2MenuItem(
        icon: String,
        label: String,
        selected: Bool = false,
        badgeText: String? = nil,
        badgeIsDanger: Bool = false,
        iconTint: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        let fg = selected ? (palette.isDark ? palette.onSurface : palette.primary) : palette.onSurface
        let resolvedIconTint = iconTint ?? (selected ? (palette.isDark ? palette.primary : palette.primary) : palette.onSurfaceVariant)

        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(resolvedIconTint)
                    .frame(width: 22)

                Text(label)
                    .font(selected ? YabaTypography.titleSmallExtraBold : YabaTypography.titleSmallBold)
                    .foregroundColor(fg)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if let badgeText, !badgeText.isEmpty {
                    Text(badgeText)
                        .font(YabaTypography.labelSmallExtraBold)
                        .yabaTabularNumerals()
                        .foregroundColor(
                            badgeIsDanger
                                ? YabaColors.pureWhite
                                : (palette.isDark ? YabaColors.vipGoldBright : YabaColors.historicGold)
                        )
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(
                                badgeIsDanger
                                    ? YabaColors.dangerRed
                                    : (palette.isDark ? YabaColors.darkWarnBg : YabaColors.lightWarnBg)
                            )
                        )
                        .environment(\.layoutDirection, .leftToRight)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? palette.accentBg : Color.clear)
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
