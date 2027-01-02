import Foundation

/// Whether a captain had already accepted the trip. The server derives the real stage itself.
public enum TripCancelStage: String, Codable, Sendable {
    case beforeAccept = "before_accept"
    case afterAccept = "after_accept"

    public init(stage: TripLifecycleStage) {
        self = stage == .requested ? .beforeAccept : .afterAccept
    }
}

/// Why the passenger cancels. Mirrors Android `PassengerCancelReason` and the server's `PASSENGER_CANCEL_REASONS`.
public struct PassengerCancelReason: Identifiable, Equatable, Sendable {
    /// Value of `reason_code` in the cancel request.
    public let code: String
    public let labelAr: String
    public let labelEn: String
    public let labelCkb: String

    public var id: String { code }
    public var takesNote: Bool { code == Self.otherCode }

    public static let otherCode = "OTHER"
    public static let maxNoteLength = 250

    public func label(for language: YabaAppLanguage) -> String {
        switch language {
        case .arabic: return labelAr
        case .english: return labelEn
        case .kurdish: return labelCkb
        }
    }

    public static func list(for stage: TripCancelStage) -> [PassengerCancelReason] {
        stage == .beforeAccept ? beforeAccept : afterAccept
    }

    /// The note as it is sent: trimmed, at most 250 characters, and only for the "other" reason.
    public func note(from text: String) -> String? {
        guard takesNote else { return nil }
        let clean = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.maxNoteLength))
        return clean.isEmpty ? nil : clean
    }

    private static let other = PassengerCancelReason(
        code: otherCode, labelAr: "سبب آخر", labelEn: "Other", labelCkb: "هۆکاری تر"
    )

    private static let beforeAccept = [
        PassengerCancelReason(
            code: "WAIT_TOO_LONG",
            labelAr: "طال وقت الانتظار", labelEn: "Wait time is too long", labelCkb: "کاتی چاوەڕوانی زۆر بوو"
        ),
        PassengerCancelReason(
            code: "CHANGED_MIND",
            labelAr: "غيّرت رأيي", labelEn: "Changed my mind", labelCkb: "بڕیارەکەم گۆڕی"
        ),
        PassengerCancelReason(
            code: "WRONG_LOCATION",
            labelAr: "خطأ في موقع الانطلاق أو الوجهة",
            labelEn: "Wrong pickup or dropoff location",
            labelCkb: "هەڵە لە شوێنی دەستپێکردن یان مەبەست"
        ),
        PassengerCancelReason(
            code: "PRICE_TOO_HIGH",
            labelAr: "السعر غير مناسب", labelEn: "Price is too high", labelCkb: "نرخەکە گونجاو نییە"
        ),
        other
    ]

    private static let afterAccept = [
        PassengerCancelReason(
            code: "CAPTAIN_TOO_FAR",
            labelAr: "الكابتن بعيد جداً", labelEn: "Captain is too far away", labelCkb: "کاپتن زۆر دوورە"
        ),
        PassengerCancelReason(
            code: "CAPTAIN_NOT_MOVING",
            labelAr: "الكابتن لا يتحرك", labelEn: "Captain is not moving", labelCkb: "کاپتن ناجوڵێت"
        ),
        PassengerCancelReason(
            code: "CAPTAIN_ASKED_CANCEL",
            labelAr: "الكابتن طلب مني الإلغاء",
            labelEn: "Captain asked me to cancel",
            labelCkb: "کاپتن داوای هەڵوەشاندنەوەی کرد"
        ),
        PassengerCancelReason(
            code: "CAPTAIN_NO_ANSWER",
            labelAr: "الكابتن لا يرد على الاتصال",
            labelEn: "Captain is not answering",
            labelCkb: "کاپتن وەڵامی پەیوەندی ناداتەوە"
        ),
        PassengerCancelReason(
            code: "WRONG_LOCATION",
            labelAr: "خطأ في موقع الانطلاق", labelEn: "Wrong pickup location", labelCkb: "هەڵە لە شوێنی دەستپێکردن"
        ),
        other
    ]
}
