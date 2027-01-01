import SwiftUI
import YabaCore

struct CaptainNavigationDrawerView: View {
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore

    @State private var showSignOutConfirm = false

    private struct DrawerItem: Identifiable {
        let destination: CaptainHubDestination
        let titleAr: String
        let titleEn: String
        let icon: String
        var id: String { destination.rawValue }
    }

    private var items: [DrawerItem] {
        [
            DrawerItem(destination: .homeRadar, titleAr: "رادار القيادة المباشر", titleEn: "Live Captain Radar", icon: "dot.radiowaves.left.and.right"),
            DrawerItem(
                destination: .earnings,
                titleAr: store.uiFeatures.walletEnabled ? "الأرباح والمحفظة" : "الأرباح والإحصائيات",
                titleEn: store.uiFeatures.walletEnabled ? "Earnings & Wallet" : "Earnings & Stats",
                icon: store.uiFeatures.walletEnabled ? "wallet.pass.fill" : "chart.bar.fill"
            ),
            DrawerItem(destination: .tripHistory, titleAr: "سجل الرحلات", titleEn: "Trip History", icon: "clock.arrow.circlepath"),
            DrawerItem(destination: .portalAndDocs, titleAr: "بوابة الكابتن والوثائق والاشتراك", titleEn: "Captain Portal, Docs & Plan", icon: "doc.text.fill"),
            DrawerItem(destination: .subscriptions, titleAr: "الاشتراك الشهري", titleEn: "Monthly Subscription", icon: "creditcard.fill"),
            DrawerItem(destination: .challengesAndDemand, titleAr: "التحديات ومناطق الطلب", titleEn: "Challenges & Demand Zones", icon: "chart.line.uptrend.xyaxis"),
            DrawerItem(destination: .medals, titleAr: "ميداليات وأوسمة يابه", titleEn: "YABA Medals", icon: "medal.fill"),
            DrawerItem(destination: .profileAndSettings, titleAr: "ملفي والإعدادات", titleEn: "Profile & Settings", icon: "gearshape.fill")
        ]
    }

    var body: some View {
        let captainName = store.profileStatus?.fullName
            ?? (store.currentSession?.fullName.isEmpty == false ? store.currentSession?.fullName : nil)
            ?? language.tr("كابتن يابة", "YABA Captain")
        let vehicle = store.profileStatus?.activeVehicle
        let vehicleSummary: String = {
            guard let v = vehicle else {
                return language.tr("بانتظار اعتماد المركبة", "Vehicle pending approval")
            }
            let model = [v.make, v.model].filter { !$0.isEmpty }.joined(separator: " ")
            let plate = v.plateNumber
            if !model.isEmpty && !plate.isEmpty { return "\(model) • \(plate)" }
            return model.isEmpty ? plate : model
        }()
        let todayEarnings = store.financialSummary?.today.grossTripRevenueIqd ?? 0

        VStack(alignment: .leading, spacing: 14) {
            // Captain Hero Card (Screen 08)
            VStack(alignment: .leading, spacing: 8) {
                Text(captainName)
                    .font(YabaTypography.headlineSmall)
                    .foregroundColor(CaptainColors.textPrimary)
                    .lineLimit(1)

                Text(vehicleSummary)
                    .font(YabaTypography.bodyMedium)
                    .foregroundColor(CaptainColors.textMuted)
                    .lineLimit(1)

                HStack {
                    Text(
                        language.tr(
                            "أرباح اليوم: \(BaghdadPeriodClock.formatIqd(todayEarnings, language: language))",
                            "Today's earnings: \(BaghdadPeriodClock.formatIqd(todayEarnings, language: language))"
                        )
                    )
                    .font(YabaTypography.labelLargeBold)
                    .foregroundColor(CaptainColors.greenBright)
                    .yabaTabularNumerals()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(CaptainColors.greenTintBg))
                .overlay(Capsule().stroke(CaptainColors.greenBorder, lineWidth: 1))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(CaptainColors.surface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(CaptainColors.cardBorder, lineWidth: 1)
            )

            ScrollView(showsIndicators: false) {
                VStack(spacing: 8) {
                    ForEach(items) { item in
                        let isSelected = store.activeDestination == item.destination
                        Button {
                            CaptainSoundManager.shared.playInteractiveTap()
                            store.activeDestination = item.destination
                            withAnimation(DesignSystem.Motion.sheetSpring) {
                                store.isDrawerOpen = false
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: item.icon)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(isSelected ? CaptainColors.creamDarkInk : CaptainColors.cream)
                                    .frame(width: 24)

                                Text(language.tr(item.titleAr, item.titleEn))
                                    .font(YabaTypography.titleSmallBold)
                                    .foregroundColor(isSelected ? CaptainColors.creamDarkInk : CaptainColors.textPrimary)
                                    .multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 13)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(isSelected ? CaptainColors.cream : CaptainColors.surfaceElevated)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(isSelected ? CaptainColors.cream : CaptainColors.cardBorder, lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Spacer(minLength: 8)

            HStack {
                YabaThemeQuickPill(
                    foreground: CaptainColors.textPrimary,
                    background: CaptainColors.surfaceElevated,
                    border: CaptainColors.cardBorder
                )
                Spacer()
                if store.uiFeatures.vipCenterEnabled && store.phase4Bootstrap.vipEnabled {
                    Button {
                        store.isDrawerOpen = false
                        store.showVipHubSheet = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "crown.fill")
                                .foregroundColor(Color(hex: 0xF5D061))
                            Text(language.tr("VIP والأوسمة", "VIP & Medals"))
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(CaptainColors.textPrimary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(CaptainColors.surfaceElevated))
                        .overlay(Capsule().stroke(Color(hex: 0xF5D061).opacity(0.45), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
            .task {
                await store.refreshMobileUiFeatures()
            }
            }

            // Bottom Actions (Red-bordered Sign Out + Close Menu)
            VStack(spacing: 10) {
                Button {
                    showSignOutConfirm = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                        Text(language.tr("تسجيل الخروج", "Sign out"))
                    }
                    .font(YabaTypography.titleSmallBold)
                    .foregroundColor(CaptainColors.redSoftInk)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(CaptainColors.redBg.opacity(0.65))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(CaptainColors.redDanger.opacity(0.6), lineWidth: 1)
                    )
                }

                Button {
                    withAnimation(DesignSystem.Motion.sheetSpring) {
                        store.isDrawerOpen = false
                    }
                } label: {
                    Text(language.tr("إغلاق القائمة", "Close menu"))
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(CaptainColors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(CaptainColors.surfaceElevated)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(CaptainColors.cardBorder, lineWidth: 1)
                        )
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 16)
        .background(
            ZStack {
                Rectangle().fill(.regularMaterial)
                CaptainColors.bgDeep.opacity(0.94)
            }
            .ignoresSafeArea()
        )
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(CaptainColors.cardBorder.opacity(0.7))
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
}
