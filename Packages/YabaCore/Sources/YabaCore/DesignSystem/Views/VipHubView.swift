import SwiftUI
import UIKit

/// Unified VIP 1–10 Hub, Spin & Win (`unredeemed_spins`), District Kings (`zone_kings_weekly`),
/// and Server-Authoritative Badges & Medals (Algorithmic Priority & Trust Only).
public struct VipHubView: View {
    @Environment(\.yabaPalette) private var palette
    @Environment(\.yabaLanguage) private var language
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dismiss) private var dismiss

    private let apiClient: ApiClient
    private let role: YabaBadgeRole
    private let holderName: String

    @State private var vipStatus: UserVipStatus
    @State private var bootstrap: Phase4BootstrapState
    @State private var serverBadges: [YabaBadgeItem] = []
    @State private var districtKings: [DistrictKingEntry] = []
    @State private var isLoading: Bool = true
    @State private var isSpinning: Bool = false
    @State private var wheelRotation: Double = 0
    @State private var spinResultText: String?
    @State private var errorMessage: String?
    @State private var copiedReferral: Bool = false
    @State private var shareImage: UIImage?
    @State private var showShareSheet: Bool = false

    public init(
        apiClient: ApiClient,
        role: YabaBadgeRole,
        holderName: String = "",
        bootstrap: Phase4BootstrapState? = nil
    ) {
        self.apiClient = apiClient
        self.role = role
        self.holderName = holderName
        self._vipStatus = State(initialValue: UserVipStatus(role: role.rawValue))
        self._bootstrap = State(initialValue: bootstrap ?? Phase4BootstrapState(appScope: role.rawValue))
    }

    private var definitions: [YabaBadgeDefinition] {
        YabaBadgeDefinition.all(for: role)
    }

    private var earnedDefinitions: [YabaBadgeDefinition] {
        let earnedIds = Set(serverBadges.filter(\.earned).map { $0.id.lowercased() })
        return definitions.filter { earnedIds.contains($0.id.lowercased()) }
    }

    public var body: some View {
        let isDark = (colorScheme == .dark)
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {
                    vipHeroCard(isDark: isDark)
                    if bootstrap.vipEnabled && bootstrap.wheel.isEnabled {
                        spinAndWinCard(isDark: isDark)
                    } else {
                        Text(language.tr("عجلة الحظ متوقفة مؤقتاً من الإدارة", "Lucky Wheel is temporarily disabled", "چەرخی بەخت بە شێوەی کاتی ڕاگیراوە"))
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(palette.onSurfaceVariant)
                            .frame(maxWidth: .infinity)
                            .padding(16)
                            .yabaGlassCard(cornerRadius: 20)
                    }
                    medalsSection(isDark: isDark)
                    districtKingsSection(isDark: isDark)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
            }
            .background(palette.background.ignoresSafeArea())
            .navigationTitle(language.tr("مركز VIP والأوسمة", "VIP Hub & Medals", "ناوەندی VIP و مەدالیاکان"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("إغلاق", "Close", "داخستن")) { dismiss() }
                        .foregroundColor(palette.accentText)
                }
            }
            .refreshable {
                await loadAll()
            }
            .task {
                await loadAll()
            }
            .sheet(isPresented: $showShareSheet) {
                if let shareImage {
                    VipActivityShareSheet(items: [shareImage])
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    // MARK: - 1. VIP 1–10 Hero Card

    private func vipHeroCard(isDark: Bool) -> some View {
        let goldGrad = LinearGradient(
            colors: [Color(hex: 0xF5D061), Color(hex: 0xC89B3C)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(goldGrad.opacity(0.22))
                        .frame(width: 46, height: 46)
                    Image(systemName: "crown.fill")
                        .font(.system(size: 20, weight: .bold))
                        .foregroundColor(Color(hex: 0xF5D061))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.tr("المستوى الدائم VIP \(vipStatus.currentLevel)", "Permanent VIP \(vipStatus.currentLevel)", "ئاستی هەمیشەیی VIP \(vipStatus.currentLevel)"))
                        .font(YabaTypography.titleMediumExtraBold)
                        .foregroundColor(palette.onSurface)
                    Text(bootstrap.vipGoalLabel ?? "\(vipStatus.currentXp) / \(vipStatus.nextLevelRequiredXp) XP • \(vipStatus.currentLevel)/\(bootstrap.vipGoalTrips)")
                        .font(YabaTypography.labelMediumBold)
                        .foregroundColor(palette.onSurfaceVariant)
                        .yabaTabularNumerals()
                }
                Spacer()
                if !vipStatus.referralCode.isEmpty {
                    Button {
                        UIPasteboard.general.string = vipStatus.referralCode
                        copiedReferral = true
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: copiedReferral ? "checkmark" : "doc.on.doc")
                            Text(copiedReferral ? language.tr("تم النسخ", "Copied") : vipStatus.referralCode)
                        }
                        .font(YabaTypography.labelSmallBold)
                        .foregroundColor(palette.accentText)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(palette.accentBg))
                    }
                    .buttonStyle(.plain)
                }
            }

            ProgressView(value: vipStatus.xpProgressRatio)
                .tint(Color(hex: 0xD4AF37))

            if vipStatus.isFrozen {
                Text(language.tr("المستوى متجمد مؤقتاً — أكمل رحلة واحدة لإعادة تفعيل المزايا فوراً.", "Temporarily paused — complete 1 trip to reactivate perks immediately."))
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(palette.error)
            }
        }
        .padding(16)
        .yabaGlassCard(cornerRadius: 20)
    }

    // MARK: - 2. Spin & Win (`unredeemed_spins`)

    private func spinAndWinCard(isDark: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(
                    language.tr("عجلة الحظ (Spin & Win)", "Spin & Win", "چەرخی بەخت"),
                    systemImage: "sparkles"
                )
                .font(YabaTypography.titleSmallExtraBold)
                .foregroundColor(palette.onSurface)
                Spacer()
                Text(language.tr("محاولات متاحة: \(vipStatus.unredeemedSpins)", "Spins left: \(vipStatus.unredeemedSpins)"))
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(Color(hex: isDark ? 0xF5D061 : 0x9A6E12))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color(hex: 0xF5D061).opacity(0.16)))
                    .yabaTabularNumerals()
            }

            HStack(spacing: 16) {
                ZStack {
                    Circle()
                        .stroke(
                            LinearGradient(colors: [Color(hex: 0xF5D061), Color(hex: 0x00B4A6)], startPoint: .topLeading, endPoint: .bottomTrailing),
                            lineWidth: 4
                        )
                        .frame(width: 82, height: 82)
                    Circle()
                        .fill(palette.surfaceVariant)
                        .frame(width: 70, height: 70)
                    Image(systemName: "arrow.trianglehead.2.clockwise.rotate.90")
                        .font(.system(size: 28, weight: .bold))
                        .foregroundColor(Color(hex: isDark ? 0xF5D061 : 0x9A6E12))
                        .rotationEffect(.degrees(wheelRotation))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(
                        spinResultText ?? language.tr(
                            "أدر العجلة للحصول على أولوية رادار وشارات موسمية معتمدة من الخادم.",
                            "Spin the wheel for server-verified priority perks & seasonal badges."
                        )
                    )
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)

                    Button {
                        Task { await performSpin() }
                    } label: {
                        HStack(spacing: 6) {
                            if isSpinning { ProgressView().scaleEffect(0.8) }
                            Text(language.tr("أدر العجلة الآن", "Spin Now"))
                                .font(YabaTypography.labelLargeExtraBold)
                        }
                        .foregroundColor(Color(hex: 0x0B0E14))
                        .padding(.horizontal, 16)
                        .frame(height: 38)
                        .background(
                            Capsule().fill(
                                vipStatus.unredeemedSpins > 0 && !isSpinning
                                    ? Color(hex: 0xF5D061)
                                    : Color(hex: 0xF5D061).opacity(0.4)
                            )
                        )
                    }
                    .disabled(vipStatus.unredeemedSpins <= 0 || isSpinning)
                }
            }
        }
        .padding(16)
        .yabaGlassCard(cornerRadius: 20)
    }

    // MARK: - 3. Badges & Medals Section + Share Card

    private func medalsSection(isDark: Bool) -> some View {
        let statusById = Dictionary(uniqueKeysWithValues: serverBadges.map { ($0.id.lowercased(), $0) })

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(
                    role == .captain
                        ? language.tr("أوسمة الكابتن (أولوية وثقة)", "Captain Medals (Priority & Trust)")
                        : language.tr("أوسمة الراكب (أولوية وبرستيج)", "Rider Medals (Priority & Prestige)"),
                    systemImage: "medal.fill"
                )
                .font(YabaTypography.titleSmallExtraBold)
                .foregroundColor(palette.onSurface)

                Spacer()

                Button {
                    renderAndShareCard()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.arrow.up")
                        Text(language.tr("مشاركة", "Share"))
                    }
                    .font(YabaTypography.labelSmallBold)
                    .foregroundColor(palette.accentText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.accentBg))
                }
                .buttonStyle(.plain)
            }

            if isLoading {
                ProgressView().frame(maxWidth: .infinity).padding(12)
            } else {
                let remoteIconByCode = Dictionary(
                    uniqueKeysWithValues: bootstrap.medals.compactMap { medal -> (String, String)? in
                        guard let iconUrl = medal.iconUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
                              !iconUrl.isEmpty,
                              iconUrl.lowercased().hasPrefix("https://") else { return nil }
                        return (medal.code.lowercased(), iconUrl)
                    }
                )
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(definitions) { def in
                        let state = statusById[def.id.lowercased()]
                        let earned = state?.earned ?? false
                        let accent = Color(hex: def.tier.accentHex)
                        let remoteUrl = remoteIconByCode[def.id.lowercased()].flatMap { URL(string: $0) }

                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                if let remoteUrl {
                                    AsyncImage(url: remoteUrl) { phase in
                                        switch phase {
                                        case .success(let image):
                                            image
                                                .resizable()
                                                .scaledToFit()
                                                .frame(width: 22, height: 22)
                                        default:
                                            Image(systemName: def.icon)
                                                .font(.system(size: 16, weight: .bold))
                                                .foregroundColor(earned ? accent : palette.onSurfaceVariant)
                                        }
                                    }
                                } else {
                                    Image(systemName: def.icon)
                                        .font(.system(size: 16, weight: .bold))
                                        .foregroundColor(earned ? accent : palette.onSurfaceVariant)
                                }
                                Spacer()
                                Text(earned ? language.tr("مكتسبة ✓", "Earned ✓") : language.tr("مغلقة", "Locked"))
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(earned ? accent : palette.onSurfaceVariant)
                            }
                            Text(def.title(for: language))
                                .font(YabaTypography.labelLargeExtraBold)
                                .foregroundColor(palette.onSurface)
                                .lineLimit(1)
                            Text(def.perk(for: language))
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(palette.onSurfaceVariant)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            if let progress = state?.progressText, !progress.isEmpty {
                                Text(progress)
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(accent)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(earned ? accent.opacity(isDark ? 0.12 : 0.08) : palette.surfaceVariant)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .stroke(earned ? accent.opacity(0.55) : palette.outline, lineWidth: earned ? 1.3 : 1)
                        )
                    }
                }
            }
        }
        .padding(16)
        .yabaGlassCard(cornerRadius: 20)
    }

    // MARK: - 4. District Kings (`zone_kings_weekly`)

    private func districtKingsSection(isDark: Bool) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(
                language.tr("ملوك المناطق الأسبوعي", "Weekly District Kings", "پاشاکانی هەفتانەی ناوچەکان"),
                systemImage: "trophy.fill"
            )
            .font(YabaTypography.titleSmallExtraBold)
            .foregroundColor(palette.onSurface)

            if districtKings.isEmpty {
                Text(language.tr("تُحدّث قائمة ملوك المناطق أسبوعياً حسب نشاط الرحلات.", "District Kings leaderboard updates weekly based on verified trips."))
                    .font(YabaTypography.bodySmall)
                    .foregroundColor(palette.onSurfaceVariant)
            } else {
                ForEach(districtKings.prefix(10)) { king in
                    HStack(spacing: 10) {
                        Text("#\(king.rank)")
                            .font(YabaTypography.labelLargeExtraBold)
                            .foregroundColor(Color(hex: isDark ? 0xF5D061 : 0x9A6E12))
                            .frame(width: 30, alignment: .leading)
                            .yabaTabularNumerals()
                        VStack(alignment: .leading, spacing: 2) {
                            Text(king.holderName)
                                .font(YabaTypography.labelLargeBold)
                                .foregroundColor(palette.onSurface)
                            Text(king.zoneNameAr)
                                .font(YabaTypography.labelSmall)
                                .foregroundColor(palette.onSurfaceVariant)
                        }
                        Spacer()
                        Text(language.tr("\(king.tripsCount) رحلة", "\(king.tripsCount) trips"))
                            .font(YabaTypography.labelSmallBold)
                            .foregroundColor(palette.accentText)
                            .yabaTabularNumerals()
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .padding(16)
        .yabaGlassCard(cornerRadius: 20)
    }

    // MARK: - Data & Actions

    private func loadAll() async {
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        let scope = role == .captain ? "captain" : "passenger"
        async let bootTask = apiClient.fetchPhase4Bootstrap(appScope: scope)
        async let vipTask: UserVipStatus? = {
            do {
                return try await apiClient.fetchVipStatus(role: role.rawValue)
            } catch {
                await MainActor.run {
                    errorMessage = language.tr("تعذر تحديث مستوى VIP حالياً. اسحب للتحديث.", "Unable to refresh VIP rank right now. Pull to refresh.")
                }
                return nil
            }
        }()
        async let badgesTask = try? apiClient.fetchBadges(role: role.rawValue)
        async let kingsTask = try? apiClient.fetchDistrictKings(role: role.rawValue)
        let (boot, v, b, k) = await (bootTask, vipTask, badgesTask, kingsTask)
        if let boot { bootstrap = boot }
        if let v { vipStatus = v }
        if let b { serverBadges = b }
        if let k { districtKings = k }
    }

    private func performSpin() async {
        guard !isSpinning, bootstrap.vipEnabled, bootstrap.wheel.isEnabled, vipStatus.unredeemedSpins > 0 else { return }
        isSpinning = true
        defer { isSpinning = false }
        let scope = role == .captain ? "captain" : "passenger"
        do {
            let result = try await apiClient.spinWheelV1(appScope: scope)
            let segments = bootstrap.wheel.segments
            let count = max(2, segments.count)
            let targetIdx = result.segmentIndex.flatMap { (0..<count).contains($0) ? $0 : nil }
                ?? segments.firstIndex(where: { seg in
                    (result.winningSegmentId != nil && seg.id == result.winningSegmentId) ||
                    (!result.rewardKey.isEmpty && seg.rewardKey.caseInsensitiveCompare(result.rewardKey) == .orderedSame)
                })
                ?? 0
            let sweep = 360.0 / Double(count)
            let desiredMod = ((360.0 - (Double(targetIdx) + 0.5) * sweep).truncatingRemainder(dividingBy: 360.0) + 360.0).truncatingRemainder(dividingBy: 360.0)
            let currentMod = ((wheelRotation.truncatingRemainder(dividingBy: 360.0)) + 360.0).truncatingRemainder(dividingBy: 360.0)
            let delta = ((desiredMod - currentMod) + 360.0).truncatingRemainder(dividingBy: 360.0)
            withAnimation(.spring(response: 1.4, dampingFraction: 0.72)) {
                wheelRotation += (4.0 * 360.0) + delta
            }
            spinResultText = language.tr(result.titleAr, result.titleEn ?? result.titleAr, result.titleKu ?? result.titleAr)
            if let refreshed = try? await apiClient.fetchVipStatus(role: role.rawValue) {
                vipStatus = refreshed
            }
        } catch {
            if let reward = try? await apiClient.spinVipWheel(role: role.rawValue) {
                withAnimation(.spring(response: 1.1, dampingFraction: 0.65)) {
                    wheelRotation += 1080
                }
                spinResultText = language.tr(reward.titleAr, reward.titleEn)
                if let refreshed = try? await apiClient.fetchVipStatus(role: role.rawValue) {
                    vipStatus = refreshed
                }
            } else {
                errorMessage = language.tr("تعذر تدوير العجلة حالياً.", "Could not spin right now.")
            }
        }
    }

    @MainActor
    private func renderAndShareCard() {
        let card = YabaBadgeShareCardView(
            holderName: holderName,
            role: role,
            vipLevel: vipStatus.currentLevel,
            earnedBadges: earnedDefinitions.isEmpty ? Array(definitions.prefix(2)) : earnedDefinitions
        )
        .environment(\.yabaLanguage, language)
        .environment(\.layoutDirection, language.layoutDirection)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3.0
        if let uiImage = renderer.uiImage {
            shareImage = uiImage
            showShareSheet = true
        }
    }
}

private struct VipActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
