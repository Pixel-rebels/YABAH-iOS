import Foundation
import SwiftUI
import UIKit
import YabaCore

/// Supported external turn-by-turn navigation apps for YabaCaptain iOS.
enum CaptainExternalNavApp: String, CaseIterable, Identifiable {
    case googleMaps = "google_maps"
    case waze = "waze"
    case darbuna = "darbuna"
    case appleMaps = "apple_maps"

    var id: String { rawValue }

    func localizedName(_ language: YabaAppLanguage) -> String {
        switch self {
        case .googleMaps:
            return language.tr("خرائط كوكل", "Google Maps", "نەخشەی گووگڵ")
        case .waze:
            return language.tr("ويز (Waze)", "Waze", "وێز (Waze)")
        case .darbuna:
            return language.tr("دربونة", "Darbuna", "دەربوونە")
        case .appleMaps:
            return language.tr("خرائط أبل", "Apple Maps", "نەخشەی ئەپڵ")
        }
    }

    func subtitle(_ language: YabaAppLanguage) -> String {
        switch self {
        case .googleMaps:
            return language.tr("توجيه صوتي مباشر عبر Google Maps", "Turn-by-turn via Google Maps", "ڕێنمایی دەنگی بە Google Maps")
        case .waze:
            return language.tr("تنبيهات الازدحام والطرق عبر Waze", "Live traffic alerts via Waze", "ئاگاداری قەرەباڵغی بە Waze")
        case .darbuna:
            return language.tr("تطبيق الملاحة العراقي (دربونة)", "Iraqi navigation app (Darbuna)", "ئەپی نەخشەی عێراقی (دەربوونە)")
        case .appleMaps:
            return language.tr("خرائط آيفون المدمجة", "Built-in iPhone navigation", "نەخشەی سەر ئایفۆن")
        }
    }

    var systemImage: String {
        switch self {
        case .googleMaps: return "map.fill"
        case .waze: return "car.fill"
        case .darbuna: return "location.north.circle.fill"
        case .appleMaps: return "safari.fill"
        }
    }

    @MainActor
    var isInstalled: Bool {
        switch self {
        case .googleMaps:
            return URL(string: "comgooglemaps://").map { UIApplication.shared.canOpenURL($0) } ?? false
        case .waze:
            return URL(string: "waze://").map { UIApplication.shared.canOpenURL($0) } ?? false
        case .darbuna:
            let primary = URL(string: "darbuna://").map { UIApplication.shared.canOpenURL($0) } ?? false
            let alt = URL(string: "iq.darbuna.app://").map { UIApplication.shared.canOpenURL($0) } ?? false
            return primary || alt
        case .appleMaps:
            return true
        }
    }
}

struct CaptainNavigationTarget: Identifiable, Equatable {
    let id = UUID()
    let lat: Double
    let lng: Double
    let label: String?
}

@MainActor
final class CaptainNavigationManager: ObservableObject {
    static let shared = CaptainNavigationManager()
    private static let defaultsKey = "yaba_captain_preferred_nav_app"
    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    @Published var preferredApp: CaptainExternalNavApp? {
        didSet {
            if let preferredApp {
                UserDefaults.standard.set(preferredApp.rawValue, forKey: Self.defaultsKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.defaultsKey)
            }
        }
    }

    @Published var pendingTarget: CaptainNavigationTarget?
    @Published var darbunaUnavailableTarget: CaptainNavigationTarget?

    private init() {
        if let raw = UserDefaults.standard.string(forKey: Self.defaultsKey),
           let app = CaptainExternalNavApp(rawValue: raw) {
            self.preferredApp = app
        } else {
            self.preferredApp = nil
        }
    }

    /// Strict numerical boundary validation + US POSIX formatting to prevent URL scheme injection or localized decimal issues.
    static func validatedCoordinates(lat: Double, lng: Double) -> (lat: String, lng: String)? {
        guard lat.isFinite, lng.isFinite,
              (-90.0...90.0).contains(lat),
              (-180.0...180.0).contains(lng),
              !(abs(lat) < 0.000001 && abs(lng) < 0.000001) else {
            return nil
        }
        let latStr = String(format: "%.6f", locale: posixLocale, lat)
        let lngStr = String(format: "%.6f", locale: posixLocale, lng)
        return (latStr, lngStr)
    }

    func requestNavigation(lat: Double, lng: Double, label: String? = nil) {
        guard Self.validatedCoordinates(lat: lat, lng: lng) != nil else { return }
        let target = CaptainNavigationTarget(lat: lat, lng: lng, label: label)
        if let preferred = preferredApp {
            launch(app: preferred, target: target)
        } else {
            pendingTarget = target
        }
    }

    func openChooser(lat: Double, lng: Double, label: String? = nil) {
        guard Self.validatedCoordinates(lat: lat, lng: lng) != nil else { return }
        pendingTarget = CaptainNavigationTarget(lat: lat, lng: lng, label: label)
    }

    func selectAndLaunch(_ app: CaptainExternalNavApp, target: CaptainNavigationTarget, saveAsDefault: Bool) {
        if saveAsDefault {
            preferredApp = app
        }
        pendingTarget = nil
        launch(app: app, target: target)
    }

    func launch(app: CaptainExternalNavApp, target: CaptainNavigationTarget) {
        guard let coords = Self.validatedCoordinates(lat: target.lat, lng: target.lng) else { return }
        let latStr = coords.lat
        let lngStr = coords.lng

        switch app {
        case .googleMaps:
            if let schemeUrl = URL(string: "comgooglemaps://?daddr=\(latStr),\(lngStr)&directionsmode=driving"),
               UIApplication.shared.canOpenURL(schemeUrl) {
                UIApplication.shared.open(schemeUrl)
            } else if let webUrl = URL(string: "https://www.google.com/maps/dir/?api=1&destination=\(latStr),\(lngStr)") {
                UIApplication.shared.open(webUrl)
            }

        case .waze:
            if let schemeUrl = URL(string: "waze://?ll=\(latStr),\(lngStr)&navigate=yes"),
               UIApplication.shared.canOpenURL(schemeUrl) {
                UIApplication.shared.open(schemeUrl)
            } else if let webUrl = URL(string: "https://waze.com/ul?ll=\(latStr),\(lngStr)&navigate=yes") {
                UIApplication.shared.open(webUrl)
            }

        case .darbuna:
            let candidateUrls = [
                URL(string: "darbuna://?daddr=\(latStr),\(lngStr)"),
                URL(string: "iq.darbuna.app://?daddr=\(latStr),\(lngStr)"),
                URL(string: "darbuna://")
            ].compactMap { $0 }

            if let installedUrl = candidateUrls.first(where: { UIApplication.shared.canOpenURL($0) }) {
                UIApplication.shared.open(installedUrl)
            } else {
                // Darbuna is not installed or doesn't expose a direct scheme handler
                darbunaUnavailableTarget = target
            }

        case .appleMaps:
            if let url = URL(string: "https://maps.apple.com/?daddr=\(latStr),\(lngStr)&dirflg=d") {
                UIApplication.shared.open(url)
            }
        }
    }

    func openDarbunaStorePage() {
        if let appStoreUrl = URL(string: "https://apps.apple.com/search?term=darbuna") {
            UIApplication.shared.open(appStoreUrl)
        }
    }
}

struct CaptainNavigationChooserSheet: View {
    @Environment(\.yabaLanguage) private var language
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var manager = CaptainNavigationManager.shared

    /// Nil when opened from Captain Settings (preference selection only).
    let target: CaptainNavigationTarget?

    @State private var alwaysSetDefault: Bool

    init(target: CaptainNavigationTarget?) {
        self.target = target
        _alwaysSetDefault = State(initialValue: CaptainNavigationManager.shared.preferredApp == nil)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 10) {
                Image(systemName: "location.north.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(CaptainColors.cream)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(CaptainColors.card))
                VStack(alignment: .leading, spacing: 2) {
                    Text(
                        target == nil
                            ? language.tr("تطبيق الملاحة المفضل", "Preferred Navigation App", "ئەپی نەخشەی دڵخواز")
                            : language.tr("اختر تطبيق التوجيه", "Choose Navigation App", "ئەپی ڕێپیشاندەر هەڵبژێرە")
                    )
                    .font(YabaTypography.titleMediumExtraBold)
                    .foregroundColor(CaptainColors.textPrimary)
                    if let label = target?.label, !label.isEmpty {
                        Text(label)
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(CaptainColors.textMuted)
                            .lineLimit(1)
                    } else {
                        Text(language.tr("وجّه رحلتك عبر التطبيق الذي تفضله", "Navigate trips using your preferred map app", "گەشتەکەت بە ئەپی دڵخوازی خۆت ئاراستە بکە"))
                            .font(YabaTypography.bodySmall)
                            .foregroundColor(CaptainColors.textMuted)
                    }
                }
                Spacer()
            }

            VStack(spacing: 10) {
                ForEach(CaptainExternalNavApp.allCases) { app in
                    let installed = app.isInstalled
                    let isDefault = manager.preferredApp == app
                    Button {
                        CaptainSoundManager.shared.playInteractiveTap()
                        if let target {
                            manager.selectAndLaunch(app, target: target, saveAsDefault: alwaysSetDefault)
                        } else {
                            manager.preferredApp = app
                        }
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: app.systemImage)
                                .font(.system(size: 17, weight: .bold))
                                .foregroundColor(isDefault ? CaptainColors.creamDarkInk : CaptainColors.cream)
                                .frame(width: 40, height: 40)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(isDefault ? CaptainColors.cream : CaptainColors.bgDeep)
                                )

                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(app.localizedName(language))
                                        .font(YabaTypography.titleSmallExtraBold)
                                        .foregroundColor(CaptainColors.textPrimary)
                                    if installed {
                                        Text(language.tr("مثبت", "Installed", "دامەزراوە"))
                                            .font(YabaTypography.labelSmallBold)
                                            .foregroundColor(CaptainColors.greenBright)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(CaptainColors.greenTintBg))
                                            .overlay(Capsule().stroke(CaptainColors.greenBorder, lineWidth: 1))
                                    }
                                }
                                Text(app.subtitle(language))
                                    .font(YabaTypography.bodySmall)
                                    .foregroundColor(CaptainColors.textMuted)
                                    .lineLimit(1)
                            }

                            Spacer()

                            if isDefault {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundColor(CaptainColors.greenBright)
                            } else {
                                Image(systemName: language.isRTL ? "chevron.left" : "chevron.right")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(CaptainColors.textMuted)
                            }
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(isDefault ? CaptainColors.greenTintBg.opacity(0.65) : CaptainColors.card)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(isDefault ? CaptainColors.greenBorder : CaptainColors.cardBorder, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }

            if target != nil {
                Toggle(isOn: $alwaysSetDefault) {
                    Text(language.tr("تعيين كافتراضي دائماً", "Always set as default", "بیکە بە هەمیشەیی سەرەکی"))
                        .font(YabaTypography.bodyMediumBold)
                        .foregroundColor(CaptainColors.textPrimary)
                }
                .tint(CaptainColors.greenSwitch)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.card))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cardBorder, lineWidth: 1))
            } else if manager.preferredApp != nil {
                Button {
                    CaptainSoundManager.shared.playInteractiveTap()
                    manager.preferredApp = nil
                    dismiss()
                } label: {
                    Text(language.tr("إلغاء الافتراضي (السؤال عند كل رحلة)", "Clear default (Ask every trip)", "سڕینەوەی سەرەکی (پرسیار لە هەموو گەشتێک)"))
                        .font(YabaTypography.labelLargeBold)
                        .foregroundColor(CaptainColors.cream)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(RoundedRectangle(cornerRadius: 12).fill(CaptainColors.card))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(CaptainColors.cardBorder, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(CaptainColors.surface.ignoresSafeArea())
        .environment(\.layoutDirection, language.layoutDirection)
    }
}
