import Foundation

// MARK: - Support Tickets & Messages (`taxi-support`, `taxi-wallet`, `rest/v1/support_*`)

public enum SupportTicketCategory: String, Codable, Sendable, CaseIterable {
    case lostItem = "lost_item"
    case fareIssue = "fare_issue"
    case captainBehavior = "captain_behavior"
    case passengerBehavior = "passenger_behavior"
    case safety = "safety"
    case payment = "payment"
    case account = "account"
    case appBug = "app_bug"
    case other = "other"
}

public struct SupportTicketItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let subject: String
    public let status: String
    public let createdAt: String
    public let category: String
    public let priority: String
    public let tripId: String?

    enum CodingKeys: String, CodingKey {
        case id, subject, status, category, priority
        case createdAt = "created_at"
        case tripId = "trip_id"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? ""
        self.subject = c.decodeNonBlankStringIfPresent(forKey: .subject) ?? "تذكرة دعم"
        self.status = c.decodeNonBlankStringIfPresent(forKey: .status) ?? "open"
        self.createdAt = c.decodeNonBlankStringIfPresent(forKey: .createdAt) ?? ""
        self.category = c.decodeNonBlankStringIfPresent(forKey: .category) ?? "other"
        self.priority = c.decodeNonBlankStringIfPresent(forKey: .priority) ?? "normal"
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId)
    }
}

public struct SupportMessageItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let ticketId: String
    public let senderId: String
    public let isStaff: Bool
    public let isFromSupport: Bool?
    public let senderRole: String?
    public let body: String
    public let createdAt: String
    public let isAutoReply: Bool

    public var isSupportMessage: Bool {
        if let isFromSupport { return isFromSupport }
        if isStaff || isAutoReply { return true }
        let role = (senderRole ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return role == "support" || role == "admin" || role == "staff" || role == "system"
    }

    public static func mergedDeduplicated(
        existing: [SupportMessageItem],
        incoming: [SupportMessageItem]
    ) -> [SupportMessageItem] {
        var byId: [String: SupportMessageItem] = [:]
        var order: [String] = []
        for item in existing + incoming {
            if byId[item.id] == nil {
                order.append(item.id)
            }
            byId[item.id] = item
        }
        return order.compactMap { byId[$0] }
    }

    enum CodingKeys: String, CodingKey {
        case id, body
        case ticketId = "ticket_id"
        case senderId = "sender_id"
        case isStaff = "is_staff"
        case isFromSupport = "is_from_support"
        case senderRole = "sender_role"
        case createdAt = "created_at"
        case isAutoReply = "is_auto_reply"
    }

    public init(
        id: String,
        ticketId: String,
        senderId: String,
        isStaff: Bool,
        isFromSupport: Bool? = nil,
        senderRole: String? = nil,
        body: String,
        createdAt: String,
        isAutoReply: Bool = false
    ) {
        self.id = id
        self.ticketId = ticketId
        self.senderId = senderId
        self.isStaff = isStaff
        self.isFromSupport = isFromSupport
        self.senderRole = senderRole
        self.body = body
        self.createdAt = createdAt
        self.isAutoReply = isAutoReply
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.ticketId = c.decodeNonBlankStringIfPresent(forKey: .ticketId) ?? ""
        self.senderId = c.decodeNonBlankStringIfPresent(forKey: .senderId) ?? ""
        self.isStaff = c.decodeFlexibleBoolIfPresent(forKey: .isStaff) ?? false
        self.isFromSupport = c.decodeFlexibleBoolIfPresent(forKey: .isFromSupport)
        self.senderRole = c.decodeNonBlankStringIfPresent(forKey: .senderRole)
        self.body = c.decodeNonBlankStringIfPresent(forKey: .body) ?? ""
        self.createdAt = c.decodeNonBlankStringIfPresent(forKey: .createdAt) ?? ""
        self.isAutoReply = c.decodeFlexibleBoolIfPresent(forKey: .isAutoReply) ?? false
    }
}

public struct OpenSupportTicketRequest: Codable, Sendable {
    public let action: String
    public let userRole: String?
    public let category: String
    public let subject: String
    public let message: String
    public let tripId: String?

    enum CodingKeys: String, CodingKey {
        case action
        case userRole = "user_role"
        case category, subject, message
        case tripId = "trip_id"
    }

    public init(
        action: String = "create_ticket",
        userRole: String? = nil,
        category: String,
        subject: String,
        message: String,
        tripId: String? = nil
    ) {
        self.action = action
        self.userRole = userRole
        self.category = category
        self.subject = String(subject.trimmingCharacters(in: .whitespacesAndNewlines).prefix(150))
        self.message = String(message.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2000))
        self.tripId = tripId
    }

    public func asWalletOpenTicketPayload() -> OpenSupportTicketRequest {
        OpenSupportTicketRequest(
            action: "open_ticket",
            userRole: userRole,
            category: category,
            subject: subject,
            message: message,
            tripId: tripId
        )
    }
}

public struct ReplySupportTicketRequest: Codable, Sendable {
    public let action: String
    public let ticketId: String
    public let message: String

    enum CodingKeys: String, CodingKey {
        case action
        case ticketId = "ticket_id"
        case message
    }

    public init(ticketId: String, message: String) {
        self.action = "reply_ticket"
        self.ticketId = ticketId
        self.message = String(message.trimmingCharacters(in: .whitespacesAndNewlines).prefix(2000))
    }
}

public struct SupportTicketResponseEnvelope: Codable, Sendable {
    public let ok: Bool
    public let ticket: SupportTicketItem?
    public let message: SupportMessageItem?

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? true
        self.ticket = try? c.decodeIfPresent(SupportTicketItem.self, forKey: .ticket)
        self.message = try? c.decodeIfPresent(SupportMessageItem.self, forKey: .message)
    }
}

public struct SupportQuickReplyItem: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let role: String
    public let category: String
    public let questionAr: String
    public let answerAr: String
    public let suggestsTicket: Bool
    public let sortOrder: Int

    enum CodingKeys: String, CodingKey {
        case id, role, category
        case questionAr = "question_ar"
        case titleAr = "title_ar"
        case answerAr = "answer_ar"
        case replyAr = "reply_ar"
        case suggestsTicket = "suggests_ticket"
        case escalateToTicket = "escalate_to_ticket"
        case sortOrder = "sort_order"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.role = c.decodeNonBlankStringIfPresent(forKey: .role) ?? "passenger"
        self.category = c.decodeNonBlankStringIfPresent(forKey: .category) ?? "other"
        self.questionAr = c.decodeNonBlankStringIfPresent(forKey: .questionAr)
            ?? c.decodeNonBlankStringIfPresent(forKey: .titleAr)
            ?? ""
        self.answerAr = c.decodeNonBlankStringIfPresent(forKey: .answerAr)
            ?? c.decodeNonBlankStringIfPresent(forKey: .replyAr)
            ?? ""
        self.suggestsTicket = c.decodeFlexibleBoolIfPresent(forKey: .suggestsTicket)
            ?? c.decodeFlexibleBoolIfPresent(forKey: .escalateToTicket)
            ?? false
        self.sortOrder = c.decodeFlexibleIntIfPresent(forKey: .sortOrder) ?? 0
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(role, forKey: .role)
        try c.encode(category, forKey: .category)
        try c.encode(questionAr, forKey: .questionAr)
        try c.encode(answerAr, forKey: .answerAr)
        try c.encode(suggestsTicket, forKey: .suggestsTicket)
        try c.encode(sortOrder, forKey: .sortOrder)
    }
}

// MARK: - Lost Item Recovery (`taxi-lost-item-recovery`)

public struct LostItemRecoveryRequest: Codable, Sendable {
    public let accountPhone: String
    public let contactPhone: String
    public let itemDescription: String
    public let verificationInfo: VerificationInfo?

    public struct VerificationInfo: Codable, Sendable {
        public let approxPickupOrDropoff: String?
        public let approxTripDate: String?
        public let accountNameHint: String?

        enum CodingKeys: String, CodingKey {
            case approxPickupOrDropoff = "approx_pickup_or_dropoff"
            case approxTripDate = "approx_trip_date"
            case accountNameHint = "account_name_hint"
        }

        public init(
            approxPickupOrDropoff: String? = nil,
            approxTripDate: String? = nil,
            accountNameHint: String? = nil
        ) {
            self.approxPickupOrDropoff = approxPickupOrDropoff
            self.approxTripDate = approxTripDate
            self.accountNameHint = accountNameHint
        }
    }

    enum CodingKeys: String, CodingKey {
        case accountPhone = "account_phone"
        case contactPhone = "alternate_contact_phone"
        case itemDescription = "item_description"
        case verificationInfo = "verification_info"
    }

    public init(
        accountPhone: String,
        contactPhone: String,
        itemDescription: String,
        verificationInfo: VerificationInfo? = nil
    ) {
        self.accountPhone = accountPhone
        self.contactPhone = contactPhone
        self.itemDescription = itemDescription
        self.verificationInfo = verificationInfo
    }
}

public struct LostItemRecoveryResponse: Codable, Sendable, Equatable {
    public let ok: Bool
    public let reportId: String
    public let status: String
    public let messageAr: String

    enum CodingKeys: String, CodingKey {
        case ok
        case reportId = "report_id"
        case id
        case status
        case messageAr = "message_ar"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.ok = c.decodeFlexibleBoolIfPresent(forKey: .ok) ?? true
        self.reportId = c.decodeNonBlankStringIfPresent(forKey: .reportId)
            ?? c.decodeNonBlankStringIfPresent(forKey: .id)
            ?? ""
        self.status = c.decodeNonBlankStringIfPresent(forKey: .status) ?? "reported"
        self.messageAr = c.decodeNonBlankStringIfPresent(forKey: .messageAr)
            ?? "تم استلام بلاغك بنجاح. سيتواصل معك فريق دعم يابة على الرقم البديل بعد التحقق."
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ok, forKey: .ok)
        try c.encode(reportId, forKey: .reportId)
        try c.encode(status, forKey: .status)
        try c.encode(messageAr, forKey: .messageAr)
    }
}

// MARK: - In-Trip Chat & Active Trip Contact RPCs

public struct TripChatMessage: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public let tripId: String
    public let senderId: String
    public let senderRole: String
    public let body: String
    public let clientMessageId: String?
    public let createdAt: String
    public let readAt: String?

    enum CodingKeys: String, CodingKey {
        case id, body
        case tripId = "trip_id"
        case senderId = "sender_id"
        case senderRole = "sender_role"
        case clientMessageId = "client_message_id"
        case createdAt = "created_at"
        case readAt = "read_at"
    }

    public init(
        id: String = UUID().uuidString,
        tripId: String,
        senderId: String,
        senderRole: String = "passenger",
        clientMessageId: String? = nil,
        body: String,
        createdAt: String,
        readAt: String? = nil
    ) {
        self.id = id
        self.tripId = tripId
        self.senderId = senderId
        self.senderRole = senderRole
        self.body = body
        self.clientMessageId = clientMessageId
        self.createdAt = createdAt
        self.readAt = readAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = c.decodeNonBlankStringIfPresent(forKey: .id) ?? UUID().uuidString
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId) ?? ""
        self.senderId = c.decodeNonBlankStringIfPresent(forKey: .senderId) ?? ""
        self.senderRole = c.decodeNonBlankStringIfPresent(forKey: .senderRole) ?? "passenger"
        self.body = c.decodeNonBlankStringIfPresent(forKey: .body) ?? ""
        self.clientMessageId = c.decodeNonBlankStringIfPresent(forKey: .clientMessageId)
        self.createdAt = c.decodeNonBlankStringIfPresent(forKey: .createdAt) ?? ""
        self.readAt = c.decodeNonBlankStringIfPresent(forKey: .readAt)
    }
}

public struct SendTripMessageRequest: Codable, Sendable {
    public let tripId: String
    public let body: String
    public let clientMessageId: String

    enum CodingKeys: String, CodingKey {
        case tripId = "p_trip_id"
        case body = "p_body"
        case clientMessageId = "p_client_message_id"
    }

    public init(tripId: String, body: String, clientMessageId: String = UUID().uuidString) {
        self.tripId = tripId
        self.body = body
        self.clientMessageId = clientMessageId
    }
}

public struct ListTripMessagesRequest: Codable, Sendable {
    public let tripId: String
    public let limit: Int
    public let beforeCreatedAt: String?
    public let beforeId: String?

    enum CodingKeys: String, CodingKey {
        case tripId = "p_trip_id"
        case limit = "p_limit"
        case beforeCreatedAt = "p_before_created_at"
        case beforeId = "p_before_id"
    }

    public init(tripId: String, limit: Int = 50, beforeCreatedAt: String? = nil, beforeId: String? = nil) {
        self.tripId = tripId
        self.limit = limit
        self.beforeCreatedAt = beforeCreatedAt
        self.beforeId = beforeId
    }
}

public struct TripContactInfo: Codable, Sendable, Equatable {
    public let tripId: String
    public let counterpartyId: String
    public let counterpartyRole: String
    public let phoneNumber: String?
    public let displayName: String?
    public let callAllowed: Bool
    public let smsAllowed: Bool

    enum CodingKeys: String, CodingKey {
        case tripId = "trip_id"
        case counterpartyId = "counterparty_id"
        case counterpartyRole = "counterparty_role"
        case phoneNumber = "phone_number"
        case phone = "phone_e164"
        case displayName = "display_name"
        case canContact = "can_contact"
        case callAllowed = "call_allowed"
        case smsAllowed = "sms_allowed"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.tripId = c.decodeNonBlankStringIfPresent(forKey: .tripId) ?? ""
        self.counterpartyId = c.decodeNonBlankStringIfPresent(forKey: .counterpartyId) ?? ""
        self.counterpartyRole = c.decodeNonBlankStringIfPresent(forKey: .counterpartyRole)?.lowercased() ?? "captain"
        self.phoneNumber = c.decodeNonBlankStringIfPresent(forKey: .phone)
            ?? c.decodeNonBlankStringIfPresent(forKey: .phoneNumber)
        self.displayName = c.decodeNonBlankStringIfPresent(forKey: .displayName)
        let canContact = c.decodeFlexibleBoolIfPresent(forKey: .canContact)
        self.callAllowed = canContact ?? c.decodeFlexibleBoolIfPresent(forKey: .callAllowed) ?? (self.phoneNumber != nil)
        self.smsAllowed = canContact ?? c.decodeFlexibleBoolIfPresent(forKey: .smsAllowed) ?? (self.phoneNumber != nil)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(tripId, forKey: .tripId)
        try c.encode(counterpartyId, forKey: .counterpartyId)
        try c.encode(counterpartyRole, forKey: .counterpartyRole)
        try c.encodeIfPresent(phoneNumber, forKey: .phone)
        try c.encodeIfPresent(displayName, forKey: .displayName)
        try c.encode(callAllowed, forKey: .callAllowed)
        try c.encode(smsAllowed, forKey: .smsAllowed)
    }
}
