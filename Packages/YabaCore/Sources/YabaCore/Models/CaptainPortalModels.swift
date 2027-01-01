import Foundation

// MARK: - Navigation Destinations

public enum CaptainHubDestination: String, CaseIterable, Codable, Sendable, Hashable {
    case homeRadar
    case earnings
    case tripHistory
    case notifications
    case wallet
    case subscriptions
    case portalAndDocs
    case challengesAndDemand
    case medals
    case vehicleAndProfile
    case violations
    case support
    case profileAndSettings
}

// MARK: - Asia/Baghdad Calendar & Formatting Helpers

public enum BaghdadPeriodClock {
    private static let baghdadTimeZone: TimeZone =
        TimeZone(identifier: "Asia/Baghdad")
        ?? TimeZone(secondsFromGMT: 3 * 3600)
        ?? .current

    private static var baghdadCalendar: Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = baghdadTimeZone
        return cal
    }

    public static func parseIsoDate(_ iso: String?) -> Date? {
        guard let raw = iso?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f1.date(from: raw) { return d }

        let f2 = ISO8601DateFormatter()
        f2.formatOptions = [.withInternetDateTime]
        if let d = f2.date(from: raw) { return d }

        let f3 = DateFormatter()
        f3.locale = Locale(identifier: "en_US_POSIX")
        f3.timeZone = baghdadTimeZone
        for fmt in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"] {
            f3.dateFormat = fmt
            if let d = f3.date(from: String(raw.prefix(fmt.count))) {
                return d
            }
        }
        return nil
    }

    public static func formatBaghdadIsoTime(_ iso: String?) -> String {
        guard let raw = iso?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return ""
        }
        if let d = parseIsoDate(raw) {
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.timeZone = baghdadTimeZone
            fmt.dateFormat = "HH:mm"
            return fmt.string(from: d)
        }
        if raw.count >= 16 {
            let start = raw.index(raw.startIndex, offsetBy: 11)
            let end = raw.index(raw.startIndex, offsetBy: 16)
            return String(raw[start..<end])
        }
        return ""
    }

    public static func formatBaghdadIsoDateTime(_ iso: String?) -> String {
        guard let raw = iso?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return ""
        }
        if let d = parseIsoDate(raw) {
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.timeZone = baghdadTimeZone
            fmt.dateFormat = "yyyy-MM-dd · HH:mm"
            return fmt.string(from: d)
        }
        return String(raw.replacingOccurrences(of: "T", with: " · ").prefix(18))
    }

    public static func formatBaghdadDateSlash(_ iso: String?) -> String {
        guard let raw = iso?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return "—"
        }
        if let d = parseIsoDate(raw) {
            let fmt = DateFormatter()
            fmt.locale = Locale(identifier: "en_US_POSIX")
            fmt.timeZone = baghdadTimeZone
            fmt.dateFormat = "yyyy/MM/dd"
            return fmt.string(from: d)
        }
        return String(raw.prefix(10)).replacingOccurrences(of: "-", with: "/")
    }

    public static func formatBaghdadDate(_ date: Date, language: YabaAppLanguage) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.timeZone = baghdadTimeZone
        fmt.dateFormat = "yyyy/MM/dd"
        return fmt.string(from: date)
    }

    private final class FormatterCache: @unchecked Sendable {
        let lock = NSLock()
        let iqdNumberFormatter: NumberFormatter = {
            let f = NumberFormatter()
            f.numberStyle = .decimal
            f.locale = Locale(identifier: "en_US_POSIX")
            return f
        }()
        let timeHHMMFormatter: DateFormatter = {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? TimeZone(secondsFromGMT: 3 * 3600) ?? .current
            f.dateFormat = "HH:mm"
            return f
        }()
    }

    private static let cache = FormatterCache()

    public static func currentTimeHHMM(now: Date = Date()) -> String {
        cache.lock.lock()
        defer { cache.lock.unlock() }
        return cache.timeHHMMFormatter.string(from: now)
    }

    public static func currentYearMonth(now: Date = Date()) -> (year: Int, month: Int) {
        let comps = baghdadCalendar.dateComponents([.year, .month], from: now)
        return (comps.year ?? 2026, comps.month ?? 1)
    }

    public static func isFutureMonth(year: Int, month: Int, now: Date = Date()) -> Bool {
        let cur = currentYearMonth(now: now)
        return year > cur.year || (year == cur.year && month > cur.month)
    }

    public static func stepMonth(year: Int, month: Int, deltaMonths: Int) -> (year: Int, month: Int) {
        var comps = DateComponents()
        comps.year = year
        comps.month = min(12, max(1, month))
        comps.day = 1
        guard let start = baghdadCalendar.date(from: comps),
              let moved = baghdadCalendar.date(byAdding: .month, value: deltaMonths, to: start) else {
            return (year, month)
        }
        let next = baghdadCalendar.dateComponents([.year, .month], from: moved)
        return (next.year ?? year, next.month ?? month)
    }

    public static func saturdayBasedFirstDayOffset(year: Int, month: Int) -> Int {
        var comps = DateComponents()
        comps.year = year
        comps.month = min(12, max(1, month))
        comps.day = 1
        guard let firstDay = baghdadCalendar.date(from: comps) else { return 0 }
        // Sunday = 1 ... Saturday = 7 -> Saturday = 0, Sunday = 1, ..., Friday = 6
        let weekday = baghdadCalendar.component(.weekday, from: firstDay)
        return weekday % 7
    }

    public static func monthName(month: Int, language: YabaAppLanguage) -> String {
        switch language {
        case .arabic:
            switch month {
            case 1: return "كانون الثاني"
            case 2: return "شباط"
            case 3: return "آذار"
            case 4: return "نيسان"
            case 5: return "أيار"
            case 6: return "حزيران"
            case 7: return "تموز"
            case 8: return "آب"
            case 9: return "أيلول"
            case 10: return "تشرين الأول"
            case 11: return "تشرين الثاني"
            case 12: return "كانون الأول"
            default: return "\(month)"
            }
        case .kurdish:
            switch month {
            case 1: return "کانوونی دووەم"
            case 2: return "شوبات"
            case 3: return "ئازار"
            case 4: return "نیسان"
            case 5: return "ئایار"
            case 6: return "حوزەیران"
            case 7: return "تەممووز"
            case 8: return "ئاب"
            case 9: return "ئەیلوول"
            case 10: return "تشرینی یەکەم"
            case 11: return "تشرینی دووەم"
            case 12: return "کانوونی یەکەم"
            default: return "\(month)"
            }
        case .english:
            switch month {
            case 1: return "January"
            case 2: return "February"
            case 3: return "March"
            case 4: return "April"
            case 5: return "May"
            case 6: return "June"
            case 7: return "July"
            case 8: return "August"
            case 9: return "September"
            case 10: return "October"
            case 11: return "November"
            case 12: return "December"
            default: return "\(month)"
            }
        }
    }

    public static func formatIqd(_ amount: Int, language: YabaAppLanguage) -> String {
        cache.lock.lock()
        let digits = cache.iqdNumberFormatter.string(from: NSNumber(value: amount)) ?? "\(amount)"
        cache.lock.unlock()
        return language == .english ? "\(digits) IQD" : "\(digits) د.ع"
    }

    public static func compactIqd(_ amount: Int) -> String {
        if abs(amount) >= 1_000_000 {
            return String(format: "%.1fM", locale: Locale(identifier: "en_US_POSIX"), Double(amount) / 1_000_000.0)
        }
        if abs(amount) >= 1_000 {
            let k = amount / 1_000
            return "\(k)K"
        }
        return "\(amount)"
    }

    public static func daysCountText(_ days: Int, language: YabaAppLanguage) -> String {
        let safe = max(0, days)
        switch language {
        case .arabic:
            if safe == 1 { return "يوم واحد" }
            if safe == 2 { return "يومان" }
            if safe >= 3 && safe <= 10 { return "\(safe) أيام" }
            return "\(safe) يوماً"
        case .kurdish:
            return "\(safe) ڕۆژ"
        case .english:
            return safe == 1 ? "1 day" : "\(safe) days"
        }
    }

    public static func formatCountdownMMSS(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let seconds = clamped % 60
        if hours > 0 {
            return String(format: "%02d:%02d:%02d", locale: Locale(identifier: "en_US_POSIX"), hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", locale: Locale(identifier: "en_US_POSIX"), minutes, seconds)
    }

    public static func walletKindLabel(_ kind: String?, language: YabaAppLanguage) -> String {
        switch kind?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "ride_earning": return language.tr("إيراد رحلة", "Ride earning", "داهاتی گەشت")
        case "promo_compensation": return language.tr("تعويض كود خصم", "Promo compensation", "قەرەبووی کۆدی داشکاندن")
        case "topup": return language.tr("شحن رصيد", "Wallet top-up", "پڕکردنەوەی باڵانس")
        case "withdrawal": return language.tr("سحب رصيد", "Withdrawal", "ڕاکێشانی باڵانس")
        case "adjustment": return language.tr("تسوية مالية", "Financial adjustment", "ڕێکخستنی دارایی")
        case "ride_refund": return language.tr("استرداد رحلة", "Trip refund", "گەڕانەوەی کرێی گەشت")
        case "ride_payment": return language.tr("دفع رحلة", "Trip payment", "پارەدانی گەشت")
        default:
            if let k = kind?.trimmingCharacters(in: .whitespacesAndNewlines), !k.isEmpty { return k }
            return language.tr("حركة مالية", "Transaction", "مامەڵەی دارایی")
        }
    }
}

// MARK: - Captain Status, Vehicle & Subscription State

public struct CaptainVehicleInfo: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let make: String
    public let model: String
    public let year: Int
    public let plateNumber: String
    public let colorAr: String
    public let vehicleClass: String
    public let seatCount: Int
    public let isActive: Bool
    public let status: String
    public let verifiedBodyStyle: String?
    public let verifiedColorCode: String?
    public let markerIcon: String?

    public init(
        id: String = "",
        make: String = "",
        model: String = "",
        year: Int = 0,
        plateNumber: String = "",
        colorAr: String = "",
        vehicleClass: String = "taxi",
        seatCount: Int = 4,
        isActive: Bool = false,
        status: String = "pending_review",
        verifiedBodyStyle: String? = nil,
        verifiedColorCode: String? = nil,
        markerIcon: String? = nil
    ) {
        self.id = id
        self.make = make
        self.model = model
        self.year = year
        self.plateNumber = plateNumber
        self.colorAr = colorAr
        self.vehicleClass = vehicleClass
        self.seatCount = seatCount
        self.isActive = isActive
        self.status = status
        self.verifiedBodyStyle = verifiedBodyStyle
        self.verifiedColorCode = verifiedColorCode
        self.markerIcon = markerIcon
    }

    enum CodingKeys: String, CodingKey {
        case id, make, model, year
        case manufactureYear = "manufacture_year"
        case plate
        case plateNumber = "plate_number"
        case color
        case colorAr = "color_ar"
        case type
        case vehicleClass = "vehicle_class"
        case seatCount = "seat_count"
        case isActive = "is_active"
        case status
        case verifiedBodyStyle = "verified_body_style"
        case verifiedColorCode = "verified_color_code"
        case markerIcon = "marker_icon"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? ""
        self.make = c.decodeNonBlankStringIfPresent(forKey: .make) ?? ""
        self.model = c.decodeNonBlankStringIfPresent(forKey: .model) ?? ""
        self.year = c.decodeFlexibleIntIfPresent(forKey: .manufactureYear)
            ?? c.decodeFlexibleIntIfPresent(forKey: .year)
            ?? 0
        self.plateNumber = c.decodeNonBlankStringIfPresent(forKey: .plate)
            ?? c.decodeNonBlankStringIfPresent(forKey: .plateNumber)
            ?? ""
        self.colorAr = c.decodeNonBlankStringIfPresent(forKey: .colorAr)
            ?? c.decodeNonBlankStringIfPresent(forKey: .color)
            ?? ""
        self.vehicleClass = c.decodeNonBlankStringIfPresent(forKey: .type)
            ?? c.decodeNonBlankStringIfPresent(forKey: .vehicleClass)
            ?? "taxi"
        self.seatCount = max(1, c.decodeFlexibleIntIfPresent(forKey: .seatCount) ?? 4)
        let st = c.decodeNonBlankStringIfPresent(forKey: .status) ?? ""
        self.status = st.isEmpty ? "pending_review" : st
        if !st.isEmpty {
            self.isActive = st.lowercased() == "approved"
        } else {
            self.isActive = c.decodeFlexibleBoolIfPresent(forKey: .isActive) ?? false
        }
        self.verifiedBodyStyle = c.decodeNonBlankStringIfPresent(forKey: .verifiedBodyStyle)
        self.verifiedColorCode = c.decodeNonBlankStringIfPresent(forKey: .verifiedColorCode)
        self.markerIcon = c.decodeNonBlankStringIfPresent(forKey: .markerIcon)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(make, forKey: .make)
        try c.encode(model, forKey: .model)
        try c.encode(year, forKey: .year)
        try c.encode(plateNumber, forKey: .plateNumber)
        try c.encode(colorAr, forKey: .colorAr)
        try c.encode(vehicleClass, forKey: .vehicleClass)
        try c.encode(seatCount, forKey: .seatCount)
        try c.encode(isActive, forKey: .isActive)
        try c.encode(status, forKey: .status)
    }
}

public struct CaptainSubscriptionInfo: Codable, Sendable, Equatable {
    public let status: String
    public let endsAtIso: String?
    public let planId: String?
    public let planNameAr: String?

    public init(status: String, endsAtIso: String?, planId: String?, planNameAr: String? = nil) {
        self.status = status
        self.endsAtIso = endsAtIso
        self.planId = planId
        self.planNameAr = planNameAr
    }

    public var endsAtDate: Date? {
        BaghdadPeriodClock.parseIsoDate(endsAtIso)
    }

    enum CodingKeys: String, CodingKey {
        case status
        case endsAt = "ends_at"
        case planId = "plan_id"
        case planNameAr = "plan_name_ar"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.status = c.decodeNonBlankStringIfPresent(forKey: .status) ?? "none"
        self.endsAtIso = c.decodeNonBlankStringIfPresent(forKey: .endsAt)
        self.planId = c.decodeNonBlankStringIfPresent(forKey: .planId)
        self.planNameAr = c.decodeNonBlankStringIfPresent(forKey: .planNameAr)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(status, forKey: .status)
        try c.encodeIfPresent(endsAtIso, forKey: .endsAt)
        try c.encodeIfPresent(planId, forKey: .planId)
        try c.encodeIfPresent(planNameAr, forKey: .planNameAr)
    }
}

public struct CaptainTrialInfo: Codable, Sendable, Equatable {
    public let startedAtIso: String?
    public let endsAtIso: String?
    public let days: Int
    public let serverDaysLeft: Int
    public let isRunning: Bool

    public init(
        startedAtIso: String? = nil,
        endsAtIso: String? = nil,
        days: Int = 7,
        serverDaysLeft: Int = 0,
        isRunning: Bool = false
    ) {
        self.startedAtIso = startedAtIso
        self.endsAtIso = endsAtIso
        self.days = days
        self.serverDaysLeft = serverDaysLeft
        self.isRunning = isRunning
    }

    enum CodingKeys: String, CodingKey {
        case startedAt = "started_at"
        case endsAt = "ends_at"
        case days
        case daysLeft = "days_left"
        case isRunning = "is_running"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.startedAtIso = c.decodeNonBlankStringIfPresent(forKey: .startedAt)
        self.endsAtIso = c.decodeNonBlankStringIfPresent(forKey: .endsAt)
        self.days = max(1, c.decodeFlexibleIntIfPresent(forKey: .days) ?? 7)
        self.serverDaysLeft = max(0, c.decodeFlexibleIntIfPresent(forKey: .daysLeft) ?? 0)
        self.isRunning = c.decodeFlexibleBoolIfPresent(forKey: .isRunning) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeIfPresent(startedAtIso, forKey: .startedAt)
        try c.encodeIfPresent(endsAtIso, forKey: .endsAt)
        try c.encode(days, forKey: .days)
        try c.encode(serverDaysLeft, forKey: .daysLeft)
        try c.encode(isRunning, forKey: .isRunning)
    }
}

public enum CaptainSubscriptionPhase: Sendable, Equatable {
    case trial(daysLeft: Int, endsAt: Date, totalDays: Int, progress: Double)
    case activePaid(endsAt: Date, daysLeft: Int)
    case expired(wasTrial: Bool, endedAt: Date?)
    case none
}

public enum CaptainSubscriptionRules {
    public static func daysLeft(until endsAt: Date, from now: Date = Date()) -> Int {
        let diff = endsAt.timeIntervalSince(now)
        if diff <= 0 { return 0 }
        return max(1, Int(ceil(diff / 86_400.0)))
    }

    public static func phase(
        subscription: CaptainSubscriptionInfo?,
        trial: CaptainTrialInfo?,
        now: Date = Date()
    ) -> CaptainSubscriptionPhase {
        if let sub = subscription,
           let ends = sub.endsAtDate,
           ends > now,
           ["trial", "active"].contains(sub.status.lowercased()) {
            let isTrial = sub.status.lowercased() == "trial" || (sub.planId == nil && trial != nullIfNil(trial))
            if isTrial {
                let total = max(1, trial?.days ?? 7)
                let start = BaghdadPeriodClock.parseIsoDate(trial?.startedAtIso)
                    ?? ends.addingTimeInterval(-TimeInterval(total) * 86_400.0)
                let span = max(1.0, ends.timeIntervalSince(start))
                let progress = min(1.0, max(0.0, now.timeIntervalSince(start) / span))
                return .trial(daysLeft: daysLeft(until: ends, from: now), endsAt: ends, totalDays: total, progress: progress)
            } else {
                return .activePaid(endsAt: ends, daysLeft: daysLeft(until: ends, from: now))
            }
        }
        if subscription == nil && trial == nil {
            return .none
        }
        let wasTrial = subscription?.planId == nil && (trial != nil || subscription?.status.lowercased() == "trial")
        let ended = subscription?.endsAtDate ?? BaghdadPeriodClock.parseIsoDate(trial?.endsAtIso)
        return .expired(wasTrial: wasTrial, endedAt: ended)
    }

    private static func nullIfNil(_ trial: CaptainTrialInfo?) -> CaptainTrialInfo? { trial }

    public static func receiptObjectPath(userId: String, uuid: String = UUID().uuidString, ext: String) -> String {
        "\(userId)/subscriptions/\(uuid).\(ext)"
    }

    public static func cleanReference(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return String(trimmed.prefix(60))
    }
}

public struct CaptainTemporaryRestriction: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let status: String
    public let levelNumber: Int
    public let violationCount: Int
    public let pointsTotal: Int
    public let durationMinutes: Int
    public let startsAtIso: String?
    public let expiresAtIso: String?
    public let remainingSeconds: Int
    public let reasonCode: String?
    public let reasonAr: String?
    public let tripId: String?
    public let requiresAdminReview: Bool
    public let appealStatus: String?
    public let appealId: String?

    public var isActive: Bool {
        status.lowercased() == "active" && remainingSeconds > 0
    }

    enum CodingKeys: String, CodingKey {
        case id, status
        case levelNumber = "level_number"
        case violationCount = "violation_count"
        case pointsTotal = "points_total"
        case durationMinutes = "duration_minutes"
        case startsAtIso = "starts_at"
        case expiresAtIso = "expires_at"
        case remainingSeconds = "remaining_seconds"
        case reasonCode = "reason_code"
        case reasonAr = "reason_ar"
        case tripId = "trip_id"
        case requiresAdminReview = "requires_admin_review"
        case appealStatus = "appeal_status"
        case appealId = "appeal_id"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.status = c.decodeNonBlankStringIfPresent(forKey: .status) ?? "active"
        self.levelNumber = max(1, c.decodeFlexibleIntIfPresent(forKey: .levelNumber) ?? 1)
        self.violationCount = max(0, c.decodeFlexibleIntIfPresent(forKey: .violationCount) ?? 0)
        self.pointsTotal = max(0, c.decodeFlexibleIntIfPresent(forKey: .pointsTotal) ?? 0)
        self.durationMinutes = max(0, c.decodeFlexibleIntIfPresent(forKey: .durationMinutes) ?? 0)
        self.startsAtIso = c.decodeNonBlankStringIfPresent(forKey: .startsAtIso)
        self.expiresAtIso = c.decodeNonBlankStringIfPresent(forKey: .expiresAtIso)
        self.remainingSeconds = max(0, c.decodeFlexibleIntIfPresent(forKey: .remainingSeconds) ?? 0)
        self.reasonCode = c.decodeNonBlankStringIfPresent(forKey: .reasonCode)
        self.reasonAr = c.decodeNonBlankStringIfPresent(forKey: .reasonAr)
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId)
        self.requiresAdminReview = c.decodeFlexibleBoolIfPresent(forKey: .requiresAdminReview) ?? false
        self.appealStatus = c.decodeNonBlankStringIfPresent(forKey: .appealStatus)
        self.appealId = c.decodeNonBlankStringIfPresent(forKey: .appealId)
    }
}

public struct CaptainViolationRecord: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tripId: String?
    public let violationType: String
    public let reasonCode: String?
    public let reasonAr: String?
    public let points: Int
    public let createdAtIso: String?
    public let stage: String?

    enum CodingKeys: String, CodingKey {
        case id
        case tripId = "trip_id"
        case violationType = "violation_type"
        case eventType = "event_type"
        case reasonCode = "reason_code"
        case reasonAr = "reason_ar"
        case descriptionAr = "description_ar"
        case points
        case pointsAwarded = "points_awarded"
        case createdAtIso = "created_at"
        case tripStage = "trip_stage"
        case stage
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId)
        self.violationType = c.decodeNonBlankStringIfPresent(forKey: .violationType)
            ?? c.decodeNonBlankStringIfPresent(forKey: .eventType)
            ?? ""
        self.reasonCode = c.decodeNonBlankStringIfPresent(forKey: .reasonCode)
        self.reasonAr = c.decodeNonBlankStringIfPresent(forKey: .reasonAr)
            ?? c.decodeNonBlankStringIfPresent(forKey: .descriptionAr)
        self.points = c.decodeFlexibleIntIfPresent(forKey: .points)
            ?? c.decodeFlexibleIntIfPresent(forKey: .pointsAwarded)
            ?? 0
        self.createdAtIso = c.decodeNonBlankStringIfPresent(forKey: .createdAtIso)
        self.stage = c.decodeNonBlankStringIfPresent(forKey: .tripStage)
            ?? c.decodeNonBlankStringIfPresent(forKey: .stage)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(tripId, forKey: .tripId)
        try c.encode(violationType, forKey: .violationType)
        try c.encodeIfPresent(reasonCode, forKey: .reasonCode)
        try c.encodeIfPresent(reasonAr, forKey: .reasonAr)
        try c.encode(points, forKey: .points)
        try c.encodeIfPresent(createdAtIso, forKey: .createdAtIso)
        try c.encodeIfPresent(stage, forKey: .stage)
    }
}

public struct CaptainEnforcementAppeal: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let restrictionId: String?
    public let tripId: String?
    public let status: String
    public let reasonText: String
    public let adminResponseAr: String?
    public let createdAtIso: String?

    enum CodingKeys: String, CodingKey {
        case id
        case restrictionId = "restriction_id"
        case tripId = "trip_id"
        case status
        case reasonText = "reason_text"
        case reason
        case adminResponseAr = "admin_response_ar"
        case resolutionNote = "resolution_note"
        case createdAtIso = "created_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.restrictionId = c.decodeNonBlankStringIfPresent(forKey: .restrictionId)
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId)
        self.status = c.decodeNonBlankStringIfPresent(forKey: .status) ?? "pending"
        self.reasonText = c.decodeNonBlankStringIfPresent(forKey: .reasonText)
            ?? c.decodeNonBlankStringIfPresent(forKey: .reason)
            ?? ""
        self.adminResponseAr = c.decodeNonBlankStringIfPresent(forKey: .adminResponseAr)
            ?? c.decodeNonBlankStringIfPresent(forKey: .resolutionNote)
        self.createdAtIso = c.decodeNonBlankStringIfPresent(forKey: .createdAtIso)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(restrictionId, forKey: .restrictionId)
        try c.encodeIfPresent(tripId, forKey: .tripId)
        try c.encode(status, forKey: .status)
        try c.encode(reasonText, forKey: .reasonText)
        try c.encodeIfPresent(adminResponseAr, forKey: .adminResponseAr)
        try c.encodeIfPresent(createdAtIso, forKey: .createdAtIso)
    }
}

public struct CaptainProfileStatus: Sendable, Equatable {
    public let userId: String
    public let fullName: String
    public let phone: String
    public let isPhoneVerified: Bool
    public let approvalStatus: String
    public let operationalEligible: Bool
    public let activeVehicle: CaptainVehicleInfo?
    public let subscriptionStatus: String
    public let subscriptionPlanNameAr: String
    public let subscriptionExpiresAtAr: String
    public let walletBalanceIqd: Int
    public let isOnline: Bool
    public let vehicleStatus: String?
    public let blockingReasons: [String]
    public let subscription: CaptainSubscriptionInfo?
    public let trial: CaptainTrialInfo?
    public let pendingSubscriptionRequest: Bool
    public let ratingCount: Int
    public let ratingAvg: Double?
    public let captainClassification: String
    public let acceptanceRatePct: Int
    public let temporaryRestriction: CaptainTemporaryRestriction?

    public init(
        userId: String = "",
        fullName: String = "كابتن يابة",
        phone: String = "",
        isPhoneVerified: Bool = false,
        approvalStatus: String = "pending_review",
        operationalEligible: Bool = false,
        activeVehicle: CaptainVehicleInfo? = nil,
        subscriptionStatus: String = "none",
        subscriptionPlanNameAr: String = "الاشتراك الشهري لكابتن يابة",
        subscriptionExpiresAtAr: String = "-",
        walletBalanceIqd: Int = 0,
        isOnline: Bool = false,
        vehicleStatus: String? = nil,
        blockingReasons: [String] = [],
        subscription: CaptainSubscriptionInfo? = nil,
        trial: CaptainTrialInfo? = nil,
        pendingSubscriptionRequest: Bool = false,
        ratingCount: Int = 0,
        ratingAvg: Double? = nil,
        captainClassification: String = "unverified",
        acceptanceRatePct: Int = 100,
        temporaryRestriction: CaptainTemporaryRestriction? = nil
    ) {
        self.userId = userId
        self.fullName = fullName
        self.phone = phone
        self.isPhoneVerified = isPhoneVerified
        self.approvalStatus = approvalStatus
        self.operationalEligible = operationalEligible
        self.activeVehicle = activeVehicle
        self.subscriptionStatus = subscriptionStatus
        self.subscriptionPlanNameAr = subscriptionPlanNameAr
        self.subscriptionExpiresAtAr = subscriptionExpiresAtAr
        self.walletBalanceIqd = walletBalanceIqd
        self.isOnline = isOnline
        self.vehicleStatus = vehicleStatus
        self.blockingReasons = blockingReasons
        self.subscription = subscription
        self.trial = trial
        self.pendingSubscriptionRequest = pendingSubscriptionRequest
        self.ratingCount = ratingCount
        self.ratingAvg = ratingAvg
        self.captainClassification = captainClassification
        self.acceptanceRatePct = acceptanceRatePct
        self.temporaryRestriction = temporaryRestriction
    }
}

// MARK: - Radar Requests & Vehicle Classes

public struct RadarRequestItem: Codable, Sendable, Equatable, Identifiable {
    public var id: String { tripId }
    public let tripId: String
    public let classCode: String
    public let classNameAr: String
    public let classNameEn: String
    public let passengerCount: Int
    public let approxLat: Double
    public let approxLng: Double
    public let pickupArea: String?
    public let dropoffArea: String?
    public let distanceToPickupM: Int
    public let routeDistanceM: Int?
    public let estimatedDurationS: Int?
    public let fareIqd: Int?
    public let paymentMethod: String
    public let requestedAtIso: String?
    public let expiresAtIso: String?
    public let tripMode: TripBookingMode
    public let stopAreas: [String]
    public let passengerDisplayName: String
    public let pickupGateLabel: String?
    public let pickupLandmarkNote: String?
    public let familyRide: Bool
    public let bookingForOther: Bool
    public let radarSummaryAr: String?
    public let passengerBadges: [String]?
    public let passengerRating: Double?

    public init(
        tripId: String,
        classCode: String = "taxi",
        classNameAr: String? = nil,
        classNameEn: String? = nil,
        passengerCount: Int = 1,
        approxLat: Double,
        approxLng: Double,
        pickupArea: String? = nil,
        dropoffArea: String? = nil,
        distanceToPickupM: Int = 0,
        routeDistanceM: Int? = nil,
        estimatedDurationS: Int? = nil,
        fareIqd: Int? = nil,
        paymentMethod: String = "cash",
        requestedAtIso: String? = nil,
        expiresAtIso: String? = nil,
        tripMode: TripBookingMode = .oneWay,
        stopAreas: [String] = [],
        passengerDisplayName: String = "راكب يابه",
        pickupGateLabel: String? = nil,
        pickupLandmarkNote: String? = nil,
        familyRide: Bool = false,
        bookingForOther: Bool = false,
        radarSummaryAr: String? = nil,
        passengerBadges: [String]? = nil,
        passengerRating: Double? = nil
    ) {
        self.tripId = tripId
        self.classCode = classCode
        self.classNameAr = classNameAr ?? ((classCode == "economy" || classCode == "eco") ? "أوفر" : "تكسي")
        self.classNameEn = classNameEn ?? classCode.capitalized
        self.passengerCount = passengerCount
        self.approxLat = approxLat
        self.approxLng = approxLng
        self.pickupArea = pickupArea
        self.dropoffArea = dropoffArea
        self.distanceToPickupM = distanceToPickupM
        self.routeDistanceM = routeDistanceM
        self.estimatedDurationS = estimatedDurationS
        self.fareIqd = fareIqd
        self.paymentMethod = paymentMethod
        self.requestedAtIso = requestedAtIso
        self.expiresAtIso = expiresAtIso
        self.tripMode = tripMode
        self.stopAreas = stopAreas
        self.passengerDisplayName = passengerDisplayName
        self.pickupGateLabel = pickupGateLabel
        self.pickupLandmarkNote = pickupLandmarkNote
        self.familyRide = familyRide
        self.bookingForOther = bookingForOther
        self.radarSummaryAr = radarSummaryAr
        self.passengerBadges = passengerBadges
        self.passengerRating = passengerRating
    }

    enum CodingKeys: String, CodingKey {
        case tripId = "trip_id"
        case id
        case classCode = "vehicle_class"
        case classCodeAlt = "class_code"
        case vehicleClassCode = "vehicle_class_code"
        case classNameAr = "vehicle_class_name_ar"
        case classNameEn = "vehicle_class_name_en"
        case passengerCount = "passenger_count"
        case approxLat = "approx_pickup_lat"
        case approxLatLegacy = "approx_latitude"
        case approxLng = "approx_pickup_lng"
        case approxLngLegacy = "approx_longitude"
        case pickupLat = "pickup_latitude"
        case pickupLng = "pickup_longitude"
        case pickupArea = "pickup_area"
        case pickupAddress = "pickup_address"
        case dropoffArea = "dropoff_area"
        case dropoffAddress = "dropoff_address"
        case distanceToPickupM = "distance_to_pickup_m"
        case distanceM = "distance_m"
        case routeDistanceM = "route_distance_m"
        case estimatedDistanceM = "estimated_distance_m"
        case tripDistanceM = "trip_distance_m"
        case estimatedDurationS = "route_duration_s"
        case durationS = "duration_s"
        case estimatedDurationSecAlt = "estimated_duration_s"
        case fareIqd = "estimated_fare_iqd"
        case fareIqdAlt = "fare_iqd"
        case offeredFareIqd = "offered_fare_iqd"
        case passengerPaysIqd = "passenger_pays_iqd"
        case paymentMethod = "payment_method"
        case requestedAtIso = "requested_at"
        case expiresAtIso = "expires_at"
        case tripMode = "trip_mode"
        case stopAreas = "stop_areas"
        case passengerDisplayName = "passenger_display_name"
        case passengerName = "passenger_name"
        case pickupGateLabel = "pickup_gate_label"
        case pickupLandmarkNote = "pickup_landmark_note"
        case familyRide = "family_ride"
        case bookingForOther = "booking_for_other"
        case radarSummaryAr = "radar_summary_ar"
        case passengerBadges = "passenger_badges"
        case passengerRating = "passenger_rating"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId)
            ?? c.decodeNonBlankStringIfPresent(forKey: .id)
            ?? UUID().uuidString
        let cls = c.decodeNonBlankStringIfPresent(forKey: .vehicleClassCode)
            ?? c.decodeNonBlankStringIfPresent(forKey: .classCode)
            ?? c.decodeNonBlankStringIfPresent(forKey: .classCodeAlt)
            ?? "taxi"
        self.classCode = cls
        self.classNameAr = c.decodeNonBlankStringIfPresent(forKey: .classNameAr) ?? ((cls == "economy" || cls == "eco") ? "أوفر" : "تكسي")
        self.classNameEn = c.decodeNonBlankStringIfPresent(forKey: .classNameEn) ?? cls.capitalized
        self.passengerCount = max(1, c.decodeFlexibleIntIfPresent(forKey: .passengerCount) ?? 1)
        self.approxLat = c.decodeFlexibleDoubleIfPresent(forKey: .approxLatLegacy)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .approxLat)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .pickupLat)
            ?? GeoMath.baghdadCenter.lat
        self.approxLng = c.decodeFlexibleDoubleIfPresent(forKey: .approxLngLegacy)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .approxLng)
            ?? c.decodeFlexibleDoubleIfPresent(forKey: .pickupLng)
            ?? GeoMath.baghdadCenter.lng
        self.pickupArea = c.decodeNonBlankStringIfPresent(forKey: .pickupArea)
            ?? c.decodeNonBlankStringIfPresent(forKey: .pickupAddress)
        self.dropoffArea = c.decodeNonBlankStringIfPresent(forKey: .dropoffArea)
            ?? c.decodeNonBlankStringIfPresent(forKey: .dropoffAddress)
        self.distanceToPickupM = max(
            0,
            c.decodeFlexibleIntIfPresent(forKey: .distanceToPickupM)
                ?? c.decodeFlexibleIntIfPresent(forKey: .distanceM)
                ?? 0
        )
        let resolvedRouteDist = c.decodeFlexibleIntIfPresent(forKey: .routeDistanceM)
            ?? c.decodeFlexibleIntIfPresent(forKey: .estimatedDistanceM)
            ?? c.decodeFlexibleIntIfPresent(forKey: .tripDistanceM)
        self.routeDistanceM = resolvedRouteDist.flatMap { $0 > 0 ? $0 : nil }
        self.estimatedDurationS = c.decodeFlexibleIntIfPresent(forKey: .estimatedDurationS)
            ?? c.decodeFlexibleIntIfPresent(forKey: .durationS)
            ?? c.decodeFlexibleIntIfPresent(forKey: .estimatedDurationSecAlt)
        let resolvedFare = c.decodeFlexibleIntIfPresent(forKey: .fareIqd)
            ?? c.decodeFlexibleIntIfPresent(forKey: .fareIqdAlt)
            ?? c.decodeFlexibleIntIfPresent(forKey: .offeredFareIqd)
            ?? c.decodeFlexibleIntIfPresent(forKey: .passengerPaysIqd)
        self.fareIqd = resolvedFare.flatMap { $0 > 0 ? $0 : nil }
        self.paymentMethod = c.decodeNonBlankStringIfPresent(forKey: .paymentMethod) ?? "cash"
        self.requestedAtIso = c.decodeNonBlankStringIfPresent(forKey: .requestedAtIso)
        self.expiresAtIso = c.decodeNonBlankStringIfPresent(forKey: .expiresAtIso)
        let rawMode = c.decodeNonBlankStringIfPresent(forKey: .tripMode) ?? "one_way"
        self.tripMode = TripBookingMode(rawValue: rawMode) ?? .oneWay
        self.stopAreas = (try? c.decodeIfPresent([String].self, forKey: .stopAreas)) ?? []
        self.passengerDisplayName = c.decodeNonBlankStringIfPresent(forKey: .passengerDisplayName)
            ?? c.decodeNonBlankStringIfPresent(forKey: .passengerName)
            ?? "راكب يابة"
        self.pickupGateLabel = c.decodeNonBlankStringIfPresent(forKey: .pickupGateLabel)
        self.pickupLandmarkNote = c.decodeNonBlankStringIfPresent(forKey: .pickupLandmarkNote)
        self.familyRide = c.decodeFlexibleBoolIfPresent(forKey: .familyRide) ?? false
        self.bookingForOther = c.decodeFlexibleBoolIfPresent(forKey: .bookingForOther) ?? false
        self.radarSummaryAr = c.decodeNonBlankStringIfPresent(forKey: .radarSummaryAr)
        self.passengerBadges = try? c.decodeIfPresent([String].self, forKey: .passengerBadges)
        self.passengerRating = c.decodeFlexibleDoubleIfPresent(forKey: .passengerRating)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(tripId, forKey: .tripId)
        try c.encode(classCode, forKey: .classCode)
        try c.encode(classNameAr, forKey: .classNameAr)
        try c.encode(classNameEn, forKey: .classNameEn)
        try c.encode(passengerCount, forKey: .passengerCount)
        try c.encode(approxLat, forKey: .approxLat)
        try c.encode(approxLng, forKey: .approxLng)
        try c.encodeIfPresent(pickupArea, forKey: .pickupArea)
        try c.encodeIfPresent(dropoffArea, forKey: .dropoffArea)
        try c.encode(distanceToPickupM, forKey: .distanceToPickupM)
        try c.encodeIfPresent(routeDistanceM, forKey: .routeDistanceM)
        try c.encodeIfPresent(estimatedDurationS, forKey: .estimatedDurationS)
        try c.encodeIfPresent(fareIqd, forKey: .fareIqd)
        try c.encode(paymentMethod, forKey: .paymentMethod)
        try c.encodeIfPresent(requestedAtIso, forKey: .requestedAtIso)
        try c.encodeIfPresent(expiresAtIso, forKey: .expiresAtIso)
        try c.encode(tripMode.rawValue, forKey: .tripMode)
        try c.encode(stopAreas, forKey: .stopAreas)
        try c.encode(passengerDisplayName, forKey: .passengerDisplayName)
        try c.encodeIfPresent(pickupGateLabel, forKey: .pickupGateLabel)
        try c.encodeIfPresent(pickupLandmarkNote, forKey: .pickupLandmarkNote)
        try c.encode(familyRide, forKey: .familyRide)
        try c.encode(bookingForOther, forKey: .bookingForOther)
        try c.encodeIfPresent(radarSummaryAr, forKey: .radarSummaryAr)
        try c.encodeIfPresent(passengerBadges, forKey: .passengerBadges)
        try c.encodeIfPresent(passengerRating, forKey: .passengerRating)
    }
}

public struct RadarClassOption: Codable, Sendable, Equatable, Identifiable {
    public var id: String { code }
    public let code: String
    public let nameAr: String
    public let nameEn: String
    public let maxPassengers: Int
    public let selected: Bool

    public init(code: String, nameAr: String, nameEn: String, maxPassengers: Int, selected: Bool) {
        self.code = code
        self.nameAr = nameAr
        self.nameEn = nameEn
        self.maxPassengers = maxPassengers
        self.selected = selected
    }

    enum CodingKeys: String, CodingKey {
        case code
        case nameAr = "name_ar"
        case nameEn = "name_en"
        case maxPassengers = "max_passengers"
        case selected
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let codeVal = c.decodeNonBlankStringIfPresent(forKey: .code) ?? "taxi"
        self.code = codeVal
        self.nameAr = c.decodeNonBlankStringIfPresent(forKey: .nameAr) ?? codeVal
        self.nameEn = c.decodeNonBlankStringIfPresent(forKey: .nameEn) ?? codeVal
        self.maxPassengers = max(1, c.decodeFlexibleIntIfPresent(forKey: .maxPassengers) ?? 4)
        self.selected = c.decodeFlexibleBoolIfPresent(forKey: .selected) ?? false
    }
}

public struct RadarClassesSnapshot: Sendable, Equatable {
    public let vehicleLabel: String?
    public let seatCount: Int?
    public let allSelected: Bool
    public let classes: [RadarClassOption]

    public var selectedCodes: [String] {
        classes.filter(\.selected).map(\.code)
    }

    public init(
        vehicleLabel: String? = nil,
        seatCount: Int? = 4,
        allSelected: Bool = true,
        classes: [RadarClassOption] = []
    ) {
        self.vehicleLabel = vehicleLabel
        self.seatCount = seatCount
        self.allSelected = allSelected
        self.classes = classes
    }
}

public struct RadarSnapshot: Sendable, Equatable {
    public let requests: [RadarRequestItem]
    public let radiusM: Int?
    public let restricted: Bool
    public let restriction: CaptainTemporaryRestriction?

    public init(
        requests: [RadarRequestItem] = [],
        radiusM: Int? = nil,
        restricted: Bool = false,
        restriction: CaptainTemporaryRestriction? = nil
    ) {
        self.requests = requests
        self.radiusM = radiusM
        self.restricted = restricted
        self.restriction = restriction
    }
}

// MARK: - Financial Summary, Calendar, Trip History & Wallet

public struct CaptainTodayFinancials: Codable, Sendable, Equatable {
    public let date: String
    public let grossTripRevenueIqd: Int
    public let recordedFeesIqd: Int
    public let netAfterRecordedFeesIqd: Int
    public let completedTrips: Int
    public let cancelledTrips: Int
    public let earlyEndedTrips: Int
    public let emergencyTrips: Int
    public let distanceM: Int

    public init(
        date: String = "",
        grossTripRevenueIqd: Int = 0,
        recordedFeesIqd: Int = 0,
        netAfterRecordedFeesIqd: Int = 0,
        completedTrips: Int = 0,
        cancelledTrips: Int = 0,
        earlyEndedTrips: Int = 0,
        emergencyTrips: Int = 0,
        distanceM: Int = 0
    ) {
        self.date = date
        self.grossTripRevenueIqd = grossTripRevenueIqd
        self.recordedFeesIqd = recordedFeesIqd
        self.netAfterRecordedFeesIqd = netAfterRecordedFeesIqd
        self.completedTrips = completedTrips
        self.cancelledTrips = cancelledTrips
        self.earlyEndedTrips = earlyEndedTrips
        self.emergencyTrips = emergencyTrips
        self.distanceM = distanceM
    }

    enum CodingKeys: String, CodingKey {
        case date
        case grossTripRevenueIqd = "gross_trip_revenue_iqd"
        case recordedFeesIqd = "recorded_fees_iqd"
        case netAfterRecordedFeesIqd = "net_after_recorded_fees_iqd"
        case completedTrips = "completed_trips"
        case cancelledTrips = "cancelled_trips"
        case earlyEndedTrips = "early_ended_trips"
        case emergencyTrips = "emergency_trips"
        case distanceM = "distance_m"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.date = c.decodeNonBlankStringIfPresent(forKey: .date) ?? ""
        self.grossTripRevenueIqd = c.decodeFlexibleIntIfPresent(forKey: .grossTripRevenueIqd) ?? 0
        self.recordedFeesIqd = c.decodeFlexibleIntIfPresent(forKey: .recordedFeesIqd) ?? 0
        self.netAfterRecordedFeesIqd = c.decodeFlexibleIntIfPresent(forKey: .netAfterRecordedFeesIqd) ?? 0
        self.completedTrips = c.decodeFlexibleIntIfPresent(forKey: .completedTrips) ?? 0
        self.cancelledTrips = c.decodeFlexibleIntIfPresent(forKey: .cancelledTrips) ?? 0
        self.earlyEndedTrips = c.decodeFlexibleIntIfPresent(forKey: .earlyEndedTrips) ?? 0
        self.emergencyTrips = c.decodeFlexibleIntIfPresent(forKey: .emergencyTrips) ?? 0
        self.distanceM = c.decodeFlexibleIntIfPresent(forKey: .distanceM) ?? 0
    }
}

public struct CaptainWeekFinancials: Codable, Sendable, Equatable {
    public let startDate: String
    public let grossTripRevenueIqd: Int
    public let completedTrips: Int

    public init(startDate: String = "", grossTripRevenueIqd: Int = 0, completedTrips: Int = 0) {
        self.startDate = startDate
        self.grossTripRevenueIqd = grossTripRevenueIqd
        self.completedTrips = completedTrips
    }

    enum CodingKeys: String, CodingKey {
        case startDate = "start_date"
        case grossTripRevenueIqd = "gross_trip_revenue_iqd"
        case completedTrips = "completed_trips"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.startDate = c.decodeNonBlankStringIfPresent(forKey: .startDate) ?? ""
        self.grossTripRevenueIqd = c.decodeFlexibleIntIfPresent(forKey: .grossTripRevenueIqd) ?? 0
        self.completedTrips = c.decodeFlexibleIntIfPresent(forKey: .completedTrips) ?? 0
    }
}

public struct CaptainMonthFinancials: Codable, Sendable, Equatable {
    public let year: Int
    public let month: Int
    public let grossTripRevenueIqd: Int
    public let recordedFeesIqd: Int
    public let settlementAdjustmentsIqd: Int
    public let netAfterRecordedFeesIqd: Int
    public let payableIqd: Int
    public let actuallyCollectedIqd: Int
    public let cashDueIqd: Int
    public let cashCollectedIqd: Int
    public let cashPendingIqd: Int
    public let cashDisputedIqd: Int
    public let walletSettledIqd: Int
    public let promoCompensationIqd: Int
    public let completedTrips: Int
    public let cancelledTrips: Int
    public let earlyEndedTrips: Int
    public let emergencyTrips: Int
    public let avgFareIqd: Int
    public let avgDailyRevenueIqd: Int
    public let workingDays: Int
    public let totalDistanceM: Int
    public let totalDurationS: Int

    public init(
        year: Int = 0,
        month: Int = 0,
        grossTripRevenueIqd: Int = 0,
        recordedFeesIqd: Int = 0,
        settlementAdjustmentsIqd: Int = 0,
        netAfterRecordedFeesIqd: Int = 0,
        payableIqd: Int = 0,
        actuallyCollectedIqd: Int = 0,
        cashDueIqd: Int = 0,
        cashCollectedIqd: Int = 0,
        cashPendingIqd: Int = 0,
        cashDisputedIqd: Int = 0,
        walletSettledIqd: Int = 0,
        promoCompensationIqd: Int = 0,
        completedTrips: Int = 0,
        cancelledTrips: Int = 0,
        earlyEndedTrips: Int = 0,
        emergencyTrips: Int = 0,
        avgFareIqd: Int = 0,
        avgDailyRevenueIqd: Int = 0,
        workingDays: Int = 0,
        totalDistanceM: Int = 0,
        totalDurationS: Int = 0
    ) {
        self.year = year
        self.month = month
        self.grossTripRevenueIqd = grossTripRevenueIqd
        self.recordedFeesIqd = recordedFeesIqd
        self.settlementAdjustmentsIqd = settlementAdjustmentsIqd
        self.netAfterRecordedFeesIqd = netAfterRecordedFeesIqd
        self.payableIqd = payableIqd
        self.actuallyCollectedIqd = actuallyCollectedIqd
        self.cashDueIqd = cashDueIqd
        self.cashCollectedIqd = cashCollectedIqd
        self.cashPendingIqd = cashPendingIqd
        self.cashDisputedIqd = cashDisputedIqd
        self.walletSettledIqd = walletSettledIqd
        self.promoCompensationIqd = promoCompensationIqd
        self.completedTrips = completedTrips
        self.cancelledTrips = cancelledTrips
        self.earlyEndedTrips = earlyEndedTrips
        self.emergencyTrips = emergencyTrips
        self.avgFareIqd = avgFareIqd
        self.avgDailyRevenueIqd = avgDailyRevenueIqd
        self.workingDays = workingDays
        self.totalDistanceM = totalDistanceM
        self.totalDurationS = totalDurationS
    }

    enum CodingKeys: String, CodingKey {
        case year, month
        case grossTripRevenueIqd = "gross_trip_revenue_iqd"
        case recordedFeesIqd = "recorded_fees_iqd"
        case settlementAdjustmentsIqd = "settlement_adjustments_iqd"
        case netAfterRecordedFeesIqd = "net_after_recorded_fees_iqd"
        case payableIqd = "payable_iqd"
        case actuallyCollectedIqd = "actually_collected_iqd"
        case cashDueIqd = "cash_due_iqd"
        case cashCollectedIqd = "cash_collected_iqd"
        case cashPendingIqd = "cash_pending_iqd"
        case cashDisputedIqd = "cash_disputed_iqd"
        case walletSettledIqd = "wallet_settled_iqd"
        case promoCompensationIqd = "promo_compensation_iqd"
        case completedTrips = "completed_trips"
        case cancelledTrips = "cancelled_trips"
        case earlyEndedTrips = "early_ended_trips"
        case emergencyTrips = "emergency_trips"
        case avgFareIqd = "avg_fare_iqd"
        case avgDailyRevenueIqd = "avg_daily_revenue_iqd"
        case workingDays = "working_days"
        case totalDistanceM = "total_distance_m"
        case totalDurationS = "total_duration_s"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.year = c.decodeFlexibleIntIfPresent(forKey: .year) ?? 0
        self.month = c.decodeFlexibleIntIfPresent(forKey: .month) ?? 0
        self.grossTripRevenueIqd = c.decodeFlexibleIntIfPresent(forKey: .grossTripRevenueIqd) ?? 0
        self.recordedFeesIqd = c.decodeFlexibleIntIfPresent(forKey: .recordedFeesIqd) ?? 0
        self.settlementAdjustmentsIqd = c.decodeFlexibleIntIfPresent(forKey: .settlementAdjustmentsIqd) ?? 0
        self.netAfterRecordedFeesIqd = c.decodeFlexibleIntIfPresent(forKey: .netAfterRecordedFeesIqd) ?? 0
        self.payableIqd = c.decodeFlexibleIntIfPresent(forKey: .payableIqd) ?? 0
        self.actuallyCollectedIqd = c.decodeFlexibleIntIfPresent(forKey: .actuallyCollectedIqd) ?? 0
        self.cashDueIqd = c.decodeFlexibleIntIfPresent(forKey: .cashDueIqd) ?? 0
        self.cashCollectedIqd = c.decodeFlexibleIntIfPresent(forKey: .cashCollectedIqd) ?? 0
        self.cashPendingIqd = c.decodeFlexibleIntIfPresent(forKey: .cashPendingIqd) ?? 0
        self.cashDisputedIqd = c.decodeFlexibleIntIfPresent(forKey: .cashDisputedIqd) ?? 0
        self.walletSettledIqd = c.decodeFlexibleIntIfPresent(forKey: .walletSettledIqd) ?? 0
        self.promoCompensationIqd = c.decodeFlexibleIntIfPresent(forKey: .promoCompensationIqd) ?? 0
        self.completedTrips = c.decodeFlexibleIntIfPresent(forKey: .completedTrips) ?? 0
        self.cancelledTrips = c.decodeFlexibleIntIfPresent(forKey: .cancelledTrips) ?? 0
        self.earlyEndedTrips = c.decodeFlexibleIntIfPresent(forKey: .earlyEndedTrips) ?? 0
        self.emergencyTrips = c.decodeFlexibleIntIfPresent(forKey: .emergencyTrips) ?? 0
        self.avgFareIqd = c.decodeFlexibleIntIfPresent(forKey: .avgFareIqd) ?? 0
        self.avgDailyRevenueIqd = c.decodeFlexibleIntIfPresent(forKey: .avgDailyRevenueIqd) ?? 0
        self.workingDays = c.decodeFlexibleIntIfPresent(forKey: .workingDays) ?? 0
        self.totalDistanceM = c.decodeFlexibleIntIfPresent(forKey: .totalDistanceM) ?? 0
        self.totalDurationS = c.decodeFlexibleIntIfPresent(forKey: .totalDurationS) ?? 0
    }
}

public struct CaptainAllTimeFinancials: Codable, Sendable, Equatable {
    public let grossTripRevenueIqd: Int
    public let completedTrips: Int
    public let totalDistanceM: Int

    public init(grossTripRevenueIqd: Int = 0, completedTrips: Int = 0, totalDistanceM: Int = 0) {
        self.grossTripRevenueIqd = grossTripRevenueIqd
        self.completedTrips = completedTrips
        self.totalDistanceM = totalDistanceM
    }

    enum CodingKeys: String, CodingKey {
        case grossTripRevenueIqd = "gross_trip_revenue_iqd"
        case completedTrips = "completed_trips"
        case totalDistanceM = "total_distance_m"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.grossTripRevenueIqd = c.decodeFlexibleIntIfPresent(forKey: .grossTripRevenueIqd) ?? 0
        self.completedTrips = c.decodeFlexibleIntIfPresent(forKey: .completedTrips) ?? 0
        self.totalDistanceM = c.decodeFlexibleIntIfPresent(forKey: .totalDistanceM) ?? 0
    }
}

public struct CaptainPeriodComparison: Codable, Sendable, Equatable {
    public let basis: String
    public let previousYear: Int
    public let previousMonth: Int
    public let currentPeriodRevenueIqd: Int
    public let previousPeriodRevenueIqd: Int
    public let deltaIqd: Int
    public let deltaPct: Double?
    public let currentPeriodTrips: Int
    public let previousPeriodTrips: Int

    public init(
        basis: String = "",
        previousYear: Int = 0,
        previousMonth: Int = 0,
        currentPeriodRevenueIqd: Int = 0,
        previousPeriodRevenueIqd: Int = 0,
        deltaIqd: Int = 0,
        deltaPct: Double? = nil,
        currentPeriodTrips: Int = 0,
        previousPeriodTrips: Int = 0
    ) {
        self.basis = basis
        self.previousYear = previousYear
        self.previousMonth = previousMonth
        self.currentPeriodRevenueIqd = currentPeriodRevenueIqd
        self.previousPeriodRevenueIqd = previousPeriodRevenueIqd
        self.deltaIqd = deltaIqd
        self.deltaPct = deltaPct
        self.currentPeriodTrips = currentPeriodTrips
        self.previousPeriodTrips = previousPeriodTrips
    }

    enum CodingKeys: String, CodingKey {
        case basis
        case previousYear = "previous_year"
        case previousMonth = "previous_month"
        case currentPeriodRevenueIqd = "current_period_revenue_iqd"
        case previousPeriodRevenueIqd = "previous_period_revenue_iqd"
        case deltaIqd = "delta_iqd"
        case deltaPct = "delta_pct"
        case currentPeriodTrips = "current_period_trips"
        case previousPeriodTrips = "previous_period_trips"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.basis = c.decodeNonBlankStringIfPresent(forKey: .basis) ?? ""
        self.previousYear = c.decodeFlexibleIntIfPresent(forKey: .previousYear) ?? 0
        self.previousMonth = c.decodeFlexibleIntIfPresent(forKey: .previousMonth) ?? 0
        self.currentPeriodRevenueIqd = c.decodeFlexibleIntIfPresent(forKey: .currentPeriodRevenueIqd) ?? 0
        self.previousPeriodRevenueIqd = c.decodeFlexibleIntIfPresent(forKey: .previousPeriodRevenueIqd) ?? 0
        self.deltaIqd = c.decodeFlexibleIntIfPresent(forKey: .deltaIqd) ?? 0
        self.deltaPct = c.decodeFlexibleDoubleIfPresent(forKey: .deltaPct)
        self.currentPeriodTrips = c.decodeFlexibleIntIfPresent(forKey: .currentPeriodTrips) ?? 0
        self.previousPeriodTrips = c.decodeFlexibleIntIfPresent(forKey: .previousPeriodTrips) ?? 0
    }
}

public struct CaptainDailyChartPoint: Codable, Sendable, Equatable, Identifiable {
    public var id: Int { day }
    public let date: String
    public let day: Int
    public let grossRevenueIqd: Int
    public let completedTrips: Int
    public let isToday: Bool
    public let isFuture: Bool

    enum CodingKeys: String, CodingKey {
        case date, day
        case grossRevenueIqd = "gross_revenue_iqd"
        case completedTrips = "completed_trips"
        case isToday = "is_today"
        case isFuture = "is_future"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.date = c.decodeNonBlankStringIfPresent(forKey: .date) ?? ""
        self.day = max(1, c.decodeFlexibleIntIfPresent(forKey: .day) ?? 1)
        self.grossRevenueIqd = c.decodeFlexibleIntIfPresent(forKey: .grossRevenueIqd) ?? 0
        self.completedTrips = c.decodeFlexibleIntIfPresent(forKey: .completedTrips) ?? 0
        self.isToday = c.decodeFlexibleBoolIfPresent(forKey: .isToday) ?? false
        self.isFuture = c.decodeFlexibleBoolIfPresent(forKey: .isFuture) ?? false
    }
}

public struct CaptainMonthlyChartPoint: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(year)-\(month)" }
    public let year: Int
    public let month: Int
    public let label: String
    public let grossRevenueIqd: Int
    public let recordedFeesIqd: Int
    public let completedTrips: Int

    enum CodingKeys: String, CodingKey {
        case year, month, label
        case grossRevenueIqd = "gross_revenue_iqd"
        case recordedFeesIqd = "recorded_fees_iqd"
        case completedTrips = "completed_trips"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.year = c.decodeFlexibleIntIfPresent(forKey: .year) ?? 0
        self.month = c.decodeFlexibleIntIfPresent(forKey: .month) ?? 0
        self.label = c.decodeNonBlankStringIfPresent(forKey: .label) ?? ""
        self.grossRevenueIqd = c.decodeFlexibleIntIfPresent(forKey: .grossRevenueIqd) ?? 0
        self.recordedFeesIqd = c.decodeFlexibleIntIfPresent(forKey: .recordedFeesIqd) ?? 0
        self.completedTrips = c.decodeFlexibleIntIfPresent(forKey: .completedTrips) ?? 0
    }
}

public struct CaptainFinancialSummary: Sendable, Equatable {
    public let selectedYear: Int
    public let selectedMonth: Int
    public let baghdadToday: String
    public let isCurrentMonth: Bool
    public let accountingNoteAr: String
    public let today: CaptainTodayFinancials
    public let week: CaptainWeekFinancials
    public let month: CaptainMonthFinancials
    public let allTime: CaptainAllTimeFinancials
    public let comparison: CaptainPeriodComparison
    public let wallet: WalletBalanceInfo
    public let dailyChart: [CaptainDailyChartPoint]
    public let monthlyChart: [CaptainMonthlyChartPoint]

    public init(
        selectedYear: Int = 0,
        selectedMonth: Int = 0,
        baghdadToday: String = "",
        isCurrentMonth: Bool = true,
        accountingNoteAr: String = "",
        today: CaptainTodayFinancials = CaptainTodayFinancials(),
        week: CaptainWeekFinancials = CaptainWeekFinancials(),
        month: CaptainMonthFinancials = CaptainMonthFinancials(),
        allTime: CaptainAllTimeFinancials = CaptainAllTimeFinancials(),
        comparison: CaptainPeriodComparison = CaptainPeriodComparison(),
        wallet: WalletBalanceInfo = WalletBalanceInfo(),
        dailyChart: [CaptainDailyChartPoint] = [],
        monthlyChart: [CaptainMonthlyChartPoint] = []
    ) {
        self.selectedYear = selectedYear
        self.selectedMonth = selectedMonth
        self.baghdadToday = baghdadToday
        self.isCurrentMonth = isCurrentMonth
        self.accountingNoteAr = accountingNoteAr
        self.today = today
        self.week = week
        self.month = month
        self.allTime = allTime
        self.comparison = comparison
        self.wallet = wallet
        self.dailyChart = dailyChart
        self.monthlyChart = monthlyChart
    }
}

public struct CaptainCalendarDay: Codable, Sendable, Equatable, Identifiable {
    public var id: String { date.isEmpty ? "\(day)" : date }
    public let date: String
    public let day: Int
    public let isToday: Bool
    public let isFuture: Bool
    public let hasCompletedTrips: Bool
    public let grossRevenueIqd: Int
    public let recordedFeesIqd: Int
    public let netAfterRecordedFeesIqd: Int
    public let completedTrips: Int
    public let cancelledTrips: Int
    public let earlyEndedTrips: Int
    public let emergencyTrips: Int
    public let distanceM: Int

    enum CodingKeys: String, CodingKey {
        case date, day
        case isToday = "is_today"
        case isFuture = "is_future"
        case hasCompletedTrips = "has_completed_trips"
        case grossRevenueIqd = "gross_revenue_iqd"
        case recordedFeesIqd = "recorded_fees_iqd"
        case netAfterRecordedFeesIqd = "net_after_recorded_fees_iqd"
        case completedTrips = "completed_trips"
        case cancelledTrips = "cancelled_trips"
        case earlyEndedTrips = "early_ended_trips"
        case emergencyTrips = "emergency_trips"
        case distanceM = "distance_m"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.date = c.decodeNonBlankStringIfPresent(forKey: .date) ?? ""
        self.day = max(1, c.decodeFlexibleIntIfPresent(forKey: .day) ?? 1)
        self.isToday = c.decodeFlexibleBoolIfPresent(forKey: .isToday) ?? false
        self.isFuture = c.decodeFlexibleBoolIfPresent(forKey: .isFuture) ?? false
        let completed = c.decodeFlexibleIntIfPresent(forKey: .completedTrips) ?? 0
        self.completedTrips = completed
        self.hasCompletedTrips = c.decodeFlexibleBoolIfPresent(forKey: .hasCompletedTrips) ?? (completed > 0)
        self.grossRevenueIqd = c.decodeFlexibleIntIfPresent(forKey: .grossRevenueIqd) ?? 0
        self.recordedFeesIqd = c.decodeFlexibleIntIfPresent(forKey: .recordedFeesIqd) ?? 0
        self.netAfterRecordedFeesIqd = c.decodeFlexibleIntIfPresent(forKey: .netAfterRecordedFeesIqd) ?? 0
        self.cancelledTrips = c.decodeFlexibleIntIfPresent(forKey: .cancelledTrips) ?? 0
        self.earlyEndedTrips = c.decodeFlexibleIntIfPresent(forKey: .earlyEndedTrips) ?? 0
        self.emergencyTrips = c.decodeFlexibleIntIfPresent(forKey: .emergencyTrips) ?? 0
        self.distanceM = c.decodeFlexibleIntIfPresent(forKey: .distanceM) ?? 0
    }
}

public struct CaptainFinancialCalendar: Codable, Sendable, Equatable {
    public let year: Int
    public let month: Int
    public let baghdadToday: String
    public let monthTotalRevenueIqd: Int
    public let monthCompletedTrips: Int
    public let monthCancelledTrips: Int
    public let monthEarlyEndedTrips: Int
    public let monthEmergencyTrips: Int
    public let workingDays: Int
    public let days: [CaptainCalendarDay]

    enum CodingKeys: String, CodingKey {
        case year, month, days
        case baghdadToday = "baghdad_today"
        case monthTotalRevenueIqd = "month_total_revenue_iqd"
        case monthCompletedTrips = "month_completed_trips"
        case monthCancelledTrips = "month_cancelled_trips"
        case monthEarlyEndedTrips = "month_early_ended_trips"
        case monthEmergencyTrips = "month_emergency_trips"
        case workingDays = "working_days"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.year = c.decodeFlexibleIntIfPresent(forKey: .year) ?? 0
        self.month = c.decodeFlexibleIntIfPresent(forKey: .month) ?? 0
        self.baghdadToday = c.decodeNonBlankStringIfPresent(forKey: .baghdadToday) ?? ""
        self.monthTotalRevenueIqd = c.decodeFlexibleIntIfPresent(forKey: .monthTotalRevenueIqd) ?? 0
        self.monthCompletedTrips = c.decodeFlexibleIntIfPresent(forKey: .monthCompletedTrips) ?? 0
        self.monthCancelledTrips = c.decodeFlexibleIntIfPresent(forKey: .monthCancelledTrips) ?? 0
        self.monthEarlyEndedTrips = c.decodeFlexibleIntIfPresent(forKey: .monthEarlyEndedTrips) ?? 0
        self.monthEmergencyTrips = c.decodeFlexibleIntIfPresent(forKey: .monthEmergencyTrips) ?? 0
        self.workingDays = c.decodeFlexibleIntIfPresent(forKey: .workingDays) ?? 0
        self.days = (try? c.decodeIfPresent([CaptainCalendarDay].self, forKey: .days)) ?? []
    }
}

public struct CaptainHistoryTripItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let shortCode: String
    public let status: String
    public let outcomeCode: String?
    public let pickupAddress: String
    public let dropoffAddress: String
    public let finalFareIqd: Int
    public let recognizedRevenueIqd: Int
    public let platformCommissionIqd: Int
    public let paymentMethod: String
    public let cashCollectionStatus: String?
    public let distanceM: Int?
    public let durationS: Int?
    public let completedAt: String?
    public let cancelledAt: String?
    public let requestedAt: String?
    public let vehicleClass: String

    enum CodingKeys: String, CodingKey {
        case id
        case shortCode = "short_code"
        case status
        case outcomeCode = "outcome_code"
        case pickupAddress = "pickup_address"
        case pickupAddressAr = "pickup_address_ar"
        case dropoffAddress = "dropoff_address"
        case dropoffAddressAr = "dropoff_address_ar"
        case finalFareIqd = "final_fare_iqd"
        case fareIqd = "fare_iqd"
        case recognizedRevenueIqd = "recognized_revenue_iqd"
        case platformCommissionIqd = "platform_commission_iqd"
        case paymentMethod = "payment_method"
        case cashCollectionStatus = "cash_collection_status"
        case distanceM = "distance_m"
        case actualDistanceM = "actual_distance_m"
        case durationS = "duration_s"
        case actualDurationS = "actual_duration_s"
        case completedAt = "completed_at"
        case cancelledAt = "cancelled_at"
        case requestedAt = "requested_at"
        case createdAt = "created_at"
        case vehicleClass = "vehicle_class"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let idVal = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.id = idVal
        self.shortCode = c.decodeNonBlankStringIfPresent(forKey: .shortCode) ?? String(idVal.prefix(8)).uppercased()
        self.status = c.decodeNonBlankStringIfPresent(forKey: .status) ?? ""
        self.outcomeCode = c.decodeNonBlankStringIfPresent(forKey: .outcomeCode)
        self.pickupAddress = c.decodeNonBlankStringIfPresent(forKey: .pickupAddress)
            ?? c.decodeNonBlankStringIfPresent(forKey: .pickupAddressAr)
            ?? ""
        self.dropoffAddress = c.decodeNonBlankStringIfPresent(forKey: .dropoffAddress)
            ?? c.decodeNonBlankStringIfPresent(forKey: .dropoffAddressAr)
            ?? ""
        self.finalFareIqd = c.decodeFlexibleIntIfPresent(forKey: .finalFareIqd)
            ?? c.decodeFlexibleIntIfPresent(forKey: .fareIqd)
            ?? 0
        self.recognizedRevenueIqd = c.decodeFlexibleIntIfPresent(forKey: .recognizedRevenueIqd) ?? 0
        self.platformCommissionIqd = c.decodeFlexibleIntIfPresent(forKey: .platformCommissionIqd) ?? 0
        self.paymentMethod = c.decodeNonBlankStringIfPresent(forKey: .paymentMethod) ?? "cash"
        self.cashCollectionStatus = c.decodeNonBlankStringIfPresent(forKey: .cashCollectionStatus)
        self.distanceM = c.decodeFlexibleIntIfPresent(forKey: .distanceM)
            ?? c.decodeFlexibleIntIfPresent(forKey: .actualDistanceM)
        self.durationS = c.decodeFlexibleIntIfPresent(forKey: .durationS)
            ?? c.decodeFlexibleIntIfPresent(forKey: .actualDurationS)
        self.completedAt = c.decodeNonBlankStringIfPresent(forKey: .completedAt)
        self.cancelledAt = c.decodeNonBlankStringIfPresent(forKey: .cancelledAt)
        self.requestedAt = c.decodeNonBlankStringIfPresent(forKey: .requestedAt)
            ?? c.decodeNonBlankStringIfPresent(forKey: .createdAt)
        self.vehicleClass = c.decodeNonBlankStringIfPresent(forKey: .vehicleClass) ?? ""
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(shortCode, forKey: .shortCode)
        try c.encode(status, forKey: .status)
        try c.encodeIfPresent(outcomeCode, forKey: .outcomeCode)
        try c.encode(pickupAddress, forKey: .pickupAddress)
        try c.encode(dropoffAddress, forKey: .dropoffAddress)
        try c.encode(finalFareIqd, forKey: .finalFareIqd)
        try c.encode(recognizedRevenueIqd, forKey: .recognizedRevenueIqd)
        try c.encode(platformCommissionIqd, forKey: .platformCommissionIqd)
        try c.encode(paymentMethod, forKey: .paymentMethod)
        try c.encodeIfPresent(cashCollectionStatus, forKey: .cashCollectionStatus)
        try c.encodeIfPresent(distanceM, forKey: .distanceM)
        try c.encodeIfPresent(durationS, forKey: .durationS)
        try c.encodeIfPresent(completedAt, forKey: .completedAt)
        try c.encodeIfPresent(cancelledAt, forKey: .cancelledAt)
        try c.encodeIfPresent(requestedAt, forKey: .requestedAt)
        try c.encode(vehicleClass, forKey: .vehicleClass)
    }
}

public struct CaptainCursor: Codable, Sendable, Equatable {
    public let beforeTs: String
    public let beforeId: String

    enum CodingKeys: String, CodingKey {
        case beforeTs = "before_ts"
        case beforeId = "before_id"
    }
}

public struct CaptainTripHistoryPage: Sendable, Equatable {
    public let trips: [CaptainHistoryTripItem]
    public let hasMore: Bool
    public let nextCursor: CaptainCursor?

    public init(trips: [CaptainHistoryTripItem], hasMore: Bool, nextCursor: CaptainCursor?) {
        self.trips = trips
        self.hasMore = hasMore
        self.nextCursor = nextCursor
    }
}

public struct CaptainDayDetails: Codable, Sendable, Equatable {
    public let date: String
    public let grossRevenueIqd: Int
    public let recordedFeesIqd: Int
    public let netAfterRecordedFeesIqd: Int
    public let completedTrips: Int
    public let cancelledTrips: Int
    public let earlyEndedTrips: Int
    public let emergencyTrips: Int
    public let totalDistanceM: Int
    public let trips: [CaptainHistoryTripItem]

    enum CodingKeys: String, CodingKey {
        case date, trips
        case grossRevenueIqd = "gross_revenue_iqd"
        case recordedFeesIqd = "recorded_fees_iqd"
        case netAfterRecordedFeesIqd = "net_after_recorded_fees_iqd"
        case completedTrips = "completed_trips"
        case cancelledTrips = "cancelled_trips"
        case earlyEndedTrips = "early_ended_trips"
        case emergencyTrips = "emergency_trips"
        case totalDistanceM = "total_distance_m"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.date = c.decodeNonBlankStringIfPresent(forKey: .date) ?? ""
        self.grossRevenueIqd = c.decodeFlexibleIntIfPresent(forKey: .grossRevenueIqd) ?? 0
        self.recordedFeesIqd = c.decodeFlexibleIntIfPresent(forKey: .recordedFeesIqd) ?? 0
        self.netAfterRecordedFeesIqd = c.decodeFlexibleIntIfPresent(forKey: .netAfterRecordedFeesIqd) ?? 0
        self.completedTrips = c.decodeFlexibleIntIfPresent(forKey: .completedTrips) ?? 0
        self.cancelledTrips = c.decodeFlexibleIntIfPresent(forKey: .cancelledTrips) ?? 0
        self.earlyEndedTrips = c.decodeFlexibleIntIfPresent(forKey: .earlyEndedTrips) ?? 0
        self.emergencyTrips = c.decodeFlexibleIntIfPresent(forKey: .emergencyTrips) ?? 0
        self.totalDistanceM = c.decodeFlexibleIntIfPresent(forKey: .totalDistanceM) ?? 0
        self.trips = (try? c.decodeIfPresent([CaptainHistoryTripItem].self, forKey: .trips)) ?? []
    }
}

public struct CaptainTripDetail: Sendable, Equatable {
    public let trip: CaptainHistoryTripItem
    public let passengerName: String?
    public let settlementTransactions: [CaptainWalletTransaction]

    public init(
        trip: CaptainHistoryTripItem,
        passengerName: String? = nil,
        settlementTransactions: [CaptainWalletTransaction] = []
    ) {
        self.trip = trip
        self.passengerName = passengerName
        self.settlementTransactions = settlementTransactions
    }
}

public struct CaptainWalletTransaction: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let type: String
    public let amountIqd: Int
    public let balanceAfterIqd: Int?
    public let description: String
    public let referenceId: String?
    public let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id, kind, type, note, description, notes
        case transactionType = "transaction_type"
        case amountIqd = "amount_iqd"
        case amount
        case balanceAfterIqd = "balance_after_iqd"
        case referenceId = "reference_id"
        case tripId = "trip_id"
        case createdAt = "created_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.type = c.decodeNonBlankStringIfPresent(forKey: .kind)
            ?? c.decodeNonBlankStringIfPresent(forKey: .transactionType)
            ?? c.decodeNonBlankStringIfPresent(forKey: .type)
            ?? "adjustment"
        self.amountIqd = c.decodeFlexibleIntIfPresent(forKey: .amountIqd)
            ?? c.decodeFlexibleIntIfPresent(forKey: .amount)
            ?? 0
        self.balanceAfterIqd = c.decodeFlexibleIntIfPresent(forKey: .balanceAfterIqd)
        self.description = c.decodeNonBlankStringIfPresent(forKey: .note)
            ?? c.decodeNonBlankStringIfPresent(forKey: .description)
            ?? c.decodeNonBlankStringIfPresent(forKey: .notes)
            ?? ""
        self.referenceId = c.decodeNonBlankStringIfPresent(forKey: .referenceId)
            ?? c.decodeNonBlankStringIfPresent(forKey: .tripId)
        self.createdAt = c.decodeNonBlankStringIfPresent(forKey: .createdAt) ?? ""
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(type, forKey: .type)
        try c.encode(amountIqd, forKey: .amountIqd)
        try c.encodeIfPresent(balanceAfterIqd, forKey: .balanceAfterIqd)
        try c.encode(description, forKey: .description)
        try c.encodeIfPresent(referenceId, forKey: .referenceId)
        try c.encode(createdAt, forKey: .createdAt)
    }
}

// MARK: - Captain Tiers («مستواي»)

public struct CaptainTierProgress: Codable, Sendable, Equatable {
    public let tripsDone: Int
    public let tripsTarget: Int
    public let commitmentPct: Double
    public let commitmentTarget: Double
    public let ratingAvg: Double?
    public let ratingTarget: Double
    public let ratingCount: Int
    public let minRatingsRequired: Int
    public let ratingConditionActive: Bool

    public init(
        tripsDone: Int = 0,
        tripsTarget: Int = 20,
        commitmentPct: Double = 100.0,
        commitmentTarget: Double = 90.0,
        ratingAvg: Double? = nil,
        ratingTarget: Double = 4.5,
        ratingCount: Int = 0,
        minRatingsRequired: Int = 15,
        ratingConditionActive: Bool = false
    ) {
        self.tripsDone = tripsDone
        self.tripsTarget = tripsTarget
        self.commitmentPct = commitmentPct
        self.commitmentTarget = commitmentTarget
        self.ratingAvg = ratingAvg
        self.ratingTarget = ratingTarget
        self.ratingCount = ratingCount
        self.minRatingsRequired = minRatingsRequired
        self.ratingConditionActive = ratingConditionActive
    }

    enum CodingKeys: String, CodingKey {
        case tripsDone = "trips_done"
        case tripsTarget = "trips_target"
        case commitmentPct = "commitment_pct"
        case commitmentTarget = "commitment_target"
        case ratingAvg = "rating_avg"
        case ratingTarget = "rating_target"
        case ratingCount = "rating_count"
        case minRatingsRequired = "min_ratings_required"
        case ratingConditionActive = "rating_condition_active"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.tripsDone = c.decodeFlexibleIntIfPresent(forKey: .tripsDone) ?? 0
        self.tripsTarget = c.decodeFlexibleIntIfPresent(forKey: .tripsTarget) ?? 20
        self.commitmentPct = c.decodeFlexibleDoubleIfPresent(forKey: .commitmentPct) ?? 100.0
        self.commitmentTarget = c.decodeFlexibleDoubleIfPresent(forKey: .commitmentTarget) ?? 90.0
        self.ratingAvg = c.decodeFlexibleDoubleIfPresent(forKey: .ratingAvg)
        self.ratingTarget = c.decodeFlexibleDoubleIfPresent(forKey: .ratingTarget) ?? 4.5
        self.ratingCount = c.decodeFlexibleIntIfPresent(forKey: .ratingCount) ?? 0
        self.minRatingsRequired = max(1, c.decodeFlexibleIntIfPresent(forKey: .minRatingsRequired) ?? 15)
        self.ratingConditionActive = c.decodeFlexibleBoolIfPresent(forKey: .ratingConditionActive) ?? false
    }
}

public struct CaptainTierInfo: Sendable, Equatable {
    public let captainId: String
    public let tierCode: String
    public let tierNameAr: String
    public let effectiveTierCode: String
    public let effectiveTierNameAr: String
    public let rankNumber: Int
    public let completedTripsWindow: Int
    public let nonExemptCancelsWindow: Int
    public let commitmentPct: Double
    public let ratingAvg: Double?
    public let ratingCount: Int
    public let nextTierCode: String?
    public let nextTierNameAr: String?
    public let remainingSummaryAr: String
    public let nextBenefitAr: String?
    public let currentBenefitsAr: [String]
    public let progress: CaptainTierProgress
    public let nextReviewAt: String?
    public let reviewPeriodDays: Int
    public let fairnessNoteAr: String?

    public init(
        captainId: String = "",
        tierCode: String = "new",
        tierNameAr: String = "المرتبة 1",
        effectiveTierCode: String = "new",
        effectiveTierNameAr: String = "المرتبة 1",
        rankNumber: Int = 1,
        completedTripsWindow: Int = 0,
        nonExemptCancelsWindow: Int = 0,
        commitmentPct: Double = 100.0,
        ratingAvg: Double? = nil,
        ratingCount: Int = 0,
        nextTierCode: String? = "bronze",
        nextTierNameAr: String? = "المرتبة 2",
        remainingSummaryAr: String = "باقيلك 20 رحلات مكتملة للترقية إلى المرتبة 2",
        nextBenefitAr: String? = nil,
        currentBenefitsAr: [String] = [],
        progress: CaptainTierProgress = CaptainTierProgress(),
        nextReviewAt: String? = nil,
        reviewPeriodDays: Int = 30,
        fairnessNoteAr: String? = nil
    ) {
        self.captainId = captainId
        self.tierCode = tierCode
        self.tierNameAr = tierNameAr
        self.effectiveTierCode = effectiveTierCode
        self.effectiveTierNameAr = effectiveTierNameAr
        self.rankNumber = rankNumber
        self.completedTripsWindow = completedTripsWindow
        self.nonExemptCancelsWindow = nonExemptCancelsWindow
        self.commitmentPct = commitmentPct
        self.ratingAvg = ratingAvg
        self.ratingCount = ratingCount
        self.nextTierCode = nextTierCode
        self.nextTierNameAr = nextTierNameAr
        self.remainingSummaryAr = remainingSummaryAr
        self.nextBenefitAr = nextBenefitAr
        self.currentBenefitsAr = currentBenefitsAr
        self.progress = progress
        self.nextReviewAt = nextReviewAt
        self.reviewPeriodDays = reviewPeriodDays
        self.fairnessNoteAr = fairnessNoteAr
    }
}

public struct CaptainWeeklyDayBreakdown: Codable, Sendable, Equatable, Identifiable {
    public var id: String { date }
    public let date: String
    public let trips: Int
    public let netIqd: Int

    enum CodingKeys: String, CodingKey {
        case date, trips
        case netIqd = "net_iqd"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.date = c.decodeNonBlankStringIfPresent(forKey: .date) ?? ""
        self.trips = c.decodeFlexibleIntIfPresent(forKey: .trips) ?? 0
        self.netIqd = c.decodeFlexibleIntIfPresent(forKey: .netIqd) ?? 0
    }
}

public struct CaptainWeeklySummary: Codable, Sendable, Equatable {
    public let weekStartBaghdad: String
    public let weekEndBaghdad: String
    public let completedTrips: Int
    public let grossIqd: Int
    public let feesIqd: Int
    public let netIqd: Int
    public let avgFareIqd: Int
    public let activeDays: Int
    public let deltaNetIqd: Int
    public let dailyBreakdown: [CaptainWeeklyDayBreakdown]

    enum CodingKeys: String, CodingKey {
        case weekStartBaghdad = "week_start_baghdad"
        case weekEndBaghdad = "week_end_baghdad"
        case completedTrips = "completed_trips"
        case grossIqd = "gross_iqd"
        case feesIqd = "fees_iqd"
        case netIqd = "net_iqd"
        case avgFareIqd = "avg_fare_iqd"
        case activeDays = "active_days"
        case deltaNetIqd = "delta_net_iqd"
        case dailyBreakdown = "daily_breakdown"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.weekStartBaghdad = c.decodeNonBlankStringIfPresent(forKey: .weekStartBaghdad) ?? ""
        self.weekEndBaghdad = c.decodeNonBlankStringIfPresent(forKey: .weekEndBaghdad) ?? ""
        self.completedTrips = c.decodeFlexibleIntIfPresent(forKey: .completedTrips) ?? 0
        self.grossIqd = c.decodeFlexibleIntIfPresent(forKey: .grossIqd) ?? 0
        self.feesIqd = c.decodeFlexibleIntIfPresent(forKey: .feesIqd) ?? 0
        self.netIqd = c.decodeFlexibleIntIfPresent(forKey: .netIqd) ?? 0
        self.avgFareIqd = c.decodeFlexibleIntIfPresent(forKey: .avgFareIqd) ?? 0
        self.activeDays = c.decodeFlexibleIntIfPresent(forKey: .activeDays) ?? 0
        self.deltaNetIqd = c.decodeFlexibleIntIfPresent(forKey: .deltaNetIqd) ?? 0
        self.dailyBreakdown = (try? c.decodeIfPresent([CaptainWeeklyDayBreakdown].self, forKey: .dailyBreakdown)) ?? []
    }
}

public struct CaptainTierStatusResponse: Sendable, Equatable {
    public let tier: CaptainTierInfo
    public let weeklySummary: CaptainWeeklySummary?

    public init(tier: CaptainTierInfo = CaptainTierInfo(), weeklySummary: CaptainWeeklySummary? = nil) {
        self.tier = tier
        self.weeklySummary = weeklySummary
    }
}

// MARK: - Live Demand Hotspots & Pro Insights (`taxi-assistant`)

public enum HotspotMode: String, CaseIterable, Sendable {
    case mostDemanded = "most_demanded"
    case bestForMe = "best_for_me"

    public func title(for language: YabaAppLanguage) -> String {
        switch self {
        case .mostDemanded: return language.tr("الأكثر طلباً", "Most Demanded", "زۆرترین داواکاری")
        case .bestForMe: return language.tr("الأنسب إليّ", "Best For Me", "باشترین بۆ من")
        }
    }
}

public enum HotspotServiceFilter: String, CaseIterable, Sendable {
    case all = "all"
    case taxi = "taxi"
    case delivery = "delivery"

    public func title(for language: YabaAppLanguage) -> String {
        switch self {
        case .all: return language.tr("الكل", "All", "هەموو")
        case .taxi: return language.tr("تكسي", "Taxi", "تەکسی")
        case .delivery: return language.tr("توصيل", "Delivery", "گەیاندن")
        }
    }
}

public struct DemandHotspotZone: Sendable, Equatable, Identifiable {
    public var id: String { zoneId }
    public let rank: Int
    public let zoneId: String
    public let zoneNameAr: String
    public let governorateAr: String
    public let waitingRequestsCount: Int
    public let lat: Double
    public let lng: Double
    public let etaMinutes: Int?
    public let competingCaptainsCount: Int?
    public let eligibleForMyClass: Bool
    public let recommendationReasonAr: String?

    public init(
        rank: Int,
        zoneId: String,
        zoneNameAr: String,
        governorateAr: String,
        waitingRequestsCount: Int,
        lat: Double,
        lng: Double,
        etaMinutes: Int? = nil,
        competingCaptainsCount: Int? = nil,
        eligibleForMyClass: Bool = true,
        recommendationReasonAr: String? = nil
    ) {
        self.rank = rank
        self.zoneId = zoneId
        self.zoneNameAr = zoneNameAr
        self.governorateAr = governorateAr
        self.waitingRequestsCount = waitingRequestsCount
        self.lat = lat
        self.lng = lng
        self.etaMinutes = etaMinutes
        self.competingCaptainsCount = competingCaptainsCount
        self.eligibleForMyClass = eligibleForMyClass
        self.recommendationReasonAr = recommendationReasonAr
    }
}

public struct DemandHotspotsSnapshot: Sendable, Equatable {
    public let mode: HotspotMode
    public let serviceFilter: HotspotServiceFilter
    public let governorateAr: String
    public let zones: [DemandHotspotZone]
    public let updatedAtIso: String?
    public let isSparseData: Bool
    public let sparseNoticeAr: String?
    public let totalLiveRequests: Int
    public let mapCenterLat: Double?
    public let mapCenterLng: Double?
    public let recommendedZoom: Double?

    public init(
        mode: HotspotMode = .mostDemanded,
        serviceFilter: HotspotServiceFilter = .all,
        governorateAr: String = "بغداد",
        zones: [DemandHotspotZone] = [],
        updatedAtIso: String? = nil,
        isSparseData: Bool = false,
        sparseNoticeAr: String? = nil,
        totalLiveRequests: Int = 0,
        mapCenterLat: Double? = nil,
        mapCenterLng: Double? = nil,
        recommendedZoom: Double? = nil
    ) {
        self.mode = mode
        self.serviceFilter = serviceFilter
        self.governorateAr = governorateAr
        self.zones = zones
        self.updatedAtIso = updatedAtIso
        self.isSparseData = isSparseData
        self.sparseNoticeAr = sparseNoticeAr
        self.totalLiveRequests = totalLiveRequests
        self.mapCenterLat = mapCenterLat
        self.mapCenterLng = mapCenterLng
        self.recommendedZoom = recommendedZoom
    }
}

public struct HistoricalWorkHourSlot: Sendable, Equatable, Identifiable {
    public var id: String { "\(dayLabelAr)-\(timeWindowAr)" }
    public let dayLabelAr: String
    public let timeWindowAr: String
    public let demandLevel: String
    public let sampleTripsCount: Int
    public let noteAr: String?

    public init(
        dayLabelAr: String,
        timeWindowAr: String,
        demandLevel: String = "medium",
        sampleTripsCount: Int = 0,
        noteAr: String? = nil
    ) {
        self.dayLabelAr = dayLabelAr
        self.timeWindowAr = timeWindowAr
        self.demandLevel = demandLevel
        self.sampleTripsCount = sampleTripsCount
        self.noteAr = noteAr
    }
}

public struct CaptainProInsights: Sendable, Equatable {
    public let proRequired: Bool
    public let upgradePromptAr: String?
    public let suggestedWorkHours: [HistoricalWorkHourSlot]
    public let isSparseHistoricalData: Bool
    public let historicalForecastLabelAr: String

    public init(
        proRequired: Bool = false,
        upgradePromptAr: String? = nil,
        suggestedWorkHours: [HistoricalWorkHourSlot] = [],
        isSparseHistoricalData: Bool = true,
        historicalForecastLabelAr: String = "توقّع من السجل التاريخي"
    ) {
        self.proRequired = proRequired
        self.upgradePromptAr = upgradePromptAr
        self.suggestedWorkHours = suggestedWorkHours
        self.isSparseHistoricalData = isSparseHistoricalData
        self.historicalForecastLabelAr = historicalForecastLabelAr
    }
}

// MARK: - Captain Documents & Onboarding

public enum CaptainDocumentUploadStatus: String, Sendable, Equatable {
    case notUploaded = "not_uploaded"
    case validating = "validating"
    case uploadingStorage = "uploading_storage"
    case registeringDatabase = "registering_database"
    case verifying = "verifying"
    case pendingReview = "pending_review"
    case approved = "approved"
    case rejected = "rejected"
    case failed = "failed"

    public var isBusy: Bool {
        switch self {
        case .validating, .uploadingStorage, .registeringDatabase, .verifying:
            return true
        default:
            return false
        }
    }

    public var isRegistered: Bool {
        self == .pendingReview || self == .approved
    }

    public static func fromReviewStatus(_ raw: String?) -> CaptainDocumentUploadStatus {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? "" {
        case "approved", "verified": return .approved
        case "pending", "pending_review", "under_review", "submitted": return .pendingReview
        case "rejected": return .rejected
        case "failed": return .failed
        default: return .notUploaded
        }
    }
}

public struct CaptainDocumentRequirement: Sendable, Equatable, Identifiable {
    public var id: String { docType }
    public let docType: String
    public let titleAr: String
    public let titleEn: String
    public let titleKu: String
    public let isVehicle: Bool
    public let isRequired: Bool
    public let needsExpiry: Bool
    public let showInPortalSummary: Bool

    public init(
        docType: String,
        titleAr: String,
        titleEn: String,
        titleKu: String,
        isVehicle: Bool = false,
        isRequired: Bool = true,
        needsExpiry: Bool = false,
        showInPortalSummary: Bool = true
    ) {
        self.docType = docType
        self.titleAr = titleAr
        self.titleEn = titleEn
        self.titleKu = titleKu
        self.isVehicle = isVehicle
        self.isRequired = isRequired
        self.needsExpiry = needsExpiry
        self.showInPortalSummary = showInPortalSummary
    }

    /// 1:1 parity with Android `CaptainDocumentContract.types` & `BaghdadCatalog.REQUIRED_CAPTAIN_DOCUMENTS_SCHEMA`.
    public static let baghdadSchema: [CaptainDocumentRequirement] = CaptainDocumentContract.types
}

/// Native upload contract matching Android `CaptainDocumentContract.kt`, Migration 062 (7 official docs + 1 car photo),
/// and the Cloudflare Worker secure upload pipeline (`uploads-dev.yaba.taxi` / `uploads.yaba.taxi`).
public enum CaptainDocumentContract {
    public static let maxBytes: Int = 10 * 1024 * 1024

    public static let types: [CaptainDocumentRequirement] = [
        CaptainDocumentRequirement(
            docType: "national_id_front",
            titleAr: "البطاقة الموحدة - الوجه",
            titleEn: "Unified National ID (front)",
            titleKu: "کارتی نیشتمانی - پێشەوە",
            isVehicle: false,
            isRequired: true,
            needsExpiry: false,
            showInPortalSummary: true
        ),
        CaptainDocumentRequirement(
            docType: "national_id_back",
            titleAr: "البطاقة الموحدة - الظهر",
            titleEn: "Unified National ID (back)",
            titleKu: "کارتی نیشتمانی - پشتەوە",
            isVehicle: false,
            isRequired: true,
            needsExpiry: false,
            showInPortalSummary: false
        ),
        CaptainDocumentRequirement(
            docType: "driver_license_front",
            titleAr: "إجازة السوق - الوجه",
            titleEn: "Driving licence (front)",
            titleKu: "مۆڵەتی شۆفێری - پێشەوە",
            isVehicle: false,
            isRequired: true,
            needsExpiry: false,
            showInPortalSummary: true
        ),
        CaptainDocumentRequirement(
            docType: "driver_license_back",
            titleAr: "إجازة السوق - الظهر",
            titleEn: "Driving licence (back)",
            titleKu: "مۆڵەتی شۆفێری - پشتەوە",
            isVehicle: false,
            isRequired: true,
            needsExpiry: false,
            showInPortalSummary: false
        ),
        CaptainDocumentRequirement(
            docType: "vehicle_registration",
            titleAr: "سنوية السيارة - الوجه",
            titleEn: "Vehicle registration (front)",
            titleKu: "ساڵیانەی ئۆتۆمبێل - پێشەوە",
            isVehicle: true,
            isRequired: true,
            needsExpiry: false,
            showInPortalSummary: true
        ),
        CaptainDocumentRequirement(
            docType: "vehicle_registration_back",
            titleAr: "سنوية السيارة - الظهر",
            titleEn: "Vehicle registration (back)",
            titleKu: "ساڵیانەی ئۆتۆمبێل - پشتەوە",
            isVehicle: true,
            isRequired: true,
            needsExpiry: false,
            showInPortalSummary: false
        ),
        CaptainDocumentRequirement(
            docType: "captain_photo",
            titleAr: "الصورة الشخصية للكابتن",
            titleEn: "Captain portrait",
            titleKu: "وێنەی کەسی شۆفێر",
            isVehicle: false,
            isRequired: true,
            needsExpiry: false,
            showInPortalSummary: false
        ),
        CaptainDocumentRequirement(
            docType: "vehicle_photo_1",
            titleAr: "صورة السيارة (صورة واضحة واحدة)",
            titleEn: "Vehicle photo (1 clear photo)",
            titleKu: "وێنەی ئۆتۆمبێل (یەک وێنەی ڕوون)",
            isVehicle: true,
            isRequired: true,
            needsExpiry: false,
            showInPortalSummary: false
        ),
        CaptainDocumentRequirement(
            docType: "vehicle_ownership",
            titleAr: "عقد الملكية أو التخويل (اختياري)",
            titleEn: "Vehicle ownership (optional)",
            titleKu: "گرێبەستی خاوەندارێتی (ئارەزوومەندانە)",
            isVehicle: true,
            isRequired: false,
            needsExpiry: false,
            showInPortalSummary: false
        )
    ]

    /// Legacy and extra car-photo slots kept strictly for reading/re-uploading older records without breaking UI.
    public static let legacyTypes: [CaptainDocumentRequirement] = [
        CaptainDocumentRequirement(
            docType: "vehicle_photo_2",
            titleAr: "صورة شكل السيارة (2)",
            titleEn: "Vehicle appearance photo (2)",
            titleKu: "وێنەی ئۆتۆمبێل (2)",
            isVehicle: true,
            isRequired: false,
            needsExpiry: false,
            showInPortalSummary: false
        ),
        CaptainDocumentRequirement(
            docType: "vehicle_photo_3",
            titleAr: "صورة شكل السيارة (3)",
            titleEn: "Vehicle appearance photo (3)",
            titleKu: "وێنەی ئۆتۆمبێل (3)",
            isVehicle: true,
            isRequired: false,
            needsExpiry: false,
            showInPortalSummary: false
        ),
        CaptainDocumentRequirement(
            docType: "vehicle_photo_4",
            titleAr: "صورة شكل السيارة (4)",
            titleEn: "Vehicle appearance photo (4)",
            titleKu: "وێنەی ئۆتۆمبێل (4)",
            isVehicle: true,
            isRequired: false,
            needsExpiry: false,
            showInPortalSummary: false
        ),
        CaptainDocumentRequirement(
            docType: "vehicle_photo_5",
            titleAr: "صورة شكل السيارة (5)",
            titleEn: "Vehicle appearance photo (5)",
            titleKu: "وێنەی ئۆتۆمبێل (5)",
            isVehicle: true,
            isRequired: false,
            needsExpiry: false,
            showInPortalSummary: false
        ),
        CaptainDocumentRequirement(
            docType: "vehicle_front",
            titleAr: "صورة السيارة من الأمام",
            titleEn: "Vehicle front photo",
            titleKu: "وێنەی ئۆتۆمبێل لە پێشەوە",
            isVehicle: true,
            isRequired: false,
            needsExpiry: false,
            showInPortalSummary: false
        ),
        CaptainDocumentRequirement(
            docType: "vehicle_back",
            titleAr: "صورة السيارة من الخلف",
            titleEn: "Vehicle rear photo",
            titleKu: "وێنەی ئۆتۆمبێل لە پشتەوە",
            isVehicle: true,
            isRequired: false,
            needsExpiry: false,
            showInPortalSummary: false
        ),
        CaptainDocumentRequirement(
            docType: "vehicle_side",
            titleAr: "صورة السيارة من الجانب",
            titleEn: "Vehicle side photo",
            titleKu: "وێنەی ئۆتۆمبێل لە لاوە",
            isVehicle: true,
            isRequired: false,
            needsExpiry: false,
            showInPortalSummary: false
        )
    ]

    public static func definition(code: String) -> CaptainDocumentRequirement? {
        types.first(where: { $0.codeMatches(code) }) ?? legacyTypes.first(where: { $0.codeMatches(code) })
    }

    public static func validExpiry(docType: String, expiresAt: String?, referenceDate: Date = Date()) -> Bool {
        guard let def = definition(code: docType) else { return false }
        let trimmed = expiresAt?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            return !def.needsExpiry
        }
        guard let expDate = CaptainOnboardingRules.parseIsoDay(trimmed),
              let todayStart = CaptainOnboardingRules.startOfDay(referenceDate) else {
            return false
        }
        return expDate >= todayStart
    }

    public static func detectFileFormat(_ data: Data) -> (mime: String, ext: String)? {
        let count = data.count
        if count >= 3 {
            let b0 = data[0], b1 = data[1], b2 = data[2]
            if b0 == 0xFF, b1 == 0xD8, b2 == 0xFF {
                return ("image/jpeg", "jpg")
            }
        }
        if count >= 8 {
            let pngSig: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
            if Array(data.prefix(8)) == pngSig {
                return ("image/png", "png")
            }
        }
        if count >= 12 {
            if String(bytes: data.prefix(4), encoding: .ascii) == "RIFF",
               String(bytes: data[8..<12], encoding: .ascii) == "WEBP" {
                return ("image/webp", "webp")
            }
        }
        if count >= 5 {
            if String(bytes: data.prefix(5), encoding: .ascii) == "%PDF-" {
                return ("application/pdf", "pdf")
            }
        }
        return nil
    }

    public static func pathMatches(
        _ path: String,
        captainId: String,
        documentType: String,
        vehicleId: String?
    ) -> Bool {
        guard let def = definition(code: documentType) else { return false }
        let parts = path.split(separator: "/").map(String.init)
        if def.isVehicle {
            return parts.count == 5 &&
                parts[0] == captainId &&
                parts[1] == "vehicle" &&
                parts[2] == vehicleId &&
                parts[3] == documentType
        } else {
            return parts.count == 4 &&
                parts[0] == captainId &&
                parts[1] == "captain" &&
                parts[2] == documentType
        }
    }

    public static func objectPath(
        captainId: String,
        documentType: String,
        vehicleId: String?,
        key: String = UUID().uuidString.lowercased(),
        ext: String
    ) -> String? {
        guard let def = definition(code: documentType) else { return nil }
        guard ["jpg", "png", "webp", "pdf"].contains(ext.lowercased()) else { return nil }
        let cleanCaptain = captainId.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanCaptain.isEmpty, !cleanKey.isEmpty else { return nil }
        if def.isVehicle {
            guard let vid = vehicleId?.trimmingCharacters(in: .whitespacesAndNewlines), !vid.isEmpty else {
                return nil
            }
            return "\(cleanCaptain)/vehicle/\(vid)/\(documentType)/\(cleanKey).\(ext.lowercased())"
        } else {
            return "\(cleanCaptain)/captain/\(documentType)/\(cleanKey).\(ext.lowercased())"
        }
    }
}

private extension CaptainDocumentRequirement {
    func codeMatches(_ code: String) -> Bool {
        docType == code
    }
}

public struct CaptainProfileDraft: Codable, Sendable, Equatable {
    public var legalName: String
    public var licenseNumber: String
    public var licenseExpiryDate: String
    public var dateOfBirth: String
    public var nationalIdLast4: String
    public var address: String
    public var cityId: Int
    public var applicationStatus: String?
    public var gender: String

    public init(
        legalName: String = "",
        licenseNumber: String = "",
        licenseExpiryDate: String = "",
        dateOfBirth: String = "",
        nationalIdLast4: String = "",
        address: String = "",
        cityId: Int = 1,
        applicationStatus: String? = nil,
        gender: String = "unverified"
    ) {
        self.legalName = legalName
        self.licenseNumber = licenseNumber
        self.licenseExpiryDate = licenseExpiryDate
        self.dateOfBirth = dateOfBirth
        self.nationalIdLast4 = nationalIdLast4
        self.address = address
        self.cityId = cityId
        self.applicationStatus = applicationStatus
        self.gender = gender
    }

    enum CodingKeys: String, CodingKey {
        case legalName = "legal_name"
        case licenseNumber = "license_number"
        case licenseExpiryDate = "license_expiry_date"
        case dateOfBirth = "date_of_birth"
        case nationalIdLast4 = "national_id_last4"
        case address
        case cityId = "city_id"
        case applicationStatus = "application_status"
        case gender = "captain_classification"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.legalName = c.decodeNonBlankStringIfPresent(forKey: .legalName) ?? ""
        self.licenseNumber = c.decodeNonBlankStringIfPresent(forKey: .licenseNumber) ?? ""
        self.licenseExpiryDate = String((c.decodeNonBlankStringIfPresent(forKey: .licenseExpiryDate) ?? "").prefix(10))
        self.dateOfBirth = String((c.decodeNonBlankStringIfPresent(forKey: .dateOfBirth) ?? "").prefix(10))
        self.nationalIdLast4 = c.decodeNonBlankStringIfPresent(forKey: .nationalIdLast4) ?? ""
        self.address = c.decodeNonBlankStringIfPresent(forKey: .address) ?? ""
        self.cityId = c.decodeFlexibleIntIfPresent(forKey: .cityId) ?? 1
        self.applicationStatus = c.decodeNonBlankStringIfPresent(forKey: .applicationStatus)
        let cls = c.decodeNonBlankStringIfPresent(forKey: .gender)
        if cls == "male" || cls == "female" || cls == "unverified" {
            self.gender = cls ?? "unverified"
        } else {
            self.gender = "unverified"
        }
    }
}

public struct CaptainVehicleDraft: Codable, Sendable, Equatable {
    public var id: String?
    public var vehicleType: String
    public var make: String
    public var model: String
    public var manufactureYear: String
    public var color: String
    public var plateNumber: String
    public var seatCount: String
    public var registrationExpiryDate: String
    public var approvalStatus: String?

    public init(
        id: String? = nil,
        vehicleType: String = "sedan",
        make: String = "",
        model: String = "",
        manufactureYear: String = "",
        color: String = "",
        plateNumber: String = "",
        seatCount: String = "4",
        registrationExpiryDate: String = "",
        approvalStatus: String? = nil
    ) {
        self.id = id
        self.vehicleType = vehicleType
        self.make = make
        self.model = model
        self.manufactureYear = manufactureYear
        self.color = color
        self.plateNumber = plateNumber
        self.seatCount = seatCount
        self.registrationExpiryDate = registrationExpiryDate
        self.approvalStatus = approvalStatus
    }

    enum CodingKeys: String, CodingKey {
        case id
        case vehicleType = "vehicle_type"
        case make
        case model
        case manufactureYear = "manufacture_year"
        case color
        case plateNumber = "plate_number"
        case seatCount = "seat_count"
        case registrationExpiryDate = "registration_expiry_date"
        case approvalStatus = "approval_status"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id)
        self.vehicleType = c.decodeNonBlankStringIfPresent(forKey: .vehicleType) ?? "sedan"
        self.make = c.decodeNonBlankStringIfPresent(forKey: .make) ?? ""
        self.model = c.decodeNonBlankStringIfPresent(forKey: .model) ?? ""
        if let yr = c.decodeFlexibleIntIfPresent(forKey: .manufactureYear) {
            self.manufactureYear = String(yr)
        } else {
            self.manufactureYear = c.decodeNonBlankStringIfPresent(forKey: .manufactureYear) ?? ""
        }
        self.color = c.decodeNonBlankStringIfPresent(forKey: .color) ?? ""
        self.plateNumber = c.decodeNonBlankStringIfPresent(forKey: .plateNumber) ?? ""
        if let seats = c.decodeFlexibleIntIfPresent(forKey: .seatCount) {
            self.seatCount = String(seats)
        } else {
            self.seatCount = c.decodeNonBlankStringIfPresent(forKey: .seatCount) ?? "4"
        }
        self.registrationExpiryDate = String((c.decodeNonBlankStringIfPresent(forKey: .registrationExpiryDate) ?? "").prefix(10))
        self.approvalStatus = c.decodeNonBlankStringIfPresent(forKey: .approvalStatus)
    }
}

public enum CaptainOnboardingRules {
    public static let vehicleTypes: [String] = ["sedan", "suv", "van", "tuktuk", "other"]

    private static func dayFormatter() -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.calendar = Calendar(identifier: .gregorian)
        f.isLenient = false
        f.dateFormat = "yyyy-MM-dd"
        return f
    }

    public static func formatIsoDay(_ date: Date) -> String {
        let f = dayFormatter()
        f.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current
        return f.string(from: date)
    }

    public static func parseIsoDay(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 10,
              trimmed.range(of: #"^\d{4}-\d{2}-\d{2}$"#, options: .regularExpression) != nil else {
            return nil
        }
        return dayFormatter().date(from: trimmed)
    }

    public static func startOfDay(_ date: Date) -> Date? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        guard let y = comps.year, let m = comps.month, let d = comps.day else { return nil }
        let iso = String(format: "%04d-%02d-%02d", y, m, d)
        return dayFormatter().date(from: iso)
    }

    public static func profileProblems(_ d: CaptainProfileDraft, referenceDate: Date = Date()) -> [String] {
        var out: [String] = []
        if d.legalName.trimmingCharacters(in: .whitespacesAndNewlines).count < 3 {
            out.append("legal_name")
        }
        if d.licenseNumber.trimmingCharacters(in: .whitespacesAndNewlines).count < 3 {
            out.append("license_number")
        }
        let today = startOfDay(referenceDate) ?? referenceDate
        if let exp = parseIsoDay(d.licenseExpiryDate) {
            if exp < today { out.append("license_expiry_date") }
        } else {
            out.append("license_expiry_date")
        }

        var utcCal = Calendar(identifier: .gregorian)
        utcCal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let adultLimit = utcCal.date(byAdding: .year, value: -18, to: today) ?? today
        if let dob = parseIsoDay(d.dateOfBirth) {
            if dob > adultLimit { out.append("date_of_birth") }
        } else {
            out.append("date_of_birth")
        }

        let id4 = d.nationalIdLast4.trimmingCharacters(in: .whitespacesAndNewlines)
        if !id4.isEmpty && id4.range(of: #"^\d{4}$"#, options: .regularExpression) == nil {
            out.append("national_id_last4")
        }
        let addr = d.address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !addr.isEmpty && !(3...500).contains(addr.count) {
            out.append("address")
        }
        return out
    }

    public static func vehicleProblems(_ v: CaptainVehicleDraft, referenceDate: Date = Date()) -> [String] {
        var out: [String] = []
        if !vehicleTypes.contains(v.vehicleType) {
            out.append("vehicle_type")
        }
        if v.make.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            out.append("make")
        }
        if v.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            out.append("model")
        }
        let currentYear = Calendar(identifier: .gregorian).component(.year, from: referenceDate)
        let maxYear = currentYear + 1
        if let yr = Int(v.manufactureYear.trimmingCharacters(in: .whitespacesAndNewlines)),
           (1980...maxYear).contains(yr) {
            // valid
        } else {
            out.append("manufacture_year")
        }
        if v.color.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            out.append("color")
        }
        if v.plateNumber.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 {
            out.append("plate_number")
        }
        if let seats = Int(v.seatCount.trimmingCharacters(in: .whitespacesAndNewlines)),
           (1...20).contains(seats) {
            // valid
        } else {
            out.append("seat_count")
        }
        let regExp = v.registrationExpiryDate.trimmingCharacters(in: .whitespacesAndNewlines)
        if !regExp.isEmpty {
            let today = startOfDay(referenceDate) ?? referenceDate
            if let exp = parseIsoDay(regExp) {
                if exp < today { out.append("registration_expiry_date") }
            } else {
                out.append("registration_expiry_date")
            }
        }
        return out
    }

    public static func message(for field: String, language: YabaAppLanguage) -> String {
        switch field {
        case "legal_name":
            return language.tr("أدخل الاسم الكامل كما في الهوية (3 أحرف على الأقل).", "Enter your full legal name (at least 3 characters).", "ناوی تەواو بنووسە وەک ناسنامە (لانی کەم ٣ پیت).")
        case "license_number":
            return language.tr("أدخل رقم إجازة السوق.", "Enter your driving licence number.", "ژمارەی مۆڵەتی شۆفێری بنووسە.")
        case "license_expiry_date":
            return language.tr("تاريخ انتهاء الإجازة مطلوب ويجب أن يكون اليوم أو بعده (YYYY-MM-DD).", "Licence expiry is required and must be today or later (YYYY-MM-DD).", "ڕێکەوتی بەسەرچوونی مۆڵەت پێویستە و دەبێت ئەمڕۆ یان داهاتوو بێت.")
        case "date_of_birth":
            return language.tr("أدخل تاريخ الميلاد (YYYY-MM-DD). يجب أن يكون عمرك 18 سنة أو أكثر.", "Enter your date of birth (YYYY-MM-DD). You must be 18 or older.", "ڕێکەوتی لەدایکبوون بنووسە (١٨ ساڵ یان سەرووتر).")
        case "national_id_last4":
            return language.tr("آخر 4 أرقام من الهوية يجب أن تكون 4 أرقام.", "The last 4 ID digits must be 4 numbers.", "٤ ژمارەی کۆتایی ناسنامە دەبێت ٤ ژمارە بێت.")
        case "address":
            return language.tr("العنوان يجب أن يكون من 3 إلى 500 حرف.", "Address must be 3–500 characters.", "ناونیشان دەبێت لە ٣ بۆ ٥٠٠ پیت بێت.")
        case "vehicle_type":
            return language.tr("اختر نوع المركبة.", "Choose the vehicle type.", "جۆری ئۆتۆمبێل هەڵبژێرە.")
        case "make":
            return language.tr("أدخل الشركة المصنعة للمركبة.", "Enter the vehicle make.", "کۆمپانیای دروستکەری ئۆتۆمبێل بنووسە.")
        case "model":
            return language.tr("أدخل موديل المركبة.", "Enter the vehicle model.", "مۆدێلی ئۆتۆمبێل بنووسە.")
        case "manufacture_year":
            return language.tr("أدخل سنة صنع صحيحة.", "Enter a valid manufacture year.", "ساڵی دروستکردنی دروست بنووسە.")
        case "color":
            return language.tr("أدخل لون المركبة.", "Enter the vehicle colour.", "ڕەنگی ئۆتۆمبێل بنووسە.")
        case "plate_number":
            return language.tr("أدخل رقم اللوحة.", "Enter the plate number.", "ژمارەی تابلۆ بنووسە.")
        case "seat_count":
            return language.tr("عدد المقاعد من 1 إلى 20.", "Seats must be between 1 and 20.", "ژمارەی کورسی دەبێت لە ١ بۆ ٢٠ بێت.")
        case "registration_expiry_date":
            return language.tr("تاريخ انتهاء السنوية يجب أن يكون اليوم أو بعده (YYYY-MM-DD).", "Registration expiry must be today or later (YYYY-MM-DD).", "ڕێکەوتی بەسەرچوونی ساڵیانە دەبێت ئەمڕۆ یان داهاتوو بێت.")
        default:
            return language.tr("تحقق من البيانات المدخلة.", "Check the entered details.", "زانیارییە تۆمارکراوەکان بپشکنە.")
        }
    }
}

public struct CaptainDocumentRecord: Codable, Sendable, Equatable, Identifiable {
    public var id: String { docType }
    public let docType: String
    public let objectPath: String?
    public let reviewStatus: String
    public let uploadedAt: String?
    public let rejectionReason: String?
    public let expiresAt: String?
    public let vehicleId: String?

    public var status: CaptainDocumentUploadStatus {
        let resolved = CaptainDocumentUploadStatus.fromReviewStatus(reviewStatus)
        if resolved != .notUploaded {
            return resolved
        }
        return (objectPath?.isEmpty == false) ? .pendingReview : .notUploaded
    }

    enum CodingKeys: String, CodingKey {
        case docType = "document_type"
        case objectPath = "object_path"
        case reviewStatus = "review_status"
        case uploadedAt = "uploaded_at"
        case rejectionReason = "rejection_reason"
        case expiresAt = "expires_at"
        case vehicleId = "vehicle_id"
    }

    public init(
        docType: String,
        objectPath: String?,
        reviewStatus: String,
        uploadedAt: String?,
        rejectionReason: String? = nil,
        expiresAt: String? = nil,
        vehicleId: String? = nil
    ) {
        self.docType = docType
        self.objectPath = objectPath
        self.reviewStatus = reviewStatus
        self.uploadedAt = uploadedAt
        self.rejectionReason = rejectionReason
        self.expiresAt = expiresAt
        self.vehicleId = vehicleId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.docType = c.decodeNonBlankStringIfPresent(forKey: .docType) ?? ""
        self.objectPath = c.decodeNonBlankStringIfPresent(forKey: .objectPath)
        self.reviewStatus = c.decodeNonBlankStringIfPresent(forKey: .reviewStatus) ?? "not_uploaded"
        self.uploadedAt = c.decodeNonBlankStringIfPresent(forKey: .uploadedAt)
        self.rejectionReason = c.decodeNonBlankStringIfPresent(forKey: .rejectionReason)
        self.expiresAt = c.decodeNonBlankStringIfPresent(forKey: .expiresAt).map { String($0.prefix(10)) }
        self.vehicleId = c.decodeNonBlankStringIfPresent(forKey: .vehicleId)
    }
}

public struct CaptainDocumentUploadOutcome: Sendable, Equatable {
    public let record: CaptainDocumentRecord?
    public let objectPath: String?
    public let storageDone: Bool

    public init(record: CaptainDocumentRecord? = nil, objectPath: String? = nil, storageDone: Bool = false) {
        self.record = record
        self.objectPath = objectPath
        self.storageDone = storageDone
    }
}

// MARK: - Captain Notifications & Lost Items

public struct CaptainNotificationItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tripId: String?
    public let notificationType: String
    public let category: String
    public let titleAr: String
    public let bodyAr: String
    public let isRead: Bool
    public let createdAt: String

    enum CodingKeys: String, CodingKey {
        case id
        case tripId = "trip_id"
        case notificationType = "notification_type"
        case category
        case titleAr = "title_ar"
        case bodyAr = "body_ar"
        case isRead = "is_read"
        case readAt = "read_at"
        case createdAt = "created_at"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId)
        self.notificationType = c.decodeNonBlankStringIfPresent(forKey: .notificationType) ?? ""
        self.category = c.decodeNonBlankStringIfPresent(forKey: .category) ?? "announcements"
        self.titleAr = c.decodeNonBlankStringIfPresent(forKey: .titleAr) ?? "إشعار يابة"
        self.bodyAr = c.decodeNonBlankStringIfPresent(forKey: .bodyAr) ?? ""
        let readAtVal = c.decodeNonBlankStringIfPresent(forKey: .readAt)
        self.isRead = c.decodeFlexibleBoolIfPresent(forKey: .isRead) ?? (readAtVal != nil)
        self.createdAt = c.decodeNonBlankStringIfPresent(forKey: .createdAt) ?? ""
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(tripId, forKey: .tripId)
        try c.encode(notificationType, forKey: .notificationType)
        try c.encode(category, forKey: .category)
        try c.encode(titleAr, forKey: .titleAr)
        try c.encode(bodyAr, forKey: .bodyAr)
        try c.encode(isRead, forKey: .isRead)
        try c.encode(createdAt, forKey: .createdAt)
    }
}

public struct CaptainLostItemReport: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tripId: String?
    public let tripShortCode: String?
    public let itemDescription: String
    public let status: String
    public let createdAt: String?
    public let returnNote: String?

    enum CodingKeys: String, CodingKey {
        case id
        case tripId = "trip_id"
        case tripShortCode = "trip_short_code"
        case itemDescription = "item_description"
        case status
        case createdAt = "created_at"
        case returnNote = "return_note"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId)
        self.tripShortCode = c.decodeNonBlankStringIfPresent(forKey: .tripShortCode)
        self.itemDescription = c.decodeNonBlankStringIfPresent(forKey: .itemDescription) ?? ""
        self.status = c.decodeNonBlankStringIfPresent(forKey: .status) ?? "reported"
        self.createdAt = c.decodeNonBlankStringIfPresent(forKey: .createdAt)
        self.returnNote = c.decodeNonBlankStringIfPresent(forKey: .returnNote)
    }
}
