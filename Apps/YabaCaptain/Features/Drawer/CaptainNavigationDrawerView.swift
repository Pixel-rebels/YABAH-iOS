import SwiftUI
import YabaCore

/// 1:1 SwiftUI parity with `CaptainSideDrawerV2.kt` (`Yaba-Captain` Android V2).
struct CaptainNavigationDrawerView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    @State private var showSignOutConfirm = false

    private struct DrawerItem: Identifiable {
        let destination: CaptainHubDestination
        let titleAr: String
        let titleEn: String
        let titleKu: String
        let icon: String
        var id: String { destination.rawValue }
    }

    private var items: [DrawerItem] {
        [
            DrawerItem(
                destination: .homeRadar,
                titleAr: "رادار القيادة المباشر",
                titleEn: "Live Captain Radar",
                titleKu: "ڕاداری ڕاستەوخۆ",
                icon: "dot.radiowaves.left.and.right"
            ),
            DrawerItem(
                destination: .earnings,
                titleAr: store.uiFeatures.walletEnabled ? "الأرباح والمحفظة" : "الأرباح والإحصائيات",
                titleEn: store.uiFeatures.walletEnabled ? "Earnings & Wallet" : "Earnings & Stats",
                titleKu: store.uiFeatures.walletEnabled ? "قازانج و جزدان" : "قازانج و ئامار",
                icon: store.uiFeatures.walletEnabled ? "wallet.pass.fill" : "chart.bar.fill"
            ),
            DrawerItem(
                destination: .tripHistory,
                titleAr: "سجل الرحلات",
                titleEn: "Trip History",
                titleKu: "مێژووی گەشتەکان",
                icon: "clock.arrow.circlepath"
            ),
            DrawerItem(
                destination: .portalAndDocs,
                titleAr: "بوابة الكابتن والوثائق",
                titleEn: "Captain Portal & Docs",
                titleKu: "پۆرتاڵی کاپتن و بەڵگەنامە",
                icon: "doc.text.fill"
            ),
            DrawerItem(
                destination: .subscriptions,
                titleAr: "الاشتراك الشهري",
                titleEn: "Monthly Subscription",
                titleKu: "بەشداربوونی مانگانە",
                icon: "creditcard.fill"
            ),
            DrawerItem(
                destination: .challengesAndDemand,
                titleAr: "التحديات ومناطق الطلب",
                titleEn: "Challenges & Demand Zones",
                titleKu: "تەحەدا و ناوچە گەرمەکان",
                icon: "chart.line.uptrend.xyaxis"
            ),
            DrawerItem(
                destination: .medals,
                titleAr: "ميداليات وأوسمة يابة",
                titleEn: "YABA Medals",
                titleKu: "مەدالیاکانی یابە",
                icon: "medal.fill"
            ),
            DrawerItem(
                destination: .profileAndSettings,
                titleAr: "ملفي والإعدادات",
                titleEn: "Profile & Settings",
                titleKu: "پرۆفایل و ڕێکخستنەکان",
                icon: "gearshape.fill"
            )
        ]
    }

    var body: some View {
        let captainName = store.profileStatus?.fullName
            ?? (store.currentSession?.fullName.isEmpty == false ? store.currentSession?.fullName : nil)
            ?? language.tr("كابتن يابة", "YABA Captain", "کاپتنی یابە")
        let initials = Self.makeInitials(captainName, isRTL: language.isRTL)
        let vehicle = store.profileStatus?.activeVehicle
        let modelLine: String = {
            guard let v = vehicle else {
                return language.tr("لم تُسجّل مركبة بعد", "No vehicle registered yet", "هیچ ئۆتۆمبێلێک تۆمار نەکراوە")
            }
            let model = [v.make, v.model].filter { !$0.isEmpty }.joined(separator: " ")
            return model.isEmpty ? language.tr("مركبة معتمدة", "Verified Vehicle") : model
        }()
        let plateNumber = vehicle?.plateNumber.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let todayEarnings = store.financialSummary?.today.grossTripRevenueIqd ?? 0
        let ratingAvg = store.profileStatus?.ratingAvg ?? 0
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.3.19"

        VStack(spacing: 0) {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 14) {
                    // 1. V2 Header: Theme Toggle Pill, Title, Circular Close Button
                    HStack(spacing: 8) {
                        YabaThemeQuickPill()

                        Spacer(minLength: 4)

                        Text(language.tr("قائمة الكابتن", "Captain Menu", "لیستی کاپتن"))
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(palette.onSurface)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        YabaV2CloseButton {
                            withAnimation(DesignSystem.Motion.sheetSpring) {
                                store.isDrawerOpen = false
                            }
                        }
                    }

                    // 2. V2 Captain Profile Card (Gold-ring Avatar, Rating, LTR Plate, 0% Commission Badge)
                    YabaV2Card(
                        cornerRadius: 20,
                        padding: 14,
                        backgroundColor: palette.surfaceElevated,
                        borderColor: palette.outline
                    ) {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(palette.primary)
                                    .frame(width: 48, height: 48)
                                    .overlay(
                                        Text(initials)
                                            .font(YabaTypography.titleMediumExtraBold)
                                            .foregroundColor(YabaColors.pureWhite)
                                    )
                                    .overlay(Circle().stroke(YabaColors.vipGoldBright, lineWidth: 2))

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(captainName)
                                        .font(YabaTypography.titleMediumExtraBold)
                                        .foregroundColor(palette.onSurface)
                                        .lineLimit(1)

                                    HStack(spacing: 6) {
                                        Text(modelLine)
                                            .font(YabaTypography.labelSmall)
                                            .foregroundColor(palette.onSurfaceVariant)
                                            .lineLimit(1)

                                        if ratingAvg > 0 {
                                            Text(String(format: "★ %.1f", ratingAvg))
                                                .font(YabaTypography.labelSmallExtraBold)
                                                .foregroundColor(palette.isDark ? YabaColors.vipGoldBright : YabaColors.historicGold)
                                                .yabaTabularNumerals()
                                                .environment(\.layoutDirection, .leftToRight)
                                        }
                                    }
                                }

                                Spacer(minLength: 4)

                                Button {
                                    store.activeDestination = .profileAndSettings
                                    withAnimation(DesignSystem.Motion.sheetSpring) {
                                        store.isDrawerOpen = false
                                    }
                                } label: {
                                    Image(systemName: "pencil")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(palette.primary)
                                        .frame(width: 34, height: 34)
                                        .background(Circle().fill(palette.surface))
                                        .overlay(Circle().stroke(palette.outline, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }

                            HStack(spacing: 8) {
                                if !plateNumber.isEmpty {
                                    YabaV2PlateBadge(plate: plateNumber)
                                }

                                YabaV2BadgePill(
                                    text: language.tr("0% عمولة", "0% Commission", "0% کۆمیسیۆن"),
                                    foreground: palette.primary,
                                    background: palette.accentBg,
                                    border: palette.primary.opacity(0.30)
                                )

                                Spacer(minLength: 0)
                            }

                            Rectangle()
                                .fill(palette.outline)
                                .frame(height: 1)

                            HStack {
                                Text(language.tr("أرباح اليوم", "Today's earnings", "قازانجی ئەمڕۆ"))
                                    .font(YabaTypography.labelSmall)
                                    .foregroundColor(palette.onSurfaceVariant)
                                Spacer()
                                Text(BaghdadPeriodClock.formatIqd(todayEarnings, language: language))
                                    .font(YabaTypography.labelLargeExtraBold)
                                    .foregroundColor(palette.primary)
                                    .yabaTabularNumerals()
                            }
                        }
                    }

                    // 3. Unified V2 Menu Card (5pt spacing, ZERO dividers)
                    YabaV2Card(
                        cornerRadius: 20,
                        padding: 8,
                        backgroundColor: palette.surfaceElevated,
                        borderColor: palette.outline
                    ) {
                        VStack(spacing: 5) {
                            ForEach(items) { item in
                                let isSelected = store.activeDestination == item.destination
                                v2DrawerItem(
                                    icon: item.icon,
                                    label: language.tr(item.titleAr, item.titleEn, item.titleKu),
                                    selected: isSelected
                                ) {
                                    CaptainSoundManager.shared.playInteractiveTap()
                                    store.activeDestination = item.destination
                                    withAnimation(DesignSystem.Motion.sheetSpring) {
                                        store.isDrawerOpen = false
                                    }
                                }
                            }

                            if store.uiFeatures.vipCenterEnabled && store.phase4Bootstrap.vipEnabled {
                                v2DrawerItem(
                                    icon: "crown.fill",
                                    label: language.tr("VIP وعجلة الحظ", "VIP & Lucky Wheel", "VIP و چەرخی بەخت"),
                                    selected: false,
                                    iconTint: palette.isDark ? YabaColors.vipGoldBright : YabaColors.historicGold
                                ) {
                                    store.isDrawerOpen = false
                                    store.showVipHubSheet = true
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 16)
            }
            .task {
                await store.refreshMobileUiFeatures()
            }

            Rectangle()
                .fill(palette.outline)
                .frame(height: 1)

            // 4. Footer: Sign Out + Version
            HStack {
                Button {
                    showSignOutConfirm = true
                } label: {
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
        .background(palette.surface.ignoresSafeArea())
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(palette.outline)
                .frame(width: 1)
                .ignoresSafeArea()
        }
        .shadow(color: Color.black.opacity(0.32), radius: 22, y: 0)
        .alert(
            language.tr("تأكيد تسجيل الخروج", "Confirm sign out"),
            isPresented: $showSignOutConfirm
        ) {
            Button(language.tr("إلغاء", "Cancel"), role: .cancel) {}
            Button(language.tr("تسجيل الخروج", "Sign out"), role: .destructive) {
                Task { await store.signOut() }
            }
        } message: {
            Text(language.tr("هل أنت متأكد من رغبتك بتسجيل الخروج من حسابك؟", "Are you sure you want to sign out?"))
        }
    }

    @ViewBuilder
    private func v2DrawerItem(
        icon: String,
        label: String,
        selected: Bool,
        iconTint: Color? = nil,
        action: @escaping () -> Void
    ) -> some View {
        let fg = selected ? (palette.isDark ? palette.onSurface : palette.primary) : palette.onSurface
        let resolvedIconTint = iconTint ?? (selected ? palette.primary : palette.onSurfaceVariant)

        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(resolvedIconTint)
                    .frame(width: 22)

                Text(label)
                    .font(selected ? YabaTypography.titleSmallExtraBold : YabaTypography.titleSmallBold)
                    .foregroundColor(fg)
                    .lineLimit(1)

                Spacer(minLength: 0)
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
        return chars.isEmpty ? (isRTL ? "ك" : "C") : chars
    }
}
