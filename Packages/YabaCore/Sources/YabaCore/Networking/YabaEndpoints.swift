import Foundation

/// Exhaustive catalog of YABAH Backend endpoints (`https://api.yaba.taxi`)
/// verified against `YabahRepository.kt`.
public enum YabaEndpoints {

    /// Validates UUID parameters before interpolating into REST/PostgREST paths so malformed/crafted
    /// IDs cannot alter query filters or route segments.
    public static func sanitizedUUID(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let parsed = UUID(uuidString: trimmed) {
            return parsed.uuidString.lowercased()
        }
        return "00000000-0000-0000-0000-000000000000"
    }

    private static func sanitizedQueryValue(_ raw: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
    }

    private static func sanitizedStorageSegment(_ raw: String, allowSlashes: Bool = false) -> String {
        let segments = raw
            .split(separator: "/")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0 != "." && $0 != ".." }
        let safe = allowSlashes ? segments : Array(segments.prefix(1))
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        return safe.map { $0.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }.joined(separator: "/")
    }

    // MARK: - 1. Authentication & Profile (`/auth/v1/*`, `taxi-check-phone`)
    public enum Auth {
        public static let otp = "auth/v1/otp"
        public static let verify = "auth/v1/verify"
        public static let tokenRefresh = "auth/v1/token?grant_type=refresh_token"
        public static let tokenPassword = "auth/v1/token?grant_type=password"
        public static let settings = "auth/v1/settings"
        public static let signup = "auth/v1/signup"
        public static let user = "auth/v1/user"
        public static let logout = "auth/v1/logout"
        public static let checkPhone = "functions/v1/taxi-check-phone"
        #if DEBUG
        public static let devAuth = "functions/v1/taxi-dev-auth"
        #endif
        public static let phoneVerificationStatus = "rest/v1/rpc/my_phone_verification_status"

        public static func profile(userId: String) -> String {
            "rest/v1/profiles?id=eq.\(YabaEndpoints.sanitizedUUID(userId))"
        }

        public static func profileFullName(userId: String) -> String {
            "rest/v1/profiles?id=eq.\(YabaEndpoints.sanitizedUUID(userId))&select=full_name"
        }

        public static func profileStatus(userId: String) -> String {
            "rest/v1/profiles?id=eq.\(YabaEndpoints.sanitizedUUID(userId))&select=account_status,ban_reason_ar,deletion_requested_at,deletion_scheduled_for"
        }

        public static func userRoles(userId: String) -> String {
            "rest/v1/user_roles?user_id=eq.\(YabaEndpoints.sanitizedUUID(userId))&select=role"
        }
    }

    // MARK: - 2. Pricing, Routes & Trips
    public enum Trips {
        public static let taxiTrips = "functions/v1/taxi-trips"
        public static let taxiPricing = "functions/v1/taxi-pricing"
        public static let taxiVip = "functions/v1/taxi-vip"
        public static let passengerRoute = "functions/v1/taxi-passenger-route"
        public static let quoteClassFares = "rest/v1/rpc/quote_class_fares"
        public static let dropoffAction = "rest/v1/rpc/dropoff_action"
        public static let vehicleClasses = "rest/v1/vehicle_classes?select=code,name_ar,name_en,description_ar,max_passengers,is_active,sort_order&order=sort_order.asc,id.asc"

        // In-trip chat & contact RPCs
        public static let sendTripMessage = "rest/v1/rpc/send_trip_message"
        public static let listTripMessages = "rest/v1/rpc/list_trip_messages"
        public static let markTripMessagesRead = "rest/v1/rpc/mark_trip_messages_read"
        public static let tripChatUnreadCount = "rest/v1/rpc/get_trip_chat_unread_count"
        public static let activeTripContact = "rest/v1/rpc/get_active_trip_contact"

        /// `taxi-trips` `action` values used across Passenger & Captain flows.
        public enum Action: String, Sendable {
            // Passenger trip lifecycle
            case requestTrip = "request_trip"
            case activeTrip = "active_trip"
            case tripDetails = "trip_details"
            case transitionTrip = "transition_trip"
            case rateTrip = "rate_trip"
            case tripHistory = "trip_history"
            case searchHeartbeat = "search_heartbeat"
            case previewPromo = "preview_promo"
            case listActivePromos = "list_active_promos"
            case getActivePromoCodes = "get_active_promo_codes"
            case convertRoundTripToOneWay = "convert_round_trip_to_one_way"

            // Scheduled rides
            case createScheduledRide = "create_scheduled_ride"
            case listScheduledRides = "list_scheduled_rides"
            case rescheduleRide = "reschedule_ride"
            case cancelScheduledRide = "cancel_scheduled_ride"
            case approvePendingScheduleFare = "approve_pending_schedule_fare"

            // Mid-trip destination change («غيّر وجهتي»)
            case initDestinationChange = "init_destination_change"
            case previewDestinationChange = "preview_destination_change"
            case requestDestinationChange = "request_destination_change"
            case cancelDestinationChange = "cancel_destination_change"
            case getDestinationChangeState = "get_destination_change_state"
            case fareRevision = "fare_revision"
            case respondFareRevision = "respond_fare_revision"
            case respondDestinationChange = "respond_destination_change"

            // Early / emergency termination & enforcement
            case requestEarlyTermination = "request_early_termination"
            case confirmEarlyTermination = "confirm_early_termination"
            case escalateEarlyTerminationSupport = "escalate_early_termination_support"
            case completeEarlyTermination = "complete_early_termination"
            case emergencyTerminateTrip = "emergency_terminate_trip"
            case enforcementStatus = "enforcement_status"
            case submitEnforcementAppeal = "submit_enforcement_appeal"

            // Meet me here, saved places, commutes & venue gates
            case updatePickupSpot = "update_pickup_spot"
            case listNearbyVenueGates = "list_nearby_venue_gates"
            case listSavedPlaces = "list_saved_places"
            case upsertSavedPlace = "upsert_saved_place"
            case deleteSavedPlace = "delete_saved_place"
            case listSavedCommutes = "list_saved_commutes"
            case upsertSavedCommute = "upsert_saved_commute"
            case deleteSavedCommute = "delete_saved_commute"
            case previewSavedCommute = "preview_saved_commute"

            // Captain dispatch, presence & cash settlement
            case captainStatus = "captain_status"
            case nearbyRequests = "nearby_requests"
            case radarRequests = "radar_requests"
            case radarClasses = "radar_classes"
            case setRadarClasses = "set_radar_classes"
            case updatePresence = "update_presence"
            case submitApplication = "submit_application"
            case confirmCash = "confirm_cash"
            case disputeCash = "dispute_cash"
        }

        /// `taxi-pricing` `action` values.
        public enum PricingAction: String, Sendable {
            case quoteFare = "quote_fare"
            case quoteDestinationChange = "quote_destination_change"
        }
    }

    // MARK: - 3. Places, Cities & Map Config
    public enum Places {
        public static let cities = "rest/v1/cities?select=id,code,name_ar,name_en,is_active,rides_enabled,center_latitude,center_longitude,service_radius_m&order=id.asc"
        public static let geoResolve = "api/v1/geo/resolve"
        public static let mapConfig = "functions/v1/taxi-map-config"
        public static let savedPlaces = "rest/v1/saved_places?select=*"
        public static let searchPlaces = "rest/v1/rpc/search_places"
        public static let logSearchGap = "rest/v1/rpc/log_search_gap"
        public static let submitMissingPlace = "rest/v1/rpc/submit_missing_place"

        public static func recentDestinations(passengerId: String, limit: Int = 30) -> String {
            "rest/v1/trips?select=id,dropoff_address,dropoff_latitude,dropoff_longitude&passenger_id=eq.\(YabaEndpoints.sanitizedUUID(passengerId))&order=requested_at.desc&limit=\(max(1, min(100, limit)))"
        }

        public static func nearbyCaptains(lat: Double, lng: Double, radiusM: Int = 5000) -> String {
            "api/v1/location/nearby?lat=\(lat)&lng=\(lng)&radius_m=\(min(25_000, max(500, radiusM)))"
        }
    }

    // MARK: - 4. Wallet & Captain Subscriptions
    public enum Wallet {
        public static let taxiWallet = "functions/v1/taxi-wallet"

        public enum Action: String, Sendable {
            case summary = "summary"
            case requestTopup = "request_topup"
            case openTicket = "open_ticket"
            case replyTicket = "reply_ticket"
        }
        public static let subscriptionPlans = "rest/v1/subscription_plans?is_active=eq.true&select=id,code,name_ar,name_en,price_iqd,duration_days,sort_order,is_active&order=sort_order.asc"
        public static let paymentInstructions = "rest/v1/app_settings?key=eq.subscription_payment_instructions&select=value"
        public static let submitSubscriptionRequest = "rest/v1/subscription_requests?select=id,status,plan_name_ar_snapshot,amount_iqd_snapshot,duration_days_snapshot,submitted_at,rejection_reason"

        public static func latestSubscriptionRequest(captainId: String) -> String {
            "rest/v1/subscription_requests?captain_id=eq.\(YabaEndpoints.sanitizedUUID(captainId))&select=id,status,plan_name_ar_snapshot,amount_iqd_snapshot,duration_days_snapshot,submitted_at,rejection_reason&order=submitted_at.desc&limit=1"
        }

        public static func storageObject(bucket: String, path: String) -> String {
            "storage/v1/object/\(YabaEndpoints.sanitizedStorageSegment(bucket))/\(YabaEndpoints.sanitizedStorageSegment(path, allowSlashes: true))"
        }
    }

    // MARK: - 5. Support & Lost Item Recovery
    public enum Support {
        public static let taxiSupport = "functions/v1/taxi-support"
        public static let lostItemRecovery = "functions/v1/taxi-lost-item-recovery"
        public static let tickets = "rest/v1/support_tickets?select=*&order=created_at.desc"

        public static func messages(ticketId: String) -> String {
            "rest/v1/support_messages?ticket_id=eq.\(YabaEndpoints.sanitizedUUID(ticketId))&select=*&order=created_at.asc"
        }
    }

    // MARK: - 6. Notifications & Push Delivery
    public enum Notifications {
        public static let taxiNotifications = "functions/v1/taxi-notifications"
        public static let ackPushDelivery = "rest/v1/rpc/ack_push_delivery"
        public static let list = "rest/v1/user_notifications?select=*&order=created_at.desc&limit=50"
        public static let markAllRead = "rest/v1/user_notifications?read_at=is.null"

        public enum Action: String, Sendable {
            case listNotifications = "list_notifications"
            case markRead = "mark_read"
            case markAllRead = "mark_all_read"
        }

        public static func markRead(notificationId: String) -> String {
            "rest/v1/user_notifications?id=eq.\(YabaEndpoints.sanitizedUUID(notificationId))"
        }
    }

    // MARK: - 6B. Family Trip Share (`taxi-trip-share`) & Direct REST (`trips/{id}/*`, `passengers/{id}/*`, `presence/*`)
    public enum FamilyShare {
        public static let taxiTripShare = "functions/v1/taxi-trip-share"

        public enum Action: String, Sendable {
            case status = "status"
            case invite = "invite"
            case regenerateCode = "regenerate_code"
            case revokeRecipient = "revoke_recipient"
            case stopAll = "stop_all"
            case join = "join"
            case myFollowedTrips = "my_followed_trips"
            case snapshot = "snapshot"
        }
    }

    public enum PassengerRest {
        public static func rateTrip(tripId: String) -> String {
            "trips/\(YabaEndpoints.sanitizedUUID(tripId))/rate"
        }
        public static func shareToken(tripId: String) -> String {
            "trips/\(YabaEndpoints.sanitizedUUID(tripId))/share-token"
        }
        public static func favoriteCaptains(passengerId: String) -> String {
            "passengers/\(YabaEndpoints.sanitizedUUID(passengerId))/favorite-captains"
        }
        public static func deleteFavoriteCaptain(passengerId: String, captainId: String) -> String {
            "passengers/\(YabaEndpoints.sanitizedUUID(passengerId))/favorite-captains/\(YabaEndpoints.sanitizedUUID(captainId))"
        }
    }

    public enum Presence {
        public static let heartbeat = "api/v1/presence/heartbeat"
        public static let disconnect = "api/v1/presence/disconnect"
    }

    // MARK: - 7. System Status, Maintenance & Account Lifecycle
    public enum System {
        public static let checkPhoneBanStatus = "rest/v1/rpc/check_phone_ban_status"
        public static let myAccountStatus = "rest/v1/rpc/get_my_account_status"
        public static let riderServiceStatus = "rest/v1/rpc/taxi_rider_service_status"
        public static let appMaintenanceStatus = "rest/v1/rpc/get_app_maintenance_status"
        public static let requestAccountDeletion = "rest/v1/rpc/request_my_account_deletion"
        public static let restoreMyAccount = "rest/v1/rpc/restore_my_account"

        public static func appSetting(key: String) -> String {
            "rest/v1/app_settings?select=value&key=eq.\(YabaEndpoints.sanitizedQueryValue(key))"
        }
    }

    // MARK: - 8. Captain Presence, Profiles, Vehicles & Documents
    public enum Captain {
        public static let captainProfiles = "rest/v1/captain_profiles"
        public static let vehicles = "rest/v1/vehicles"
        public static let documentsUpsert = "rest/v1/captain_documents"

        public static func presence(captainId: String) -> String {
            "rest/v1/captain_presence?captain_id=eq.\(YabaEndpoints.sanitizedUUID(captainId))&select=is_online"
        }

        public static func documents(captainId: String) -> String {
            "rest/v1/captain_documents?select=document_type,object_path,review_status,uploaded_at,rejection_reason,expires_at,vehicle_id&captain_id=eq.\(YabaEndpoints.sanitizedUUID(captainId))&order=uploaded_at.desc&limit=100"
        }
    }

    // MARK: - 9. AI & Voice Assistant (`taxi-assistant`)
    public enum Assistant {
        public static let taxiAssistant = "functions/v1/taxi-assistant"

        public enum Action: String, Sendable {
            case getEntitlement = "get_entitlement"
            case localVoiceConfig = "local_voice_config"
            case supportQuickReplies = "support_quick_replies"
            case activateTrial = "activate_trial"
            case submitSubscriptionRequest = "submit_subscription_request"
            case createSession = "create_session"
            case closeSession = "close_session"
            case sendText = "send_text"
            case whereAmI = "where_am_i"
            case resolveDestination = "resolve_destination"
            case prepareBookingOffer = "prepare_booking_offer"
            case confirmScheduledRide = "confirm_scheduled_ride"
            case prepareReturnRide = "prepare_return_ride"
            case quotePreparedReturn = "quote_prepared_return"
            case confirmPreparedReturn = "confirm_prepared_return"
            case getBelongingsReminder = "get_belongings_reminder"
            case upsertBelongingsReminder = "upsert_belongings_reminder"
            case reportLostItem = "report_lost_item"
            case listLostItems = "list_lost_items"
            case updateLostItemStatus = "update_lost_item_status"
        }
    }

    // MARK: - 10. Website Parity (Broadcast Banner, Smart Updates, Campaigns, Destination Mode)
    public enum Parity {
        public static let appSettingsBroadcast = "rest/v1/app_settings?select=value&key=eq.in_app_broadcast_banner"
        public static let appSettings3dVehicles = "rest/v1/app_settings?select=value&key=eq.enable_3d_vehicles"
        public static let getActivePromoCodesRpc = "rest/v1/rpc/get_active_promo_codes"
        public static let promosActive = "api/v1/promos/active"
        public static let appUpdateCheck = "api/v1/app/update-check"

        public static func appUpdatePolicies(appType: String) -> String {
            "rest/v1/app_update_policies?app_type=eq.\(YabaEndpoints.sanitizedQueryValue(appType))&order=updated_at.desc&limit=1"
        }

        public static let campaignTime = "campaign/time"
        public static func campaignConfig(appType: String) -> String {
            "campaign/config?app_type=\(YabaEndpoints.sanitizedQueryValue(appType))"
        }
        public static let campaignAuthorize = "campaign/authorize"
        public static func campaignEvent(_ event: String) -> String {
            "campaign/\(YabaEndpoints.sanitizedQueryValue(event))"
        }
        public static func captainDestinationMode(captainId: String) -> String {
            "captains/\(YabaEndpoints.sanitizedUUID(captainId))/destination-mode"
        }

        public static func appBootstrap(appScope: String) -> String {
            "api/v1/app/bootstrap?app_scope=\(YabaEndpoints.sanitizedQueryValue(appScope))"
        }
        public static let wheelSpin = "api/v1/wheel/spin"
        public static let phoneChangeRequest = "api/v1/profile/phone-change/request"
        public static let phoneChangeVerify = "api/v1/profile/phone-change/verify"
        public static let presignAvatar = "api/v1/media/presign-avatar"
        public static let confirmAvatar = "api/v1/media/confirm-avatar"
    }
}

// MARK: - Flexible Decoding Helpers (mirrors `ServerContractParsers.kt` resilience)

public extension KeyedDecodingContainer {
    /// Decodes a `String` safely, converting `"null"` or empty strings to `nil` when requested.
    func decodeNonBlankStringIfPresent(forKey key: Key) -> String? {
        guard let raw = try? decodeIfPresent(String.self, forKey: key) else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.lowercased() != "null" else {
            return nil
        }
        return trimmed
    }

    /// Decodes an `Int` whether the backend sends a JSON number, Double, or numeric string (e.g. `"15000"`).
    func decodeFlexibleIntIfPresent(forKey key: Key) -> Int? {
        if let intVal = try? decodeIfPresent(Int.self, forKey: key) {
            return intVal
        }
        if let doubleVal = try? decodeIfPresent(Double.self, forKey: key), doubleVal.isFinite {
            return Int(doubleVal)
        }
        if let strVal = try? decodeIfPresent(String.self, forKey: key) {
            let trimmed = strVal.trimmingCharacters(in: .whitespacesAndNewlines)
            if let intVal = Int(trimmed) { return intVal }
            if let doubleVal = Double(trimmed), doubleVal.isFinite { return Int(doubleVal) }
        }
        return nil
    }

    /// Decodes a `Double` whether the backend sends a JSON number or numeric string.
    func decodeFlexibleDoubleIfPresent(forKey key: Key) -> Double? {
        if let doubleVal = try? decodeIfPresent(Double.self, forKey: key), doubleVal.isFinite {
            return doubleVal
        }
        if let intVal = try? decodeIfPresent(Int.self, forKey: key) {
            return Double(intVal)
        }
        if let strVal = try? decodeIfPresent(String.self, forKey: key) {
            let trimmed = strVal.trimmingCharacters(in: .whitespacesAndNewlines)
            if let doubleVal = Double(trimmed), doubleVal.isFinite {
                return doubleVal
            }
        }
        return nil
    }

    /// Decodes a `Bool` whether the backend sends `true/false`, `1/0`, or `"true"/"false"`.
    func decodeFlexibleBoolIfPresent(forKey key: Key) -> Bool? {
        if let boolVal = try? decodeIfPresent(Bool.self, forKey: key) {
            return boolVal
        }
        if let intVal = try? decodeIfPresent(Int.self, forKey: key) {
            return intVal != 0
        }
        if let strVal = try? decodeIfPresent(String.self, forKey: key) {
            switch strVal.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "1", "yes": return true
            case "false", "0", "no": return false
            default: return nil
            }
        }
        return nil
    }
}
