import CryptoKit
import Foundation
import os

private let captainApiLogger = Logger(subsystem: "com.yaba.core", category: "CaptainAPI")

/// Captain-specific typed backend endpoints (`taxi-trips`, `taxi-assistant`, `taxi-notifications`, `rest/v1/*`).
public extension ApiClient {

    // MARK: - 1. Captain Profile, Presence, Radar & Vehicle Classes

    func fetchCaptainStatus() async throws -> CaptainProfileStatus {
        let rawData = try await sendRawData(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ["action": YabaEndpoints.Trips.Action.captainStatus.rawValue],
            requireUserToken: true
        )
        let session = await currentSession()
        let obj = (try? JSONSerialization.jsonObject(with: rawData) as? [String: Any]) ?? [:]
        if (obj["ok"] as? Bool) == false, let err = obj["error"] as? String {
            let msgAr = (obj["message_ar"] as? String) ?? err
            throw ApiError.backendCode(statusCode: 400, code: err, messageAr: msgAr, messageEn: err)
        }
        let root = (obj["status"] as? [String: Any]) ?? (obj["captain"] as? [String: Any]) ?? obj
        let appObj = root["application"] as? [String: Any]
        let vehObj = (root["vehicle"] as? [String: Any]) ?? (root["active_vehicle"] as? [String: Any])
        let subObj = root["subscription"] as? [String: Any]
        let trialObj = root["trial"] as? [String: Any]
        let presObj = root["presence"] as? [String: Any]
        let ratingObj = root["rating"] as? [String: Any]

        let vehicle: CaptainVehicleInfo? = vehObj.flatMap { v in
            guard let vData = try? JSONSerialization.data(withJSONObject: v) else { return nil }
            return try? JSONDecoder().decode(CaptainVehicleInfo.self, from: vData)
        }

        let subscription: CaptainSubscriptionInfo? = subObj.flatMap { s in
            guard let sData = try? JSONSerialization.data(withJSONObject: s) else { return nil }
            return try? JSONDecoder().decode(CaptainSubscriptionInfo.self, from: sData)
        }

        let trial: CaptainTrialInfo? = trialObj.flatMap { t in
            guard let tData = try? JSONSerialization.data(withJSONObject: t) else { return nil }
            return try? JSONDecoder().decode(CaptainTrialInfo.self, from: tData)
        }

        let restDict = (root["temporary_restriction"] as? [String: Any])
            ?? (obj["temporary_restriction"] as? [String: Any])
            ?? ((root["enforcement"] as? [String: Any])?["restriction"] as? [String: Any])
            ?? ((obj["enforcement"] as? [String: Any])?["restriction"] as? [String: Any])
        let restriction: CaptainTemporaryRestriction? = restDict.flatMap { r in
            guard let rData = try? JSONSerialization.data(withJSONObject: r) else { return nil }
            return try? JSONDecoder().decode(CaptainTemporaryRestriction.self, from: rData)
        }

        var isOnlineValue = (presObj?["is_online"] as? Bool) ?? (root["is_online"] as? Bool)
        if isOnlineValue == nil, let uid = session?.userId, !uid.isEmpty {
            isOnlineValue = await fetchCaptainOnlinePresence(captainId: uid)
        }

        let rawReasons = (root["blocking_reasons"] as? [String]) ?? (obj["blocking_reasons"] as? [String]) ?? []
        let fullNameRaw = (root["full_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let legalName = (appObj?["legal_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = [fullNameRaw, legalName, session?.fullName, "كابتن يابة"]
            .compactMap { $0 }
            .first(where: { !$0.isEmpty && $0.lowercased() != "null" }) ?? "كابتن يابة"

        let ratingCount = max(0, (ratingObj?["count"] as? NSNumber)?.intValue ?? 0)
        let ratingAvg: Double? = ratingCount > 0 ? (ratingObj?["avg"] as? NSNumber)?.doubleValue : nil

        let acceptancePct = (root["acceptance_rate_pct"] as? NSNumber)?.intValue
            ?? (ratingObj?["acceptance_rate_pct"] as? NSNumber)?.intValue
            ?? 100

        let endsAt = (subObj?["ends_at"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanEnds: String
        if let endsAt, !endsAt.isEmpty, endsAt.lowercased() != "null" {
            cleanEnds = String(endsAt.prefix(10))
        } else {
            cleanEnds = "-"
        }

        return CaptainProfileStatus(
            userId: (root["user_id"] as? String) ?? session?.userId ?? "",
            fullName: resolvedName,
            phone: (root["phone"] as? String) ?? session?.phoneE164 ?? "",
            isPhoneVerified: (root["phone_verified"] as? Bool) ?? session?.isPhoneVerified ?? false,
            approvalStatus: (appObj?["status"] as? String) ?? (root["approval_status"] as? String) ?? "pending_review",
            operationalEligible: (root["can_receive_trips"] as? Bool) ?? (root["operational_eligible"] as? Bool) ?? false,
            activeVehicle: vehicle,
            subscriptionStatus: (subObj?["status"] as? String) ?? (root["subscription_status"] as? String) ?? "none",
            subscriptionPlanNameAr: (subObj?["plan_name_ar"] as? String)
                ?? (root["subscription_plan"] as? String)
                ?? "الاشتراك الشهري لكابتن يابة",
            subscriptionExpiresAtAr: cleanEnds,
            walletBalanceIqd: (root["wallet_balance_iqd"] as? NSNumber)?.intValue ?? 0,
            isOnline: isOnlineValue ?? false,
            vehicleStatus: vehObj?["status"] as? String,
            blockingReasons: rawReasons,
            subscription: subscription,
            trial: trial,
            pendingSubscriptionRequest: (root["pending_subscription_request"] as? Bool) ?? false,
            ratingCount: ratingCount,
            ratingAvg: ratingAvg,
            captainClassification: (appObj?["classification"] as? String) ?? "unverified",
            acceptanceRatePct: min(100, max(0, acceptancePct)),
            temporaryRestriction: restriction
        )
    }

    func fetchCaptainOnlinePresence(captainId: String) async -> Bool? {
        guard !captainId.isEmpty else { return nil }
        struct PresenceRow: Decodable {
            let isOnline: Bool?
            enum CodingKeys: String, CodingKey { case isOnline = "is_online" }
        }
        let rows: [PresenceRow]? = try? await send(
            path: YabaEndpoints.Captain.presence(captainId: captainId),
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
        return rows?.first?.isOnline
    }

    func updateCaptainPresence(
        online: Bool,
        latitude: Double? = nil,
        longitude: Double? = nil,
        forceSync: Bool = false
    ) async throws -> Bool {
        struct PresenceBody: Encodable {
            let action: String
            let isOnline: Bool
            let forceSync: Bool?
            let latitude: Double?
            let longitude: Double?

            enum CodingKeys: String, CodingKey {
                case action
                case isOnline = "is_online"
                case forceSync = "force_sync"
                case latitude, longitude
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: PresenceBody(
                action: YabaEndpoints.Trips.Action.updatePresence.rawValue,
                isOnline: online,
                forceSync: forceSync ? true : nil,
                latitude: latitude,
                longitude: longitude
            ),
            requireUserToken: true
        )
        return online
    }

    func fetchRadarRequests(classCodes: [String]? = nil, limit: Int = 25) async throws -> RadarSnapshot {
        struct RadarBody: Encodable {
            let action: String
            let limit: Int
            let classCodes: [String]?
            enum CodingKeys: String, CodingKey {
                case action, limit
                case classCodes = "class_codes"
            }
        }
        let data = try await sendRawData(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: RadarBody(
                action: YabaEndpoints.Trips.Action.radarRequests.rawValue,
                limit: limit,
                classCodes: classCodes?.isEmpty == false ? classCodes : nil
            ),
            requireUserToken: true
        )
        let obj = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let restricted = (obj["restricted"] as? Bool) ?? false
        let restDict = (obj["restriction"] as? [String: Any]) ?? (obj["temporary_restriction"] as? [String: Any])
        let restriction: CaptainTemporaryRestriction? = restDict.flatMap { r in
            guard let d = try? JSONSerialization.data(withJSONObject: r) else { return nil }
            return try? JSONDecoder().decode(CaptainTemporaryRestriction.self, from: d)
        }
        var items: [RadarRequestItem] = []
        if !restricted, let arr = obj["requests"] as? [[String: Any]] {
            for row in arr {
                if let rData = try? JSONSerialization.data(withJSONObject: row),
                   let decoded = try? JSONDecoder().decode(RadarRequestItem.self, from: rData) {
                    items.append(decoded)
                }
            }
        }
        let radiusM = (obj["requests"] as? [[String: Any]])?.first?["radius_m"] as? Int
        return RadarSnapshot(requests: items, radiusM: radiusM, restricted: restricted, restriction: restriction)
    }

    func fetchRadarClasses() async throws -> RadarClassesSnapshot {
        let data = try await sendRawData(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ["action": YabaEndpoints.Trips.Action.radarClasses.rawValue],
            requireUserToken: true
        )
        return parseRadarClassesData(data)
    }

    func setRadarClasses(classCodes: [String]?) async throws -> RadarClassesSnapshot {
        struct SetClassesBody: Encodable {
            let action: String
            let classCodes: [String]?
            enum CodingKeys: String, CodingKey {
                case action
                case classCodes = "class_codes"
            }
        }
        let data = try await sendRawData(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: SetClassesBody(
                action: YabaEndpoints.Trips.Action.setRadarClasses.rawValue,
                classCodes: classCodes?.isEmpty == false ? classCodes : nil
            ),
            requireUserToken: true
        )
        return parseRadarClassesData(data)
    }

    private func parseRadarClassesData(_ data: Data) -> RadarClassesSnapshot {
        let obj = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let v = obj["vehicle"] as? [String: Any]
        let vehicleLabel = [
            v?["make"] as? String,
            v?["model"] as? String,
            v?["plate"] as? String
        ].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let seatCount = (v?["seat_count"] as? NSNumber)?.intValue
        let allSelected = (obj["all_selected"] as? Bool) ?? false
        var options: [RadarClassOption] = []
        if let arr = obj["classes"] as? [[String: Any]],
           let cData = try? JSONSerialization.data(withJSONObject: arr),
           let decoded = try? JSONDecoder().decode([RadarClassOption].self, from: cData) {
            options = decoded
        }
        return RadarClassesSnapshot(
            vehicleLabel: vehicleLabel.isEmpty ? nil : vehicleLabel,
            seatCount: seatCount,
            allSelected: allSelected,
            classes: options
        )
    }

    func fetchCaptainActiveTrip() async throws -> ActiveTripSummary? {
        guard let session = await currentSession(), !session.userId.isEmpty else { return nil }
        guard let trip = try await fetchActiveTripDetails() else { return nil }
        if let capId = trip.captain?.captainId, !capId.isEmpty, capId != session.userId {
            return nil
        }
        return trip
    }

    func transitionCaptainTrip(
        tripId: String,
        tripAction: String,
        reason: String? = nil,
        reasonCode: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil,
        accuracyM: Double? = nil,
        idempotencyKey: String = UUID().uuidString
    ) async throws -> ActiveTripSummary? {
        struct CapTransBody: Encodable {
            let action: String
            let tripId: String
            let tripAction: String
            let reason: String?
            let reasonCode: String?
            let latitude: Double?
            let longitude: Double?
            let accuracyM: Double?
            let idempotencyKey: String

            enum CodingKeys: String, CodingKey {
                case action
                case tripId = "trip_id"
                case tripAction = "trip_action"
                case reason
                case reasonCode = "reason_code"
                case latitude, longitude
                case accuracyM = "accuracy_m"
                case idempotencyKey = "idempotency_key"
            }
        }
        let rawData = try await sendRawData(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: CapTransBody(
                action: YabaEndpoints.Trips.Action.transitionTrip.rawValue,
                tripId: tripId,
                tripAction: tripAction,
                reason: reason,
                reasonCode: reasonCode,
                latitude: latitude,
                longitude: longitude,
                accuracyM: (accuracyM?.isFinite == true) ? accuracyM : nil,
                idempotencyKey: idempotencyKey
            ),
            timeoutInterval: tripAction == "accept" ? 12 : nil,
            requireUserToken: true
        )
        let obj = (try? JSONSerialization.jsonObject(with: rawData) as? [String: Any]) ?? [:]
        let errStr = (obj["error"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        if (obj["ok"] as? Bool) == false || (errStr?.isEmpty == false) {
            throw mapServerError(statusCode: 400, data: rawData, response: nil)
        }
        let env = try? JSONDecoder().decode(TripActionEnvelope.self, from: rawData)
        return env?.details ?? env?.trip
    }

    func respondCaptainDestinationChange(
        changeId: String,
        accept: Bool,
        declineReason: String? = nil,
        idempotencyKey: String = UUID().uuidString
    ) async throws -> ActiveTripSummary? {
        struct RespondBody: Encodable {
            let action: String
            let changeId: String
            let accept: Bool
            let declineReason: String?
            let idempotencyKey: String

            enum CodingKeys: String, CodingKey {
                case action
                case changeId = "change_id"
                case accept
                case declineReason = "decline_reason"
                case idempotencyKey = "idempotency_key"
            }
        }
        let cleanedDecline = declineReason?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let boundedDecline: String? = cleanedDecline.flatMap { $0.isEmpty ? nil : String($0.prefix(300)) }
        let env: TripActionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: RespondBody(
                action: YabaEndpoints.Trips.Action.respondDestinationChange.rawValue,
                changeId: changeId,
                accept: accept,
                declineReason: boundedDecline,
                idempotencyKey: idempotencyKey
            ),
            requireUserToken: true
        )
        return env.details ?? env.trip
    }

    func escalateCaptainEarlyTerminationSupport(tripId: String, reason: String? = nil) async throws {
        struct Body: Encodable {
            let action: String
            let tripId: String
            let reason: String?
            enum CodingKeys: String, CodingKey {
                case action
                case tripId = "trip_id"
                case reason
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: Body(
                action: YabaEndpoints.Trips.Action.escalateEarlyTerminationSupport.rawValue,
                tripId: tripId,
                reason: reason?.trimmingCharacters(in: .whitespacesAndNewlines)
            ),
            requireUserToken: true
        )
    }

    func completeCaptainEarlyTermination(tripId: String) async throws -> ActiveTripSummary? {
        struct Body: Encodable {
            let action: String
            let tripId: String
            enum CodingKeys: String, CodingKey {
                case action
                case tripId = "trip_id"
            }
        }
        let env: TripActionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: Body(
                action: YabaEndpoints.Trips.Action.completeEarlyTermination.rawValue,
                tripId: tripId
            ),
            requireUserToken: true
        )
        return env.details ?? env.trip
    }

    func captainEmergencyTerminateTrip(
        tripId: String,
        reasonCode: String,
        notes: String? = nil,
        latitude: Double? = nil,
        longitude: Double? = nil
    ) async throws -> ActiveTripSummary? {
        struct Body: Encodable {
            let action: String
            let tripId: String
            let reasonCode: String
            let notes: String?
            let latitude: Double?
            let longitude: Double?
            enum CodingKeys: String, CodingKey {
                case action
                case tripId = "trip_id"
                case reasonCode = "reason_code"
                case notes, latitude, longitude
            }
        }
        let env: TripActionEnvelope = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: Body(
                action: YabaEndpoints.Trips.Action.emergencyTerminateTrip.rawValue,
                tripId: tripId,
                reasonCode: reasonCode,
                notes: notes?.trimmingCharacters(in: .whitespacesAndNewlines),
                latitude: latitude,
                longitude: longitude
            ),
            requireUserToken: true
        )
        return env.details ?? env.trip
    }

    // MARK: - 2. Earnings, Financial Calendar, Trip History, Wallet & Tiers

    func fetchCaptainFinancialSummary(year: Int? = nil, month: Int? = nil) async throws -> CaptainFinancialSummary {
        struct SummaryBody: Encodable {
            let action: String
            let year: Int?
            let month: Int?
        }
        let data = try await sendRawData(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: SummaryBody(action: "captain_financial_summary", year: year, month: month),
            requireUserToken: true
        )
        let root = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let s = (root["summary"] as? [String: Any]) ?? root
        let decoder = JSONDecoder()

        func decodeSection<T: Decodable>(_ key: String, fallback: T) -> T {
            guard let sub = s[key],
                  let subData = try? JSONSerialization.data(withJSONObject: sub),
                  let val = try? decoder.decode(T.self, from: subData) else {
                return fallback
            }
            return val
        }

        let today = decodeSection("today", fallback: CaptainTodayFinancials())
        let week = decodeSection("week", fallback: CaptainWeekFinancials())
        let monthFin = decodeSection("month", fallback: CaptainMonthFinancials())
        let allTime = decodeSection("all_time", fallback: CaptainAllTimeFinancials())
        let comparison = decodeSection("comparison", fallback: CaptainPeriodComparison())
        let wallet = decodeSection("wallet", fallback: WalletBalanceInfo())
        let daily: [CaptainDailyChartPoint] = decodeSection("daily_chart", fallback: [])
        let monthly: [CaptainMonthlyChartPoint] = decodeSection("monthly_chart", fallback: [])

        return CaptainFinancialSummary(
            selectedYear: (s["selected_year"] as? NSNumber)?.intValue ?? monthFin.year,
            selectedMonth: (s["selected_month"] as? NSNumber)?.intValue ?? monthFin.month,
            baghdadToday: (s["baghdad_today"] as? String) ?? today.date,
            isCurrentMonth: (s["is_current_month"] as? Bool) ?? true,
            accountingNoteAr: (s["accounting_note_ar"] as? String) ?? "",
            today: today,
            week: week,
            month: monthFin,
            allTime: allTime,
            comparison: comparison,
            wallet: wallet,
            dailyChart: daily,
            monthlyChart: monthly
        )
    }

    func fetchCaptainFinancialCalendar(year: Int? = nil, month: Int? = nil) async throws -> CaptainFinancialCalendar {
        struct CalBody: Encodable {
            let action: String
            let year: Int?
            let month: Int?
        }
        let data = try await sendRawData(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: CalBody(action: "captain_financial_calendar", year: year, month: month),
            requireUserToken: true
        )
        let root = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let calObj = (root["calendar"] as? [String: Any]) ?? root
        let calData = try JSONSerialization.data(withJSONObject: calObj)
        return try JSONDecoder().decode(CaptainFinancialCalendar.self, from: calData)
    }

    func fetchCaptainDayDetails(date: String) async throws -> CaptainDayDetails {
        let data = try await sendRawData(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ["action": "captain_day_details", "date": date],
            requireUserToken: true
        )
        let root = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let dayObj = (root["day"] as? [String: Any]) ?? root
        let dayData = try JSONSerialization.data(withJSONObject: dayObj)
        return try JSONDecoder().decode(CaptainDayDetails.self, from: dayData)
    }

    func fetchCaptainTripHistory(
        category: String = "all",
        period: String = "all",
        year: Int? = nil,
        month: Int? = nil,
        dateFrom: String? = nil,
        dateTo: String? = nil,
        beforeTs: String? = nil,
        beforeId: String? = nil,
        limit: Int = 25
    ) async throws -> CaptainTripHistoryPage {
        struct HistoryBody: Encodable {
            let action: String
            let category: String
            let period: String
            let limit: Int
            let year: Int?
            let month: Int?
            let dateFrom: String?
            let dateTo: String?
            let beforeTs: String?
            let beforeId: String?

            enum CodingKeys: String, CodingKey {
                case action, category, period, limit, year, month
                case dateFrom = "date_from"
                case dateTo = "date_to"
                case beforeTs = "before_ts"
                case beforeId = "before_id"
            }
        }
        let data = try await sendRawData(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: HistoryBody(
                action: "captain_trip_history",
                category: category,
                period: period,
                limit: min(50, max(1, limit)),
                year: year,
                month: month,
                dateFrom: dateFrom,
                dateTo: dateTo,
                beforeTs: beforeTs,
                beforeId: beforeId
            ),
            requireUserToken: true
        )
        let root = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let tripsArr = root["trips"] as? [[String: Any]] ?? []
        let tripsData = try JSONSerialization.data(withJSONObject: tripsArr)
        let trips = (try? JSONDecoder().decode([CaptainHistoryTripItem].self, from: tripsData)) ?? []
        let hasMore = (root["has_more"] as? Bool) ?? false
        var cursor: CaptainCursor?
        if let curObj = root["next_cursor"] as? [String: Any],
           let curData = try? JSONSerialization.data(withJSONObject: curObj) {
            cursor = try? JSONDecoder().decode(CaptainCursor.self, from: curData)
        }
        return CaptainTripHistoryPage(trips: trips, hasMore: hasMore, nextCursor: cursor)
    }

    func fetchCaptainTripDetail(tripId: String) async throws -> CaptainTripDetail {
        let data = try await sendRawData(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ["action": "captain_trip_detail", "trip_id": tripId],
            requireUserToken: true
        )
        let root = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let tObj = (root["trip"] as? [String: Any]) ?? root
        let tData = try JSONSerialization.data(withJSONObject: tObj)
        let trip = try JSONDecoder().decode(CaptainHistoryTripItem.self, from: tData)
        let passengerName = (tObj["passenger_name"] as? String)
            ?? ((tObj["passenger"] as? [String: Any])?["full_name"] as? String)
        let txArr = (root["settlement_transactions"] as? [[String: Any]]) ?? []
        let txData = try JSONSerialization.data(withJSONObject: txArr)
        let txs = (try? JSONDecoder().decode([CaptainWalletTransaction].self, from: txData)) ?? []
        return CaptainTripDetail(trip: trip, passengerName: passengerName, settlementTransactions: txs)
    }

    func fetchCaptainWalletTransactions(limit: Int = 40) async throws -> [CaptainWalletTransaction] {
        try await send(
            path: "rest/v1/wallet_transactions?select=*&order=created_at.desc&limit=\(min(50, max(1, limit)))",
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
    }

    func fetchCaptainTierStatus() async throws -> CaptainTierStatusResponse {
        let data = try await sendRawData(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ["action": "captain_tier_status"],
            requireUserToken: true
        )
        let root = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let t = (root["tier"] as? [String: Any]) ?? [:]
        let pDict = (t["progress"] as? [String: Any]) ?? [:]
        let progress = (try? JSONSerialization.data(withJSONObject: pDict))
            .flatMap { try? JSONDecoder().decode(CaptainTierProgress.self, from: $0) }
            ?? CaptainTierProgress()

        let tierCode = ((t["tier_code"] as? String) ?? "new").lowercased()
        let effCode = ((t["effective_tier_code"] as? String) ?? tierCode).lowercased()
        let rankNumber: Int = {
            switch effCode {
            case "bronze": return 2
            case "silver": return 3
            case "gold": return 4
            default: return 1
            }
        }()
        let tierInfo = CaptainTierInfo(
            captainId: (t["captain_id"] as? String) ?? "",
            tierCode: tierCode,
            tierNameAr: (t["tier_name_ar"] as? String) ?? "المرتبة \(rankNumber)",
            effectiveTierCode: effCode,
            effectiveTierNameAr: (t["effective_tier_name_ar"] as? String) ?? "المرتبة \(rankNumber)",
            rankNumber: rankNumber,
            completedTripsWindow: (t["completed_trips_window"] as? NSNumber)?.intValue ?? 0,
            nonExemptCancelsWindow: (t["non_exempt_cancels_window"] as? NSNumber)?.intValue ?? 0,
            commitmentPct: (t["commitment_pct"] as? NSNumber)?.doubleValue ?? 100.0,
            ratingAvg: (t["rating_avg"] as? NSNumber)?.doubleValue,
            ratingCount: (t["rating_count"] as? NSNumber)?.intValue ?? 0,
            nextTierCode: (t["next_tier_code"] as? String)?.lowercased(),
            nextTierNameAr: t["next_tier_name_ar"] as? String,
            remainingSummaryAr: (t["remaining_summary_ar"] as? String) ?? "باقيلك 20 رحلات مكتملة للترقية إلى المرتبة 2",
            nextBenefitAr: t["next_benefit_ar"] as? String,
            currentBenefitsAr: (t["current_benefits_ar"] as? [String]) ?? [],
            progress: progress,
            nextReviewAt: t["next_review_at"] as? String,
            reviewPeriodDays: max(1, (t["review_period_days"] as? NSNumber)?.intValue ?? 30),
            fairnessNoteAr: t["fairness_note_ar"] as? String
        )

        var weekly: CaptainWeeklySummary?
        if let wObj = root["weekly_summary"] as? [String: Any],
           let wData = try? JSONSerialization.data(withJSONObject: wObj) {
            weekly = try? JSONDecoder().decode(CaptainWeeklySummary.self, from: wData)
        }
        return CaptainTierStatusResponse(tier: tierInfo, weeklySummary: weekly)
    }

    // MARK: - 3. Live Demand Hotspots & Pro Insights

    func fetchCaptainDemandHotspots(
        mode: HotspotMode,
        serviceFilter: HotspotServiceFilter,
        latitude: Double? = nil,
        longitude: Double? = nil
    ) async throws -> DemandHotspotsSnapshot {
        struct HotspotsBody: Encodable {
            let action: String
            let mode: String
            let serviceFilter: String
            let latitude: Double?
            let longitude: Double?

            enum CodingKeys: String, CodingKey {
                case action, mode
                case serviceFilter = "service_filter"
                case latitude, longitude
            }
        }
        let rawData: Data
        do {
            rawData = try await sendRawData(
                path: YabaEndpoints.Assistant.taxiAssistant,
                method: "POST",
                body: HotspotsBody(
                    action: "captain_demand_hotspots",
                    mode: mode.rawValue,
                    serviceFilter: serviceFilter.rawValue,
                    latitude: latitude,
                    longitude: longitude
                ),
                requireUserToken: true
            )
        } catch {
            // Fall back cleanly instead of flashing "تعذر تحميل مناطق الطلب حالياً" on transient 404/network/disabled responses.
            return DemandHotspotsSnapshot(
                mode: mode,
                serviceFilter: serviceFilter,
                governorateAr: "بغداد",
                zones: [],
                updatedAtIso: ISO8601DateFormatter().string(from: Date()),
                isSparseData: true,
                sparseNoticeAr: nil,
                totalLiveRequests: 0
            )
        }
        let root = (try? JSONSerialization.jsonObject(with: rawData) as? [String: Any]) ?? [:]
        if (root["ok"] as? Bool) == false {
            return DemandHotspotsSnapshot(
                mode: mode,
                serviceFilter: serviceFilter,
                governorateAr: (root["governorate_name_ar"] as? String) ?? "بغداد",
                zones: [],
                updatedAtIso: ISO8601DateFormatter().string(from: Date()),
                isSparseData: true,
                sparseNoticeAr: root["sparse_notice_ar"] as? String,
                totalLiveRequests: 0
            )
        }
        let govAr = (root["governorate_name_ar"] as? String)
            ?? (root["governorate_ar"] as? String)
            ?? (root["governorate"] as? String)
            ?? "بغداد"
        let rawZones = (root["zones"] as? [[String: Any]])
            ?? (root["hotspots"] as? [[String: Any]])
            ?? (root["top_zones"] as? [[String: Any]])
            ?? []
        var zones: [DemandHotspotZone] = []
        for (idx, z) in rawZones.enumerated() {
            guard let lat = (z["lat"] as? NSNumber)?.doubleValue ?? (z["latitude"] as? NSNumber)?.doubleValue,
                  let lng = (z["lng"] as? NSNumber)?.doubleValue ?? (z["longitude"] as? NSNumber)?.doubleValue,
                  lat.isFinite, lng.isFinite else {
                continue
            }
            let name = (z["zone_name_ar"] as? String)
                ?? (z["area_name_ar"] as? String)
                ?? (z["name_ar"] as? String)
                ?? "منطقة \(idx + 1)"
            let waiting = max(0, (z["waiting_requests_count"] as? NSNumber)?.intValue
                ?? (z["open_requests"] as? NSNumber)?.intValue
                ?? (z["request_count"] as? NSNumber)?.intValue
                ?? 0)
            zones.append(
                DemandHotspotZone(
                    rank: max(1, (z["rank"] as? NSNumber)?.intValue ?? (idx + 1)),
                    zoneId: (z["zone_id"] as? String) ?? (z["id"] as? String) ?? "zone_\(idx + 1)",
                    zoneNameAr: name,
                    governorateAr: (z["governorate_ar"] as? String) ?? govAr,
                    waitingRequestsCount: waiting,
                    lat: lat,
                    lng: lng,
                    etaMinutes: (z["eta_minutes"] as? NSNumber)?.intValue,
                    competingCaptainsCount: (z["competing_captains_count"] as? NSNumber)?.intValue,
                    eligibleForMyClass: (z["eligible_for_my_class"] as? Bool) ?? true,
                    recommendationReasonAr: (z["recommendation_reason_ar"] as? String) ?? (z["reason_ar"] as? String)
                )
            )
        }
        zones.sort { $0.rank < $1.rank }
        let total = (root["total_live_open_requests"] as? NSNumber)?.intValue ?? zones.reduce(0) { $0 + $1.waitingRequestsCount }
        let boundsObj = root["map_bounds"] as? [String: Any]
        return DemandHotspotsSnapshot(
            mode: mode,
            serviceFilter: serviceFilter,
            governorateAr: govAr,
            zones: Array(zones.prefix(3)),
            updatedAtIso: (root["updated_at"] as? String) ?? (root["last_updated_at"] as? String),
            isSparseData: (root["sparse_data"] as? Bool) ?? zones.isEmpty,
            sparseNoticeAr: root["sparse_notice_ar"] as? String,
            totalLiveRequests: total,
            mapCenterLat: (boundsObj?["center_lat"] as? NSNumber)?.doubleValue ?? zones.first?.lat,
            mapCenterLng: (boundsObj?["center_lng"] as? NSNumber)?.doubleValue ?? zones.first?.lng,
            recommendedZoom: (boundsObj?["recommended_zoom"] as? NSNumber)?.doubleValue
        )
    }

    func fetchCaptainProInsights(period: String = "today") async throws -> CaptainProInsights {
        let data = try await sendRawData(
            path: YabaEndpoints.Assistant.taxiAssistant,
            method: "POST",
            body: ["action": "captain_pro_insights", "period": period],
            requireUserToken: true
        )
        let root = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let proReq = (root["pro_required"] as? Bool) ?? (root["upgrade_required"] as? Bool) ?? false
        let rawHours = (root["suggested_work_hours"] as? [[String: Any]])
            ?? (root["work_hours_forecast"] as? [[String: Any]])
            ?? []
        let slots: [HistoricalWorkHourSlot] = rawHours.compactMap { h in
            guard let window = (h["time_window_ar"] as? String) ?? (h["window_ar"] as? String) else { return nil }
            return HistoricalWorkHourSlot(
                dayLabelAr: (h["day_label_ar"] as? String) ?? "اليوم",
                timeWindowAr: window,
                demandLevel: (h["demand_level"] as? String) ?? "medium",
                sampleTripsCount: (h["sample_trips_count"] as? NSNumber)?.intValue ?? 0,
                noteAr: h["note_ar"] as? String
            )
        }
        return CaptainProInsights(
            proRequired: proReq,
            upgradePromptAr: root["upgrade_prompt_ar"] as? String,
            suggestedWorkHours: slots,
            isSparseHistoricalData: (root["sparse_historical_data"] as? Bool) ?? slots.isEmpty,
            historicalForecastLabelAr: (root["historical_forecast_label_ar"] as? String) ?? "توقّع من السجل التاريخي"
        )
    }

    // MARK: - 4. Captain Profiles, Vehicles, Documents, Applications & Subscriptions

    private func fetchOwnCaptainProfileRow(userId: String) async throws -> CaptainProfileDraft? {
        let safeUserId = YabaEndpoints.sanitizedUUID(userId)
        let withClsPath = "\(YabaEndpoints.Captain.captainProfiles)?user_id=eq.\(safeUserId)&select=legal_name,captain_classification,license_number,license_expiry_date,date_of_birth,national_id_last4,address,city_id,application_status&limit=1"
        do {
            let rows: [CaptainProfileDraft] = try await send(
                path: withClsPath,
                method: "GET",
                body: Optional<EmptyCodable>.none,
                requireUserToken: true
            )
            return rows.first
        } catch let apiError as ApiError {
            if case .backendCode(let statusCode, let code, let msgAr, let msgEn) = apiError,
               statusCode == 400,
               (code + msgAr + msgEn).lowercased().contains("captain_classification") {
                let legacyPath = "\(YabaEndpoints.Captain.captainProfiles)?user_id=eq.\(safeUserId)&select=legal_name,license_number,license_expiry_date,date_of_birth,national_id_last4,address,city_id,application_status&limit=1"
                let rows: [CaptainProfileDraft] = try await send(
                    path: legacyPath,
                    method: "GET",
                    body: Optional<EmptyCodable>.none,
                    requireUserToken: true
                )
                return rows.first
            }
            captainApiLogger.error("fetchOwnCaptainProfileRow failed: \(apiError.localizedDescription, privacy: .public)")
            throw apiError
        }
    }

    private func fetchOwnVehicleRow(userId: String) async throws -> CaptainVehicleDraft? {
        let safeUserId = YabaEndpoints.sanitizedUUID(userId)
        let path = "\(YabaEndpoints.Captain.vehicles)?captain_id=eq.\(safeUserId)&retired_at=is.null&select=id,vehicle_type,make,model,manufacture_year,color,plate_number,seat_count,registration_expiry_date,approval_status,is_primary&order=is_primary.desc,created_at.desc&limit=1"
        do {
            let rows: [CaptainVehicleDraft] = try await send(
                path: path,
                method: "GET",
                body: Optional<EmptyCodable>.none,
                requireUserToken: true
            )
            return rows.first
        } catch {
            captainApiLogger.error("fetchOwnVehicleRow failed: \(error.localizedDescription, privacy: .public)")
            throw error
        }
    }

    func fetchCaptainOnboardingDraft() async throws -> (profile: CaptainProfileDraft?, vehicle: CaptainVehicleDraft?) {
        guard let session = await currentSession(), !session.userId.isEmpty else {
            throw ApiError.invalidSession
        }
        async let profileTask = fetchOwnCaptainProfileRow(userId: session.userId)
        async let vehicleTask = fetchOwnVehicleRow(userId: session.userId)
        return try await (profileTask, vehicleTask)
    }

    func saveCaptainProfile(_ draft: CaptainProfileDraft) async throws -> CaptainProfileDraft {
        guard let session = await currentSession(), !session.userId.isEmpty else {
            throw ApiError.invalidSession
        }
        let existing = try await fetchOwnCaptainProfileRow(userId: session.userId)
        let id4 = draft.nationalIdLast4.trimmingCharacters(in: .whitespacesAndNewlines)
        let addr = draft.address.trimmingCharacters(in: .whitespacesAndNewlines)
        var bodyDict: [String: Any] = [
            "legal_name": draft.legalName.trimmingCharacters(in: .whitespacesAndNewlines),
            "license_number": draft.licenseNumber.trimmingCharacters(in: .whitespacesAndNewlines),
            "license_expiry_date": draft.licenseExpiryDate.trimmingCharacters(in: .whitespacesAndNewlines),
            "date_of_birth": draft.dateOfBirth.trimmingCharacters(in: .whitespacesAndNewlines),
            "national_id_last4": id4.isEmpty ? NSNull() : id4,
            "address": addr.isEmpty ? NSNull() : addr,
            "city_id": draft.cityId
        ]
        if existing == nil {
            bodyDict["user_id"] = session.userId
        }
        let selectCols = "legal_name,captain_classification,license_number,license_expiry_date,date_of_birth,national_id_last4,address,city_id,application_status"
        let legacyCols = "legal_name,license_number,license_expiry_date,date_of_birth,national_id_last4,address,city_id,application_status"
        let method = existing == nil ? "POST" : "PATCH"
        let safeUserId = YabaEndpoints.sanitizedUUID(session.userId)
        let baseFilter = existing == nil ? "" : "user_id=eq.\(safeUserId)&"

        do {
            let rows: [CaptainProfileDraft] = try await sendJsonDictionary(
                path: "\(YabaEndpoints.Captain.captainProfiles)?\(baseFilter)select=\(selectCols)",
                method: method,
                jsonObject: bodyDict,
                extraHeaders: ["Prefer": "return=representation"]
            )
            if let saved = rows.first {
                return saved
            }
            throw ApiError.decodingFailed
        } catch let apiError as ApiError {
            if case .backendCode(let statusCode, let code, let msgAr, let msgEn) = apiError,
               statusCode == 400,
               (code + msgAr + msgEn).lowercased().contains("captain_classification") {
                let rows: [CaptainProfileDraft] = try await sendJsonDictionary(
                    path: "\(YabaEndpoints.Captain.captainProfiles)?\(baseFilter)select=\(legacyCols)",
                    method: method,
                    jsonObject: bodyDict,
                    extraHeaders: ["Prefer": "return=representation"]
                )
                if let saved = rows.first {
                    return saved
                }
            }
            captainApiLogger.error("saveCaptainProfile failed: \(apiError.localizedDescription, privacy: .public)")
            throw apiError
        }
    }

    func saveCaptainVehicle(_ draft: CaptainVehicleDraft) async throws -> CaptainVehicleDraft {
        guard let session = await currentSession(), !session.userId.isEmpty else {
            throw ApiError.invalidSession
        }
        guard try await fetchOwnCaptainProfileRow(userId: session.userId) != nil else {
            throw ApiError.backendCode(
                statusCode: 400,
                code: "CAPTAIN_PROFILE_MISSING",
                messageAr: "أكمل بياناتك في الخطوة 1 واحفظها أولاً.",
                messageEn: "Complete and save your captain profile details in step 1 first."
            )
        }
        let existing = try await fetchOwnVehicleRow(userId: session.userId)
        let regExp = draft.registrationExpiryDate.trimmingCharacters(in: .whitespacesAndNewlines)
        let yearInt = Int(draft.manufactureYear.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 2020
        let seatsInt = Int(draft.seatCount.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 4
        var bodyDict: [String: Any] = [
            "vehicle_type": draft.vehicleType,
            "make": draft.make.trimmingCharacters(in: .whitespacesAndNewlines),
            "model": draft.model.trimmingCharacters(in: .whitespacesAndNewlines),
            "manufacture_year": yearInt,
            "color": draft.color.trimmingCharacters(in: .whitespacesAndNewlines),
            "plate_number": draft.plateNumber.trimmingCharacters(in: .whitespacesAndNewlines),
            "seat_count": seatsInt,
            "registration_expiry_date": regExp.isEmpty ? NSNull() : regExp
        ]
        let selectQuery = "select=id,vehicle_type,make,model,manufacture_year,color,plate_number,seat_count,registration_expiry_date,approval_status,is_primary"
        let path: String
        let method: String
        if let existingId = existing?.id, !existingId.isEmpty {
            method = "PATCH"
            let safeId = YabaEndpoints.sanitizedUUID(existingId)
            let safeCaptainId = YabaEndpoints.sanitizedUUID(session.userId)
            path = "\(YabaEndpoints.Captain.vehicles)?id=eq.\(safeId)&captain_id=eq.\(safeCaptainId)&\(selectQuery)"
        } else {
            method = "POST"
            bodyDict["captain_id"] = session.userId
            path = "\(YabaEndpoints.Captain.vehicles)?\(selectQuery)"
        }
        let rows: [CaptainVehicleDraft] = try await sendJsonDictionary(
            path: path,
            method: method,
            jsonObject: bodyDict,
            extraHeaders: ["Prefer": "return=representation"]
        )
        if let saved = rows.first {
            return saved
        }
        throw ApiError.decodingFailed
    }

    func fetchCaptainDocuments() async throws -> [CaptainDocumentRecord] {
        guard let session = await currentSession(), !session.userId.isEmpty else {
            return []
        }
        return try await send(
            path: YabaEndpoints.Captain.documents(captainId: session.userId),
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
    }

    func uploadCaptainDocumentStaged(
        docType: String,
        data: Data,
        expiresAt: String? = nil,
        retryObjectPath: String? = nil,
        onStorageUploaded: (@Sendable (String) -> Void)? = nil,
        onStage: (@Sendable (CaptainDocumentUploadStatus) -> Void)? = nil
    ) async throws -> CaptainDocumentUploadOutcome {
        onStage?(.validating)
        guard let session = await currentSession(), !session.userId.isEmpty else {
            throw ApiError.invalidSession
        }
        guard let def = CaptainDocumentContract.definition(code: docType) else {
            throw ApiError.backendCode(
                statusCode: 400,
                code: "UNKNOWN_DOCUMENT_TYPE",
                messageAr: "نوع المستند غير معروف.",
                messageEn: "Unknown document type."
            )
        }
        guard CaptainDocumentContract.validExpiry(docType: docType, expiresAt: expiresAt) else {
            throw ApiError.backendCode(
                statusCode: 400,
                code: "DOCUMENT_EXPIRY_DATE_REQUIRED_OR_INVALID",
                messageAr: "يرجى إدخال تاريخ انتهاء صالح (اليوم أو بعده).",
                messageEn: "Please enter a valid expiry date (today or later)."
            )
        }

        let detectedFormat: (mime: String, ext: String)?
        if retryObjectPath == nil {
            guard !data.isEmpty, data.count <= CaptainDocumentContract.maxBytes else {
                throw ApiError.backendCode(
                    statusCode: 400,
                    code: "INVALID_DOCUMENT_SIZE",
                    messageAr: "حجم الملف يتجاوز 10 ميجابايت أو فارغ.",
                    messageEn: "Document size exceeds 10 MB or is empty."
                )
            }
            guard let fmt = CaptainDocumentContract.detectFileFormat(data) else {
                throw ApiError.backendCode(
                    statusCode: 400,
                    code: "UNSUPPORTED_DOCUMENT_FORMAT",
                    messageAr: "صيغة الملف غير مدعومة. اختر JPG أو PNG أو WEBP أو PDF.",
                    messageEn: "Unsupported format. Choose JPG, PNG, WEBP, or PDF."
                )
            }
            detectedFormat = fmt
        } else {
            detectedFormat = nil
        }

        guard try await fetchOwnCaptainProfileRow(userId: session.userId) != nil else {
            throw ApiError.backendCode(
                statusCode: 400,
                code: "CAPTAIN_PROFILE_REQUIRED",
                messageAr: "أكمل بياناتك في الخطوة 1 واحفظها أولاً قبل رفع المستندات.",
                messageEn: "Complete and save your details in step 1 before uploading documents."
            )
        }

        let vehicleId: String?
        if def.isVehicle {
            guard let vid = try await fetchOwnVehicleRow(userId: session.userId)?.id, !vid.isEmpty else {
                throw ApiError.backendCode(
                    statusCode: 400,
                    code: "CAPTAIN_VEHICLE_REQUIRED",
                    messageAr: "أضف معلومات المركبة في الخطوة 2 أولاً قبل رفع صورها.",
                    messageEn: "Add your vehicle details in step 2 before uploading vehicle photos."
                )
            }
            vehicleId = vid
        } else {
            vehicleId = nil
        }

        let gatewayBase = config.uploadGatewayBaseURL
        let cleanExpires = expiresAt?.trimmingCharacters(in: .whitespacesAndNewlines)

        // Secure upload pipeline via Cloudflare Worker + R2 quarantine + isolated ClamAV scanner
        // (mirrors Android `uploadCaptainDocumentViaSecureGateway` 1:1).
        struct GatewayInitBody: Encodable {
            let document_type: String
            let vehicle_id: String?
            let expires_at: String?
            let filename: String
            let `extension`: String
            let content_type: String
            let size_bytes: Int
            let sha256_hex: String
            let idempotency_key: String
        }
        struct GatewayResponse: Decodable {
            let upload_id: String?
            let status: String?
            let upload_url: String?
            let message_ar: String?
            let error: String?
            let can_retry: Bool?
            let review_status: String?
            let rejection_reason: String?
            let expires_at: String?
            let uploaded_at: String?
        }

        let fmt: (mime: String, ext: String)
        if let f = detectedFormat {
            fmt = f
        } else if let f = CaptainDocumentContract.detectFileFormat(data) {
            fmt = f
        } else {
            throw ApiError.backendCode(
                statusCode: 400,
                code: "UNSUPPORTED_DOCUMENT_FORMAT",
                messageAr: "صيغة الملف غير مدعومة. اختر JPG أو PNG أو WEBP أو PDF.",
                messageEn: "Unsupported format. Choose JPG, PNG, WEBP, or PDF."
            )
        }

        let shaHex = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        let initURL = gatewayBase.appendingPathComponent("v1/uploads/init")
        var initReq = URLRequest(url: initURL)
        initReq.httpMethod = "POST"
        initReq.timeoutInterval = 20
        initReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        initReq.httpBody = try JSONEncoder().encode(
            GatewayInitBody(
                document_type: docType,
                vehicle_id: vehicleId,
                expires_at: (cleanExpires?.isEmpty == false) ? cleanExpires : nil,
                filename: "\(docType).\(fmt.ext)",
                extension: fmt.ext,
                content_type: fmt.mime,
                size_bytes: data.count,
                sha256_hex: shaHex,
                idempotency_key: "ios-cap-\(UUID().uuidString.lowercased())"
            )
        )
        try await authInterceptor.authorize(&initReq, requireUserToken: true)
        let (initData, initHttp) = try await perform(initReq)
        let initDecoded = try? JSONDecoder().decode(GatewayResponse.self, from: initData)
        guard (200..<300).contains(initHttp.statusCode),
              let uploadId = initDecoded?.upload_id,
              !uploadId.isEmpty else {
            let errCode = initDecoded?.error ?? "INIT_FAILED"
            throw ApiError.backendCode(
                statusCode: initHttp.statusCode,
                code: errCode,
                messageAr: initDecoded?.message_ar ?? "تعذر تهيئة رفع المستند عبر بوابة الأمان.",
                messageEn: "Could not initialize secure document upload."
            )
        }

        var currentStatus = (initDecoded?.status ?? "pending_upload").lowercased()
        if currentStatus == "pending_upload",
           let uploadUrlStr = initDecoded?.upload_url,
           uploadUrlStr.lowercased().hasPrefix("https://"),
           let putUrl = URL(string: uploadUrlStr) {
            onStage?(.uploadingStorage)
            var putReq = URLRequest(url: putUrl)
            putReq.httpMethod = "PUT"
            putReq.timeoutInterval = 90
            putReq.setValue(fmt.mime, forHTTPHeaderField: "Content-Type")
            putReq.setValue(String(data.count), forHTTPHeaderField: "Content-Length")
            let (putData, putResp) = try await URLSession.shared.upload(for: putReq, from: data)
            guard let putHttp = putResp as? HTTPURLResponse, (200..<300).contains(putHttp.statusCode) else {
                let putDecoded = try? JSONDecoder().decode(GatewayResponse.self, from: putData)
                let putCode = (putResp as? HTTPURLResponse)?.statusCode ?? 400
                throw ApiError.backendCode(
                    statusCode: putCode,
                    code: putDecoded?.error ?? "UPLOAD_PUT_FAILED",
                    messageAr: putDecoded?.message_ar ?? "فشل رفع الملف عبر بوابة الأمان.",
                    messageEn: "Failed to upload file through secure gateway."
                )
            }
            currentStatus = (putDecodedStatus(putData) ?? "quarantined").lowercased()
        }

        // Poll scanning status (bounded 120s window to cover cold-start ephemeral ClamAV scanner)
        if currentStatus != "clean" {
            onStage?(.registeringDatabase)
            let deadline = Date().addingTimeInterval(120)
            var delayNs: UInt64 = 1_500_000_000
            var reachedClean = false
            while Date() < deadline {
                try await Task.sleep(nanoseconds: delayNs)
                if delayNs < 2_500_000_000 {
                    delayNs = 2_500_000_000
                } else if delayNs < 4_000_000_000 {
                    delayNs = 4_000_000_000
                } else {
                    delayNs = 5_000_000_000
                }
                let statusURL = gatewayBase.appendingPathComponent("v1/uploads/\(uploadId)/status")
                var statusReq = URLRequest(url: statusURL)
                statusReq.httpMethod = "GET"
                statusReq.timeoutInterval = 20
                try await authInterceptor.authorize(&statusReq, requireUserToken: true)
                guard let (stData, stHttp) = try? await perform(statusReq) else { continue }
                if stHttp.statusCode == 401 { throw ApiError.invalidSession }
                guard (200..<300).contains(stHttp.statusCode),
                      let stDecoded = try? JSONDecoder().decode(GatewayResponse.self, from: stData) else {
                    continue
                }
                let stVal = (stDecoded.status ?? "").lowercased()
                switch stVal {
                case "pending_upload", "quarantined", "scanning":
                    continue
                case "clean":
                    reachedClean = true
                case "rejected":
                    throw ApiError.backendCode(
                        statusCode: 422,
                        code: stDecoded.error ?? "DOCUMENT_UNSAFE_REJECTED",
                        messageAr: stDecoded.message_ar ?? "الملف غير آمن وتم رفضه.",
                        messageEn: "File was rejected during security scan."
                    )
                case "failed", "expired":
                    throw ApiError.backendCode(
                        statusCode: 502,
                        code: stDecoded.error ?? "DOCUMENT_SCAN_FAILED",
                        messageAr: stDecoded.message_ar ?? "تعذر فحص الملف، يرجى المحاولة لاحقاً.",
                        messageEn: "Document security scan failed. Please retry."
                    )
                default:
                    continue
                }
                if reachedClean { break }
            }
            guard reachedClean else {
                throw ApiError.backendCode(
                    statusCode: 504,
                    code: "DOCUMENT_SCAN_TIMEOUT",
                    messageAr: "استغرق فحص الملف وقتاً أطول من المعتاد. يرجى المحاولة بعد قليل.",
                    messageEn: "Document scan timed out. Please retry shortly."
                )
            }
        }

        // Verify read-back from DB so UI never fakes registration.
        onStage?(.verifying)
        let safeCaptainId = YabaEndpoints.sanitizedUUID(session.userId)
        let verifyPath = "\(YabaEndpoints.Captain.documentsUpsert)?captain_id=eq.\(safeCaptainId)&document_type=eq.\(docType)&select=document_type,object_path,review_status,uploaded_at,rejection_reason,expires_at,vehicle_id&order=uploaded_at.desc&limit=1"
        let rows: [CaptainDocumentRecord] = try await send(
            path: verifyPath,
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        )
        guard let confirmed = rows.first,
              confirmed.docType == docType else {
            throw ApiError.backendCode(
                statusCode: 400,
                code: "METADATA_NOT_CONFIRMED",
                messageAr: "تم رفع الملف لكن لم يُؤكد تسجيله في الخادم. اضغط إعادة المحاولة.",
                messageEn: "File uploaded, but server registration was not confirmed. Tap Retry."
            )
        }
        if let confirmedPath = confirmed.objectPath, !confirmedPath.isEmpty {
            onStorageUploaded?(confirmedPath)
        }
        return CaptainDocumentUploadOutcome(record: confirmed, objectPath: confirmed.objectPath, storageDone: true)
    }

    private func putDecodedStatus(_ data: Data) -> String? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return obj["status"] as? String
    }

    func uploadCaptainDocument(
        docType: String,
        data: Data,
        fileExtension: String,
        contentType: String,
        expiresAt: String? = nil
    ) async throws -> String {
        let outcome = try await uploadCaptainDocumentStaged(
            docType: docType,
            data: data,
            expiresAt: expiresAt,
            retryObjectPath: nil,
            onStage: nil
        )
        return outcome.record?.objectPath ?? outcome.objectPath ?? ""
    }

    private func sendJsonDictionary<ResponseBody: Decodable>(
        path: String,
        method: String,
        jsonObject: [String: Any],
        extraHeaders: [String: String] = [:]
    ) async throws -> ResponseBody {
        guard let encoded = try? JSONSerialization.data(withJSONObject: jsonObject) else {
            throw ApiError.invalidURL
        }
        let dict = try JSONDecoder().decode([String: AnyCodableSendValue].self, from: encoded)
        return try await send(
            path: path,
            method: method,
            body: dict,
            extraHeaders: extraHeaders,
            requireUserToken: true
        )
    }

    func submitCaptainApplication(
        fullName: String,
        phone: String,
        vehicleMake: String,
        vehicleModel: String,
        vehicleYear: Int,
        plateNumber: String,
        vehicleClass: String
    ) async throws {
        struct ApplyBody: Encodable {
            let action: String
            let fullName: String
            let phone: String
            let vehicleMake: String
            let vehicleModel: String
            let vehicleYear: Int
            let plateNumber: String
            let vehicleClass: String

            enum CodingKeys: String, CodingKey {
                case action
                case fullName = "full_name"
                case phone
                case vehicleMake = "vehicle_make"
                case vehicleModel = "vehicle_model"
                case vehicleYear = "vehicle_year"
                case plateNumber = "plate_number"
                case vehicleClass = "vehicle_class"
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: ApplyBody(
                action: YabaEndpoints.Trips.Action.submitApplication.rawValue,
                fullName: fullName,
                phone: phone,
                vehicleMake: vehicleMake,
                vehicleModel: vehicleModel,
                vehicleYear: vehicleYear,
                plateNumber: plateNumber,
                vehicleClass: vehicleClass
            ),
            requireUserToken: true
        )
    }

    func uploadCaptainSubscriptionReceipt(
        data: Data,
        fileExtension: String,
        contentType: String
    ) async throws -> String {
        guard let session = await currentSession(), !session.userId.isEmpty else {
            throw ApiError.invalidSession
        }
        let path = CaptainSubscriptionRules.receiptObjectPath(userId: session.userId, ext: fileExtension)
        return try await uploadStorageObject(
            bucket: "taxi-receipts",
            objectPath: path,
            data: data,
            contentType: contentType
        )
    }

    // MARK: - 5. Captain Notifications, Enforcement & Lost Items

    func fetchCaptainNotifications(category: String = "all", unreadOnly: Bool = false) async throws -> [CaptainNotificationItem] {
        struct NotifBody: Encodable {
            let action: String
            let category: String
            let unreadOnly: Bool
            let appType: String
            let limit: Int
            enum CodingKeys: String, CodingKey {
                case action, category, limit
                case unreadOnly = "unread_only"
                case appType = "app_type"
            }
        }
        struct NotifEnv: Decodable {
            let notifications: [CaptainNotificationItem]?
        }
        let env: NotifEnv = try await send(
            path: YabaEndpoints.Notifications.taxiNotifications,
            method: "POST",
            body: NotifBody(
                action: YabaEndpoints.Notifications.Action.listNotifications.rawValue,
                category: category,
                unreadOnly: unreadOnly,
                appType: "captain",
                limit: 50
            ),
            requireUserToken: true
        )
        return env.notifications ?? []
    }

    func fetchCaptainUnreadNotificationCount() async throws -> Int {
        struct CountEnv: Decodable {
            let unreadCount: Int?
            enum CodingKeys: String, CodingKey { case unreadCount = "unread_count" }
        }
        let env: CountEnv = try await send(
            path: YabaEndpoints.Notifications.taxiNotifications,
            method: "POST",
            body: ["action": "unread_count", "app_type": "captain"],
            requireUserToken: true
        )
        return max(0, env.unreadCount ?? 0)
    }

    func markAllCaptainNotificationsRead() async throws {
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Notifications.taxiNotifications,
            method: "POST",
            body: [
                "action": YabaEndpoints.Notifications.Action.markAllRead.rawValue,
                "category": "all",
                "app_type": "captain"
            ],
            requireUserToken: true
        )
    }

    func fetchCaptainEnforcementSnapshot() async throws -> (
        restriction: CaptainTemporaryRestriction?,
        violations: [CaptainViolationRecord],
        appeals: [CaptainEnforcementAppeal]
    ) {
        let data = try await sendRawData(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: [
                "action": YabaEndpoints.Trips.Action.enforcementStatus.rawValue,
                "role": "captain"
            ],
            requireUserToken: true
        )
        let root = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        let restDict = (root["restriction"] as? [String: Any]) ?? (root["temporary_restriction"] as? [String: Any])
        let restriction: CaptainTemporaryRestriction? = restDict.flatMap { r in
            guard let d = try? JSONSerialization.data(withJSONObject: r) else { return nil }
            return try? JSONDecoder().decode(CaptainTemporaryRestriction.self, from: d)
        }
        let vArr = (root["violations"] as? [[String: Any]]) ?? []
        let violations = (try? JSONSerialization.data(withJSONObject: vArr))
            .flatMap { try? JSONDecoder().decode([CaptainViolationRecord].self, from: $0) } ?? []
        let aArr = (root["appeals"] as? [[String: Any]]) ?? []
        let appeals = (try? JSONSerialization.data(withJSONObject: aArr))
            .flatMap { try? JSONDecoder().decode([CaptainEnforcementAppeal].self, from: $0) } ?? []
        return (restriction, violations, appeals)
    }

    func submitCaptainEnforcementAppeal(restrictionId: String, tripId: String?, reasonText: String) async throws {
        struct AppealBody: Encodable {
            let action: String
            let restrictionId: String
            let tripId: String?
            let reasonText: String
            enum CodingKeys: String, CodingKey {
                case action
                case restrictionId = "restriction_id"
                case tripId = "trip_id"
                case reasonText = "reason_text"
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Trips.taxiTrips,
            method: "POST",
            body: AppealBody(
                action: YabaEndpoints.Trips.Action.submitEnforcementAppeal.rawValue,
                restrictionId: restrictionId,
                tripId: tripId,
                reasonText: reasonText
            ),
            requireUserToken: true
        )
    }

    func listCaptainLostItems() async throws -> [CaptainLostItemReport] {
        struct LostEnv: Decodable {
            let items: [CaptainLostItemReport]?
            let reports: [CaptainLostItemReport]?
        }
        let env: LostEnv = try await send(
            path: YabaEndpoints.Assistant.taxiAssistant,
            method: "POST",
            body: [
                "action": YabaEndpoints.Assistant.Action.listLostItems.rawValue,
                "role": "captain"
            ],
            requireUserToken: true
        )
        return env.reports ?? env.items ?? []
    }

    func reportCaptainFoundItem(tripId: String?, itemDescription: String) async throws {
        struct ReportBody: Encodable {
            let action: String
            let tripId: String?
            let itemDescription: String
            enum CodingKeys: String, CodingKey {
                case action
                case tripId = "trip_id"
                case itemDescription = "item_description"
            }
        }
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Assistant.taxiAssistant,
            method: "POST",
            body: ReportBody(
                action: "captain_report_found_item",
                tripId: tripId,
                itemDescription: itemDescription.trimmingCharacters(in: .whitespacesAndNewlines)
            ),
            requireUserToken: true
        )
    }

    func updateCaptainLostItemStatus(
        itemId: String,
        status: String,
        returnNote: String? = nil
    ) async throws {
        struct UpdateLostBody: Encodable {
            let action: String
            let itemId: String
            let status: String
            let returnNote: String?
            enum CodingKeys: String, CodingKey {
                case action
                case itemId = "item_id"
                case status
                case returnNote = "return_note"
            }
        }
        let cleanedNote = returnNote?.trimmingCharacters(in: .whitespacesAndNewlines)
        let _: EmptyCodable = try await send(
            path: YabaEndpoints.Assistant.taxiAssistant,
            method: "POST",
            body: UpdateLostBody(
                action: YabaEndpoints.Assistant.Action.updateLostItemStatus.rawValue,
                itemId: itemId,
                status: status,
                returnNote: (cleanedNote?.isEmpty == false) ? cleanedNote : nil
            ),
            requireUserToken: true
        )
    }

    // MARK: - Raw Data Transport Helper (uses existing URLSession + AuthInterceptor)

    private func sendRawData<RequestBody: Encodable>(
        path: String,
        method: String = "POST",
        body: RequestBody? = nil,
        timeoutInterval: TimeInterval? = nil,
        requireUserToken: Bool = true
    ) async throws -> Data {
        // Perform authenticated HTTP request using sendRawJSON helper on ApiClient
        let box: RawJsonBox = try await send(
            path: path,
            method: method,
            body: body,
            timeoutInterval: timeoutInterval,
            requireUserToken: requireUserToken
        )
        return box.rawData
    }
}

private struct AnyDataWrapper: Decodable {
    let data: Data
}

private enum AnyCodableSendValue: Codable, Sendable {
    case string(String)
    case int(Int)
    case double(Double)
    case bool(Bool)
    case null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() {
            self = .null
        } else if let b = try? c.decode(Bool.self) {
            self = .bool(b)
        } else if let i = try? c.decode(Int.self) {
            self = .int(i)
        } else if let d = try? c.decode(Double.self) {
            self = .double(d)
        } else if let s = try? c.decode(String.self) {
            self = .string(s)
        } else {
            self = .null
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let s): try c.encode(s)
        case .int(let i): try c.encode(i)
        case .double(let d): try c.encode(d)
        case .bool(let b): try c.encode(b)
        case .null: try c.encodeNil()
        }
    }
}

/// Decodes arbitrary valid JSON response preserving exact UTF-8 bytes for flexible Captain parsers.
private struct RawJsonBox: Decodable, Sendable {
    let rawData: Data

    init(from decoder: Decoder) throws {
        let anyVal = try AnyCodableJSON(from: decoder).foundationObject
        self.rawData = (try? JSONSerialization.data(withJSONObject: anyVal)) ?? Data("{}".utf8)
    }
}

private enum AnyCodableJSON: Decodable, Sendable {
    case object([String: AnyCodableJSON])
    case array([AnyCodableJSON])
    case string(String)
    case integer(Int64)
    case number(Double)
    case bool(Bool)
    case null

    init(from decoder: Decoder) throws {
        if let container = try? decoder.container(keyedBy: DynamicKey.self) {
            var dict: [String: AnyCodableJSON] = [:]
            for key in container.allKeys {
                dict[key.stringValue] = (try? container.decode(AnyCodableJSON.self, forKey: key)) ?? .null
            }
            self = .object(dict)
        } else if var arrayContainer = try? decoder.unkeyedContainer() {
            var items: [AnyCodableJSON] = []
            while !arrayContainer.isAtEnd {
                items.append((try? arrayContainer.decode(AnyCodableJSON.self)) ?? .null)
            }
            self = .array(items)
        } else if let single = try? decoder.singleValueContainer() {
            if single.decodeNil() {
                self = .null
            } else if let b = try? single.decode(Bool.self) {
                self = .bool(b)
            } else if let i = try? single.decode(Int64.self) {
                self = .integer(i)
            } else if let n = try? single.decode(Double.self) {
                self = .number(n)
            } else if let s = try? single.decode(String.self) {
                self = .string(s)
            } else {
                self = .null
            }
        } else {
            self = .null
        }
    }

    var foundationObject: Any {
        switch self {
        case .object(let dict):
            return dict.mapValues(\.foundationObject)
        case .array(let arr):
            return arr.map(\.foundationObject)
        case .string(let s):
            return s
        case .integer(let i):
            return NSNumber(value: i)
        case .number(let n):
            return NSNumber(value: n)
        case .bool(let b):
            return NSNumber(value: b)
        case .null:
            return NSNull()
        }
    }

    private struct DynamicKey: CodingKey {
        let stringValue: String
        let intValue: Int?
        init?(stringValue: String) {
            self.stringValue = stringValue
            self.intValue = nil
        }
        init?(intValue: Int) {
            self.stringValue = "\(intValue)"
            self.intValue = intValue
        }
    }
}


public extension ApiClient {
    func fetchCaptainDestinationMode(captainId: String) async -> CaptainDestinationModeState? {
        struct Env: Decodable {
            let mode: CaptainDestinationModeState?
            let destinationMode: CaptainDestinationModeState?
            enum CodingKeys: String, CodingKey {
                case mode
                case destinationMode = "destination_mode"
            }
        }
        guard let data = try? await sendRawData(
            path: YabaEndpoints.Parity.captainDestinationMode(captainId: captainId),
            method: "GET",
            body: Optional<EmptyCodable>.none,
            requireUserToken: true
        ) else { return nil }
        if let env = try? JSONDecoder().decode(Env.self, from: data), let m = env.mode ?? env.destinationMode {
            return m
        }
        return try? JSONDecoder().decode(CaptainDestinationModeState.self, from: data)
    }

    func updateCaptainDestinationMode(
        captainId: String,
        enabled: Bool,
        targetLat: Double? = nil,
        targetLng: Double? = nil,
        labelAr: String? = nil,
        labelEn: String? = nil
    ) async throws -> CaptainDestinationModeState {
        struct Req: Encodable {
            let enabled: Bool
            let targetLat: Double?
            let targetLng: Double?
            let labelAr: String?
            let labelEn: String?
            enum CodingKeys: String, CodingKey {
                case enabled
                case targetLat = "target_lat"
                case targetLng = "target_lng"
                case labelAr = "label_ar"
                case labelEn = "label_en"
            }
        }
        struct Env: Decodable {
            let mode: CaptainDestinationModeState?
            let destinationMode: CaptainDestinationModeState?
            enum CodingKeys: String, CodingKey {
                case mode
                case destinationMode = "destination_mode"
            }
        }
        let data = try await sendRawData(
            path: YabaEndpoints.Parity.captainDestinationMode(captainId: captainId),
            method: "PUT",
            body: Req(
                enabled: enabled,
                targetLat: targetLat,
                targetLng: targetLng,
                labelAr: labelAr,
                labelEn: labelEn
            ),
            requireUserToken: true
        )
        if let env = try? JSONDecoder().decode(Env.self, from: data), let m = env.mode ?? env.destinationMode {
            return m
        }
        return try JSONDecoder().decode(CaptainDestinationModeState.self, from: data)
    }
}
