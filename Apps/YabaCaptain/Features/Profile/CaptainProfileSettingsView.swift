import PhotosUI
import SwiftUI
import UIKit
import YabaCore

struct CaptainProfileSettingsView: View {
    @Environment(\.yabaLanguage) private var language
    @EnvironmentObject private var store: CaptainStore
    @ObservedObject private var soundManager = CaptainSoundManager.shared
    @ObservedObject private var navManager = CaptainNavigationManager.shared
    @State private var showNavAppSheet = false

    @State private var showTierDetails = false
    @State private var showPrivacySheet = false
    @State private var showRulesSheet = false
    @State private var showContactSheet = false
    @State private var showDeleteConfirm = false
    @State private var showSignOutConfirm = false
    @State private var showPhoneChangeSheet = false
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var avatarPreviewImage: UIImage?
    @State private var avatarUploadMessage: String?
    @State private var deleteReason = ""

    var body: some View {
        let profile = store.profileStatus ?? CaptainProfileStatus()
        let session = store.currentSession
        let displayName = profile.fullName.isEmpty ? (session?.fullName ?? language.tr("كابتن يابة", "YABA Captain")) : profile.fullName
        let phone = profile.phone.isEmpty ? (session?.phoneE164 ?? "—") : profile.phone
        let isVerified = profile.isPhoneVerified || (session?.isPhoneVerified ?? false)
        let isSuspended = (session?.accountStatus.lowercased() == "suspended")

        VStack(spacing: 0) {
            CaptainTopSubBar(
                title: language.tr("ملفي والإعدادات", "Profile & Settings"),
                onBack: { store.activeDestination = .homeRadar },
                onOpenMenu: {
                    withAnimation(DesignSystem.Motion.sheetSpring) { store.isDrawerOpen = true }
                },
                hasUnreadBadge: store.unreadNotificationCount > 0
            )

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(language.tr("حسابي الشخصي", "My Personal Account"))
                        .font(YabaTypography.headlineMedium)
                        .foregroundColor(CaptainColors.textPrimary)

                    // Account Identity Card (Screen 23)
                    CaptainDarkCard {
                        HStack(spacing: 12) {
                            PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                                ZStack(alignment: .bottomTrailing) {
                                    if let avatarPreviewImage {
                                        Image(uiImage: avatarPreviewImage)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 48, height: 48)
                                            .clipShape(Circle())
                                    } else {
                                        Circle()
                                            .fill(CaptainColors.card)
                                            .frame(width: 48, height: 48)
                                            .overlay(
                                                Image(systemName: "person.fill")
                                                    .font(.system(size: 20))
                                                    .foregroundColor(CaptainColors.cream)
                                            )
                                    }
                                    Image(systemName: "camera.fill")
                                        .font(.system(size: 9, weight: .bold))
                                        .foregroundColor(.white)
                                        .padding(4)
                                        .background(Circle().fill(Color(hex: 0x0E5F47)))
                                }
                            }
                            .buttonStyle(.plain)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(displayName)
                                    .font(YabaTypography.titleLargeExtraBold)
                                    .foregroundColor(CaptainColors.textPrimary)
                                HStack(spacing: 8) {
                                    Text(phone)
                                        .font(YabaTypography.bodyMedium)
                                        .foregroundColor(CaptainColors.textMuted)
                                        .environment(\.layoutDirection, .leftToRight)
                                        .yabaTabularNumerals()
                                    Button {
                                        showPhoneChangeSheet = true
                                    } label: {
                                        Text(language.tr("تغيير الرقم", "Change", "گۆڕینی ژمارە"))
                                            .font(YabaTypography.labelSmallBold)
                                            .foregroundColor(CaptainColors.cream)
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Capsule().fill(CaptainColors.card))
                                    }
                                    .buttonStyle(.plain)
                                }
                                if let avatarUploadMessage, !avatarUploadMessage.isEmpty {
                                    Text(avatarUploadMessage)
                                        .font(YabaTypography.labelSmall)
                                        .foregroundColor(CaptainColors.greenBright)
                                }
                            }
                            Spacer()
                        }

                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.shield.fill")
                                .foregroundColor(isVerified ? CaptainColors.greenBright : CaptainColors.amberGold)
                            Text(
                                isVerified
                                    ? language.tr("رقم الهاتف موثق رسمياً", "Phone number officially verified")
                                    : language.tr("رقم الهاتف محفوظ كبيانات تواصل", "Phone saved as contact")
                            )
                            .font(YabaTypography.bodyMediumBold)
                            .foregroundColor(CaptainColors.textPrimary)
                            Spacer()
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.greenTintBg))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.greenBorder, lineWidth: 1))

                        HStack {
                            Text(language.tr("نوع الحساب: كابتن", "Account type: Captain"))
                                .font(YabaTypography.bodyMedium)
                                .foregroundColor(CaptainColors.textSecondary)
                            Spacer()
                            Text(
                                isSuspended
                                    ? language.tr("الحالة: موقوف", "Status: Suspended")
                                    : language.tr("الحالة: فعال", "Status: Active")
                            )
                            .font(YabaTypography.titleSmallExtraBold)
                            .foregroundColor(isSuspended ? CaptainColors.redSoftInk : CaptainColors.greenBright)
                        }
                    }

                    // 3 Quick Tiles: الدعم | الإشعارات | القواعد (Screen 23)
                    HStack(spacing: 10) {
                        quickActionTile(icon: "headphones", title: language.tr("الدعم", "Support")) {
                            store.activeDestination = .support
                        }
                        quickActionTile(icon: "bell.fill", title: language.tr("الإشعارات", "Notifications")) {
                            openSystemNotificationSettings()
                        }
                        quickActionTile(icon: "hammer.fill", title: language.tr("القواعد", "Rules")) {
                            showRulesSheet = true
                        }
                    }

                    // My Tier & Permanent VIP 1–10 Card (Screen 23 + Golden Frame for VIP 8+)
                    let tier = store.tierStatus.tier
                    let vip = store.vipStatus
                    let isGoldenFrame = vip.currentLevel >= 8
                    let frameStroke = isGoldenFrame ? Color(hex: 0xD4AF37) : CaptainColors.cardBorder
                    CaptainDarkCard(borderColor: frameStroke) {
                        HStack {
                            HStack(spacing: 10) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(isGoldenFrame ? Color(hex: 0xD4AF37).opacity(0.22) : CaptainColors.card)
                                        .frame(width: 46, height: 46)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12)
                                                .stroke(isGoldenFrame ? Color(hex: 0xD4AF37) : CaptainColors.cardBorder, lineWidth: isGoldenFrame ? 2 : 1)
                                        )
                                    Text("\(vip.currentLevel)")
                                        .font(YabaTypography.titleLargeExtraBold)
                                        .foregroundColor(isGoldenFrame ? Color(hex: 0xF5D061) : CaptainColors.cream)
                                        .yabaTabularNumerals()
                                }
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(language.tr("VIP \(vip.currentLevel) • كابتن يابة", "VIP \(vip.currentLevel) • YABA Captain"))
                                            .font(YabaTypography.titleMediumExtraBold)
                                            .foregroundColor(CaptainColors.textPrimary)
                                        if vip.currentLevel == 10 {
                                            Text("ELITE")
                                                .font(YabaTypography.labelSmallExtraBold)
                                                .foregroundColor(CaptainColors.creamDarkInk)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Capsule().fill(Color(hex: 0xD4AF37)))
                                        }
                                    }
                                    Text("\(vip.currentXp) / \(vip.nextLevelRequiredXp) XP • \(tier.effectiveTierNameAr)")
                                        .font(YabaTypography.labelSmallBold)
                                        .foregroundColor(CaptainColors.textMuted)
                                        .yabaTabularNumerals()
                                }
                            }
                            Spacer()
                            Text("VIP \(vip.currentLevel)")
                                .font(YabaTypography.labelLargeBold)
                                .foregroundColor(isGoldenFrame ? Color(hex: 0xF5D061) : CaptainColors.cream)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(CaptainColors.card))
                                .overlay(Capsule().stroke(frameStroke, lineWidth: 1))
                        }

                        // XP Progress Bar
                        ProgressView(value: vip.xpProgressRatio)
                            .tint(isGoldenFrame ? Color(hex: 0xD4AF37) : CaptainColors.cream)

                        if !vip.perksAr.isEmpty {
                            Text(language.tr(vip.perksAr, vip.perksEn))
                                .font(YabaTypography.bodySmallBold)
                                .foregroundColor(CaptainColors.cream)
                        }

                        // Active VIP Perks Chips (`اتجاهي للبيت` from VIP 4, Airport from VIP 7)
                        HStack(spacing: 8) {
                            Text(language.tr("اتجاهي للبيت 2x/يوم", "Heading Home 2x/day"))
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(vip.currentLevel >= 4 ? CaptainColors.greenBright : CaptainColors.textMuted)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(vip.currentLevel >= 4 ? CaptainColors.greenTintBg : CaptainColors.card))
                            Text(language.tr("المطار والمحافظات", "Airport & Intercity"))
                                .font(YabaTypography.labelSmallBold)
                                .foregroundColor(vip.currentLevel >= 7 ? CaptainColors.greenBright : CaptainColors.textMuted)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(vip.currentLevel >= 7 ? CaptainColors.greenTintBg : CaptainColors.card))
                        }

                        if !vip.referralCode.isEmpty {
                            HStack {
                                Text(language.tr("كود دعوة الكباتن (+2,500 XP): \(vip.referralCode)", "Invite Code (+2,500 XP): \(vip.referralCode)"))
                                    .font(YabaTypography.labelSmallBold)
                                    .foregroundColor(CaptainColors.textSecondary)
                                    .yabaTabularNumerals()
                                Spacer()
                                Button {
                                    UIPasteboard.general.string = vip.referralCode
                                    CaptainSoundManager.shared.playInteractiveTap()
                                    store.showToast(language.tr("تم نسخ كود الدعوة ✓", "Referral code copied ✓"))
                                } label: {
                                    Text(language.tr("نسخ", "Copy"))
                                        .font(YabaTypography.labelSmallExtraBold)
                                        .foregroundColor(CaptainColors.creamDarkInk)
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(CaptainColors.cream))
                                }
                            }
                        }

                        Button {
                            showTierDetails = true
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "info.circle.fill")
                                Text(language.tr("التفاصيل", "Details"))
                            }
                            .font(YabaTypography.titleSmallBold)
                            .foregroundColor(CaptainColors.cream)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.bgDeep))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cream.opacity(0.65), lineWidth: 1))
                        }
                    }

                    // App Language Selector (Screens 23 & 24)
                    CaptainDarkCard {
                        HStack(spacing: 8) {
                            Image(systemName: "globe")
                                .foregroundColor(CaptainColors.cream)
                            Text(language.tr("لغة التطبيق", "App Language"))
                                .font(YabaTypography.titleSmallExtraBold)
                                .foregroundColor(CaptainColors.textPrimary)
                        }

                        HStack(spacing: 8) {
                            ForEach(YabaAppLanguage.allCases, id: \.self) { lang in
                                let selected = store.language == lang
                                Button {
                                    CaptainSoundManager.shared.playInteractiveTap()
                                    store.language = lang
                                } label: {
                                    Text(lang.displayName)
                                        .font(YabaTypography.titleSmallExtraBold)
                                        .foregroundColor(selected ? CaptainColors.creamDarkInk : CaptainColors.textPrimary)
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 44)
                                        .background(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .fill(selected ? CaptainColors.cream : CaptainColors.card)
                                        )
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                .stroke(selected ? CaptainColors.cream : CaptainColors.cardBorder, lineWidth: 1)
                                        )
                                }
                            }
                        }
                    }

                    // App Appearance / Dual-Theme Card (`تلقائي`, `نهاري`, `ليلي`)
                    CaptainDarkCard {
                        HStack(spacing: 8) {
                            Image(systemName: "paintbrush.pointed.fill")
                                .foregroundColor(CaptainColors.cream)
                            Text(language.tr("مظهر قمرة الكابتن", "Cockpit Appearance", "ڕووکاری ئەپی شۆفێر"))
                                .font(YabaTypography.titleSmallExtraBold)
                                .foregroundColor(CaptainColors.textPrimary)
                        }

                        YabaThemeModePicker(
                            activeFill: CaptainColors.cream,
                            activeText: CaptainColors.creamDarkInk,
                            inactiveFill: CaptainColors.card,
                            inactiveText: CaptainColors.textPrimary,
                            borderColor: CaptainColors.cardBorder
                        )

                        Text(
                            language.tr(
                                "وضع نهاري عالي التباين تحت شمس العراق، ووضع ليلي مريح للقيادة المسائية.",
                                "High-contrast daylight mode for bright sunlight, and comfortable obsidian dark mode for night driving.",
                                "دۆخی ڕۆژ بۆ بەر خۆر و دۆخی شەو بۆ لێخوڕینی ئارام."
                            )
                        )
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(CaptainColors.textMuted)
                    }

                    // External Navigation App Preference Card
                    CaptainDarkCard {
                        Button {
                            CaptainSoundManager.shared.playInteractiveTap()
                            showNavAppSheet = true
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: navManager.preferredApp?.systemImage ?? "location.north.circle.fill")
                                    .font(.system(size: 18, weight: .bold))
                                    .foregroundColor(CaptainColors.cream)
                                    .frame(width: 36, height: 36)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(CaptainColors.card))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(language.tr("تطبيق الملاحة المفضل", "Preferred Navigation App", "ئەپی نەخشەی دڵخواز"))
                                        .font(YabaTypography.titleSmallExtraBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                    Text(
                                        navManager.preferredApp?.localizedName(language)
                                            ?? language.tr("السؤال عند كل رحلة", "Ask on every trip", "پرسیار لە هەموو گەشتێک")
                                    )
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(CaptainColors.greenBright)
                                }
                                Spacer()
                                Image(systemName: language.isRTL ? "chevron.left" : "chevron.right")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(CaptainColors.textMuted)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .sheet(isPresented: $showNavAppSheet) {
                        CaptainNavigationChooserSheet(target: nil)
                            .presentationDetents([.medium, .large])
                            .presentationDragIndicator(.visible)
                    }

                    // Sounds & Vibration Settings (Screens 24 & 25)
                    CaptainDarkCard {
                        HStack(spacing: 8) {
                            Image(systemName: "speaker.wave.2.fill")
                                .foregroundColor(CaptainColors.cream)
                            Text(language.tr("الأصوات والاهتزاز", "Sounds & Vibration"))
                                .font(YabaTypography.titleSmallExtraBold)
                                .foregroundColor(CaptainColors.textPrimary)
                        }

                        Toggle(isOn: $soundManager.interactiveSoundsEnabled) {
                            Text(language.tr("الأصوات التفاعلية", "Interactive sounds"))
                                .font(YabaTypography.bodyMediumBold)
                                .foregroundColor(CaptainColors.textPrimary)
                        }
                        .tint(CaptainColors.greenSwitch)

                        Divider().background(CaptainColors.cardBorder)

                        Toggle(isOn: $soundManager.tripNotificationSoundsEnabled) {
                            Text(language.tr("أصوات إشعارات الرحلات", "Trip notification sounds"))
                                .font(YabaTypography.bodyMediumBold)
                                .foregroundColor(CaptainColors.textPrimary)
                        }
                        .tint(CaptainColors.greenSwitch)

                        Button {
                            openSystemNotificationSettings()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "bell.fill")
                                    .foregroundColor(CaptainColors.cream)
                                Text(language.tr("إعدادات إشعارات النظام", "System notification settings"))
                                    .font(YabaTypography.titleSmallBold)
                                    .foregroundColor(CaptainColors.textPrimary)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.bgDeep))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cardBorder, lineWidth: 1))
                        }

                        Divider().background(CaptainColors.cardBorder)

                        Toggle(isOn: $soundManager.vibrationEnabled) {
                            Text(language.tr("الاهتزاز", "Vibration"))
                                .font(YabaTypography.bodyMediumBold)
                                .foregroundColor(CaptainColors.textPrimary)
                        }
                        .tint(CaptainColors.greenSwitch)

                        Divider().background(CaptainColors.cardBorder)

                        Button {
                            soundManager.previewIncomingTripSound()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "play.fill")
                                    .foregroundColor(CaptainColors.cream)
                                Text(language.tr("معاينة صوت الطلب الجديد", "Preview incoming trip sound"))
                                    .font(YabaTypography.titleSmallExtraBold)
                                    .foregroundColor(CaptainColors.textPrimary)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 48)
                            .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.card))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cream.opacity(0.65), lineWidth: 1))
                        }

                        Text(
                            language.tr(
                                "يحترم التطبيق الوضع الصامت وعدم الإزعاج وإعدادات الصوت في هاتفك.",
                                "The app respects silent mode, Do Not Disturb, and your phone's volume settings."
                            )
                        )
                        .font(YabaTypography.bodySmall)
                        .foregroundColor(CaptainColors.textMuted)
                    }

                    // Bottom Legal, Contact & Delete Account Card (Screen 25)
                    VStack(spacing: 0) {
                        legalMenuRow(icon: "shield.lefthalf.filled", iconColor: CaptainColors.cream, title: language.tr("سياسة الخصوصية والشروط", "Privacy Policy & Terms")) {
                            showPrivacySheet = true
                        }
                        Divider().background(CaptainColors.cardBorder)
                        legalMenuRow(icon: "hammer.fill", iconColor: CaptainColors.cream, title: language.tr("قواعد يابة وإرشادات المجتمع", "YABA Rules & Community Guidelines")) {
                            showRulesSheet = true
                        }
                        Divider().background(CaptainColors.cardBorder)
                        legalMenuRow(icon: "headphones", iconColor: CaptainColors.cream, title: language.tr("تواصل معنا والدعم", "Contact & Support")) {
                            showContactSheet = true
                        }
                        Divider().background(CaptainColors.cardBorder)
                        legalMenuRow(icon: "trash.fill", iconColor: CaptainColors.redSoftInk, title: language.tr("حذف حسابي", "Delete My Account"), titleColor: CaptainColors.redSoftInk) {
                            showDeleteConfirm = true
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: 18).fill(CaptainColors.surface))
                    .overlay(RoundedRectangle(cornerRadius: 18).stroke(CaptainColors.cardBorder, lineWidth: 1))

                    // Red-outlined Sign Out Button (Screen 25)
                    Button {
                        showSignOutConfirm = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "rectangle.portrait.and.arrow.right")
                            Text(language.tr("تسجيل الخروج", "Sign out"))
                        }
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(CaptainColors.redSoftInk)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(RoundedRectangle(cornerRadius: 14).fill(CaptainColors.bgDeep))
                        .overlay(RoundedRectangle(cornerRadius: 14).stroke(CaptainColors.redDanger.opacity(0.65), lineWidth: 1))
                    }
                }
                .padding(16)
            }
        }
        .background(CaptainColors.bgDeep.ignoresSafeArea())
        .sheet(isPresented: $showPrivacySheet) {
            privacySheetView
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showRulesSheet) {
            rulesSheetView
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showContactSheet) {
            contactSheetView
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showTierDetails) {
            tierDetailsSheetView
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showPhoneChangeSheet) {
            PhoneChangeOtpSheet(apiClient: store.apiClient) { _ in
                Task { await store.refreshCaptainStatus() }
            }
        }
        .onChange(of: selectedPhotoItem) { newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let img = UIImage(data: data),
                   let jpeg = img.jpegData(compressionQuality: 0.85) {
                    avatarPreviewImage = img
                    avatarUploadMessage = language.tr("جاري رفع الصورة...", "Uploading photo...")
                    do {
                        _ = try await store.apiClient.uploadAvatarPresigned(imageData: jpeg, mimeType: "image/jpeg")
                        avatarUploadMessage = language.tr("تم تحديث الصورة ✓", "Photo updated ✓")
                    } catch {
                        avatarUploadMessage = language.tr("تعذر رفع الصورة", "Failed to upload photo")
                    }
                }
            }
        }
        .alert(language.tr("تأكيد تسجيل الخروج", "Confirm Sign Out"), isPresented: $showSignOutConfirm) {
            Button(language.tr("إلغاء", "Cancel"), role: .cancel) {}
            Button(language.tr("تسجيل الخروج", "Sign out"), role: .destructive) {
                Task { await store.signOut() }
            }
        } message: {
            Text(language.tr("هل أنت متأكد من رغبتك بتسجيل الخروج من حسابك؟", "Are you sure you want to sign out?"))
        }
        .alert(language.tr("حذف الحساب نهائياً", "Delete Account"), isPresented: $showDeleteConfirm) {
            TextField(language.tr("سبب الحذف (اختياري)", "Reason (optional)"), text: $deleteReason)
            Button(language.tr("إلغاء", "Cancel"), role: .cancel) {}
            Button(language.tr("تأكيد الحذف", "Confirm Delete"), role: .destructive) {
                let reason = deleteReason.isEmpty ? "captain_requested" : deleteReason
                Task { await store.requestAccountDeletion(reason: reason) }
            }
        } message: {
            Text(language.tr("سيتم جدولة حسابك للحذف وإزالة بياناتك الشخصية وفق سياسة يابة.", "Your account will be scheduled for deletion per YABA policy."))
        }
    }

    private func quickActionTile(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button {
            CaptainSoundManager.shared.playInteractiveTap()
            action()
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Circle().fill(CaptainColors.card).frame(width: 36, height: 36)
                    Image(systemName: icon)
                        .font(.system(size: 16))
                        .foregroundColor(CaptainColors.cream)
                }
                Text(title)
                    .font(YabaTypography.titleSmallBold)
                    .foregroundColor(CaptainColors.textPrimary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(RoundedRectangle(cornerRadius: 16).fill(CaptainColors.surface))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(CaptainColors.cardBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func legalMenuRow(
        icon: String,
        iconColor: Color,
        title: String,
        titleColor: Color = CaptainColors.textPrimary,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundColor(iconColor)
                    .frame(width: 24)
                Text(title)
                    .font(YabaTypography.titleSmallBold)
                    .foregroundColor(titleColor)
                Spacer()
                Image(systemName: language.isRTL ? "chevron.left" : "chevron.right")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(CaptainColors.textMuted)
            }
            .padding(16)
        }
        .buttonStyle(.plain)
    }

    private func openSystemNotificationSettings() {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }

    // MARK: - Legal & Support Bottom Sheets (Screens 26, 27, 28)

    private var privacySheetView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(language.tr("سياسة الخصوصية وشروط الاستخدام", "Privacy Policy & Terms of Service"))
                    .font(YabaTypography.headlineMedium)
                    .foregroundColor(CaptainColors.textPrimary)

                legalSection(
                    title: language.tr("1. بيانات الموقع والتتبع المباشر", "1. Location Data & Live Tracking"),
                    body: language.tr(
                        "يستخدم تطبيق كابتن يابة موقعك الجغرافي عبر خدمة أمامية ظاهرة أثناء تفعيل وضع «متصل» لاستقبال طلبات الركاب القريبين وأثناء الرحلات النشطة لتوجيه المسار ومشاركة موقعك المباشر مع الراكب. يتوقف التتبع تلقائياً فور التحويل إلى «غير متصل» وانتهاء الرحلة النشطة.",
                        "YABA Captain uses your location while Online to receive nearby rider requests and during active trips for route guidance. Live tracking stops immediately when you switch Offline and when the trip completes."
                    )
                )

                legalSection(
                    title: language.tr("2. بيانات الحساب ومستندات الكباتن", "2. Account Data & Captain Documents"),
                    body: language.tr(
                        "تُحفظ بيانات الحساب ومستندات الكباتن والمركبات ووصلات الاشتراكات ضمن تخزين خاص ومحمي بصلاحيات وصول مشددة، ولا تُشارك مع أطراف غير مخوّلة.",
                        "Account details, vehicle/captain documents, and subscription receipts are kept in private access-controlled storage and never shared with unauthorized parties."
                    )
                )

                legalSection(
                    title: language.tr("3. الاحتفاظ بالبيانات وحذف الحساب", "3. Data Retention & Account Deletion"),
                    body: language.tr(
                        "يمكنك طلب حذف حسابك في أي وقت من شاشة «حسابي». تُحذف بياناتك الشخصية والأماكن المحفوظة ورموز الإشعارات، مع الاحتفاظ بالسجلات المالية وسجلات الرحلات المكتملة بصيغة مجهولة الهوية عند اللزوم القانوني.",
                        "You can request account deletion at any time from your profile. Personal profile details and notification tokens are deleted, while financial records remain anonymized if legally required."
                    )
                )

                legalSection(
                    title: language.tr("4. سياسة الكابتن النسائي، مطابقة الهوية، والحظر الفوري", "4. Female Captain Policy & Zero-Tolerance Ban"),
                    body: language.tr(
                        "• خدمة الكابتن النسائي مخصّصة للراكبات والعائلات فقط؛ يُمنع منعاً باتاً استخدام حساب نسائي أو عائلي من قِبل رجل منفرد، وأي تزوير يؤدي إلى حظر الحساب نهائياً.\n• يلتزم كل كابتن بمطابقة صورته ونوع المركبة ورقم اللوحة مع البيانات المعتمدة 100%.",
                        "• Female Captain service is exclusively for female passengers and families. Any misuse triggers a permanent ban.\n• Every captain must match approved vehicle and identity details 100%."
                    )
                )

                Button {
                    showPrivacySheet = false
                } label: {
                    Text(language.tr("إغلاق", "Close"))
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(CaptainColors.cream)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 8)
                }
            }
            .padding(20)
        }
        .background(CaptainColors.surface.ignoresSafeArea())
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private var rulesSheetView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text(language.tr("قواعد يابة وإرشادات المجتمع", "YABA Rules & Community Guidelines"))
                    .font(YabaTypography.headlineMedium)
                    .foregroundColor(CaptainColors.textPrimary)

                legalSection(
                    title: language.tr("1. قواعد السلوك والسلامة", "1. Conduct & Safety"),
                    body: language.tr(
                        "الالتزام بالاحترام المتبادل بين الراكب والكابتن، والحفاظ على نظافة المركبة، والالتزام بقوانين المرور داخل محافظة بغداد.",
                        "Maintain mutual respect with passengers, keep your vehicle clean, and obey traffic regulations."
                    )
                )

                legalSection(
                    title: language.tr("2. التسعير والانطلاق والنزول العادل", "2. Pricing & Fair Dropoff Protection"),
                    body: language.tr(
                        "يُحسب السعر من الخادم قبل تأكيد الرحلة. إذا طلب الراكب التوقف المبكر أو اختلف موقع النزول الفعلي، يُوثّق السبب وإحداثيات GPS لحماية الكابتن من أي غرامات آلية غير عادلة.",
                        "Fares are calculated by the server before confirmation. GPS coordinates and reasons protect captains from unfair automatic penalties."
                    )
                )

                legalSection(
                    title: language.tr("3. الإلغاء والنزاعات والشكاوى", "3. Cancellations & Disputes"),
                    body: language.tr(
                        "عند وجود خلاف حول الأجرة النقدية أو الخدمة، يمكنك فتح نزاع من بطاقة الرحلة أو إنشاء تذكرة دعم فني ليراجعها فريق يابة.",
                        "Open a cash dispute on the trip card or create a support ticket for review by the YABA team."
                    )
                )

                legalSection(
                    title: language.tr("4. اشتراكات الكباتن", "4. Captain Subscriptions"),
                    body: language.tr(
                        "تُفعّل اشتراكات الكباتن فقط بعد مراجعة وصل التحويل الرسمي من قبل الإدارة، ولا تُفرض أي رسوم خارج الخطط المعروضة داخل التطبيق.",
                        "Captain subscriptions activate only after admin approval of the official transfer receipt."
                    )
                )

                Button {
                    showRulesSheet = false
                } label: {
                    Text(language.tr("إغلاق", "Close"))
                        .font(YabaTypography.titleSmallExtraBold)
                        .foregroundColor(CaptainColors.cream)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .padding(.top, 8)
                }
            }
            .padding(20)
        }
        .background(CaptainColors.surface.ignoresSafeArea())
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private var contactSheetView: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(language.tr("تواصل معنا والدعم", "Contact & Support"))
                .font(YabaTypography.headlineSmall)
                .foregroundColor(CaptainColors.textPrimary)

            Text(
                language.tr(
                    "يمكنك التواصل مع فريق دعم يابة مباشرة عبر نظام تذاكر الدعم داخل التطبيق ومتابعة الردود الفورية من الإدارة.",
                    "Contact the YABA support team directly via the in-app support ticket system for fast admin responses."
                )
            )
            .font(YabaTypography.bodyMedium)
            .foregroundColor(CaptainColors.textPrimary)

            Text(
                language.tr(
                    "قنوات التواصل الهاتفية والاجتماعية الرسمية تظهر هنا تلقائياً عند اعتمادها وتفعيلها في إعدادات الخادم.",
                    "Official phone and social channels appear here once enabled by server configuration."
                )
            )
            .font(YabaTypography.bodySmall)
            .foregroundColor(CaptainColors.textMuted)

            Button {
                showContactSheet = false
                store.activeDestination = .support
            } label: {
                Text(language.tr("فتح تذاكر الدعم الفني", "Open Support Tickets"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(CaptainColors.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.card))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cardBorder, lineWidth: 1))
            }

            Button {
                showContactSheet = false
                showPrivacySheet = true
            } label: {
                Text(language.tr("سياسة الخصوصية والشروط", "Privacy Policy & Terms"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(CaptainColors.textPrimary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.bgDeep))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cardBorder, lineWidth: 1))
            }

            Spacer()

            Button {
                showContactSheet = false
            } label: {
                Text(language.tr("إغلاق", "Close"))
                    .font(YabaTypography.titleSmallExtraBold)
                    .foregroundColor(CaptainColors.cream)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(20)
        .background(CaptainColors.surface.ignoresSafeArea())
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private var tierDetailsSheetView: some View {
        let tier = store.tierStatus.tier
        return NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    CaptainDarkCard {
                        CaptainAccountingRow(
                            label: language.tr("المستوى الفعّال", "Effective Tier"),
                            value: tier.effectiveTierNameAr,
                            valueColor: CaptainColors.cream,
                            isBold: true
                        )
                        CaptainAccountingRow(
                            label: language.tr("الرحلات المكتملة", "Completed Trips"),
                            value: "\(tier.progress.tripsDone) / \(tier.progress.tripsTarget)"
                        )
                        CaptainAccountingRow(
                            label: language.tr("نسبة الالتزام", "Commitment"),
                            value: "\(Int(tier.commitmentPct))%",
                            valueColor: CaptainColors.greenBright
                        )
                    }
                    if !tier.currentBenefitsAr.isEmpty {
                        CaptainDarkCard {
                            Text(language.tr("مزايا مستواك الحالي", "Current Benefits"))
                                .font(YabaTypography.titleSmallExtraBold)
                                .foregroundColor(CaptainColors.cream)
                            ForEach(tier.currentBenefitsAr, id: \.self) { b in
                                Text("• \(b)")
                                    .font(YabaTypography.bodyMedium)
                                    .foregroundColor(CaptainColors.textPrimary)
                            }
                        }
                    }
                }
                .padding(16)
            }
            .background(CaptainColors.bgDeep.ignoresSafeArea())
            .navigationTitle(language.tr("تفاصيل مستويات يابة", "YABA Captain Tiers"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.tr("إغلاق", "Close")) { showTierDetails = false }
                }
            }
        }
        .environment(\.layoutDirection, language.layoutDirection)
    }

    private func legalSection(title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(YabaTypography.titleMediumExtraBold)
                .foregroundColor(CaptainColors.textPrimary)
            Text(body)
                .font(YabaTypography.bodyMedium)
                .foregroundColor(CaptainColors.textMuted)
        }
    }
}
