import Foundation

/// Customer-facing normalized errors matching Android `YabahErrorCode`.
public enum ApiError: Error, LocalizedError, Sendable, Equatable {
    case invalidConfiguration
    case invalidURL
    case invalidPhoneNumber
    case invalidSession
    case phoneBanned(reasonAr: String)
    case unauthorized
    case rateLimited(retryAfterSeconds: Int?)
    case serverError(statusCode: Int, messageAr: String, messageEn: String)
    case backendCode(statusCode: Int, code: String, messageAr: String, messageEn: String)
    case decodingFailed
    case networkUnavailable

    public var errorCode: String? {
        if case .backendCode(_, let code, _, _) = self {
            return code
        }
        return nil
    }

    public var statusCode: Int? {
        switch self {
        case .serverError(let code, _, _): return code
        case .backendCode(let code, _, _, _): return code
        case .unauthorized: return 401
        case .rateLimited: return 429
        default: return nil
        }
    }

    public var errorDescription: String? {
        localizedMessage(isArabic: true)
    }

    public func localizedMessage(isArabic: Bool) -> String {
        switch self {
        case .invalidConfiguration:
            return isArabic
                ? "الخدمة غير مهيأة حالياً. يرجى المحاولة لاحقاً."
                : "Service configuration is missing. Please try again later."
        case .invalidURL:
            return isArabic
                ? "تعذر تنفيذ الطلب حالياً."
                : "The request could not be constructed."
        case .invalidPhoneNumber:
            return isArabic
                ? "يرجى إدخال رقم هاتف عراقي صحيح (مثال: 07701234567)."
                : "Please enter a valid Iraqi mobile number (e.g. 07701234567)."
        case .invalidSession, .unauthorized:
            return isArabic
                ? "انتهت صلاحية الجلسة. يرجى تسجيل الدخول مجدداً."
                : "Your session has expired. Please sign in again."
        case .phoneBanned(let reasonAr):
            return reasonAr.isEmpty
                ? (isArabic ? "تم حظر رقمك من الدخول إلى يابه من قبل الإدارة." : "Your number has been suspended.")
                : reasonAr
        case .rateLimited(let seconds):
            if let seconds {
                return isArabic
                    ? "تم إرسال عدة طلبات متتالية. يرجى الانتظار \(seconds) ثانية."
                    : "Too many requests. Please wait \(seconds) seconds."
            }
            return isArabic
                ? "يرجى الانتظار قليلاً قبل إعادة المحاولة."
                : "Please wait a moment before trying again."
        case .serverError(_, let messageAr, let messageEn):
            return isArabic ? messageAr : messageEn
        case .backendCode(_, _, let messageAr, let messageEn):
            return isArabic ? messageAr : messageEn
        case .decodingFailed:
            return isArabic
                ? "تعذر قراءة استجابة الخادم. يرجى تحديث التطبيق أو المحاولة مجدداً."
                : "Could not read server response. Please try again."
        case .networkUnavailable:
            return isArabic
                ? "تعذر الاتصال بالإنترنت. يرجى التحقق من الشبكة والمحاولة مجدداً."
                : "Network connection unavailable. Please check your internet and retry."
        }
    }
}
