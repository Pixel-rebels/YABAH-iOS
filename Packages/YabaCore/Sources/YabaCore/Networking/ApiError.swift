import Foundation

public extension Notification.Name {
    static let yabaAccountBannedForceLogout = Notification.Name("taxi.yaba.accountBannedForceLogout")
}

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
        localizedMessage(for: .arabic)
    }

    public func localizedMessage(isArabic: Bool) -> String {
        localizedMessage(for: isArabic ? .arabic : .english)
    }

    public func localizedMessage(for language: YabaAppLanguage) -> String {
        switch self {
        case .invalidConfiguration:
            return language.tr(
                "الخدمة غير مهيأة حالياً. يرجى المحاولة لاحقاً.",
                "Service configuration is missing. Please try again later."
            )
        case .invalidURL:
            return language.tr(
                "تعذر تنفيذ الطلب حالياً.",
                "The request could not be constructed."
            )
        case .invalidPhoneNumber:
            return language.tr(
                "يرجى إدخال رقم هاتف عراقي صحيح (مثال: 07701234567).",
                "Please enter a valid Iraqi mobile number (e.g. 07701234567)."
            )
        case .invalidSession, .unauthorized:
            return language.tr(
                "انتهت صلاحية الجلسة. يرجى تسجيل الدخول مجدداً.",
                "Your session has expired. Please sign in again."
            )
        case .phoneBanned(let reasonAr):
            return reasonAr.isEmpty
                ? language.tr(
                    "تم حظر رقمك من الدخول إلى يابة من قبل الإدارة.",
                    "Your number has been suspended."
                )
                : (language == .kurdish ? YabaLocalization.kurdish(forArabic: reasonAr, fallbackEnglish: reasonAr) : reasonAr)
        case .rateLimited(let seconds):
            if let seconds {
                return language.tr(
                    "تم إرسال عدة طلبات متتالية. يرجى الانتظار \(seconds) ثانية.",
                    "Too many requests. Please wait \(seconds) seconds.",
                    "داواکاریی زۆر لەسەریەک نێردرا. تکایە \(seconds) چرکە چاوەڕێ بکە."
                )
            }
            return language.tr(
                "يرجى الانتظار قليلاً قبل إعادة المحاولة.",
                "Please wait a moment before trying again."
            )
        case .serverError(let statusCode, let messageAr, let messageEn):
            let base = language.tr(messageAr, messageEn)
            #if DEBUG
            return "\(base) [HTTP \(statusCode)]"
            #else
            return base
            #endif
        case .backendCode(let statusCode, let code, let messageAr, let messageEn):
            let base = language.tr(messageAr, messageEn)
            #if DEBUG
            return "\(base) [HTTP \(statusCode): \(code)]"
            #else
            return base
            #endif
        case .decodingFailed:
            return language.tr(
                "تعذر قراءة استجابة الخادم. يرجى تحديث التطبيق أو المحاولة مجدداً.",
                "Could not read server response. Please try again."
            )
        case .networkUnavailable:
            return language.tr(
                "تعذر الاتصال بالإنترنت. يرجى التحقق من الشبكة والمحاولة مجدداً.",
                "Network connection unavailable. Please check your internet and retry."
            )
        }
    }
}
