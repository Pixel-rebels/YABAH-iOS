import CryptoKit
import Foundation

public struct PassengerAvatarSnapshot: Codable, Equatable, Sendable {
    public let ok: Bool?
    public let avatarPath: String?
    public let avatarUrl: String?

    enum CodingKeys: String, CodingKey {
        case ok
        case avatarPath = "avatar_path"
        case avatarUrl = "avatar_url"
    }
}

public struct AvatarUploadOutcome: Sendable, Equatable {
    public let ok: Bool
    public let avatarPath: String?
    public let avatarUrl: String?
    public let messageAr: String
    public let rejectionCode: String?

    public init(
        ok: Bool,
        avatarPath: String? = nil,
        avatarUrl: String? = nil,
        messageAr: String,
        rejectionCode: String? = nil
    ) {
        self.ok = ok
        self.avatarPath = avatarPath
        self.avatarUrl = avatarUrl
        self.messageAr = messageAr
        self.rejectionCode = rejectionCode
    }
}

public extension ApiClient {
    private struct AvatarUploadInitBody: Encodable, Sendable {
        let document_type: String
        let filename: String
        let extensionName: String
        let content_type: String
        let size_bytes: Int
        let sha256_hex: String
        let idempotency_key: String

        enum CodingKeys: String, CodingKey {
            case document_type
            case filename
            case extensionName = "extension"
            case content_type
            case size_bytes
            case sha256_hex
            case idempotency_key
        }
    }

    private struct AvatarGatewayResponse: Decodable, Sendable {
        let ok: Bool?
        let upload_id: String?
        let status: String?
        let upload_url: String?
        let avatar_path: String?
        let avatar_url: String?
        let rejection_code: String?
        let message_ar: String?
        let error: String?
    }

    func resolvePublicAvatarURL(avatarPath: String?, explicitUrl: String? = nil) -> String? {
        if let u = explicitUrl?.trimmingCharacters(in: .whitespacesAndNewlines),
           u.lowercased().hasPrefix("https://") {
            return u
        }
        guard let p = avatarPath?.trimmingCharacters(in: .whitespacesAndNewlines),
              !p.isEmpty else {
            return nil
        }
        let base = config.baseURL.absoluteString.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let cleanPath = p.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        return "\(base)/storage/v1/object/public/taxi-public/\(cleanPath)"
    }

    func fetchMyAvatar() async -> PassengerAvatarSnapshot? {
        do {
            let snap: PassengerAvatarSnapshot = try await send(
                path: "api/v1/avatar/me",
                method: "GET",
                body: Optional<EmptyCodable>.none,
                requireUserToken: true
            )
            let resolved = resolvePublicAvatarURL(avatarPath: snap.avatarPath, explicitUrl: snap.avatarUrl)
            return PassengerAvatarSnapshot(ok: snap.ok, avatarPath: snap.avatarPath, avatarUrl: resolved)
        } catch {
            return nil
        }
    }

    /// Uploads Passenger Avatar through Cloudflare Edge Upload Gateway + R2 Quarantine + Local 18+ NSFWJS check.
    func uploadMyAvatar(jpegData: Data) async -> AvatarUploadOutcome {
        guard !jpegData.isEmpty else {
            return AvatarUploadOutcome(ok: false, messageAr: "ملف الصورة فارغ.")
        }
        guard jpegData.count <= 5 * 1024 * 1024 else {
            return AvatarUploadOutcome(ok: false, messageAr: "حجم الصورة يتجاوز الحد المسموح (5 ميجابايت).")
        }

        let shaHex = SHA256.hash(data: jpegData).map { String(format: "%02x", $0) }.joined()
        let initBody = AvatarUploadInitBody(
            document_type: "passenger_avatar",
            filename: "avatar.jpg",
            extensionName: "jpg",
            content_type: "image/jpeg",
            size_bytes: jpegData.count,
            sha256_hex: shaHex,
            idempotency_key: "ios-av-\(UUID().uuidString.lowercased())"
        )

        let initResp: AvatarGatewayResponse
        do {
            initResp = try await send(
                path: "api/v1/avatar/upload/init",
                method: "POST",
                body: initBody,
                requireUserToken: true
            )
        } catch {
            return AvatarUploadOutcome(ok: false, messageAr: "تعذر تهيئة رفع الصورة عبر بوابة الأمان.")
        }

        guard let uploadId = initResp.upload_id,
              !uploadId.isEmpty,
              let uploadUrlStr = initResp.upload_url,
              uploadUrlStr.lowercased().hasPrefix("https://"),
              let putUrl = URL(string: uploadUrlStr) else {
            return AvatarUploadOutcome(
                ok: false,
                messageAr: initResp.message_ar ?? "استجابة غير صالحة من بوابة رفع الصور."
            )
        }

        // Direct PUT to Cloudflare Worker (`uploads-dev.yaba.taxi` / `uploads.yaba.taxi`)
        var putReq = URLRequest(url: putUrl)
        putReq.httpMethod = "PUT"
        putReq.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        putReq.setValue(String(jpegData.count), forHTTPHeaderField: "Content-Length")
        putReq.timeoutInterval = 45

        let putData: Data
        let putHttp: HTTPURLResponse
        do {
            let (d, r) = try await URLSession.shared.upload(for: putReq, from: jpegData)
            guard let hr = r as? HTTPURLResponse else {
                return AvatarUploadOutcome(ok: false, messageAr: "استجابة غير صالحة من بوابة Cloudflare.")
            }
            putData = d
            putHttp = hr
        } catch {
            return AvatarUploadOutcome(ok: false, messageAr: "انقطع الاتصال أثناء رفع الصورة عبر Cloudflare.")
        }

        let putDecoded = try? JSONDecoder().decode(AvatarGatewayResponse.self, from: putData)
        if !(200...299).contains(putHttp.statusCode) {
            return AvatarUploadOutcome(
                ok: false,
                messageAr: putDecoded?.message_ar ?? "تم رفض ملف الصورة من بوابة الحماية (Cloudflare).",
                rejectionCode: putDecoded?.error
            )
        }

        func toVerdict(_ r: AvatarGatewayResponse?) -> AvatarUploadOutcome? {
            guard let r, let st = r.status?.lowercased() else { return nil }
            switch st {
            case "clean":
                let fullUrl = resolvePublicAvatarURL(avatarPath: r.avatar_path, explicitUrl: r.avatar_url)
                return AvatarUploadOutcome(
                    ok: true,
                    avatarPath: r.avatar_path,
                    avatarUrl: fullUrl,
                    messageAr: r.message_ar ?? "تم فحص وتحديث صورتك الشخصية بنجاح."
                )
            case "rejected":
                return AvatarUploadOutcome(
                    ok: false,
                    messageAr: r.message_ar ?? "تم رفض الصورة لاحتوائها على محتوى غير لائق (+18) مخالف لسياسة يابة.",
                    rejectionCode: r.rejection_code ?? "REJECTED"
                )
            case "failed", "expired":
                return AvatarUploadOutcome(
                    ok: false,
                    messageAr: r.message_ar ?? "تعذر فحص الصورة حالياً، يرجى المحاولة لاحقاً.",
                    rejectionCode: "SCAN_FAILED"
                )
            default:
                return nil
            }
        }

        if let immediate = toVerdict(putDecoded) {
            return immediate
        }

        let encodedId = uploadId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? uploadId
        for _ in 0..<10 {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if let st: AvatarGatewayResponse = try? await send(
                path: "api/v1/avatar/upload/\(encodedId)/status",
                method: "GET",
                body: Optional<EmptyCodable>.none,
                requireUserToken: true
            ), let verdict = toVerdict(st) {
                return verdict
            }
        }

        return AvatarUploadOutcome(ok: false, messageAr: "انتهت مهلة فحص الصورة، يرجى المحاولة مرة أخرى.")
    }

    func deleteMyAvatar() async -> AvatarUploadOutcome {
        do {
            let resp: AvatarGatewayResponse = try await send(
                path: "api/v1/avatar",
                method: "DELETE",
                body: Optional<EmptyCodable>.none,
                requireUserToken: true
            )
            return AvatarUploadOutcome(
                ok: resp.ok ?? true,
                avatarPath: nil,
                avatarUrl: nil,
                messageAr: resp.message_ar ?? "تم حذف الصورة الشخصية بنجاح."
            )
        } catch {
            return AvatarUploadOutcome(ok: false, messageAr: "تعذر حذف الصورة الشخصية حالياً.")
        }
    }
}
