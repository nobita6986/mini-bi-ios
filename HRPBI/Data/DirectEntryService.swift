import Foundation
import CryptoKit

// MARK: - Direct Entry ("Cấp mới") & CCCD Review Service
// Mirrors Android's `data/DirectEntryService.kt` 100%

public enum DirectEntryContract {
    public static let docTypeWorkerPortrait = "WORKER_PORTRAIT"
    public static let docTypeCccdFront = "CCCD_FRONT"
    public static let docTypeCccdBack = "CCCD_BACK"
    public static let docTypeEmploymentContract = "EMPLOYMENT_CONTRACT"
    public static let docTypeSafetyCard = "SAFETY_CARD"
    public static let docTypeBankQr = "BANK_QR"

    public static let docTypeBankQrLabelVi = "Ảnh mã QR nhận tiền (Bank / ZaloPay / MoMo)"
    public static let bankQrMaxBytes: Int = 10 * 1024 * 1024 // 10 MiB
    public static let bankQrAllowedMimeTypes: Set<String> = ["image/jpeg", "image/png"]

    public static let allSupportedDocumentTypes: [String] = [
        docTypeWorkerPortrait,
        docTypeCccdFront,
        docTypeCccdBack,
        docTypeEmploymentContract,
        docTypeSafetyCard,
        docTypeBankQr
    ]

    public static let invalidPaymentAccountMessageVi = "Số tài khoản chỉ gồm chữ cái không dấu và chữ số (1–64 ký tự, không chứa dấu cách)."
    private static let paymentAccountRegex = try! NSRegularExpression(pattern: #"^[A-Za-z0-9]{1,64}$"#)

    /// Strictly validates `^[A-Za-z0-9]{1,64}$` (1..64 ASCII letters or digits, no spaces, no accents).
    public static func isValidPaymentAccountNumber(_ raw: String) -> Bool {
        guard !raw.isEmpty else { return false }
        let range = NSRange(location: 0, length: raw.utf16.count)
        return paymentAccountRegex.firstMatch(in: raw, options: [], range: range) != nil
    }

    /// Validates payment account number; returns Vietnamese error string when invalid, or `nil` when valid.
    public static func validatePaymentAccountNumber(_ raw: String?, allowEmpty: Bool = false) -> String? {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return allowEmpty ? nil : invalidPaymentAccountMessageVi
        }
        // Reject leading/trailing or internal spaces if caller passed un-trimmed internal spaces
        return isValidPaymentAccountNumber(trimmed) ? nil : invalidPaymentAccountMessageVi
    }

    /// Filters keyboard/paste input to ASCII `[A-Za-z0-9]` capped at 64 characters.
    public static func sanitizePaymentAccountInput(_ raw: String) -> String {
        let filtered = raw.unicodeScalars.filter {
            ($0.value >= 0x30 && $0.value <= 0x39)
                || ($0.value >= 0x41 && $0.value <= 0x5A)
                || ($0.value >= 0x61 && $0.value <= 0x7A)
        }
        return String(String.UnicodeScalarView(filtered).prefix(64))
    }

    public static func documentTypeLabelVi(_ docType: String) -> String {
        switch docType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case docTypeWorkerPortrait: return "Ảnh chân dung NLĐ"
        case docTypeCccdFront: return "CCCD mặt trước"
        case docTypeCccdBack: return "CCCD mặt sau"
        case docTypeEmploymentContract: return "Hợp đồng lao động"
        case docTypeSafetyCard: return "Thẻ an toàn"
        case docTypeBankQr: return docTypeBankQrLabelVi
        default: return docType
        }
    }

    /// Validates Direct Entry document uploads, enforcing strict `BANK_QR` constraints (`image/jpeg` | `image/png`, NO PDF, <= 10 MiB).
    public static func validateDocumentUpload(
        docType: String,
        mimeType: String,
        sizeBytes: Int,
        rawData: Data? = nil
    ) -> (errorCode: String, message: String)? {
        let normalizedType = docType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let cleanMime = (mimeType.split(separator: ";").first.map(String.init) ?? mimeType)
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        if normalizedType == docTypeBankQr {
            if let rawData, rawData.count >= 4,
               Array(rawData.prefix(4)) == [0x25, 0x50, 0x44, 0x46] { // "%PDF"
                return (
                    "UNSUPPORTED_MEDIA_TYPE",
                    "Ảnh mã QR nhận tiền chỉ hỗ trợ định dạng JPG hoặc PNG (không nhận PDF)."
                )
            }
            guard bankQrAllowedMimeTypes.contains(cleanMime) else {
                return (
                    "UNSUPPORTED_MEDIA_TYPE",
                    "Ảnh mã QR nhận tiền chỉ hỗ trợ định dạng JPG hoặc PNG (không nhận PDF)."
                )
            }
            guard sizeBytes > 0 else {
                return (
                    "UNSUPPORTED_MEDIA_TYPE",
                    "Tệp ảnh mã QR nhận tiền không hợp lệ hoặc bị rỗng."
                )
            }
            guard sizeBytes <= bankQrMaxBytes else {
                return (
                    "FILE_TOO_LARGE",
                    "Ảnh mã QR nhận tiền vượt quá dung lượng tối đa 10 MB."
                )
            }
            return nil
        }

        guard sizeBytes > 0 else {
            return ("UNSUPPORTED_MEDIA_TYPE", "Tệp đính kèm không hợp lệ hoặc bị rỗng.")
        }
        guard sizeBytes <= bankQrMaxBytes else {
            return (
                "FILE_TOO_LARGE",
                BackendHttpClient.codeMessagesVi["FILE_TOO_LARGE"] ?? "Tệp đính kèm vượt quá dung lượng tối đa 10 MB."
            )
        }
        return nil
    }

    /// Replaces control characters `/[\u0000-\u001f\u007f-\u009f]/u` (including `\n`, `\r`, `\t`) with `" "`,
    /// collapses whitespace runs, and trims leading/trailing whitespace before validation & JSON serialization.
    public static func normalizeEpisodeDeleteReason(_ raw: String?) -> String {
        guard let raw else { return "" }
        var scalars = String.UnicodeScalarView()
        for scalar in raw.unicodeScalars {
            let v = scalar.value
            if v <= 0x001F || (v >= 0x007F && v <= 0x009F) {
                scalars.append(" ")
            } else {
                scalars.append(scalar)
            }
        }
        return String(scalars)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Validates BoD/Admin episode deletion reason (`3..500` normalized chars).
    public static func validateEpisodeDeleteReason(_ raw: String?) -> String? {
        let normalized = normalizeEpisodeDeleteReason(raw)
        guard normalized.count >= 3 && normalized.count <= 500 else {
            return BackendHttpClient.codeMessagesVi["EPISODE_DELETE_REASON_INVALID"]
                ?? "Vui lòng nhập lý do xóa đợt làm việc từ 3 đến 500 ký tự."
        }
        return nil
    }

    public static let reviewStatusMatched = "MATCHED"
    public static let reviewStatusMismatch = "MISMATCH"
    public static let reviewStatusPendingQr = "PENDING_QR"
    public static let reviewStatusUnreadableQr = "UNREADABLE_QR"
    public static let reviewStatusMissingQr = "MISSING_QR"

    public static let resolveActionStandardizeFromQr = "STANDARDIZE_FROM_QR"
    public static let resolveActionUpdateEnteredCccd = "UPDATE_ENTERED_CCCD"

    public static func isValidCccd12(_ raw: String?) -> Bool {
        normalizeCccd12(raw) != nil
    }

    /// Normalizes a borrowed-ID holder full name (NFC, trimmed, collapsed whitespace, 1–256 chars, no control chars).
    public static func normalizeBorrowedHolderName(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let normalized = raw
            .precomposedStringWithCanonicalMapping
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        guard !normalized.isEmpty,
              normalized.count <= 256,
              !normalized.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F })
        else {
            return nil
        }
        return normalized
    }

    /// Validates borrowed-ID holder name and 12-digit CCCD (preserving leading zeros, rejecting `000000000000`).
    public static func validateBorrowedHolderFields(
        name: String?,
        cccd: String?
    ) -> (errorCode: String, message: String)? {
        if normalizeBorrowedHolderName(name) == nil {
            return (
                "BORROWED_HOLDER_NAME_REQUIRED",
                BackendHttpClient.codeMessagesVi["BORROWED_HOLDER_NAME_REQUIRED"]
                    ?? "Vui lòng nhập họ tên người cho mượn CCCD."
            )
        }
        if normalizeCccd12(cccd) == nil {
            return (
                "BORROWED_HOLDER_CCCD_INVALID",
                BackendHttpClient.codeMessagesVi["BORROWED_HOLDER_CCCD_INVALID"]
                    ?? "Số CCCD người cho mượn phải gồm đúng 12 chữ số hợp lệ (giữ nguyên số 0 ở đầu)."
            )
        }
        return nil
    }

    /// Normalizes a 12-digit Vietnamese CCCD string, preserving leading zeros and rejecting `000000000000`.
    public static func normalizeCccd12(_ raw: String?) -> String? {
        guard let raw else { return nil }
        if raw.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F }) {
            return nil
        }
        let cleaned = raw
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: "-", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count == 12,
              cleaned.unicodeScalars.allSatisfy({ $0.value >= 0x30 && $0.value <= 0x39 }),
              cleaned != "000000000000"
        else {
            return nil
        }
        return cleaned
    }

    /// Maps Vietnamese/English gender labels to canonical Phase 4 enum (`MALE` | `FEMALE` | `OTHER`).
    public static func normalizeWorkerIdentityGender(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        switch trimmed.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN")).uppercased() {
        case "MALE", "NAM", "M":
            return "MALE"
        case "FEMALE", "NU", "F":
            return "FEMALE"
        case "OTHER", "KHAC":
            return "OTHER"
        default:
            return nil
        }
    }

    /// Normalizes `dd/MM/yyyy` or `YYYY-MM-DD` -> strict `YYYY-MM-DD`, returning `nil` if empty or invalid.
    public static func normalizeIsoDate(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let iso = uiDateToIsoDate(trimmed)
        let prefix10 = String(iso.prefix(10))
        let parts = prefix10.split(separator: "-")
        guard parts.count == 3,
              parts[0].count == 4, parts[0].allSatisfy(\.isNumber),
              parts[1].count == 2, parts[1].allSatisfy(\.isNumber),
              parts[2].count == 2, parts[2].allSatisfy(\.isNumber)
        else {
            return nil
        }
        return prefix10
    }

    /// Ensures a valid 1..128 printable `Idempotency-Key` header value (no control chars).
    public static func sanitizeIdempotencyKey(_ raw: String?) -> String {
        let stripped = (raw ?? "")
            .unicodeScalars
            .filter { $0.value >= 0x20 && $0.value != 0x7F }
            .map(String.init)
            .joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if stripped.isEmpty {
            return UUID().uuidString.lowercased()
        }
        return String(stripped.prefix(128))
    }

    public static func uiDateToIsoDate(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.contains("/") {
            let parts = trimmed.split(separator: "/")
            if parts.count == 3 {
                let d = String(parts[0]).paddingLeftZeros(count: 2)
                let m = String(parts[1]).paddingLeftZeros(count: 2)
                let y = String(parts[2])
                if y.count == 4 {
                    return "\(y)-\(m)-\(d)"
                }
            }
        }
        if trimmed.contains("-") {
            let parts = trimmed.split(separator: "-")
            if parts.count == 3 {
                if parts[0].count == 4 {
                    return trimmed
                }
                if parts[2].count == 4 {
                    let d = String(parts[0]).paddingLeftZeros(count: 2)
                    let m = String(parts[1]).paddingLeftZeros(count: 2)
                    return "\(parts[2])-\(m)-\(d)"
                }
            }
        }
        return trimmed
    }

    public static func isoDateToUiDate(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let prefix10 = String(trimmed.prefix(10))
        if prefix10.contains("-") {
            let parts = prefix10.split(separator: "-")
            if parts.count == 3 {
                if parts[0].count == 4 {
                    let y = String(parts[0])
                    let m = String(parts[1]).paddingLeftZeros(count: 2)
                    let d = String(parts[2]).paddingLeftZeros(count: 2)
                    return "\(d)/\(m)/\(y)"
                }
                if parts[2].count == 4 {
                    let d = String(parts[0]).paddingLeftZeros(count: 2)
                    let m = String(parts[1]).paddingLeftZeros(count: 2)
                    let y = String(parts[2])
                    return "\(d)/\(m)/\(y)"
                }
            }
        }
        return trimmed
    }

    public static func reviewStatusDisplayLabel(_ status: String) -> String {
        switch status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case reviewStatusMatched, "MATCHED_INITIAL", "RESOLVED":
            return "Đã khớp CCCD"
        case reviewStatusMismatch:
            return "Lệch thông tin"
        case reviewStatusPendingQr, "PENDING":
            return "Đang chờ đọc QR"
        case reviewStatusUnreadableQr, "QR_UNREADABLE":
            return "QR mờ / không đọc được"
        case reviewStatusMissingQr:
            return "Thiếu ảnh CCCD"
        default:
            return status.isEmpty ? "Chờ kiểm tra" : status
        }
    }

    private static let revisionFormatLock = NSLock()
    private static let revisionIsoFractionalFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let revisionIsoStandardFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    private static let revisionDisplayTimestampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = HrpDateFormatting.vietnamTimeZone
        f.dateFormat = "HH:mm · dd/MM/yyyy"
        return f
    }()

    public static func isSystemRevision(source: String?, reasonNote: String?) -> Bool {
        let upperSource = (source ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if upperSource.contains("BACKFILL") || upperSource.contains("MIGRATION") || upperSource.contains("SYSTEM") {
            return true
        }
        let cleanReason = (reasonNote ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanReason.isEmpty,
           cleanReason.range(
               of: #"(?i)(phase\s*\d+\s+backfill|\bbackfill\b|\brehearsal\b|\bmigration\b|\bsystem[_\s-]?sync\b)"#,
               options: .regularExpression
           ) != nil {
            return true
        }
        return false
    }

    public static func formatRevisionSourceLabel(
        source: String?,
        reasonNote: String?,
        version: Int = 1
    ) -> String {
        if isSystemRevision(source: source, reasonNote: reasonNote) {
            return "Đồng bộ từ hệ thống"
        }
        let trimmed = (source ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return version <= 1 ? "Khởi tạo hồ sơ" : "Cập nhật thông tin"
        }
        switch trimmed.uppercased() {
        case "CREATE", "CREATED", "INTAKE_CREATE", "INITIAL", "INITIAL_CREATE":
            return "Tạo hồ sơ mới"
        case "INTAKE_EDIT", "INTAKE_UPDATE", "PATCH", "PROFILE_PATCH", "UPDATE", "UPDATED":
            return "Cập nhật thông tin"
        case "PRIVILEGED_EDIT", "ADMIN_EDIT", "DIRECT_EDIT":
            return "Sửa trực tiếp"
        case "RECONCILE_MERGE", "MERGE", "HOLD_RESOLVE", "RECONCILIATION":
            return "Hợp nhất hồ sơ"
        case "CHANGE_REQUEST", "APPROVED_CHANGE_REQUEST":
            return "Duyệt đề xuất sửa"
        default:
            if trimmed.range(of: #"^[A-Za-z0-9_-]+$"#, options: .regularExpression) != nil {
                return "Cập nhật thông tin"
            }
            return trimmed
        }
    }

    private static let revisionChangedFieldLabelsVi: [String: String] = [
        "display_name": "Họ và tên",
        "full_name": "Họ và tên",
        "national_id": "Số CCCD",
        "national_id_normalized": "Số CCCD",
        "cccd": "Số CCCD",
        "date_of_birth": "Ngày sinh",
        "dob": "Ngày sinh",
        "gender": "Giới tính",
        "phone": "Số điện thoại",
        "phone_number": "Số điện thoại",
        "address": "Địa chỉ",
        "permanent_address": "Địa chỉ",
        "national_id_issued_at": "Ngày cấp CCCD",
        "cccd_issue_date": "Ngày cấp CCCD",
        "national_id_issued_place": "Nơi cấp CCCD",
        "cccd_issue_place": "Nơi cấp CCCD",
        "worker_code": "Mã NLĐ",
        "employee_code": "Mã đợt",
        "bank_name": "Ngân hàng",
        "bank_account_no": "Số tài khoản",
        "bank_account_number": "Số tài khoản",
        "bank_account_holder": "Chủ tài khoản",
        "general_note": "Ghi chú",
        "note": "Ghi chú",
        "employment_status": "Trạng thái làm việc",
        "project_id": "Dự án",
        "recruiter_id": "Người tuyển",
        "collaborator_id": "CTV",
        "provider_type": "Nguồn tuyển",
        "labor_type": "Loại hình LĐ",
        "first_work_date": "Ngày bắt đầu",
        "leave_date": "Ngày nghỉ",
        "leave_reason_text": "Lý do nghỉ"
    ]

    private static let hiddenRevisionFieldKeys: Set<String> = [
        "identity_status", "national_id_kind", "profile_candidate_id",
        "cccd_hash", "cccd_ref", "cccd_last4", "cccd_locked",
        "worker_id", "merged_from_worker_id", "merged_into_worker_id",
        "canonical_worker_id", "source_entry_id", "reconciliation_hold_id",
        "version", "profile_version", "created_at", "updated_at",
        "created_by", "updated_by", "run_id", "candidate_id"
    ]

    public static func formatRevisionChangedFieldsUi(_ fields: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for raw in fields {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            let mapped: String
            if let explicit = revisionChangedFieldLabelsVi[key] {
                mapped = explicit
            } else if hiddenRevisionFieldKeys.contains(key)
                || key.hasSuffix("_hash")
                || key.hasSuffix("_ref")
                || key.hasSuffix("_id") {
                continue
            } else if key.contains("_"),
                      key.range(of: #"^[a-z][a-z0-9_]*$"#, options: .regularExpression) != nil {
                mapped = "Thông tin khác"
            } else {
                mapped = trimmed
            }
            if seen.insert(mapped).inserted {
                result.append(mapped)
            }
        }
        return result
    }

    public static func formatRevisionReasonUi(source: String?, reasonNote: String?) -> String? {
        if isSystemRevision(source: source, reasonNote: reasonNote) {
            return "Đồng bộ hồ sơ từ dữ liệu hệ thống cũ"
        }
        let raw = (reasonNote ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        let stripped = raw.replacingOccurrences(
            of: #"\s*\([^)]*(?:run_id\s*=|[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})[^)]*\)"#,
            with: "",
            options: .regularExpression
        )
        let collapsed = stripped
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return collapsed.isEmpty ? nil : collapsed
    }

    public static func formatRevisionTimestampUi(_ raw: String?) -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.contains("T") {
            revisionFormatLock.lock()
            let parsed = revisionIsoFractionalFormatter.date(from: trimmed)
                ?? revisionIsoStandardFormatter.date(from: trimmed)
            let formatted = parsed.map { revisionDisplayTimestampFormatter.string(from: $0) }
            revisionFormatLock.unlock()
            if let formatted {
                return formatted
            }
        }
        return HrpDateFormatting.isoToDisplay(trimmed)
    }

    private static let profileCreatedAtDisplayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = HrpDateFormatting.vietnamTimeZone
        f.dateFormat = "dd/MM/yyyy HH:mm"
        return f
    }()

    private static let vietnamStrictIsoDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = HrpDateFormatting.vietnamTimeZone
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    /// Formats `created_by_display_name` with `"Chưa ghi nhận"` fallback when nil/empty.
    public static func formatProfileCreatedByVi(_ raw: String?) -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Chưa ghi nhận" : trimmed
    }

    /// Formats root profile `created_at` in `Asia/Ho_Chi_Minh` as `dd/MM/yyyy HH:mm` (fallback `"Chưa ghi nhận"`).
    public static func formatProfileCreatedAtVi(_ raw: String?) -> String {
        let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Chưa ghi nhận" }

        let normalizedTimestamp: String = {
            if trimmed.contains("T") { return trimmed }
            if trimmed.count > 10, trimmed[trimmed.index(trimmed.startIndex, offsetBy: 10)] == " " {
                var s = trimmed
                let spaceIdx = s.index(s.startIndex, offsetBy: 10)
                s.replaceSubrange(spaceIdx...spaceIdx, with: "T")
                if s.range(of: #"[+-]\d{2}$"#, options: .regularExpression) != nil {
                    s += ":00"
                }
                return s
            }
            return trimmed
        }()

        if normalizedTimestamp.contains("T") {
            revisionFormatLock.lock()
            let parsed = revisionIsoFractionalFormatter.date(from: normalizedTimestamp)
                ?? revisionIsoStandardFormatter.date(from: normalizedTimestamp)
            let formatted = parsed.map { profileCreatedAtDisplayFormatter.string(from: $0) }
            revisionFormatLock.unlock()
            if let formatted {
                return formatted
            }
        }

        if let dateOnly = parseValidVietnamIsoDate(trimmed) {
            revisionFormatLock.lock()
            let formatted = profileCreatedAtDisplayFormatter.string(from: dateOnly)
            revisionFormatLock.unlock()
            return formatted
        }
        return "Chưa ghi nhận"
    }

    /// Validates & normalizes `YYYY-MM-DD` (or `dd/MM/yyyy`) as a real Gregorian calendar date in `Asia/Ho_Chi_Minh`.
    public static func normalizeValidCalendarIsoDate(_ raw: String?) -> String? {
        guard let candidate = normalizeIsoDate(raw) else { return nil }
        revisionFormatLock.lock()
        defer { revisionFormatLock.unlock() }
        guard let parsed = vietnamStrictIsoDateFormatter.date(from: candidate),
              vietnamStrictIsoDateFormatter.string(from: parsed) == candidate else {
            return nil
        }
        return candidate
    }

    /// Parses a valid `YYYY-MM-DD` (or `dd/MM/yyyy`) string into a `Date` anchored at 00:00 in `Asia/Ho_Chi_Minh`.
    public static func parseValidVietnamIsoDate(_ raw: String?) -> Date? {
        guard let candidate = normalizeValidCalendarIsoDate(raw) else { return nil }
        revisionFormatLock.lock()
        defer { revisionFormatLock.unlock() }
        return vietnamStrictIsoDateFormatter.date(from: candidate)
    }

    /// Resolves smart off-date default, `DatePicker` bounds (`minDate...maxDate`), and Vietnamese overlap-prevention helper banner (PR #139 / PR #140).
    public static func resolveSmartOffDateGuidance(
        firstWorkDate: String? = nil,
        suggestedOffDate: String? = nil,
        subsequentEpisodeFirstWorkDate: String? = nil,
        subsequentEpisodeProjectName: String? = nil,
        targetFirstWorkDate: String? = nil,
        targetProjectName: String? = nil,
        todayVN: String = LeaveContract.todayVietnamIsoDate()
    ) -> WorkerSmartOffDateGuidance {
        let validTodayIso = normalizeValidCalendarIsoDate(todayVN) ?? LeaveContract.todayVietnamIsoDate()
        let todayDate = parseValidVietnamIsoDate(validTodayIso) ?? Date()

        let validFirstWorkIso = normalizeValidCalendarIsoDate(firstWorkDate)
        let validSuggestedIso = normalizeValidCalendarIsoDate(suggestedOffDate)
        let validSubsequentStartIso = normalizeValidCalendarIsoDate(subsequentEpisodeFirstWorkDate)
        let validTargetStartIso = normalizeValidCalendarIsoDate(targetFirstWorkDate)

        let nextStartIso = validSubsequentStartIso ?? validTargetStartIso
        let maxDateIso: String = {
            if let nextStartIso {
                return min(validTodayIso, nextStartIso)
            }
            return validTodayIso
        }()
        let maxDate = parseValidVietnamIsoDate(maxDateIso) ?? todayDate

        let minDateIso: String? = {
            guard let fw = validFirstWorkIso, fw <= maxDateIso else { return nil }
            return fw
        }()
        let minDate = minDateIso.flatMap { parseValidVietnamIsoDate($0) }

        let defaultEffectiveDateIso: String = {
            if let validSuggestedIso {
                return validSuggestedIso
            }
            if let validTargetStartIso {
                let capped = min(validTodayIso, validTargetStartIso)
                if let fw = validFirstWorkIso {
                    return max(fw, capped)
                }
                return capped
            }
            if let validSubsequentStartIso {
                let capped = min(validTodayIso, validSubsequentStartIso)
                if let fw = validFirstWorkIso {
                    return max(fw, capped)
                }
                return capped
            }
            return validTodayIso
        }()
        let defaultEffectiveDate = parseValidVietnamIsoDate(defaultEffectiveDateIso) ?? maxDate
        let defaultEffectiveDateUi = HrpDateFormatting.isoToDisplay(defaultEffectiveDateIso)

        let cleanSubsequentProj = subsequentEpisodeProjectName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanTargetProj = targetProjectName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let nextProjectName: String? = !cleanSubsequentProj.isEmpty
            ? cleanSubsequentProj
            : (!cleanTargetProj.isEmpty ? cleanTargetProj : nil)

        let helperBannerText: String? = {
            guard let nextStartIso else { return nil }
            let nextStartDisplay = HrpDateFormatting.isoToDisplay(nextStartIso)
            let suggestedDisplay = defaultEffectiveDateUi
            if let nextProjectName, !nextProjectName.isEmpty {
                return "NLĐ đã sang dự án \(nextProjectName) từ \(nextStartDisplay). Hệ thống gợi ý ngày nghỉ \(suggestedDisplay) để không trùng đợt làm việc (có thể chọn ngày sớm hơn nếu NLĐ nghỉ trước đó)."
            }
            return "NLĐ đã có đợt làm việc mới từ \(nextStartDisplay). Hệ thống gợi ý ngày nghỉ \(suggestedDisplay) để không trùng đợt làm việc (có thể chọn ngày sớm hơn nếu NLĐ nghỉ trước đó)."
        }()

        return WorkerSmartOffDateGuidance(
            defaultEffectiveDateIso: defaultEffectiveDateIso,
            defaultEffectiveDateUi: defaultEffectiveDateUi,
            defaultEffectiveDate: defaultEffectiveDate,
            minDateIso: minDateIso,
            minDate: minDate,
            maxDateIso: maxDateIso,
            maxDate: maxDate,
            nextStartIso: nextStartIso,
            nextProjectName: nextProjectName,
            helperBannerText: helperBannerText
        )
    }
}

public struct WorkerSmartOffDateGuidance: Equatable, Sendable {
    public let defaultEffectiveDateIso: String
    public let defaultEffectiveDateUi: String
    public let defaultEffectiveDate: Date
    public let minDateIso: String?
    public let minDate: Date?
    public let maxDateIso: String
    public let maxDate: Date
    public let nextStartIso: String?
    public let nextProjectName: String?
    public let helperBannerText: String?

    public init(
        defaultEffectiveDateIso: String,
        defaultEffectiveDateUi: String,
        defaultEffectiveDate: Date,
        minDateIso: String?,
        minDate: Date?,
        maxDateIso: String,
        maxDate: Date,
        nextStartIso: String?,
        nextProjectName: String?,
        helperBannerText: String?
    ) {
        self.defaultEffectiveDateIso = defaultEffectiveDateIso
        self.defaultEffectiveDateUi = defaultEffectiveDateUi
        self.defaultEffectiveDate = defaultEffectiveDate
        self.minDateIso = minDateIso
        self.minDate = minDate
        self.maxDateIso = maxDateIso
        self.maxDate = maxDate
        self.nextStartIso = nextStartIso
        self.nextProjectName = nextProjectName
        self.helperBannerText = helperBannerText
    }
}

private extension String {
    func paddingLeftZeros(count: Int) -> String {
        if self.count >= count { return self }
        return String(repeating: "0", count: count - self.count) + self
    }
}

/// Per-`baseUrl` capability cache detecting HTTP 404 (including HTML 404) on Phase 4 worker-profiles endpoints.
/// Never treats 401/403/409/5xx or network errors as unavailable.
public final class WorkerIdentityCapabilityCache: @unchecked Sendable {
    public static let shared = WorkerIdentityCapabilityCache()

    private let lock = NSLock()
    private var unavailableBaseUrls: Set<String> = []

    public init() {}

    public static func normalizedKey(_ rawBaseUrl: String) -> String {
        rawBaseUrl
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .lowercased()
    }

    public func isUnavailable(baseUrl: String) -> Bool {
        let key = Self.normalizedKey(baseUrl)
        lock.lock()
        defer { lock.unlock() }
        return unavailableBaseUrls.contains(key)
    }

    public func markUnavailable(baseUrl: String) {
        let key = Self.normalizedKey(baseUrl)
        guard !key.isEmpty else { return }
        lock.lock()
        unavailableBaseUrls.insert(key)
        lock.unlock()
    }

    public func markAvailable(baseUrl: String) {
        let key = Self.normalizedKey(baseUrl)
        guard !key.isEmpty else { return }
        lock.lock()
        unavailableBaseUrls.remove(key)
        lock.unlock()
    }

    public func reset() {
        lock.lock()
        unavailableBaseUrls.removeAll()
        lock.unlock()
    }
}

/// Response contract for `POST /api/direct-entry/entries/{targetEntryId}/temporary-loan/decision` (PR #101).
public struct TemporaryLoanDecisionResult: Equatable, Sendable {
    public let decision: String
    public let changed: Bool
    public let replayed: Bool
    public let alreadyConfirmed: Bool?
    public let alreadyRejected: Bool?
    public let targetEntryId: String
    public let homeEntryId: String
    public let homeProjectName: String
    public let targetProjectName: String
    public let intakeConfirmationStatus: String
    public let countsForRecruitmentKpi: Bool
    public let duplicateKpiSuppressed: Bool
    public let notificationsResolvedCount: Int

    public init(
        decision: String,
        changed: Bool = false,
        replayed: Bool = false,
        alreadyConfirmed: Bool? = nil,
        alreadyRejected: Bool? = nil,
        targetEntryId: String = "",
        homeEntryId: String = "",
        homeProjectName: String = "",
        targetProjectName: String = "",
        intakeConfirmationStatus: String = "CONFIRMED",
        countsForRecruitmentKpi: Bool = false,
        duplicateKpiSuppressed: Bool = false,
        notificationsResolvedCount: Int = 0
    ) {
        self.decision = decision
        self.changed = changed
        self.replayed = replayed
        self.alreadyConfirmed = alreadyConfirmed
        self.alreadyRejected = alreadyRejected
        self.targetEntryId = targetEntryId
        self.homeEntryId = homeEntryId
        self.homeProjectName = homeProjectName
        self.targetProjectName = targetProjectName
        self.intakeConfirmationStatus = intakeConfirmationStatus
        self.countsForRecruitmentKpi = countsForRecruitmentKpi
        self.duplicateKpiSuppressed = duplicateKpiSuppressed
        self.notificationsResolvedCount = notificationsResolvedCount
    }
}

public final class DirectEntryService: @unchecked Sendable {
    public static let shared = DirectEntryService()
    /// Synced with BI PR #134 `DIRECT_ENTRY_TEMPORARY_LOAN_ENABLED` (default `false`): hides Temporary Loan selection during new intake while keeping historical badges & `TemporaryLoanDecisionSheet` intact.
    public static let temporaryLoanIntakeEnabled: Bool = false

    private let httpClient: BackendHttpClient
    private let capabilityCache: WorkerIdentityCapabilityCache
    public private(set) var lastLoadedCatalog: DirectEntryAssigneeOptions = DirectEntryAssigneeOptions()

    public init(
        httpClient: BackendHttpClient = .shared,
        capabilityCache: WorkerIdentityCapabilityCache = .shared
    ) {
        self.httpClient = httpClient
        self.capabilityCache = capabilityCache
    }

    public var isWorkerIdentityUnavailable: Bool {
        capabilityCache.isUnavailable(baseUrl: httpClient.baseUrl)
    }

    public func resetCapabilityCache() {
        capabilityCache.reset()
    }

    public static func resetCapabilityCache() {
        WorkerIdentityCapabilityCache.shared.reset()
    }

    // MARK: - 1. CCCD Review Queue (`GET /api/direct-entry/cccd-review`)

    public func fetchCccdReviewList(
        status: String = "ALL",
        search: String = "",
        page: Int = 1,
        pageSize: Int = 15
    ) async -> MiniBiApiResult<(items: [CccdReviewItem], total: Int)> {
        let safeLimit = min(max(pageSize, 1), 100)
        let safeOffset = max(0, (max(page, 1) - 1) * safeLimit)
        let normalizedStatus: String = {
            let s = status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if s.isEmpty || s == "ALL" { return "NEEDS_REVIEW" }
            return s
        }()

        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "status", value: normalizedStatus),
            URLQueryItem(name: "limit", value: String(safeLimit)),
            URLQueryItem(name: "offset", value: String(safeOffset))
        ]
        if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            queryItems.append(URLQueryItem(name: "search", value: search.trimmingCharacters(in: .whitespacesAndNewlines)))
        }

        let response = await httpClient.request(
            method: "GET",
            path: "/api/direct-entry/cccd-review",
            queryItems: queryItems
        )
        if response.statusCode == 403 || response.statusCode == 404 {
            return .success((items: [], total: 0), statusCode: response.statusCode)
        }
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Không tải được danh sách duyệt CCCD.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }

        let root = response.jsonObject ?? [:]
        let dataObj = (root["data"] as? [String: Any]) ?? root
        let rawList = dataObj.optObjectArray("items")
            .ifEmpty(dataObj.optObjectArray("rows"))
            .ifEmpty(dataObj.optObjectArray("entries"))

        let items = rawList.enumerated().map { idx, obj in
            Self.parseCccdReviewItem(obj, fallbackIndex: idx)
        }
        let total = dataObj.optInt("total", "total_count", defaultValue: items.count)
        return .success((items: items, total: total), statusCode: response.statusCode)
    }

    public func resolveCccdReview(
        entryId: Int64,
        action: String,
        correctedCccd: String? = nil,
        note: String = ""
    ) async -> MiniBiApiResult<CccdReviewItem> {
        await resolveCccdReview(
            entryIdUuid: String(entryId),
            expectedEntryVersion: 1,
            action: action,
            correctedCccd: correctedCccd,
            note: note
        )
    }

    public func resolveCccdReview(
        entryIdUuid: String,
        expectedEntryVersion: Int = 1,
        action: String,
        correctedCccd: String? = nil,
        note: String = ""
    ) async -> MiniBiApiResult<CccdReviewItem> {
        var body: [String: Any] = [
            "action": action,
            "expected_entry_version": max(1, expectedEntryVersion),
            "note": note,
            "resolution_note": note
        ]
        if let correctedCccd, !correctedCccd.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let clean = correctedCccd.trimmingCharacters(in: .whitespacesAndNewlines)
            body["corrected_cccd"] = clean
            body["entered_national_id"] = clean
            body["national_id"] = clean
        }

        let encoded = entryIdUuid.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? entryIdUuid
        let idemKey = UUID().uuidString.lowercased()
        var response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/entries/\(encoded)/cccd-review/resolve",
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": idemKey]
        )
        if response.statusCode == 404 {
            response = await httpClient.request(
                method: "POST",
                path: "/api/direct-entry/cccd-review/\(encoded)/resolve",
                jsonBody: body,
                additionalHeaders: ["Idempotency-Key": idemKey]
            )
        }
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Không thể cập nhật kết quả duyệt CCCD.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }

        let root = response.jsonObject ?? [:]
        let obj = (root["item"] as? [String: Any])
            ?? (root["entry"] as? [String: Any])
            ?? (root["data"] as? [String: Any])
            ?? root
        return .success(Self.parseCccdReviewItem(obj, fallbackIndex: 0), statusCode: response.statusCode)
    }

    public func retryCccdQrExtraction(entryId: Int64) async -> MiniBiApiResult<CccdReviewItem> {
        await retryCccdQrExtraction(entryIdUuid: String(entryId))
    }

    public func retryCccdQrExtraction(entryIdUuid: String) async -> MiniBiApiResult<CccdReviewItem> {
        let encoded = entryIdUuid.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? entryIdUuid
        var response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/entries/\(encoded)/cccd-review/retry-qr",
            jsonBody: [:]
        )
        if response.statusCode == 404 {
            response = await httpClient.request(
                method: "POST",
                path: "/api/direct-entry/cccd-review/\(encoded)/retry-qr",
                jsonBody: [:]
            )
        }
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Không thể trích xuất lại mã QR CCCD.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }

        let root = response.jsonObject ?? [:]
        let obj = (root["item"] as? [String: Any])
            ?? (root["entry"] as? [String: Any])
            ?? (root["data"] as? [String: Any])
            ?? root
        return .success(Self.parseCccdReviewItem(obj, fallbackIndex: 0), statusCode: response.statusCode)
    }

    // MARK: - 2. Direct Entry ("Cấp mới") Options, Duplicate Check, Batch Submit & Document Upload

    public static func parseAssigneeOptions(_ root: [String: Any]) -> DirectEntryAssigneeOptions {
        let dataObj = (root["catalog"] as? [String: Any])
            ?? (root["data"] as? [String: Any])
            ?? root

        var catalogProjects: [DirectEntryCatalogProject] = []
        if let projObjs = dataObj["projects"] as? [[String: Any]] {
            for p in projObjs {
                if p.keys.contains("is_active") && !p.optBool("is_active", defaultValue: true) { continue }
                let pid = p.optString("project_id", "id", "code")
                let name = p.optString("display_name", "name", "project_display", defaultValue: pid)
                if !pid.isEmpty && !name.isEmpty {
                    catalogProjects.append(DirectEntryCatalogProject(projectId: pid, displayName: name))
                }
            }
        }
        catalogProjects.sort { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }

        var catalogRecruiters: [DirectEntryCatalogRecruiter] = []
        if let recObjs = dataObj["recruiters"] as? [[String: Any]] {
            for r in recObjs {
                if r.keys.contains("is_active") && !r.optBool("is_active", defaultValue: true) { continue }
                let rid = r.optString("recruiter_id", "id", "code")
                let name = r.optString("display_name", "name", "recruiter_display", defaultValue: rid)
                let pCode = r.optString("personnel_code", "employee_code", "code")
                let pType = r.optString("provider_type", defaultValue: "hrp").lowercased() == "vendor" ? "vendor" : "hrp"
                let vendorId = r.optNullableString("vendor_id")
                let teamId = r.optNullableString("team_id")
                let teamDisplay = r.optNullableString("team_display_name", "team_name")
                if !rid.isEmpty && !name.isEmpty {
                    catalogRecruiters.append(
                        DirectEntryCatalogRecruiter(
                            recruiterId: rid,
                            displayName: name,
                            personnelCode: pCode,
                            providerType: pType,
                            vendorId: vendorId,
                            teamId: teamId,
                            teamDisplayName: teamDisplay
                        )
                    )
                }
            }
        }
        catalogRecruiters.sort { $0.label.localizedCaseInsensitiveCompare($1.label) == .orderedAscending }

        let rawCollaborators = dataObj["collaborators"]
        let supportsCollaborators = rawCollaborators != nil && !(rawCollaborators is NSNull)
        var catalogCollaborators: [DirectEntryCatalogCollaborator] = []
        if let collabObjs = rawCollaborators as? [[String: Any]] {
            var seenIds = Set<String>()
            for c in collabObjs {
                let cid = c.optString("collaborator_id", "id", "code").trimmingCharacters(in: .whitespacesAndNewlines)
                guard DirectEntryCatalogCollaborator.isValidId(cid), !seenIds.contains(cid) else { continue }
                seenIds.insert(cid)
                let name = c.optString("display_name", "name", defaultValue: cid).trimmingCharacters(in: .whitespacesAndNewlines)
                let isActive = c.optBool("active", "is_active", defaultValue: true)
                catalogCollaborators.append(
                    DirectEntryCatalogCollaborator(
                        collaboratorId: cid,
                        displayName: name.isEmpty ? cid : name,
                        active: isActive
                    )
                )
            }
        }
        catalogCollaborators.sort { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }

        var catalogBanks: [DirectEntryCatalogBank] = []
        if let bankObjs = dataObj["banks"] as? [[String: Any]] {
            for b in bankObjs {
                let bid = b.optString("bank_id", "id", "code")
                let name = b.optString("display_name", "name", "bank_name", defaultValue: bid)
                if !bid.isEmpty && !name.isEmpty {
                    catalogBanks.append(DirectEntryCatalogBank(bankId: bid, displayName: name))
                }
            }
        }
        catalogBanks.sort { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }

        var catalogLaborTypes: [DirectEntryCatalogLaborType] = []
        if let ltObjs = dataObj["labor_types"] as? [[String: Any]] {
            for lt in ltObjs {
                if lt.keys.contains("is_active") && !lt.optBool("is_active", defaultValue: true) { continue }
                let key = lt.optString("labor_type_key", "key", "code")
                let name = lt.optString("display_name", "name", "label", defaultValue: key)
                let order = lt.optInt("sort_order", defaultValue: 100)
                if !key.isEmpty && !name.isEmpty {
                    catalogLaborTypes.append(DirectEntryCatalogLaborType(laborTypeKey: key, displayName: name, sortOrder: order))
                }
            }
        }
        catalogLaborTypes.sort { $0.sortOrder < $1.sortOrder }
        if catalogLaborTypes.isEmpty {
            catalogLaborTypes = DirectEntryAssigneeOptions.fallbackLaborTypes
        }

        var projects = catalogProjects.map(\.displayName)
        if projects.isEmpty {
            projects = dataObj.optStringArray("projects", "du_an")
        }

        var recruiters = catalogRecruiters.map(\.label)
        if recruiters.isEmpty {
            recruiters = dataObj.optStringArray("recruiters", "nguoi_tuyen")
        }

        var banks = catalogBanks.map(\.displayName)
        if banks.isEmpty {
            banks = dataObj.optStringArray("banks", "ngan_hang")
        }

        var managers = dataObj.optStringArray("managers", "quan_ly")
        if managers.isEmpty, let mgrObjs = dataObj["managers"] as? [[String: Any]] {
            managers = mgrObjs.compactMap { m in
                let label = m.optString("display_name", "name", "manager_display", "manager_id")
                return label.isEmpty ? nil : label
            }
        }

        return DirectEntryAssigneeOptions(
            projects: projects,
            managers: managers,
            recruiters: recruiters,
            banks: banks,
            catalogProjects: catalogProjects,
            catalogRecruiters: catalogRecruiters,
            catalogCollaborators: catalogCollaborators,
            supportsCollaborators: supportsCollaborators,
            catalogBanks: catalogBanks,
            catalogLaborTypes: catalogLaborTypes
        )
    }

    public func fetchAssigneeOptions() async -> MiniBiApiResult<DirectEntryAssigneeOptions> {
        let effectiveDate = LeaveContract.todayVietnamIsoDate()
        let response = await httpClient.request(
            method: "GET",
            path: "/api/direct-entry/catalog",
            queryItems: [URLQueryItem(name: "effective_date", value: effectiveDate)]
        )
        if response.isSuccess, let root = response.jsonObject {
            let options = Self.parseAssigneeOptions(root)
            self.lastLoadedCatalog = options
            return .success(options, statusCode: response.statusCode)
        }
        return .failure(
            message: response.errorMessage ?? "Không tải được danh mục cấp mới.",
            httpStatus: response.statusCode,
            errorCode: response.errorCode
        )
    }

    public func setLoadedCatalog(_ catalog: DirectEntryAssigneeOptions) {
        self.lastLoadedCatalog = catalog
    }

    public func clearCatalogCache() {
        self.lastLoadedCatalog = DirectEntryAssigneeOptions()
    }

    public func listOwnSubmissions(
        pageSize: Int = 20,
        cursor: String? = nil
    ) async -> MiniBiApiResult<OwnSubmissionsPage> {
        let clampedPageSize = min(max(pageSize, 1), 100)
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "page_size", value: String(clampedPageSize))
        ]
        if let cleanCursor = cursor?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanCursor.isEmpty {
            queryItems.append(URLQueryItem(name: "cursor", value: cleanCursor))
        }
        let response = await httpClient.request(
            method: "GET",
            path: "/api/direct-entry/submissions",
            queryItems: queryItems
        )
        if response.statusCode == 403 || response.statusCode == 404 {
            return .success(OwnSubmissionsPage(items: [], nextCursor: nil, hasMore: false), statusCode: response.statusCode)
        }
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Không tải được lịch sử lô cấp mới.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }

        let root = response.jsonObject ?? [:]
        let dataObj = (root["data"] as? [String: Any]) ?? root
        let rawList = dataObj.optObjectArray("items")
            .ifEmpty(dataObj.optObjectArray("submissions"))
            .ifEmpty(dataObj.optObjectArray("batches"))

        let items = rawList.enumerated().map { idx, obj in
            let subUuid = obj.optString("submission_id", "batch_id", "id")
            let stableHash = abs(subUuid.hashValue)
            return DirectEntryBatchHistoryItem(
                batchId: obj.optInt64("submission_id", "batch_id", "id") ?? Int64(stableHash > 0 ? stableHash : idx + 1),
                submissionIdUuid: subUuid,
                status: obj.optString("state", "status", defaultValue: "SUBMITTED"),
                totalRows: obj.optInt("entry_count", "total_rows", "total"),
                approvedRows: obj.optInt("submitted_count", "approved_rows", "approved_count"),
                pendingRows: obj.optInt("draft_count", "pending_rows", "pending_count"),
                createdAt: obj.optString("submitted_at", "created_at", "updated_at")
            )
        }
        let rawNextCursor = dataObj.optString("next_cursor")
            .ifEmpty(root.optString("next_cursor"))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let nextCursor: String? = rawNextCursor.isEmpty ? nil : rawNextCursor
        let hasMore = (dataObj["has_more"] as? Bool)
            ?? (root["has_more"] as? Bool)
            ?? (nextCursor != nil)
        return .success(
            OwnSubmissionsPage(items: items, nextCursor: nextCursor, hasMore: hasMore),
            statusCode: response.statusCode
        )
    }

    public func fetchBatchHistory() async -> MiniBiApiResult<[DirectEntryBatchHistoryItem]> {
        let res = await listOwnSubmissions(pageSize: 20, cursor: nil)
        switch res {
        case .success(let page, let code):
            return .success(page.items, statusCode: code)
        case .failure(let msg, let code, let errCode, let rawBody):
            return .failure(message: msg, httpStatus: code, errorCode: errCode, rawBody: rawBody)
        }
    }

    public func checkDuplicates(drafts: [NewWorkerEntryDraft]) async -> MiniBiApiResult<[DirectEntryDuplicateCandidate]> {
        let cccds = drafts.map { $0.soCccd.filter(\.isNumber) }.filter { $0.count == 12 }
        guard !cccds.isEmpty else {
            return .success([])
        }

        let body: [String: Any] = ["cccds": cccds]
        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/check-duplicates",
            jsonBody: body
        )
        guard response.isSuccess else {
            return .success([])
        }

        let root = response.jsonObject ?? [:]
        let dataObj = (root["data"] as? [String: Any]) ?? root
        let rawList = dataObj.optObjectArray("duplicates")
            .ifEmpty(dataObj.optObjectArray("conflicts"))
            .ifEmpty(dataObj.optObjectArray("items"))

        let items = rawList.enumerated().map { idx, obj in
            DirectEntryDuplicateCandidate(
                id: "dup_\(idx)",
                cccd: obj.optString("cccd", "so_cccd", "national_id"),
                hoTen: obj.optString("ho_ten", "display_name", "full_name"),
                duAn: obj.optString("du_an", "project_name", "project"),
                maNld: obj.optString("ma_nld", "employee_code"),
                trangThai: obj.optString("trang_thai", "status")
            )
        }
        return .success(items, statusCode: response.statusCode)
    }

    public func buildFullProfileEntryPayload(_ d: NewWorkerEntryDraft) -> [String: Any] {
        let catalog = self.lastLoadedCatalog

        let resolvedProjectId: String = {
            let explicit = d.projectId.trimmingCharacters(in: .whitespacesAndNewlines)
            if !explicit.isEmpty { return explicit }
            let disp = d.duAn.trimmingCharacters(in: .whitespacesAndNewlines)
            if let matched = catalog.catalogProjects.first(where: { $0.displayName.caseInsensitiveCompare(disp) == .orderedSame || $0.projectId == disp }) {
                return matched.projectId
            }
            return disp
        }()

        let sourceMode = d.effectiveSourceMode
        let providerType = sourceMode.apiProviderType

        let resolvedRecruiterId: String = {
            let explicit = d.recruiterId.trimmingCharacters(in: .whitespacesAndNewlines)
            if !explicit.isEmpty { return explicit }
            let disp = d.nguoiTuyen.trimmingCharacters(in: .whitespacesAndNewlines)
            if let matchedByProvider = catalog.catalogRecruiters.first(where: {
                $0.providerType.lowercased() == providerType && (
                    $0.label.caseInsensitiveCompare(disp) == .orderedSame ||
                    $0.displayName.caseInsensitiveCompare(disp) == .orderedSame ||
                    $0.recruiterId == disp
                )
            }) {
                return matchedByProvider.recruiterId
            }
            if let matched = catalog.catalogRecruiters.first(where: {
                $0.label.caseInsensitiveCompare(disp) == .orderedSame ||
                $0.displayName.caseInsensitiveCompare(disp) == .orderedSame ||
                $0.recruiterId == disp
            }) {
                return matched.recruiterId
            }
            return disp
        }()

        let resolvedLaborType: String = {
            let explicit = d.laborTypeKey.trimmingCharacters(in: .whitespacesAndNewlines)
            let disp = d.nganhNghe.trimmingCharacters(in: .whitespacesAndNewlines)
            if !explicit.isEmpty, let matchedByKey = catalog.catalogLaborTypes.first(where: {
                $0.laborTypeKey.caseInsensitiveCompare(explicit) == .orderedSame
            }) {
                return matchedByKey.laborTypeKey
            }
            if !explicit.isEmpty && explicit != "SEASONAL" {
                return explicit
            }
            if !disp.isEmpty, let matchedByDisplay = catalog.catalogLaborTypes.first(where: {
                $0.displayName.caseInsensitiveCompare(disp) == .orderedSame
            }) {
                return matchedByDisplay.laborTypeKey
            }
            if disp.lowercased().contains("chính thức") {
                if let official = catalog.catalogLaborTypes.first(where: {
                    $0.displayName.lowercased().contains("chính thức") ||
                    $0.laborTypeKey.lowercased().contains("official") ||
                    $0.laborTypeKey.lowercased().contains("chinh_thuc")
                }) {
                    return official.laborTypeKey
                }
                return "OFFICIAL"
            }
            if let seasonal = catalog.catalogLaborTypes.first(where: {
                $0.displayName.lowercased().contains("thời vụ") ||
                $0.laborTypeKey.uppercased() == "TEMPORARY" ||
                $0.laborTypeKey.uppercased().contains("SEASONAL") ||
                $0.laborTypeKey.uppercased().contains("TEMP")
            }) ?? catalog.catalogLaborTypes.first {
                return seasonal.laborTypeKey
            }
            return !explicit.isEmpty ? explicit : "TEMPORARY"
        }()

        let firstWorkDateIso: String = {
            let iso = DirectEntryContract.uiDateToIsoDate(d.ngayVaoLam)
            return iso.isEmpty ? LeaveContract.todayVietnamIsoDate() : iso
        }()

        let statusUpper: String = {
            let st = d.trangThai.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if st.contains("chờ") || st.contains("unconfirmed") || st.contains("phỏng vấn") {
                return "UNCONFIRMED"
            }
            return "ON"
        }()

        func optionalTextField(_ value: String, maxLength: Int = 500) -> [String: Any] {
            let clean = String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxLength))
            return clean.isEmpty ? ["state": "omitted"] : ["state": "provided", "value": clean]
        }

        func optionalFreeDateField(_ value: String) -> [String: Any] {
            let clean = String(value.trimmingCharacters(in: .whitespacesAndNewlines).prefix(10))
            return clean.isEmpty ? ["state": "omitted"] : ["state": "provided", "value": clean]
        }

        let genderField: [String: Any] = {
            let g = d.gioiTinh.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if g == "nam" || g == "male" {
                return ["state": "provided", "value": "MALE"]
            }
            if g == "nữ" || g == "nu" || g == "female" {
                return ["state": "provided", "value": "FEMALE"]
            }
            return ["state": "omitted"]
        }()

        let cccdDigits = d.soCccd.filter(\.isNumber)
        let cleanDisplayName = String(
            d.hoTen.trimmingCharacters(in: .whitespacesAndNewlines).prefix(256)
        )

        let safePhoneField: [String: Any] = {
            let trimmed = d.sdt.trimmingCharacters(in: .whitespacesAndNewlines)
            if HrpMaskedPhone.isMasked(trimmed, phoneMaskedFlag: d.phoneMasked) || trimmed.contains("*") {
                return ["state": "omitted"]
            }
            return optionalTextField(trimmed, maxLength: 64)
        }()

        let nationalIdField: [String: Any] = {
            if d.isBorrowedId && cccdDigits.isEmpty {
                return ["state": "omitted"]
            }
            return [
                "state": "provided",
                "value": cccdDigits
            ]
        }()

        let workerObj: [String: Any] = [
            "gender": genderField,
            "date_of_birth": optionalFreeDateField(d.ngaySinh),
            "national_id": nationalIdField,
            "national_id_issued_at": optionalFreeDateField(d.ngayCap),
            "national_id_issued_place": ["state": "omitted"],
            "address": optionalTextField(d.queQuan, maxLength: 1024),
            "phone": safePhoneField
        ]

        let bankName = d.nganHang.trimmingCharacters(in: .whitespacesAndNewlines)
        let accNum = d.soTaiKhoan.replacingOccurrences(of: " ", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        let holderName = d.bankAccountHolder.trimmingCharacters(in: .whitespacesAndNewlines)

        let paymentValue: Any = {
            if bankName.isEmpty && accNum.isEmpty && holderName.isEmpty {
                return NSNull()
            }
            var dict: [String: Any] = ["state": "provided"]
            if !accNum.isEmpty { dict["account_number"] = String(accNum.prefix(64)) }
            if !bankName.isEmpty { dict["bank_name"] = String(bankName.prefix(256)) }
            if !holderName.isEmpty { dict["account_holder_name"] = String(holderName.prefix(256)) }
            return dict
        }()

        var rowObj: [String: Any] = [
            "project_id": resolvedProjectId,
            "first_work_date": firstWorkDateIso,
            "provider_type": providerType,
            "recruiter_id": resolvedRecruiterId,
            "labor_type": resolvedLaborType,
            "display_name": cleanDisplayName,
            "worker": workerObj,
            "general_note": optionalTextField(d.ghiChu, maxLength: 4000),
            "payment": paymentValue,
            "employment": [
                "initial_status": statusUpper
            ]
        ]

        // Only include `collaborator_id` when source is `.ctv`; NEVER send `NSNull()` on create.
        if sourceMode == .ctv {
            let cleanCollabId = d.collaboratorId.trimmingCharacters(in: .whitespacesAndNewlines)
            if DirectEntryCatalogCollaborator.isValidId(cleanCollabId) {
                rowObj["collaborator_id"] = cleanCollabId
            }
        }

        // PR #132 Borrowed CCCD fields: emit all 3 ONLY when `isBorrowedId == true`; omit when `false`.
        if d.isBorrowedId {
            let normalizedHolderName = DirectEntryContract.normalizeBorrowedHolderName(d.borrowedHolderFullName)
                ?? d.borrowedHolderFullName.trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanedBorrowedCccd = DirectEntryContract.normalizeCccd12(d.borrowedHolderCccd)
                ?? d.borrowedHolderCccd.filter(\.isNumber)
            rowObj["is_borrowed_id"] = true
            rowObj["borrowed_holder_full_name"] = normalizedHolderName
            rowObj["borrowed_holder_cccd"] = cleanedBorrowedCccd
        }

        return rowObj
    }

    public func submitBatch(
        drafts: [NewWorkerEntryDraft],
        confirmDuplicates: Bool = false
    ) async -> MiniBiApiResult<DirectEntryBatchSubmitOutcome> {
        if self.lastLoadedCatalog.catalogProjects.isEmpty && self.lastLoadedCatalog.catalogLaborTypes.isEmpty {
            _ = await fetchAssigneeOptions()
        }

        let batchHasCollaborator = drafts.contains {
            $0.effectiveSourceMode == .ctv || !$0.collaboratorId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }

        if batchHasCollaborator {
            for draft in drafts where draft.effectiveSourceMode == .ctv {
                let cleanCollab = draft.collaboratorId.trimmingCharacters(in: .whitespacesAndNewlines)
                guard DirectEntryCatalogCollaborator.isValidId(cleanCollab) else {
                    return .failure(
                        message: "Vui lòng chọn Cộng tác viên (CTV) đang hoạt động.",
                        httpStatus: 400,
                        errorCode: "COLLABORATOR_REQUIRED"
                    )
                }
                if let matched = lastLoadedCatalog.catalogCollaborators.first(where: { $0.collaboratorId == cleanCollab }),
                   !matched.active {
                    return .failure(
                        message: "Cộng tác viên \"\(matched.displayName)\" đã ngừng hoạt động. Vui lòng chọn Cộng tác viên đang hoạt động.",
                        httpStatus: 400,
                        errorCode: "COLLABORATOR_INACTIVE"
                    )
                }
            }
        }

        let fullProfileRows = drafts.map { buildFullProfileEntryPayload($0) }
        let fullProfileBody: [String: Any] = [
            "contract_version": "worker-profile/1.2",
            "rows": fullProfileRows
        ]
        let batchIdempotencyKey = UUID().uuidString.lowercased()

        var response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/batches/full-profile",
            jsonBody: fullProfileBody,
            additionalHeaders: ["Idempotency-Key": batchIdempotencyKey]
        )

        if batchHasCollaborator {
            let errUpper = (response.errorCode ?? "").uppercased()
            let isUnsupported404 = response.statusCode == 404
            let isUnsupportedBatchInvalid = response.statusCode == 400
                && errUpper == "BATCH_INVALID"
                && !self.lastLoadedCatalog.supportsCollaborators
            if isUnsupported404 || isUnsupportedBatchInvalid {
                return .failure(
                    message: "Máy chủ hiện tại chưa hỗ trợ ghi nhận nguồn Cộng tác viên (CTV). Hồ sơ và lựa chọn đã nhập vẫn được giữ nguyên.",
                    httpStatus: response.statusCode,
                    errorCode: response.errorCode ?? "COLLABORATOR_UNSUPPORTED"
                )
            }
        } else if response.statusCode == 404 {
            // Fallback to `/api/direct-entry/batches` only when batch has NO collaborator rows
            let legacyRows: [[String: Any]] = drafts.map { d in
                [
                    "row_id": d.rowId,
                    "ho_ten": d.hoTen.trimmingCharacters(in: .whitespacesAndNewlines),
                    "so_cccd": d.soCccd.trimmingCharacters(in: .whitespacesAndNewlines),
                    "du_an": d.duAn.trimmingCharacters(in: .whitespacesAndNewlines),
                    "trang_thai": d.trangThai.trimmingCharacters(in: .whitespacesAndNewlines)
                ]
            }
            response = await httpClient.request(
                method: "POST",
                path: "/api/direct-entry/batches",
                jsonBody: [
                    "rows": legacyRows,
                    "entries": legacyRows,
                    "confirm_duplicates": confirmDuplicates
                ],
                additionalHeaders: ["Idempotency-Key": batchIdempotencyKey]
            )
        }

        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Lưu lô cấp mới thất bại.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }

        let root = response.jsonObject ?? [:]
        let dataObj = (root["submission"] as? [String: Any])
            ?? (root["data"] as? [String: Any])
            ?? root
        let submissionIdUuid = dataObj.optString("submission_id", "batch_id", "id")
            .ifEmpty(root.optString("submission_id", "batch_id", "id"))
        let batchId = dataObj.optInt64("submission_id", "batch_id", "id")
            ?? root.optInt64("submission_id", "batch_id", "id")
            ?? 0
        let submissionVersion = max(1, dataObj.optInt("version", "submission_version", defaultValue: root.optInt("version", defaultValue: 1)))

        var entryIdByRowId: [String: Int64] = [:]
        var entryIdUuidByRowId: [String: String] = [:]

        // Parse `entry_ids: ["<uuid>", ...]` returned by `/api/direct-entry/batches/full-profile`
        let entryIdStringArray: [String] = {
            if let arr = dataObj["entry_ids"] as? [String], !arr.isEmpty { return arr }
            if let arr = root["entry_ids"] as? [String], !arr.isEmpty { return arr }
            return []
        }()

        if !entryIdStringArray.isEmpty {
            for (idx, entryUuid) in entryIdStringArray.enumerated() where idx < drafts.count {
                let cleanUuid = entryUuid.trimmingCharacters(in: .whitespacesAndNewlines)
                let rowId = drafts[idx].rowId
                if !cleanUuid.isEmpty && !rowId.isEmpty {
                    entryIdUuidByRowId[rowId] = cleanUuid
                    entryIdByRowId[rowId] = Int64(idx + 1)
                }
            }
        }

        let createdEntries = root.optObjectArray("entries")
            .ifEmpty(dataObj.optObjectArray("entries"))
            .ifEmpty(dataObj.optObjectArray("rows"))

        for (idx, entryObj) in createdEntries.enumerated() {
            let entryIdInt = entryObj.optInt64("entry_id", "id") ?? Int64(idx + 1)
            let entryUuid = entryObj.optString("entry_id", "id", defaultValue: String(entryIdInt))
            let rowId = entryObj.optString(
                "client_row_id",
                "row_id",
                defaultValue: idx < drafts.count ? drafts[idx].rowId : ""
            )
            if !rowId.isEmpty {
                entryIdByRowId[rowId] = entryIdInt
                entryIdUuidByRowId[rowId] = entryUuid
            }
        }

        // Transition submission from DRAFT -> SUBMITTED (mirrors `DirectEntryService.kt:transitionSubmissionToSubmitted`)
        if !submissionIdUuid.isEmpty {
            let encodedSub = submissionIdUuid.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? submissionIdUuid
            let transitionIdemKey = UUID().uuidString.lowercased()
            let transitionBody: [String: Any] = [
                "expected_version": submissionVersion,
                "target_state": "SUBMITTED",
                "idempotency_key": transitionIdemKey
            ]

            let transitionRes = await httpClient.request(
                method: "POST",
                path: "/api/direct-entry/submissions/\(encodedSub)/transition",
                jsonBody: transitionBody,
                additionalHeaders: ["Idempotency-Key": transitionIdemKey]
            )
            if !transitionRes.isSuccess && transitionRes.statusCode != 404 {
                return .failure(
                    message: transitionRes.errorMessage ?? "Chuyển trạng thái gửi duyệt lô cấp mới thất bại.",
                    httpStatus: transitionRes.statusCode,
                    errorCode: transitionRes.errorCode
                )
            }
        }

        let createdTotal = max(drafts.count, max(entryIdStringArray.count, createdEntries.count))
        let outcome = DirectEntryBatchSubmitOutcome(
            batchId: batchId,
            submissionIdUuid: submissionIdUuid,
            createdCount: createdTotal,
            entryIdByRowId: entryIdByRowId,
            entryIdUuidByRowId: entryIdUuidByRowId
        )
        return .success(outcome, statusCode: response.statusCode)
    }

    public func uploadEntryDocumentAttachments(
        entryId: Int64,
        docType: String,
        attachments: [LocalAttachmentItem]
    ) async -> MiniBiApiResult<String> {
        await uploadEntryDocumentAttachments(
            entryIdUuid: String(entryId),
            docType: docType,
            attachments: attachments
        )
    }

    public func uploadEntryDocumentAttachments(
        entryIdUuid: String,
        docType: String,
        attachments: [LocalAttachmentItem],
        initialEntryVersion: Int? = nil,
        reason: String? = nil,
        idempotencyKeyPrefix: String? = nil
    ) async -> MiniBiApiResult<String> {
        let outcome = await uploadEntryDocumentAttachmentsWithVersion(
            entryIdUuid: entryIdUuid,
            docType: docType,
            attachments: attachments,
            initialEntryVersion: initialEntryVersion,
            reason: reason,
            idempotencyKeyPrefix: idempotencyKeyPrefix
        )
        return outcome.result
    }

    public func uploadEntryDocumentAttachmentsWithVersion(
        entryIdUuid: String,
        docType: String,
        attachments: [LocalAttachmentItem],
        initialEntryVersion: Int? = nil,
        reason: String? = nil,
        idempotencyKeyPrefix: String? = nil
    ) async -> (result: MiniBiApiResult<String>, nextEntryVersion: Int) {
        let fallbackVersion = max(1, initialEntryVersion ?? 1)
        guard !attachments.isEmpty else {
            return (.failure(message: "Không có tệp đính kèm để tải lên."), fallbackVersion)
        }

        let normalizedDocType = docType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if normalizedDocType == DirectEntryContract.docTypeBankQr {
            guard attachments.count == 1 else {
                return (
                    .failure(
                        message: "Ảnh mã QR nhận tiền chỉ cho phép tải lên 1 tệp ảnh JPG hoặc PNG.",
                        httpStatus: 400,
                        errorCode: "UNSUPPORTED_MEDIA_TYPE"
                    ),
                    fallbackVersion
                )
            }
            let rawAtt = attachments[0]
            if rawAtt.isPdf {
                return (
                    .failure(
                        message: "Ảnh mã QR nhận tiền chỉ hỗ trợ định dạng JPG hoặc PNG (không nhận PDF).",
                        httpStatus: 400,
                        errorCode: "UNSUPPORTED_MEDIA_TYPE"
                    ),
                    fallbackVersion
                )
            }
            if let err = DirectEntryContract.validateDocumentUpload(
                docType: normalizedDocType,
                mimeType: rawAtt.mimeType,
                sizeBytes: rawAtt.data.count,
                rawData: rawAtt.data
            ) {
                return (
                    .failure(message: err.message, httpStatus: 400, errorCode: err.errorCode),
                    fallbackVersion
                )
            }
        }

        let prepared: PreparedContractUploadPayload
        do {
            prepared = try PdfContractMerger.prepareContractUploadPayload(attachments: attachments)
        } catch {
            return (.failure(message: error.localizedDescription), fallbackVersion)
        }

        if let err = DirectEntryContract.validateDocumentUpload(
            docType: normalizedDocType,
            mimeType: prepared.mimeType,
            sizeBytes: prepared.data.count,
            rawData: prepared.data
        ) {
            return (
                .failure(message: err.message, httpStatus: 400, errorCode: err.errorCode),
                fallbackVersion
            )
        }

        let cleanEntryId = entryIdUuid.trimmingCharacters(in: .whitespacesAndNewlines)
        let encodedEntryId = cleanEntryId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanEntryId

        var expectedEntryVersion = fallbackVersion
        if initialEntryVersion == nil {
            let detailRes = await httpClient.request(
                method: "GET",
                path: "/api/direct-entry/entries/\(encodedEntryId)"
            )
            if detailRes.isSuccess, let dRoot = detailRes.jsonObject {
                let entryObj = (dRoot["entry"] as? [String: Any]) ?? (dRoot["data"] as? [String: Any]) ?? dRoot
                expectedEntryVersion = max(1, entryObj.optInt("version", "entry_version", defaultValue: 1))
            }
        }

        let cleanPrefix = idempotencyKeyPrefix?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let baseIdemKey = cleanPrefix.isEmpty
            ? UUID().uuidString.lowercased()
            : "\(cleanPrefix)-\(UUID().uuidString.lowercased())"
        let cleanReason = reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let reasonValue: Any = cleanReason.isEmpty ? NSNull() : cleanReason

        func reserveSlot(version: Int, idemSuffix: String) async -> BackendHttpResponse {
            let initBody: [String: Any] = [
                "document_type": docType,
                "expected_entry_version": version,
                "size_bytes": prepared.data.count,
                "mime_type": prepared.mimeType,
                "reason": reasonValue
            ]
            return await httpClient.request(
                method: "POST",
                path: "/api/direct-entry/entries/\(encodedEntryId)/documents",
                jsonBody: initBody,
                additionalHeaders: ["Idempotency-Key": "\(baseIdemKey):\(idemSuffix)"]
            )
        }

        // Step 1: Reserve R2 presigned upload slot (`POST /api/direct-entry/entries/{entryId}/documents`)
        // Never blind-retry or auto-replace expected_entry_version on HTTP 409 version conflict.
        let initRes = await reserveSlot(version: expectedEntryVersion, idemSuffix: "reserve")

        if initRes.isSuccess, let root = initRes.jsonObject {
            let docObj = (root["document"] as? [String: Any]) ?? root
            let docId = root.optString("document_id", "doc_id", "id")
                .ifEmpty(docObj.optString("document_id", "doc_id", "id"))
            let reservedEntryVersion = max(
                expectedEntryVersion,
                root.optInt("entry_version", defaultValue: docObj.optInt("entry_version", defaultValue: expectedEntryVersion))
            )
            let uploadObj = (root["upload"] as? [String: Any]) ?? (docObj["upload"] as? [String: Any])
            let uploadUrl = uploadObj?.optString("url", "upload_url") ?? ""

            if !docId.isEmpty && !uploadUrl.isEmpty {
                var extraHeaders: [String: String] = [:]
                if let headersDict = uploadObj?["headers"] as? [String: Any] {
                    for (k, v) in headersDict {
                        if let s = v as? String { extraHeaders[k] = s }
                    }
                }
                let putRes = await httpClient.putPresignedUrl(
                    uploadUrl: uploadUrl,
                    fileData: prepared.data,
                    contentType: prepared.mimeType,
                    additionalHeaders: extraHeaders
                )
                guard putRes.isSuccess else {
                    return (
                        .failure(
                            message: putRes.errorMessage ?? "Tải tệp lên kho lưu trữ thất bại.",
                            httpStatus: putRes.statusCode,
                            errorCode: putRes.errorCode
                        ),
                        reservedEntryVersion
                    )
                }

                let encodedDocId = docId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? docId
                let finalizeRes = await httpClient.request(
                    method: "POST",
                    path: "/api/direct-entry/entries/\(encodedEntryId)/documents/\(encodedDocId)/finalize",
                    jsonBody: [
                        "expected_entry_version": reservedEntryVersion
                    ],
                    additionalHeaders: ["Idempotency-Key": "\(baseIdemKey):finalize"]
                )
                guard finalizeRes.isSuccess else {
                    return (
                        .failure(
                            message: finalizeRes.errorMessage ?? "Xác nhận tệp đính kèm thất bại.",
                            httpStatus: finalizeRes.statusCode,
                            errorCode: finalizeRes.errorCode
                        ),
                        reservedEntryVersion
                    )
                }
                httpClient.invalidateBinaryCache()
                let finalizedVersion = finalizeRes.jsonObject?.optInt("entry_version", defaultValue: reservedEntryVersion) ?? reservedEntryVersion
                return (.success(docId, statusCode: finalizeRes.statusCode), max(reservedEntryVersion, finalizedVersion))
            }

            let fileUrl = docObj.optString("file_url", "url", "document_id", "doc_id", defaultValue: prepared.fileName)
            return (.success(fileUrl, statusCode: initRes.statusCode), reservedEntryVersion)
        }

        guard initRes.statusCode == 404 || initRes.statusCode == 405 else {
            return (
                .failure(
                    message: initRes.errorMessage ?? "Tải tệp hồ sơ cấp mới thất bại.",
                    httpStatus: initRes.statusCode,
                    errorCode: initRes.errorCode
                ),
                expectedEntryVersion
            )
        }

        // Fallback to multipart upload for legacy/test servers
        let response = await httpClient.uploadMultipart(
            path: "/api/direct-entry/entries/\(encodedEntryId)/documents",
            fieldName: "file",
            fileName: prepared.fileName,
            mimeType: prepared.mimeType,
            fileData: prepared.data,
            extraFields: ["doc_type": docType, "document_type": docType]
        )
        guard response.isSuccess else {
            return (
                .failure(
                    message: response.errorMessage ?? initRes.errorMessage ?? "Tải tệp hồ sơ cấp mới thất bại.",
                    httpStatus: response.statusCode,
                    errorCode: response.errorCode ?? initRes.errorCode
                ),
                expectedEntryVersion
            )
        }

        let fileUrl = response.jsonObject?.optString("file_url", "url", defaultValue: prepared.fileName) ?? prepared.fileName
        return (.success(fileUrl, statusCode: response.statusCode), expectedEntryVersion)
    }

    // MARK: - Direct Edit Worker Profile (GET Detail, Patch Builder, Field Validation, Privileged Edit)

    // Accepts both `hrp-YYYY-XXXXXX` (Phase 4 canonical) and legacy `hrp-MMYY-XXXXXX`.
    private static let employeeCodeRegex = try! NSRegularExpression(pattern: #"^hrp-\d{4}-\d{6}$"#, options: [.caseInsensitive])
    private static let safeCatalogIdRegex = try! NSRegularExpression(pattern: #"^[A-Za-z0-9_.\-]{1,128}$"#)
    private static let laborTypeKeyRegex = try! NSRegularExpression(pattern: #"^[A-Za-z0-9_\-]{1,64}$"#)
    private static let paymentAccountDigitsRegex = try! NSRegularExpression(pattern: #"^[A-Za-z0-9]{1,64}$"#)

    private static func matchesRegex(_ regex: NSRegularExpression, _ text: String) -> Bool {
        let range = NSRange(location: 0, length: text.utf16.count)
        return regex.firstMatch(in: text, options: [], range: range) != nil
    }

    private static func isValidCccd9Or12(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.allSatisfy(\.isNumber) && (trimmed.count == 9 || trimmed.count == 12) else {
            return false
        }
        return trimmed != "000000000" && trimmed != "000000000000"
    }

    private static func isValidCccd12(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.allSatisfy(\.isNumber) && trimmed.count == 12 && trimmed != "000000000000"
    }

    private static func optNullableBool(_ dict: [String: Any], _ keys: String...) -> Bool? {
        for key in keys {
            guard let raw = dict[key], !(raw is NSNull) else { continue }
            if let b = raw as? Bool { return b }
            if let n = raw as? NSNumber { return n.boolValue }
            if let s = raw as? String {
                let lower = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if ["true", "1", "yes"].contains(lower) { return true }
                if ["false", "0", "no"].contains(lower) { return false }
            }
        }
        return nil
    }

    // MARK: - BREAKING #3 Masked Phone Protection Helpers

    /// Protects masked phone values on root profile edits (`PATCH /worker-profiles/{id}` and
    /// `POST /worker-profiles/{id}/privileged-edit`).
    /// - When the original phone was masked (`phone_masked == true` or contains `"*"`) and the user
    ///   left input blank or unchanged masked (`"*"`), returns `(false, nil)` so callers OMIT `"phone"`
    ///   from `patch` instead of wiping the real DB phone or sending `"*"`.
    /// - Never returns `shouldInclude == true` for any string containing `"*"`.
    public static func sanitizePhoneForRootPatch(
        input: String?,
        originalPhone: String?,
        originalPhoneMasked: Bool
    ) -> (shouldInclude: Bool, value: Any?) {
        let trimmedInput = input?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let isOriginalMasked = HrpMaskedPhone.isMasked(originalPhone, phoneMaskedFlag: originalPhoneMasked)
        if isOriginalMasked {
            if trimmedInput.isEmpty || trimmedInput.contains("*") {
                return (false, nil)
            }
            return (true, trimmedInput)
        }
        if trimmedInput.contains("*") {
            return (false, nil)
        }
        let trimmedOriginal = originalPhone?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmedInput.isEmpty {
            return trimmedOriginal.isEmpty ? (false, nil) : (true, NSNull())
        }
        if trimmedInput == trimmedOriginal {
            return (false, nil)
        }
        return (true, trimmedInput)
    }

    /// Protects masked phone values on tri-state `worker_details.phone` entry edits
    /// (`privileged-edit` and `change-requests`).
    /// - When the baseline phone was masked and the user left input blank or unchanged masked (`"*"`),
    ///   strictly keeps `["state": "omitted"]` with `changed == false` (NEVER sends `provided` with `"*"`
    ///   and NEVER sends `intentionally_blank`).
    public static func sanitizeTriStatePhoneForEntryEdit(
        input: String?,
        baselinePhone: String?,
        baselinePhoneMasked: Bool,
        baselineState: String? = nil
    ) -> (dict: [String: Any], changed: Bool) {
        let trimmedInput = input?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let isBaseMasked = HrpMaskedPhone.isMasked(baselinePhone, phoneMaskedFlag: baselinePhoneMasked)
        if isBaseMasked {
            if trimmedInput.isEmpty || trimmedInput.contains("*") {
                return (["state": "omitted"], false)
            }
            return (["state": "provided", "value": trimmedInput], true)
        }
        if trimmedInput.contains("*") {
            return (["state": "omitted"], false)
        }
        let baseVal = baselinePhone?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let effectiveBaseState = baselineState ?? (baseVal.isEmpty ? "omitted" : "provided")
        if trimmedInput.isEmpty {
            if effectiveBaseState == "provided" {
                return (["state": "intentionally_blank"], true)
            }
            return (["state": effectiveBaseState], false)
        }
        if effectiveBaseState == "provided" && trimmedInput == baseVal {
            return (["state": "provided", "value": trimmedInput], false)
        }
        return (["state": "provided", "value": trimmedInput], true)
    }

    public static func parseWorkerEntryDetail(_ root: [String: Any]) -> WorkerEntryDetail {
        let entryObj = (root["entry"] as? [String: Any])
            ?? (root["data"] as? [String: Any])
            ?? root

        let entryId = entryObj.optString("entry_id", "worker_entry_id", "id")
        let submissionId = entryObj.optString("submission_id")
        let version = max(1, entryObj.optInt("version", "entry_version", defaultValue: 1))
        let catalog = DirectEntryService.shared.lastLoadedCatalog
        let projectObj = entryObj["project"] as? [String: Any]
        let projectId = projectObj?.optString("project_id", "id") ?? entryObj.optString("project_id")
        let rawProjectDisplay = projectObj?.optString("display_name", "display", "name")
            ?? entryObj.optString("project_display", "project_name", "du_an")
        let projectDisplay: String = {
            if (rawProjectDisplay.isEmpty || rawProjectDisplay == projectId),
               let matchedProj = catalog.catalogProjects.first(where: { $0.projectId.caseInsensitiveCompare(projectId) == .orderedSame }) {
                return matchedProj.displayName
            }
            return rawProjectDisplay.isEmpty ? projectId : rawProjectDisplay
        }()
        let rawFirstWorkDate = entryObj.optString("first_work_date", "ngay_vao_lam")
        let firstWorkDate = (rawFirstWorkDate.count >= 10 && rawFirstWorkDate.contains("-"))
            ? String(rawFirstWorkDate.prefix(10))
            : rawFirstWorkDate
        let employeeCode = entryObj.optString("employee_code", "ma_nld")
        let recruiterObj = entryObj["recruiter"] as? [String: Any]
        let recruiterId = recruiterObj?.optString("recruiter_id", "id") ?? entryObj.optString("recruiter_id")
        let rawRecruiterDisplay = recruiterObj?.optString("display_name", "display", "name")
            ?? entryObj.optString("recruiter_display", "recruiter_name", "nguoi_tuyen")
        let recruiterDisplay: String = {
            if !rawRecruiterDisplay.isEmpty && !WorkerItem.isUuidLike(rawRecruiterDisplay) {
                return rawRecruiterDisplay
            }
            if !recruiterId.isEmpty,
               let matchedRec = catalog.catalogRecruiters.first(where: { $0.recruiterId.caseInsensitiveCompare(recruiterId) == .orderedSame }) {
                return matchedRec.displayName
            }
            return WorkerItem.isUuidLike(rawRecruiterDisplay) ? "" : rawRecruiterDisplay
        }()
        let teamId = entryObj.optNullableString("team_id")
        let providerType = entryObj.optString("provider_type").ifEmpty(
            recruiterObj?.optString("provider_type") ?? ""
        ).ifEmpty("hrp")
        let collaboratorObj = entryObj["collaborator"] as? [String: Any]
        let rawCollaboratorId = entryObj.optNullableString("collaborator_id", "collaboratorId")
            ?? collaboratorObj?.optNullableString("collaborator_id", "id")
        let collaboratorId: String? = {
            guard let cid = rawCollaboratorId?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !cid.isEmpty,
                  cid != "__system_vendor__" else {
                return nil
            }
            return cid
        }()
        let rawCollaboratorDisplay = entryObj.optNullableString("collaborator_display_name", "collaboratorDisplayName", "collaborator_name")
            ?? collaboratorObj?.optNullableString("display_name", "name")
        let collaboratorDisplayName: String? = {
            if let disp = rawCollaboratorDisplay?.trimmingCharacters(in: .whitespacesAndNewlines), !disp.isEmpty {
                return disp
            }
            if let collaboratorId,
               let matched = catalog.catalogCollaborators.first(where: { $0.collaboratorId == collaboratorId }) {
                return matched.displayName
            }
            return nil
        }()
        let laborType = entryObj.optString("labor_type", defaultValue: "thoi_vu")
        let rawLaborTypeDisplay = entryObj.optString("labor_type_display", defaultValue: laborType)
        let laborTypeDisplay: String = {
            if let matchedLt = catalog.catalogLaborTypes.first(where: { $0.laborTypeKey.caseInsensitiveCompare(laborType) == .orderedSame }) {
                return matchedLt.displayName
            }
            let lower = rawLaborTypeDisplay.lowercased()
            if lower == "thoi_vu" || lower == "temporary" { return "Thời vụ" }
            if lower == "chinh_thuc" || lower == "official" || lower == "permanent" { return "Chính thức" }
            return rawLaborTypeDisplay
        }()
        let allowedObj = entryObj["allowed_actions"] as? [String: Any]
        let canDirectEdit = allowedObj?.optBool("direct_edit", "privileged_edit", defaultValue: false)
            ?? entryObj.optBool("can_direct_edit", defaultValue: false)
        let canAdminDeleteEpisode = entryObj.optBool(
            "can_admin_delete_episode",
            defaultValue: root.optBool(
                "can_admin_delete_episode",
                defaultValue: allowedObj?.optBool("can_admin_delete_episode", "admin_delete_episode", "admin_delete", defaultValue: false) ?? false
            )
        )

        let wdObj = (entryObj["worker_details"] as? [String: Any])
            ?? (entryObj["worker"] as? [String: Any])
            ?? (entryObj["pii"] as? [String: Any])
            ?? [:]
        let displayName = wdObj.optString("display_name")
            .ifEmpty(entryObj.optString("display_name", "ho_ten", "full_name"))

        func extractTriState(_ dict: [String: Any], _ key: String, fallbackKey: String? = nil) -> (state: String, value: String?) {
            let raw = dict[key] ?? (fallbackKey.flatMap { dict[$0] })
            guard let raw, !(raw is NSNull) else {
                return ("omitted", nil)
            }
            if let sub = raw as? [String: Any] {
                let st = sub.optString("state", defaultValue: "omitted")
                let val = sub.optNullableString("value")
                if st == "provided" {
                    return ("provided", val)
                }
                if st != "intentionally_blank" && st != "omitted", let val, !val.isEmpty {
                    return ("provided", val)
                }
                if sub["state"] == nil, let val, !val.isEmpty {
                    return ("provided", val)
                }
                return (st, nil)
            }
            if let s = raw as? String {
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? ("omitted", nil) : ("provided", trimmed)
            }
            return ("omitted", nil)
        }

        var wdStates: [String: String] = [:]
        let genderPair = extractTriState(wdObj, "gender")
        wdStates["gender"] = genderPair.state
        let dobPair = extractTriState(wdObj, "date_of_birth")
        wdStates["date_of_birth"] = dobPair.state
        let nidPair = extractTriState(wdObj, "national_id")
        wdStates["national_id"] = nidPair.state
        let issuedAtPair = extractTriState(wdObj, "national_id_issued_at", fallbackKey: "national_id_issued_date")
        wdStates["national_id_issued_at"] = issuedAtPair.state
        let issuedPlacePair = extractTriState(wdObj, "national_id_issued_place")
        wdStates["national_id_issued_place"] = issuedPlacePair.state
        let addressPair = extractTriState(wdObj, "address")
        wdStates["address"] = addressPair.state
        let phonePair = extractTriState(wdObj, "phone", fallbackKey: "phone_number")
        wdStates["phone"] = phonePair.state

        let notePair = extractTriState(entryObj, "general_note")
        let generalNote = notePair.value ?? entryObj.optNullableString("general_note", "note")

        let paymentObj = (entryObj["payment"] as? [String: Any])
            ?? (wdObj["payment"] as? [String: Any])
        let paymentState = paymentObj?.optString("state", defaultValue: "empty") ?? "empty"
        let bankId = paymentObj?.optNullableString("bank_id")
        let rawBankName = paymentObj?.optNullableString("bank_name")
        let bankDisplay = paymentObj?.optNullableString("bank_display", "bank_name", "bank_id")
        let accountNumber = paymentObj?.optNullableString("account_number")
        let accountHolderName = paymentObj?.optNullableString("account_holder_name")

        let empObj = entryObj["employment_status"] as? [String: Any]
        let employmentObj = entryObj["employment"] as? [String: Any]
        let statusObj = entryObj["status"] as? [String: Any]
        let employmentStatus = (
            empObj?.optString("status")
            ?? employmentObj?.optString("status", "employment_status")
            ?? statusObj?.optString("status", "code")
            ?? entryObj.optString("employment_status", defaultValue: "ON")
        ).uppercased()
        let rawLeaveDate = empObj?.optNullableString("leave_date")
            ?? employmentObj?.optNullableString("leave_date")
            ?? statusObj?.optNullableString("leave_date")
            ?? entryObj.optNullableString("leave_date", "employment_leave_date")
        let employmentLeaveDate: String? = {
            guard let raw = rawLeaveDate?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
                return nil
            }
            if let normalized = DirectEntryContract.normalizeIsoDate(raw) {
                return normalized
            }
            return (raw.count >= 10 && raw.contains("-")) ? String(raw.prefix(10)) : raw
        }()
        let rawEffectiveDate = (empObj?.optString("effective_date") ?? "")
            .ifEmpty(employmentObj?.optString("effective_date") ?? "")
            .ifEmpty(statusObj?.optString("effective_date") ?? "")
            .ifEmpty(employmentLeaveDate ?? "")
            .ifEmpty(entryObj.optString("employment_effective_date", defaultValue: firstWorkDate))
            .ifEmpty(firstWorkDate)
        let employmentEffectiveDate = (rawEffectiveDate.count >= 10 && rawEffectiveDate.contains("-"))
            ? String(rawEffectiveDate.prefix(10))
            : rawEffectiveDate
        let employmentStatusVersion = max(1, empObj?.optInt("version", defaultValue: 1) ?? 1)
        let employmentLeaveReason = empObj?.optNullableString("leave_reason", "leave_reason_text")
            ?? employmentObj?.optNullableString("leave_reason", "leave_reason_text")
            ?? statusObj?.optNullableString("leave_reason", "leave_reason_text")
            ?? entryObj.optNullableString("employment_leave_reason", "leave_reason", "leave_reason_text")

        let portraitWrapper = entryObj["worker_portrait"] as? [String: Any]
        let currentPortraitObj = (portraitWrapper?["current"] as? [String: Any]) ?? portraitWrapper
        let portraitDocId = currentPortraitObj?.optString("document_id", "doc_id", "id") ?? ""
        let portraitVer = max(1, currentPortraitObj?.optInt("file_version", "version", defaultValue: 1) ?? 1)
        let portraitUpStatus = (currentPortraitObj?.optString("upload_status", "status", defaultValue: "READY") ?? "READY").uppercased()
        let isPortraitReady = !portraitDocId.isEmpty && (portraitUpStatus == "READY" || portraitUpStatus == "UPLOADED")
        let computedPortraitPreviewPath: String? = (!entryId.isEmpty && isPortraitReady)
            ? "/api/direct-entry/entries/\(entryId)/documents/\(portraitDocId)/preview"
            : nil
        let computedPortraitDownloadPath: String? = nil

        var docs: [WorkerDocumentSummary] = []
        var fileVers: [String: Int] = [:]
        for d in entryObj.optObjectArray("documents") {
            let dType = d.optString("document_type", "doc_type", "type").uppercased()
            guard !dType.isEmpty else { continue }
            let docId = d.optString("document_id", "doc_id", "id")
            let fVer = max(1, d.optInt("file_version", "version", defaultValue: 1))
            fileVers[dType] = fVer
            let upStatus = d.optString("upload_status", "status", defaultValue: "READY").uppercased()
            let isReady = upStatus == "READY" || upStatus == "UPLOADED"
            let mime = d.optString("mime_type").lowercased()
            let computedPreviewPath: String? = {
                guard !entryId.isEmpty && !docId.isEmpty && isReady else { return nil }
                if dType == "WORKER_PORTRAIT" {
                    return "/api/direct-entry/entries/\(entryId)/documents/\(docId)/preview"
                }
                if (dType == "CCCD_FRONT" || dType == "CCCD_BACK") && (mime.isEmpty || mime.hasPrefix("image/")) {
                    return "/api/direct-entry/entries/\(entryId)/documents/\(docId)/cccd-preview"
                }
                if dType == "BANK_QR" && (mime.isEmpty || mime.hasPrefix("image/")) {
                    return d.optNullableString("download_path", "download_url", "file_url")
                        ?? "/api/direct-entry/entries/\(entryId)/documents/\(docId)/download"
                }
                return nil
            }()
            let computedDownloadPath: String? = (!entryId.isEmpty && !docId.isEmpty && isReady && dType != "WORKER_PORTRAIT")
                ? "/api/direct-entry/entries/\(entryId)/documents/\(docId)/download"
                : nil

            let dlPath = d.optNullableString("download_path", "download_url", "file_url") ?? computedDownloadPath
            let pvPath = d.optNullableString("preview_path", "preview_url") ?? computedPreviewPath
            let hasFile = d.optBool("has_file", defaultValue: dlPath != nil || pvPath != nil || isReady)
            let docInheritedFrom = d.optNullableString("inherited_from_entry_id")
            docs.append(
                WorkerDocumentSummary(
                    documentType: dType,
                    uploadStatus: upStatus,
                    fileVersion: fVer,
                    downloadPath: dlPath,
                    previewPath: pvPath,
                    hasFile: hasFile,
                    inheritedFromEntryId: docInheritedFrom
                )
            )
        }

        let explicitPortraitPreview = entryObj.optNullableString("portrait_preview_path")
        let explicitPortraitDownload = entryObj.optNullableString("portrait_download_path")
        let portraitDoc = docs.first(where: { $0.documentType == "WORKER_PORTRAIT" })
        let portraitPreviewPath = explicitPortraitPreview
            ?? computedPortraitPreviewPath
            ?? portraitDoc?.previewPath
        let portraitDownloadPath = explicitPortraitDownload
            ?? computedPortraitDownloadPath
            ?? portraitDoc?.downloadPath
            ?? portraitPreviewPath

        if !docs.contains(where: { $0.documentType == "WORKER_PORTRAIT" && $0.hasFile }) &&
            (isPortraitReady || portraitPreviewPath != nil || portraitDownloadPath != nil) {
            docs.removeAll { $0.documentType == "WORKER_PORTRAIT" }
            docs.insert(
                WorkerDocumentSummary(
                    documentType: "WORKER_PORTRAIT",
                    uploadStatus: "READY",
                    fileVersion: portraitVer,
                    downloadPath: portraitDownloadPath,
                    previewPath: portraitPreviewPath,
                    hasFile: true
                ),
                at: 0
            )
            fileVers["WORKER_PORTRAIT"] = portraitVer
        }

        let resolvedPhone = phonePair.value ?? entryObj.optNullableString("phone", "phone_number")
        let phoneFieldObj = wdObj["phone"] as? [String: Any]
        let rawPhoneMaskedFlag = entryObj.optBool("phone_masked", "phoneMasked", defaultValue: false)
            || wdObj.optBool("phone_masked", "phoneMasked", defaultValue: false)
            || (phoneFieldObj?.optBool("phone_masked", "masked", defaultValue: false) ?? false)
        let phoneMasked = HrpMaskedPhone.isMasked(resolvedPhone, phoneMaskedFlag: rawPhoneMaskedFlag)

        let assignmentKind = entryObj.optNullableString("assignment_kind")
        let loanHomeEntryId = entryObj.optNullableString("loan_home_entry_id")
        let loanHomeProjectName = entryObj.optNullableString("loan_home_project_name")
        let countsForRecruitmentKpi = Self.optNullableBool(entryObj, "counts_for_recruitment_kpi")
        let activeLoanOutProjectName = entryObj.optNullableString("active_loan_out_project_name")
        let pendingLoanTargetEntryId = entryObj.optNullableString("pending_loan_target_entry_id")
        let pendingLoanTargetProjectName = entryObj.optNullableString("pending_loan_target_project_name")
        let isBorrowedId = entryObj.optBool("is_borrowed_id", defaultValue: false)
        let borrowedHolderFullName = entryObj.optNullableString("borrowed_holder_full_name")
        let borrowedHolderCccdMasked = entryObj.optNullableString("borrowed_holder_cccd_masked")
        let borrowedHolderCccd = entryObj.optNullableString("borrowed_holder_cccd")

        return WorkerEntryDetail(
            entryId: entryId,
            submissionId: submissionId,
            version: version,
            projectId: projectId,
            projectDisplay: projectDisplay,
            firstWorkDate: firstWorkDate,
            employeeCode: employeeCode,
            recruiterId: recruiterId,
            recruiterDisplay: recruiterDisplay,
            teamId: teamId,
            providerType: providerType,
            collaboratorId: collaboratorId,
            collaboratorDisplayName: collaboratorDisplayName,
            laborType: laborType,
            laborTypeDisplay: laborTypeDisplay,
            displayName: displayName,
            gender: genderPair.value ?? entryObj.optNullableString("gender"),
            dateOfBirth: dobPair.value ?? entryObj.optNullableString("date_of_birth"),
            nationalId: nidPair.value ?? entryObj.optNullableString("national_id"),
            nationalIdIssuedAt: issuedAtPair.value ?? entryObj.optNullableString("national_id_issued_at", "national_id_issued_date"),
            nationalIdIssuedPlace: issuedPlacePair.value ?? entryObj.optNullableString("national_id_issued_place"),
            address: addressPair.value ?? entryObj.optNullableString("address"),
            phone: resolvedPhone,
            generalNote: generalNote,
            paymentState: paymentState,
            bankId: bankId,
            bankName: bankDisplay,
            rawBankName: rawBankName,
            accountNumber: accountNumber,
            accountHolderName: accountHolderName,
            employmentStatus: employmentStatus,
            employmentEffectiveDate: employmentEffectiveDate,
            employmentStatusVersion: employmentStatusVersion,
            employmentLeaveDate: employmentLeaveDate,
            employmentLeaveReason: employmentLeaveReason,
            portraitPreviewPath: portraitPreviewPath,
            portraitDownloadPath: portraitDownloadPath,
            documents: docs,
            workerDetailsStates: wdStates,
            fileVersions: fileVers,
            canDirectEdit: canDirectEdit,
            canAdminDeleteEpisode: canAdminDeleteEpisode,
            workerId: entryObj.optNullableString("worker_id"),
            workerCode: entryObj.optNullableString("worker_code"),
            workerProfileVersion: entryObj.optNullableInt("worker_profile_version"),
            intakeConfirmationStatus: entryObj.optNullableString("intake_confirmation_status"),
            intakeConfirmedAt: entryObj.optNullableString("intake_confirmed_at"),
            transferSourceEntryId: entryObj.optNullableString("transfer_source_entry_id"),
            inheritedFromEntryId: entryObj.optNullableString("inherited_from_entry_id"),
            phoneMasked: phoneMasked,
            assignmentKind: assignmentKind,
            loanHomeEntryId: loanHomeEntryId,
            loanHomeProjectName: loanHomeProjectName,
            countsForRecruitmentKpi: countsForRecruitmentKpi,
            activeLoanOutProjectName: activeLoanOutProjectName,
            pendingLoanTargetEntryId: pendingLoanTargetEntryId,
            pendingLoanTargetProjectName: pendingLoanTargetProjectName,
            isBorrowedId: isBorrowedId,
            borrowedHolderFullName: borrowedHolderFullName,
            borrowedHolderCccdMasked: borrowedHolderCccdMasked,
            borrowedHolderCccd: borrowedHolderCccd,
            suggestedOffDate: DirectEntryContract.normalizeValidCalendarIsoDate(entryObj.optNullableString("suggested_off_date")),
            subsequentEpisodeFirstWorkDate: DirectEntryContract.normalizeValidCalendarIsoDate(entryObj.optNullableString("subsequent_episode_first_work_date")),
            subsequentEpisodeProjectName: entryObj.optNullableString("subsequent_episode_project_name")
        )
    }

    public static func buildDirectEditFormInput(from detail: WorkerEntryDetail) -> DirectEditFormInput {
        let resolvedBank = VietQrBankCatalog.resolveForInitialValue(
            bankId: detail.bankId,
            bankName: detail.rawBankName ?? detail.bankName
        )
        let resolvedSource = detail.resolvedSourceMode
        let initialPhone = HrpMaskedPhone.isMasked(detail.phone, phoneMaskedFlag: detail.phoneMasked)
            ? ""
            : (detail.phone ?? "")
        return DirectEditFormInput(
            employeeCode: detail.employeeCode,
            projectId: detail.projectId,
            projectDisplay: detail.projectDisplay,
            firstWorkDateUi: DirectEntryContract.isoDateToUiDate(detail.firstWorkDate),
            sourceMode: resolvedSource,
            collaboratorId: resolvedSource == .ctv ? (detail.collaboratorId ?? "") : "",
            collaboratorDisplayName: resolvedSource == .ctv ? (detail.resolvedCollaboratorDisplay ?? "") : "",
            recruiterId: detail.recruiterId,
            recruiterDisplay: detail.recruiterDisplay,
            laborTypeKey: detail.laborType,
            laborTypeDisplay: detail.laborTypeDisplay,
            statusCode: detail.employmentStatus,
            statusEffectiveDateUi: DirectEntryContract.isoDateToUiDate(
                detail.employmentEffectiveDate.isEmpty ? detail.firstWorkDate : detail.employmentEffectiveDate
            ),
            leaveReason: detail.employmentLeaveReason ?? "",
            displayName: detail.displayName,
            gender: detail.gender?.uppercased() ?? "",
            dateOfBirthUi: DirectEntryContract.isoDateToUiDate(detail.dateOfBirth ?? ""),
            nationalId: detail.nationalId ?? "",
            nationalIdIssuedAtUi: DirectEntryContract.isoDateToUiDate(detail.nationalIdIssuedAt ?? ""),
            nationalIdIssuedPlace: detail.nationalIdIssuedPlace ?? "",
            address: detail.address ?? "",
            phone: initialPhone,
            accountHolderName: detail.accountHolderName ?? "",
            accountNumber: detail.accountNumber ?? "",
            bankId: resolvedBank.bankId,
            bankName: resolvedBank.bankName,
            isCustomBank: resolvedBank.bankId == nil && !resolvedBank.bankName.isEmpty,
            isBorrowedId: detail.isBorrowedId,
            borrowedHolderFullName: detail.borrowedHolderFullName ?? "",
            borrowedHolderCccd: detail.borrowedHolderCccd ?? ""
        )
    }

    public static func validateDirectEditFormFields(
        baseline: WorkerEntryDetail,
        input: DirectEditFormInput
    ) -> [String: String] {
        var errors: [String: String] = [:]

        let cleanEmployeeCode = input.employeeCode.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanEmployeeCode != baseline.employeeCode.trimmingCharacters(in: .whitespacesAndNewlines) &&
            !matchesRegex(employeeCodeRegex, cleanEmployeeCode) {
            errors["employee_code"] = "Mã NLĐ sai định dạng. Hãy nhập theo mẫu hrp-MMYY-XXXXXX (ví dụ: hrp-1026-001456)."
        }

        let cleanProjectId = input.projectId.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanProjectId != baseline.projectId.trimmingCharacters(in: .whitespacesAndNewlines) &&
            !matchesRegex(safeCatalogIdRegex, cleanProjectId) {
            errors["project_id"] = "Vui lòng chọn một Dự án hợp lệ từ danh sách."
        }

        let cleanLaborType = input.laborTypeKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanLaborType != baseline.laborType.trimmingCharacters(in: .whitespacesAndNewlines) &&
            !matchesRegex(laborTypeKeyRegex, cleanLaborType) {
            errors["labor_type"] = "Vui lòng chọn Loại hình lao động hợp lệ từ danh sách."
        }

        let cleanRecruiterId = input.recruiterId.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanRecruiterId.isEmpty {
            errors["recruiter_id"] = input.sourceMode == .vendor
                ? "Vui lòng chọn Nhà cung cấp (Vendor) hợp lệ từ danh sách."
                : "Vui lòng chọn Người tuyển (HRP) hợp lệ từ danh sách."
        } else if cleanRecruiterId != baseline.recruiterId.trimmingCharacters(in: .whitespacesAndNewlines) &&
            UUID(uuidString: cleanRecruiterId) == nil {
            errors["recruiter_id"] = input.sourceMode == .vendor
                ? "Vui lòng chọn Nhà cung cấp (Vendor) hợp lệ từ danh sách."
                : "Vui lòng chọn Người tuyển hợp lệ từ danh sách."
        }

        if input.sourceMode == .ctv {
            let cleanCollabId = input.collaboratorId.trimmingCharacters(in: .whitespacesAndNewlines)
            let baseCollabId = (baseline.collaboratorId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if cleanCollabId.isEmpty {
                errors["collaborator_id"] = "Vui lòng chọn Cộng tác viên (CTV) đang hoạt động."
            } else if cleanCollabId != baseCollabId && !DirectEntryCatalogCollaborator.isValidId(cleanCollabId) {
                errors["collaborator_id"] = "Mã Cộng tác viên (CTV) không hợp lệ."
            }
        }

        let isoFirstWork = DirectEntryContract.uiDateToIsoDate(input.firstWorkDateUi)
        if isoFirstWork.isEmpty {
            errors["first_work_date"] = "Ngày bắt đầu không hợp lệ. Hãy nhập đúng DD/MM/YYYY (ví dụ: 30/10/2026)."
        }

        let cleanStatus = input.statusCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if !cleanStatus.isEmpty {
            let isoEff = DirectEntryContract.uiDateToIsoDate(input.statusEffectiveDateUi)
            if isoEff.isEmpty {
                errors["employment_effective_date"] = "Ngày hiệu lực không hợp lệ. Hãy nhập đúng DD/MM/YYYY (ví dụ: 30/10/2026)."
            } else {
                let baseEffectiveDate = baseline.employmentEffectiveDate.isEmpty ? baseline.firstWorkDate : baseline.employmentEffectiveDate
                let statusChanged = cleanStatus != baseline.employmentStatus.uppercased() ||
                    isoEff != baseEffectiveDate ||
                    (cleanStatus == "OFF" && input.leaveReason.trimmingCharacters(in: .whitespacesAndNewlines) != (baseline.employmentLeaveReason ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
                if statusChanged && cleanStatus == "OFF" && input.leaveReason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    errors["employment_leave_reason"] = "Khi chọn trạng thái Đã nghỉ, bắt buộc phải nhập Lý do nghỉ việc."
                }
            }
        }

        let cleanDisplayName = input.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNationalId = input.nationalId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanNationalId.isEmpty && !isValidCccd9Or12(cleanNationalId) {
            errors["national_id"] = "Số CCCD/CMND phải gồm đúng 9 hoặc 12 chữ số hợp lệ (hiện đang nhập \(cleanNationalId.count) chữ số), hoặc xóa trống."
        }

        let hasValid12Cccd = isValidCccd12(cleanNationalId)
        if cleanDisplayName.isEmpty && !hasValid12Cccd && cleanDisplayName != baseline.displayName.trimmingCharacters(in: .whitespacesAndNewlines) {
            errors["display_name"] = "Họ và tên không được để trống (trừ khi đã nhập đủ 12 chữ số CCCD hợp lệ)."
        } else if cleanDisplayName.count > 256 {
            errors["display_name"] = "Họ và tên không hợp lệ (tối đa 256 ký tự)."
        }

        let cleanDob = input.dateOfBirthUi.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanDob.isEmpty {
            let baseDobUi = DirectEntryContract.isoDateToUiDate(baseline.dateOfBirth ?? "")
            if cleanDob != baseDobUi && DirectEntryContract.uiDateToIsoDate(cleanDob).isEmpty {
                errors["date_of_birth"] = "Ngày sinh không hợp lệ. Hãy nhập đúng DD/MM/YYYY (ví dụ: 15/05/1995) hoặc xóa trống."
            }
        }

        let cleanIssuedAt = input.nationalIdIssuedAtUi.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanIssuedAt.isEmpty {
            let baseIssuedUi = DirectEntryContract.isoDateToUiDate(baseline.nationalIdIssuedAt ?? "")
            if cleanIssuedAt != baseIssuedUi && DirectEntryContract.uiDateToIsoDate(cleanIssuedAt).isEmpty {
                errors["national_id_issued_at"] = "Ngày cấp CCCD không hợp lệ. Hãy nhập đúng DD/MM/YYYY (ví dụ: 20/08/2021) hoặc xóa trống."
            }
        }

        let cleanPhone = input.phone.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanPhone.contains("*") {
            let isOriginalMasked = HrpMaskedPhone.isMasked(baseline.phone, phoneMaskedFlag: baseline.phoneMasked)
            let basePhoneTrimmed = (baseline.phone ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !isOriginalMasked || cleanPhone != basePhoneTrimmed {
                errors["phone"] = BackendHttpClient.codeMessagesVi["WORKER_PHONE_INVALID"]
                    ?? "Số điện thoại người lao động chưa hợp lệ. Vui lòng nhập đúng SĐT Việt Nam hoặc để trống để giữ nguyên."
            }
        }

        let cleanAccount = input.accountNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanAccount.isEmpty && !matchesRegex(paymentAccountDigitsRegex, cleanAccount) {
            errors["account_number"] = DirectEntryContract.invalidPaymentAccountMessageVi
        }

        let cleanBankName = input.bankName.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanBankName.count > 256 {
            errors["bank_query_text"] = "Tên ngân hàng không hợp lệ (tối đa 256 ký tự)."
        }

        let cleanHolder = input.accountHolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanHolder.count > 256 {
            errors["account_holder_name"] = "Tên chủ tài khoản không hợp lệ (tối đa 256 ký tự)."
        }

        if input.isBorrowedId {
            if DirectEntryContract.normalizeBorrowedHolderName(input.borrowedHolderFullName) == nil {
                errors["borrowed_holder_full_name"] = BackendHttpClient.codeMessagesVi["BORROWED_HOLDER_NAME_REQUIRED"]
                    ?? "Vui lòng nhập họ tên người cho mượn CCCD."
            }
            let rawBorrowedCccd = input.borrowedHolderCccd.trimmingCharacters(in: .whitespacesAndNewlines)
            let mustProvideCccd = !baseline.isBorrowedId || baseline.borrowedHolderCccd != nil || !rawBorrowedCccd.isEmpty
            if mustProvideCccd && DirectEntryContract.normalizeCccd12(rawBorrowedCccd) == nil {
                errors["borrowed_holder_cccd"] = BackendHttpClient.codeMessagesVi["BORROWED_HOLDER_CCCD_INVALID"]
                    ?? "Số CCCD người cho mượn phải gồm đúng 12 chữ số hợp lệ (giữ nguyên số 0 ở đầu)."
            }
        }

        return errors
    }

    public static func buildDirectEditPatch(
        baseline: WorkerEntryDetail,
        input: DirectEditFormInput,
        canEditEmploymentStatus: Bool = true
    ) -> [String: Any] {
        var patch: [String: Any] = [:]

        let cleanProjectId = input.projectId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanProjectId.isEmpty && cleanProjectId != baseline.projectId.trimmingCharacters(in: .whitespacesAndNewlines) {
            patch["project_id"] = cleanProjectId
        }

        let isoFirstWork = DirectEntryContract.uiDateToIsoDate(input.firstWorkDateUi)
        if !isoFirstWork.isEmpty && isoFirstWork != baseline.firstWorkDate.trimmingCharacters(in: .whitespacesAndNewlines) {
            patch["first_work_date"] = isoFirstWork
        }

        let cleanEmployeeCode = input.employeeCode.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanEmployeeCode.isEmpty && cleanEmployeeCode != baseline.employeeCode.trimmingCharacters(in: .whitespacesAndNewlines) {
            patch["employee_code"] = cleanEmployeeCode.lowercased()
        }

        let cleanRecruiterId = input.recruiterId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanRecruiterId.isEmpty && cleanRecruiterId != baseline.recruiterId.trimmingCharacters(in: .whitespacesAndNewlines) {
            patch["recruiter_id"] = cleanRecruiterId
        }

        let baseCollabId = (baseline.collaboratorId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let nextCollabId = input.sourceMode == .ctv
            ? input.collaboratorId.trimmingCharacters(in: .whitespacesAndNewlines)
            : ""
        if !baseCollabId.isEmpty && input.sourceMode != .ctv {
            // Actively switched from `.ctv` to `.hrpDirect` or `.vendor`: explicitly send `null` to detach collaborator
            patch["collaborator_id"] = NSNull()
        } else if input.sourceMode == .ctv && !nextCollabId.isEmpty && nextCollabId != baseCollabId {
            // Actively assigned a new or different collaborator
            patch["collaborator_id"] = nextCollabId
        }
        // Otherwise omit `"collaborator_id"` from `patch` so historical (even inactive) CTV link is preserved.

        let cleanLaborType = input.laborTypeKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanLaborType.isEmpty && cleanLaborType != baseline.laborType.trimmingCharacters(in: .whitespacesAndNewlines) {
            patch["labor_type"] = cleanLaborType
        }

        // Personal section (`worker_details`)
        func resolveOptionalField(
            fieldKey: String,
            baselineValue: String?,
            rawInput: String,
            isDate: Bool
        ) -> (dict: [String: Any]?, changed: Bool) {
            let baseState = baseline.workerDetailsStates[fieldKey] ?? ((baselineValue?.isEmpty == false) ? "provided" : "omitted")
            let rawBaseVal = baselineValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let baseVal: String = {
                if isDate && rawBaseVal.count >= 10 && rawBaseVal.contains("-") {
                    return String(rawBaseVal.prefix(10))
                }
                return rawBaseVal
            }()
            let trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalizedVal: String = {
                if trimmed.isEmpty { return "" }
                if isDate {
                    let iso = DirectEntryContract.uiDateToIsoDate(trimmed)
                    return iso.isEmpty ? trimmed : iso
                }
                return trimmed
            }()

            if normalizedVal.isEmpty {
                if baseState == "provided" {
                    return (["state": "intentionally_blank"], true)
                }
                return (["state": baseState], false)
            }
            if baseState == "provided" && normalizedVal == baseVal {
                return (["state": "provided", "value": normalizedVal], false)
            }
            return (["state": "provided", "value": normalizedVal], true)
        }

        func normalizeGenderToken(_ raw: String?) -> String {
            let g = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            if g == "NAM" || g == "MALE" { return "MALE" }
            if g == "NỮ" || g == "NU" || g == "FEMALE" { return "FEMALE" }
            return ""
        }
        let normalizedGender = normalizeGenderToken(input.gender)
        let normalizedBaseGender = normalizeGenderToken(baseline.gender)

        let genderRes = resolveOptionalField(fieldKey: "gender", baselineValue: normalizedBaseGender.isEmpty ? baseline.gender : normalizedBaseGender, rawInput: normalizedGender, isDate: false)
        let dobRes = resolveOptionalField(fieldKey: "date_of_birth", baselineValue: baseline.dateOfBirth, rawInput: input.dateOfBirthUi, isDate: true)
        let nidRes = resolveOptionalField(fieldKey: "national_id", baselineValue: baseline.nationalId, rawInput: input.nationalId, isDate: false)
        let issuedAtRes = resolveOptionalField(fieldKey: "national_id_issued_at", baselineValue: baseline.nationalIdIssuedAt, rawInput: input.nationalIdIssuedAtUi, isDate: true)
        let issuedPlaceRes = resolveOptionalField(fieldKey: "national_id_issued_place", baselineValue: baseline.nationalIdIssuedPlace, rawInput: input.nationalIdIssuedPlace, isDate: false)
        let addressRes = resolveOptionalField(fieldKey: "address", baselineValue: baseline.address, rawInput: input.address, isDate: false)
        let phoneRes = Self.sanitizeTriStatePhoneForEntryEdit(
            input: input.phone,
            baselinePhone: baseline.phone,
            baselinePhoneMasked: baseline.phoneMasked,
            baselineState: baseline.workerDetailsStates["phone"]
        )

        let cleanDisplayName = input.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let personalChanged = cleanDisplayName != baseline.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            || genderRes.changed || dobRes.changed || nidRes.changed
            || issuedAtRes.changed || issuedPlaceRes.changed || addressRes.changed || phoneRes.changed

        if personalChanged {
            var wd: [String: Any] = [
                "display_name": cleanDisplayName,
                "date_of_birth": dobRes.dict ?? ["state": "omitted"],
                "national_id": nidRes.dict ?? ["state": "omitted"],
                "address": addressRes.dict ?? ["state": "omitted"],
                "phone": phoneRes.dict
            ]
            if let gDict = genderRes.dict { wd["gender"] = gDict }
            if let iaDict = issuedAtRes.dict { wd["national_id_issued_at"] = iaDict }
            if let ipDict = issuedPlaceRes.dict { wd["national_id_issued_place"] = ipDict }
            patch["worker_details"] = wd
        }

        // Payment section (`payment`)
        let trimmedAccount = input.accountNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedHolder = input.accountHolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBankId = input.bankId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedBankName = input.bankName.trimmingCharacters(in: .whitespacesAndNewlines)

        if trimmedAccount.isEmpty && trimmedHolder.isEmpty && trimmedBankId.isEmpty && trimmedBankName.isEmpty {
            if baseline.paymentState == "provided" {
                patch["payment"] = [
                    "state": "intentionally_blank",
                    "account_number": NSNull(),
                    "bank_id": NSNull(),
                    "bank_name": NSNull(),
                    "account_holder_name": NSNull()
                ]
            }
        } else {
            let resolvedBank = VietQrBankCatalog.resolveForInitialValue(
                bankId: trimmedBankId.isEmpty ? nil : trimmedBankId,
                bankName: trimmedBankName.isEmpty ? nil : trimmedBankName
            )
            let nextBankId = resolvedBank.bankId
            let nextBankName = resolvedBank.bankName.isEmpty ? nil : resolvedBank.bankName
            let nextAcc: String? = trimmedAccount.isEmpty ? nil : trimmedAccount
            let nextHolder: String? = trimmedHolder.isEmpty ? nil : trimmedHolder

            let baseAcc = baseline.accountNumber?.trimmingCharacters(in: .whitespacesAndNewlines)
            let baseBankId = baseline.bankId?.trimmingCharacters(in: .whitespacesAndNewlines)
            let baseBankName = (baseline.rawBankName ?? baseline.bankName)?.trimmingCharacters(in: .whitespacesAndNewlines)
            let baseHolder = baseline.accountHolderName?.trimmingCharacters(in: .whitespacesAndNewlines)

            let bankSame = (baseBankId ?? "") == (nextBankId ?? "") &&
                (nextBankId != nil || (baseBankName ?? "") == (nextBankName ?? ""))
            let paymentUnchanged = baseline.paymentState == "provided"
                && (baseAcc ?? "") == (nextAcc ?? "")
                && bankSame
                && (baseHolder ?? "") == (nextHolder ?? "")

            if !paymentUnchanged {
                var payDict: [String: Any] = [
                    "state": "provided",
                    "account_number": nextAcc ?? NSNull(),
                    "bank_id": nextBankId ?? NSNull(),
                    "account_holder_name": nextHolder ?? NSNull()
                ]
                if nextBankName != nil || nextBankId == nil {
                    payDict["bank_name"] = nextBankName ?? NSNull()
                }
                patch["payment"] = payDict
            }
        }

        // Employment status (`employment_status`)
        if canEditEmploymentStatus {
            let cleanStatus = input.statusCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let isoEff = DirectEntryContract.uiDateToIsoDate(input.statusEffectiveDateUi)
            let cleanLeaveReason = input.leaveReason.trimmingCharacters(in: .whitespacesAndNewlines)
            let baseEffectiveDate = baseline.employmentEffectiveDate.isEmpty ? baseline.firstWorkDate : baseline.employmentEffectiveDate
            let statusChanged = !cleanStatus.isEmpty && (
                cleanStatus != baseline.employmentStatus.uppercased() ||
                (!isoEff.isEmpty && isoEff != baseEffectiveDate) ||
                (cleanStatus == "OFF" && cleanLeaveReason != (baseline.employmentLeaveReason ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
            )
            if statusChanged {
                var empDict: [String: Any] = [
                    "status": cleanStatus,
                    "effective_date": isoEff
                ]
                if cleanStatus == "OFF" {
                    empDict["leave_reason"] = cleanLeaveReason
                }
                patch["employment_status"] = empDict
            }
        }

        // Borrowed CCCD fields (PR #132)
        if input.isBorrowedId {
            let nextName = DirectEntryContract.normalizeBorrowedHolderName(input.borrowedHolderFullName)
                ?? input.borrowedHolderFullName.trimmingCharacters(in: .whitespacesAndNewlines)
            let baseName = DirectEntryContract.normalizeBorrowedHolderName(baseline.borrowedHolderFullName)
                ?? (baseline.borrowedHolderFullName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let rawNextCccd = input.borrowedHolderCccd.trimmingCharacters(in: .whitespacesAndNewlines)
            let nextCccd = DirectEntryContract.normalizeCccd12(rawNextCccd) ?? ""
            let baseCccd = DirectEntryContract.normalizeCccd12(baseline.borrowedHolderCccd) ?? ""

            let borrowedChanged = !baseline.isBorrowedId
                || nextName != baseName
                || (!rawNextCccd.isEmpty && nextCccd != baseCccd)
            if borrowedChanged {
                patch["is_borrowed_id"] = true
                patch["borrowed_holder_full_name"] = nextName
                if !rawNextCccd.isEmpty {
                    patch["borrowed_holder_cccd"] = nextCccd.isEmpty ? rawNextCccd : nextCccd
                }
            }
        } else if baseline.isBorrowedId {
            // Toggling `true -> false`: explicitly clear both holder fields to null.
            patch["is_borrowed_id"] = false
            patch["borrowed_holder_full_name"] = NSNull()
            patch["borrowed_holder_cccd"] = NSNull()
        }

        return patch
    }

    /// Optimistically applies a privileged-edit patch to a `WorkerEntryDetail` snapshot so UI reflects edits immediately.
    public static func applyPrivilegedEditPatchToDetail(
        _ detail: WorkerEntryDetail,
        patch: [String: Any],
        newVersion: Int? = nil
    ) -> WorkerEntryDetail {
        let nextVersion = newVersion ?? detail.version
        let nextIsBorrowed: Bool = {
            if let explicit = patch["is_borrowed_id"] as? Bool { return explicit }
            return detail.isBorrowedId
        }()
        let nextBorrowedName: String? = {
            if !nextIsBorrowed { return nil }
            if patch.keys.contains("borrowed_holder_full_name") {
                if patch["borrowed_holder_full_name"] is NSNull { return nil }
                return (patch["borrowed_holder_full_name"] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return detail.borrowedHolderFullName
        }()
        let nextBorrowedCccd: String? = {
            if !nextIsBorrowed { return nil }
            if patch.keys.contains("borrowed_holder_cccd") {
                if patch["borrowed_holder_cccd"] is NSNull { return nil }
                return DirectEntryContract.normalizeCccd12(patch["borrowed_holder_cccd"] as? String)
                    ?? (patch["borrowed_holder_cccd"] as? String)
            }
            return detail.borrowedHolderCccd
        }()
        let nextBorrowedMasked: String? = {
            if !nextIsBorrowed { return nil }
            if let full = nextBorrowedCccd, full.count >= 4 {
                return "***\(full.suffix(4))"
            }
            return detail.borrowedHolderCccdMasked
        }()
        return WorkerEntryDetail(
            entryId: detail.entryId,
            submissionId: detail.submissionId,
            version: nextVersion,
            projectId: (patch["project_id"] as? String) ?? detail.projectId,
            projectDisplay: detail.projectDisplay,
            firstWorkDate: (patch["first_work_date"] as? String) ?? detail.firstWorkDate,
            employeeCode: (patch["employee_code"] as? String) ?? detail.employeeCode,
            recruiterId: (patch["recruiter_id"] as? String) ?? detail.recruiterId,
            recruiterDisplay: detail.recruiterDisplay,
            teamId: detail.teamId,
            providerType: detail.providerType,
            collaboratorId: patch.keys.contains("collaborator_id")
                ? (patch["collaborator_id"] as? String)
                : detail.collaboratorId,
            collaboratorDisplayName: patch.keys.contains("collaborator_id") && (patch["collaborator_id"] is NSNull)
                ? nil
                : detail.collaboratorDisplayName,
            laborType: (patch["labor_type"] as? String) ?? detail.laborType,
            laborTypeDisplay: detail.laborTypeDisplay,
            displayName: ((patch["worker_details"] as? [String: Any])?["display_name"] as? String) ?? detail.displayName,
            gender: detail.gender,
            dateOfBirth: detail.dateOfBirth,
            nationalId: detail.nationalId,
            nationalIdIssuedAt: detail.nationalIdIssuedAt,
            nationalIdIssuedPlace: detail.nationalIdIssuedPlace,
            address: detail.address,
            phone: detail.phone,
            generalNote: detail.generalNote,
            paymentState: detail.paymentState,
            bankId: detail.bankId,
            bankName: detail.bankName,
            rawBankName: detail.rawBankName,
            accountNumber: detail.accountNumber,
            accountHolderName: detail.accountHolderName,
            employmentStatus: detail.employmentStatus,
            employmentEffectiveDate: detail.employmentEffectiveDate,
            employmentStatusVersion: detail.employmentStatusVersion,
            employmentLeaveDate: detail.employmentLeaveDate,
            employmentLeaveReason: detail.employmentLeaveReason,
            portraitPreviewPath: detail.portraitPreviewPath,
            portraitDownloadPath: detail.portraitDownloadPath,
            documents: detail.documents,
            workerDetailsStates: detail.workerDetailsStates,
            fileVersions: detail.fileVersions,
            canDirectEdit: detail.canDirectEdit,
            canAdminDeleteEpisode: detail.canAdminDeleteEpisode,
            workerId: detail.workerId,
            workerCode: detail.workerCode,
            workerProfileVersion: detail.workerProfileVersion,
            intakeConfirmationStatus: detail.intakeConfirmationStatus,
            intakeConfirmedAt: detail.intakeConfirmedAt,
            transferSourceEntryId: detail.transferSourceEntryId,
            inheritedFromEntryId: detail.inheritedFromEntryId,
            phoneMasked: detail.phoneMasked,
            assignmentKind: detail.assignmentKind,
            loanHomeEntryId: detail.loanHomeEntryId,
            loanHomeProjectName: detail.loanHomeProjectName,
            countsForRecruitmentKpi: detail.countsForRecruitmentKpi,
            activeLoanOutProjectName: detail.activeLoanOutProjectName,
            pendingLoanTargetEntryId: detail.pendingLoanTargetEntryId,
            pendingLoanTargetProjectName: detail.pendingLoanTargetProjectName,
            isBorrowedId: nextIsBorrowed,
            borrowedHolderFullName: nextBorrowedName,
            borrowedHolderCccdMasked: nextBorrowedMasked,
            borrowedHolderCccd: nextBorrowedCccd,
            suggestedOffDate: detail.suggestedOffDate,
            subsequentEpisodeFirstWorkDate: detail.subsequentEpisodeFirstWorkDate,
            subsequentEpisodeProjectName: detail.subsequentEpisodeProjectName
        )
    }

    public static func describePrivilegedEditInvalidError(patch: [String: Any]) -> String {
        let keys = Set(patch.keys)
        if keys == ["payment"] {
            return "Không lưu được Thông tin tài khoản ngân hàng: Máy chủ từ chối giá trị ngân hàng hoặc thiếu thông tin. Hãy kiểm tra Số tài khoản (chữ không dấu / số), chọn một Ngân hàng từ danh sách gợi ý VietQR (ví dụ: Vietcombank, BIDV, Techcombank...) và nhập Tên chủ tài khoản."
        }
        var hints: [String] = []
        if keys.contains("employee_code") {
            let codeVal = patch["employee_code"] as? String ?? ""
            hints.append("• Mã NLĐ (\"\(codeVal)\"): Phải đúng định dạng hrp-XXXX-XXXXXX (ví dụ hrp-2026-001456).")
        }
        if keys.contains("first_work_date") || keys.contains("project_id") || keys.contains("recruiter_id") || keys.contains("collaborator_id") || keys.contains("labor_type") {
            hints.append("• Thông tin công việc: Kiểm tra Ngày bắt đầu (DD/MM/YYYY), Dự án, Người tuyển, CTV và Loại hình lao động phải đang hoạt động hợp lệ.")
        }
        if keys.contains("employment_status") {
            hints.append("• Trạng thái làm việc: Kiểm tra Ngày hiệu lực (DD/MM/YYYY) và nhập Lý do nghỉ nếu chọn Đã nghỉ.")
        }
        if keys.contains("worker_details") {
            hints.append("• Thông tin cá nhân: Kiểm tra Họ và tên, Số CCCD (đúng 9 hoặc 12 chữ số), Ngày sinh và Ngày cấp CCCD (DD/MM/YYYY).")
        }
        if keys.contains("payment") {
            hints.append("• Thông tin tài khoản ngân hàng: Kiểm tra Số tài khoản (chữ không dấu / số), chọn Ngân hàng từ danh sách gợi ý VietQR và nhập Tên chủ tài khoản.")
        }
        if hints.isEmpty {
            return "Dữ liệu chỉnh sửa chưa hợp lệ. Vui lòng kiểm tra lại các trường vừa thay đổi."
        }
        return "Không lưu được do trường vừa sửa chưa hợp lệ:\n" + hints.joined(separator: "\n")
    }

    public func fetchWorkerEntryDetail(entryId: String) async -> MiniBiApiResult<WorkerEntryDetail> {
        let cleanId = entryId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else {
            return .failure(message: "Không tìm thấy mã định danh hồ sơ NLĐ.")
        }
        let encoded = cleanId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanId
        let response = await httpClient.request(
            method: "GET",
            path: "/api/direct-entry/entries/\(encoded)"
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: response.errorMessage ?? "Không thể tải chi tiết hồ sơ NLĐ từ máy chủ.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        let detail = Self.parseWorkerEntryDetail(root)
        return .success(detail, statusCode: response.statusCode)
    }

    /// `POST /api/direct-entry/entries/{entryId}/admin-delete` (PR #142 / Migration #388 BoD/Admin Episode Deletion).
    public func adminDeleteWorkerEpisode(
        entryId: String,
        expectedVersion: Int,
        reason: String,
        idempotencyKey: String? = nil
    ) async -> MiniBiApiResult<Bool> {
        let cleanId = entryId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else {
            return .failure(message: "Không tìm thấy mã định danh đợt làm việc NLĐ.")
        }
        let normalizedReason = DirectEntryContract.normalizeEpisodeDeleteReason(reason)
        if let reasonErr = DirectEntryContract.validateEpisodeDeleteReason(normalizedReason) {
            return .failure(
                message: reasonErr,
                httpStatus: 400,
                errorCode: "EPISODE_DELETE_REASON_INVALID"
            )
        }
        let cleanIdemKey = DirectEntryContract.sanitizeIdempotencyKey(idempotencyKey)
        let encoded = cleanId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanId
        let body: [String: Any] = [
            "expected_version": max(1, expectedVersion),
            "reason": normalizedReason,
            "idempotency_key": cleanIdemKey
        ]
        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/entries/\(encoded)/admin-delete",
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": cleanIdemKey]
        )
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Không thể xóa đợt làm việc này.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        if let root = response.jsonObject, let ok = root["ok"] as? Bool, !ok {
            let (code, msg) = BackendHttpClient.extractErrorDetails(
                statusCode: response.statusCode,
                jsonObject: root,
                rawBody: response.rawBody
            )
            return .failure(
                message: msg ?? "Không thể xóa đợt làm việc này.",
                httpStatus: response.statusCode,
                errorCode: code ?? response.errorCode
            )
        }
        return .success(true, statusCode: response.statusCode)
    }

    public func submitPrivilegedEdit(
        entryId: String,
        expectedEntryVersion: Int,
        patch: [String: Any],
        reason: String? = nil,
        originalEmploymentStatus: String? = nil,
        originalPhone: String? = nil,
        originalPhoneMasked: Bool = false
    ) async -> MiniBiApiResult<WorkerEntryDetail> {
        let cleanId = entryId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else {
            return .failure(message: "Không tìm thấy mã định danh hồ sơ NLĐ.")
        }

        // PR #104 / Mục 5 (#058): Any edit to `employment_status` when currently `OFF`
        // (reopen `OFF -> ON/UNCONFIRMED`, or `OFF -> OFF` updating `effective_date` / `leave_reason`) requires non-empty `reason`.
        let normalizedOriginalStatus = originalEmploymentStatus?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if normalizedOriginalStatus == "OFF",
           patch["employment_status"] != nil {
            let cleanReason = reason?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if cleanReason.isEmpty {
                return .failure(
                    message: BackendHttpClient.codeMessagesVi["WORKER_EDIT_REASON_REQUIRED"]
                        ?? "Vui lòng nhập lý do khi khôi phục hoặc chỉnh sửa trạng thái nghỉ việc.",
                    httpStatus: 400,
                    errorCode: "WORKER_EDIT_REASON_REQUIRED"
                )
            }
        }

        // BREAKING #3 Masked Phone Protection on `worker_details.phone`:
        // Never send `"*"` to server and never overwrite a masked DB phone with `intentionally_blank`.
        var effectivePatch = patch
        if var wd = effectivePatch["worker_details"] as? [String: Any], let rawPhone = wd["phone"] {
            let isOriginalMasked = HrpMaskedPhone.isMasked(originalPhone, phoneMaskedFlag: originalPhoneMasked)
            if let phoneDict = rawPhone as? [String: Any] {
                let state = phoneDict.optString("state").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let value = phoneDict.optNullableString("value")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if isOriginalMasked {
                    if state == "intentionally_blank" || (state == "provided" && (value.isEmpty || value.contains("*"))) {
                        wd["phone"] = ["state": "omitted"]
                    }
                } else if value.contains("*") {
                    return .failure(
                        message: BackendHttpClient.codeMessagesVi["WORKER_PHONE_INVALID"]
                            ?? "Số điện thoại người lao động chưa hợp lệ. Vui lòng nhập đúng SĐT Việt Nam hoặc để trống để giữ nguyên.",
                        httpStatus: 400,
                        errorCode: "WORKER_PHONE_INVALID"
                    )
                }
            } else if let strPhone = rawPhone as? String {
                let trimmed = strPhone.trimmingCharacters(in: .whitespacesAndNewlines)
                if isOriginalMasked {
                    if trimmed.isEmpty || trimmed.contains("*") {
                        wd["phone"] = ["state": "omitted"]
                    }
                } else if trimmed.contains("*") {
                    return .failure(
                        message: BackendHttpClient.codeMessagesVi["WORKER_PHONE_INVALID"]
                            ?? "Số điện thoại người lao động chưa hợp lệ. Vui lòng nhập đúng SĐT Việt Nam hoặc để trống để giữ nguyên.",
                        httpStatus: 400,
                        errorCode: "WORKER_PHONE_INVALID"
                    )
                }
            } else if rawPhone is NSNull, isOriginalMasked {
                wd["phone"] = ["state": "omitted"]
            }
            effectivePatch["worker_details"] = wd
        }

        let encoded = cleanId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanId
        let idemKey = UUID().uuidString.lowercased()
        var body: [String: Any] = [
            "expected_entry_version": max(1, expectedEntryVersion),
            "patch": effectivePatch
        ]
        if let r = reason?.trimmingCharacters(in: .whitespacesAndNewlines), !r.isEmpty {
            body["reason"] = r
        } else {
            body["reason"] = NSNull()
        }

        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/entries/\(encoded)/privileged-edit",
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": idemKey]
        )
        guard response.isSuccess else {
            if response.errorCode == "PRIVILEGED_EDIT_INVALID" {
                return .failure(
                    message: Self.describePrivilegedEditInvalidError(patch: effectivePatch),
                    httpStatus: response.statusCode,
                    errorCode: response.errorCode
                )
            }
            return .failure(
                message: response.errorMessage ?? "Cập nhật trực tiếp hồ sơ thất bại.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        if let root = response.jsonObject,
           root["entry"] != nil || root["worker_details"] != nil {
            let updated = Self.parseWorkerEntryDetail(root)
            if !updated.entryId.isEmpty {
                return .success(updated, statusCode: response.statusCode)
            }
        }
        return await fetchWorkerEntryDetail(entryId: cleanId)
    }

    /// Canonical alias for `submitPrivilegedEdit` (entry-level privileged edit with masked-phone and PR #104 reopen guards).
    public func privilegedEditEntry(
        entryId: String,
        expectedEntryVersion: Int,
        patch: [String: Any],
        reason: String? = nil,
        originalEmploymentStatus: String? = nil,
        originalPhone: String? = nil,
        originalPhoneMasked: Bool = false
    ) async -> MiniBiApiResult<WorkerEntryDetail> {
        await submitPrivilegedEdit(
            entryId: entryId,
            expectedEntryVersion: expectedEntryVersion,
            patch: patch,
            reason: reason,
            originalEmploymentStatus: originalEmploymentStatus,
            originalPhone: originalPhone,
            originalPhoneMasked: originalPhoneMasked
        )
    }

    /// Splits multi-group direct-entry change requests into single-item payloads so each `POST /api/direct-entry/change-requests`
    /// satisfies `UNIQUE (request_id, entry_id)`, strips `bank_name` from `PAYMENT` proposals, and applies BREAKING #3 masked phone protection.
    public static func buildChangeRequestPayloads(
        entryId: String,
        expectedVersion: Int,
        baseline: WorkerEntryDetail,
        input: DirectEditFormInput,
        reason: String,
        idempotencyKey: String,
        canEditEmploymentStatus: Bool = true
    ) -> MiniBiApiResult<[[String: Any]]> {
        let cleanEntryId = entryId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanEntryId.isEmpty else {
            return .failure(
                message: "Không tìm thấy mã định danh hồ sơ NLĐ.",
                httpStatus: 400,
                errorCode: "ENTRY_ID_INVALID"
            )
        }
        let cleanReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanReason.isEmpty else {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["WORKER_EDIT_REASON_REQUIRED"]
                    ?? "Vui lòng nhập lý do đề xuất chỉnh sửa.",
                httpStatus: 400,
                errorCode: "WORKER_EDIT_REASON_REQUIRED"
            )
        }

        let cleanPhone = input.phone.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanPhone.contains("*") {
            let isBaseMasked = HrpMaskedPhone.isMasked(baseline.phone, phoneMaskedFlag: baseline.phoneMasked)
            let basePhoneTrimmed = (baseline.phone ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !isBaseMasked || cleanPhone != basePhoneTrimmed {
                return .failure(
                    message: BackendHttpClient.codeMessagesVi["WORKER_PHONE_INVALID"]
                        ?? "Số điện thoại người lao động chưa hợp lệ. Vui lòng nhập đúng SĐT Việt Nam hoặc để trống để giữ nguyên.",
                    httpStatus: 400,
                    errorCode: "WORKER_PHONE_INVALID"
                )
            }
        }

        let cleanAccount = input.accountNumber.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanAccount.isEmpty && !DirectEntryContract.isValidPaymentAccountNumber(cleanAccount) {
            return .failure(
                message: DirectEntryContract.invalidPaymentAccountMessageVi,
                httpStatus: 400,
                errorCode: "PAYMENT_DETAILS_INVALID"
            )
        }

        let patch = buildDirectEditPatch(
            baseline: baseline,
            input: input,
            canEditEmploymentStatus: canEditEmploymentStatus
        )
        let safeVersion = max(1, expectedVersion)
        var groupedItems: [(suffix: String, item: [String: Any])] = []

        var entryFieldProposal: [String: Any] = [:]
        for key in ["project_id", "first_work_date", "employee_code", "recruiter_id", "collaborator_id", "labor_type", "worker_details"] {
            if let val = patch[key] {
                entryFieldProposal[key] = val
            }
        }
        if !entryFieldProposal.isEmpty {
            groupedItems.append((
                "entry",
                [
                    "entry_id": cleanEntryId,
                    "target_kind": "ENTRY_FIELD",
                    "expected_version": safeVersion,
                    "proposal": entryFieldProposal
                ]
            ))
        }
        if let rawPaymentProposal = patch["payment"] as? [String: Any] {
            var strictPaymentProposal: [String: Any] = [:]
            for key in ["state", "account_number", "bank_id", "account_holder_name"] {
                if let val = rawPaymentProposal[key] {
                    strictPaymentProposal[key] = val
                }
            }
            if !strictPaymentProposal.isEmpty {
                groupedItems.append((
                    "payment",
                    [
                        "entry_id": cleanEntryId,
                        "target_kind": "PAYMENT",
                        "expected_version": safeVersion,
                        "proposal": strictPaymentProposal
                    ]
                ))
            }
        }
        if let statusProposal = patch["employment_status"] as? [String: Any] {
            groupedItems.append((
                "status",
                [
                    "entry_id": cleanEntryId,
                    "target_kind": "WORK_STATUS",
                    "expected_version": safeVersion,
                    "proposal": statusProposal
                ]
            ))
        }

        guard !groupedItems.isEmpty else {
            return .failure(
                message: "Chưa có thay đổi thông tin nào để gửi đề xuất.",
                httpStatus: 400,
                errorCode: "CHANGE_REQUEST_INVALID"
            )
        }

        let cleanBaseKey = DirectEntryContract.sanitizeIdempotencyKey(idempotencyKey)
        let payloads: [[String: Any]] = groupedItems.map { entry in
            let key = groupedItems.count == 1
                ? cleanBaseKey
                : DirectEntryContract.sanitizeIdempotencyKey("\(cleanBaseKey)-\(entry.suffix)")
            return [
                "items": [entry.item],
                "reason": cleanReason,
                "idempotency_key": key
            ]
        }
        return .success(payloads)
    }

    public static func buildChangeRequestPayload(
        entryId: String,
        expectedVersion: Int,
        baseline: WorkerEntryDetail,
        input: DirectEditFormInput,
        reason: String,
        idempotencyKey: String,
        canEditEmploymentStatus: Bool = true
    ) -> MiniBiApiResult<[String: Any]> {
        switch buildChangeRequestPayloads(
            entryId: entryId,
            expectedVersion: expectedVersion,
            baseline: baseline,
            input: input,
            reason: reason,
            idempotencyKey: idempotencyKey,
            canEditEmploymentStatus: canEditEmploymentStatus
        ) {
        case .success(let payloads, let statusCode):
            guard let first = payloads.first else {
                return .failure(
                    message: "Chưa có thay đổi thông tin nào để gửi đề xuất.",
                    httpStatus: 400,
                    errorCode: "CHANGE_REQUEST_INVALID"
                )
            }
            return .success(first, statusCode: statusCode)
        case .failure(let message, let httpStatus, let errorCode, _):
            return .failure(message: message, httpStatus: httpStatus, errorCode: errorCode)
        }
    }

    /// Submits change request payload(s) sequentially to `POST /api/direct-entry/change-requests` with BREAKING #3 masked phone protection.
    public func submitChangeRequest(
        entryId: String,
        expectedVersion: Int,
        baseline: WorkerEntryDetail,
        input: DirectEditFormInput,
        reason: String,
        idempotencyKey: String,
        canEditEmploymentStatus: Bool = true
    ) async -> MiniBiApiResult<[String: Any]> {
        let payloadsResult = Self.buildChangeRequestPayloads(
            entryId: entryId,
            expectedVersion: expectedVersion,
            baseline: baseline,
            input: input,
            reason: reason,
            idempotencyKey: idempotencyKey,
            canEditEmploymentStatus: canEditEmploymentStatus
        )
        guard case .success(let payloads, _) = payloadsResult else {
            switch payloadsResult {
            case .failure(let message, let httpStatus, let errorCode, _):
                return .failure(message: message, httpStatus: httpStatus, errorCode: errorCode)
            case .success:
                return .failure(message: "Không thể dựng yêu cầu chỉnh sửa.")
            }
        }

        func labelForTargetKind(_ kind: String) -> String {
            switch kind {
            case "ENTRY_FIELD": return "Thông tin hồ sơ"
            case "PAYMENT": return "Tài khoản ngân hàng"
            case "WORK_STATUS": return "Trạng thái làm việc"
            default: return kind
            }
        }

        var succeededLabels: [String] = []
        var lastResponseObj: [String: Any] = [:]
        var lastStatusCode = 200

        for payload in payloads {
            let items = payload["items"] as? [[String: Any]] ?? []
            let targetKind = (items.first?["target_kind"] as? String) ?? ""
            let label = labelForTargetKind(targetKind)
            let headerIdemKey = (payload["idempotency_key"] as? String)
                ?? DirectEntryContract.sanitizeIdempotencyKey(idempotencyKey)
            let response = await httpClient.request(
                method: "POST",
                path: "/api/direct-entry/change-requests",
                jsonBody: payload,
                additionalHeaders: ["Idempotency-Key": headerIdemKey]
            )
            guard response.isSuccess else {
                let errMsg = response.errorMessage ?? "Gửi đề xuất chỉnh sửa thất bại."
                let finalMsg = succeededLabels.isEmpty
                    ? errMsg
                    : "Đã gửi \(succeededLabels.joined(separator: ", ")), nhưng phần \(label) gặp lỗi: \(errMsg)"
                return .failure(
                    message: finalMsg,
                    httpStatus: response.statusCode,
                    errorCode: response.errorCode
                )
            }
            succeededLabels.append(label)
            lastResponseObj = response.jsonObject ?? [:]
            lastStatusCode = response.statusCode
        }
        return .success(lastResponseObj, statusCode: lastStatusCode)
    }

    // MARK: - Phase 4 Canonical Worker Identity APIs (`/api/direct-entry/worker-profiles/**`)

    private static let workerProfileWritableKeys: Set<String> = [
        "display_name",
        "date_of_birth",
        "gender",
        "phone",
        "address",
        "national_id_issued_at",
        "national_id_issued_place"
    ]

    private func sanitizeProfilePatch(
        _ rawPatch: [String: Any],
        allowNationalId: Bool,
        originalPhone: String? = nil,
        originalPhoneMasked: Bool = false
    ) -> (patch: [String: Any], errorCode: String?, errorMessage: String?) {
        var sanitized: [String: Any] = [:]
        let isOriginalPhoneMasked = HrpMaskedPhone.isMasked(originalPhone, phoneMaskedFlag: originalPhoneMasked)

        for (rawKey, rawValue) in rawPatch {
            let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
            if key == "national_id" {
                guard allowNationalId else { continue }
                if let str = rawValue as? String, let cccd = DirectEntryContract.normalizeCccd12(str) {
                    sanitized["national_id"] = cccd
                }
                continue
            }
            guard Self.workerProfileWritableKeys.contains(key) else { continue }

            if key == "phone" {
                if rawValue is NSNull {
                    // Never wipe real DB phone when original phone was masked.
                    if !isOriginalPhoneMasked {
                        sanitized["phone"] = NSNull()
                    }
                    continue
                }
                guard let str = rawValue as? String else {
                    return (
                        [:],
                        "WORKER_PHONE_INVALID",
                        BackendHttpClient.codeMessagesVi["WORKER_PHONE_INVALID"]
                            ?? "Số điện thoại người lao động chưa hợp lệ. Vui lòng nhập đúng SĐT Việt Nam hoặc để trống để giữ nguyên."
                    )
                }
                let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                if isOriginalPhoneMasked {
                    // Masked + blank OR masked `"*"` -> OMIT `"phone"` completely from `patch`.
                    if trimmed.isEmpty || trimmed.contains("*") {
                        continue
                    }
                    sanitized["phone"] = trimmed
                    continue
                }
                if trimmed.contains("*") {
                    return (
                        [:],
                        "WORKER_PHONE_INVALID",
                        BackendHttpClient.codeMessagesVi["WORKER_PHONE_INVALID"]
                            ?? "Số điện thoại người lao động chưa hợp lệ. Vui lòng nhập đúng SĐT Việt Nam hoặc để trống để giữ nguyên."
                    )
                }
                sanitized["phone"] = trimmed.isEmpty ? NSNull() : trimmed
                continue
            }

            if rawValue is NSNull {
                if key != "display_name" {
                    sanitized[key] = NSNull()
                }
                continue
            }

            if let str = rawValue as? String {
                let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
                switch key {
                case "display_name":
                    if !trimmed.isEmpty {
                        sanitized[key] = trimmed
                    }
                case "date_of_birth", "national_id_issued_at":
                    if trimmed.isEmpty {
                        sanitized[key] = NSNull()
                    } else if let iso = DirectEntryContract.normalizeIsoDate(trimmed) {
                        sanitized[key] = iso
                    }
                case "gender":
                    if trimmed.isEmpty {
                        sanitized[key] = NSNull()
                    } else if let normalized = DirectEntryContract.normalizeWorkerIdentityGender(trimmed) {
                        sanitized[key] = normalized
                    }
                default:
                    sanitized[key] = trimmed.isEmpty ? NSNull() : trimmed
                }
            }
        }
        return (sanitized, nil, nil)
    }

    /// `POST /api/direct-entry/worker-profiles/lookup` (Zero CCCD in URL; caches 404 per `baseUrl`).
    public func lookupWorkerProfile(nationalId: String) async -> MiniBiApiResult<WorkerProfileLookupResult> {
        guard let cccd = DirectEntryContract.normalizeCccd12(nationalId) else {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["WORKER_NATIONAL_ID_INVALID"]
                    ?? "Số CCCD không hợp lệ (phải gồm đúng 12 chữ số hợp lệ).",
                httpStatus: 400,
                errorCode: "WORKER_NATIONAL_ID_INVALID"
            )
        }
        let baseUrl = httpClient.baseUrl
        if capabilityCache.isUnavailable(baseUrl: baseUrl) {
            return .failure(
                message: "Máy chủ chưa kích hoạt tra cứu hồ sơ gốc NLĐ.",
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }

        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/worker-profiles/lookup",
            jsonBody: ["national_id": cccd]
        )
        if response.isNotFoundEndpoint {
            capabilityCache.markUnavailable(baseUrl: baseUrl)
            return .failure(
                message: "Máy chủ chưa kích hoạt tra cứu hồ sơ gốc NLĐ.",
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: response.errorMessage ?? "Không thể tra cứu hồ sơ gốc theo số CCCD.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        capabilityCache.markAvailable(baseUrl: baseUrl)

        let rawStatus = root.optString("status").uppercased()
        let status: WorkerLookupStatus = {
            switch rawStatus {
            case "EXISTING_PROFILE": return .existing
            case "NOT_FOUND": return .notFound
            case "NEEDS_RECONCILIATION": return .needsReconciliation
            default: return .notFound
            }
        }()
        let profile = (root["profile"] as? [String: Any]).map { Self.parseWorkerProfileSummary($0) }
        let reconciliation: WorkerLookupReconciliation? = (root["reconciliation"] as? [String: Any]).map { rec in
            WorkerLookupReconciliation(
                reason: rec.optString("reason"),
                holdId: rec.optNullableString("hold_id"),
                holdReason: rec.optNullableString("hold_reason"),
                unmappedEntryCount: rec.optInt("unmapped_entry_count", defaultValue: 0)
            )
        }
        return .success(
            WorkerProfileLookupResult(
                status: status,
                rawStatus: rawStatus,
                cccdRef: root.optString("cccd_ref"),
                nationalId: root.optNullableString("national_id"),
                nationalIdMasked: root.optString("national_id_masked"),
                profile: profile,
                reconciliation: reconciliation
            ),
            statusCode: response.statusCode
        )
    }

    /// `POST /api/direct-entry/worker-profiles/search` (Zero CCCD in URL).
    public func searchWorkerProfiles(
        query: String? = nil,
        nationalId: String? = nil,
        code: String? = nil,
        onlyUnattached: Bool? = nil,
        pageSize: Int = 20,
        offset: Int = 0
    ) async -> MiniBiApiResult<WorkerSearchPage> {
        let baseUrl = httpClient.baseUrl
        if capabilityCache.isUnavailable(baseUrl: baseUrl) {
            return .failure(
                message: "Máy chủ chưa kích hoạt tìm kiếm hồ sơ gốc NLĐ.",
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }

        let clampedPageSize = min(max(pageSize, 1), 50)
        let clampedOffset = min(max(offset, 0), 5000)
        var body: [String: Any] = [
            "page_size": clampedPageSize,
            "offset": clampedOffset
        ]
        if let cleanQuery = query?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanQuery.isEmpty {
            body["query"] = cleanQuery
        }
        if let rawNationalId = nationalId?.trimmingCharacters(in: .whitespacesAndNewlines), !rawNationalId.isEmpty {
            guard let normalizedCccd = DirectEntryContract.normalizeCccd12(rawNationalId) else {
                return .failure(
                    message: BackendHttpClient.codeMessagesVi["WORKER_NATIONAL_ID_INVALID"]
                        ?? "Số CCCD không hợp lệ (phải gồm đúng 12 chữ số hợp lệ).",
                    httpStatus: 400,
                    errorCode: "WORKER_NATIONAL_ID_INVALID"
                )
            }
            body["national_id"] = normalizedCccd
        }
        if let cleanCode = code?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanCode.isEmpty {
            body["code"] = cleanCode
        }
        if let onlyUnattached {
            body["only_unattached"] = onlyUnattached
        }

        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/worker-profiles/search",
            jsonBody: body
        )
        if response.isNotFoundEndpoint {
            capabilityCache.markUnavailable(baseUrl: baseUrl)
            return .failure(
                message: "Máy chủ chưa kích hoạt tìm kiếm hồ sơ gốc NLĐ.",
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: response.errorMessage ?? "Không thể tìm kiếm hồ sơ gốc người lao động.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        capabilityCache.markAvailable(baseUrl: baseUrl)

        let items = root.optObjectArray("items").map { Self.parseWorkerSearchHit($0) }
        let total = root.optInt("total", defaultValue: items.count)
        let respPageSize = root.optInt("page_size", defaultValue: clampedPageSize)
        let respOffset = root.optInt("offset", defaultValue: clampedOffset)
        return .success(
            WorkerSearchPage(items: items, total: total, pageSize: respPageSize, offset: respOffset),
            statusCode: response.statusCode
        )
    }

    /// `POST /api/direct-entry/worker-profiles` (flat scalars, Header-only `Idempotency-Key`, handles `201 CREATED` and `200 EXISTING_PROFILE`/`replayed`).
    public func createWorkerProfile(
        nationalId: String?,
        displayName: String,
        dateOfBirth: String? = nil,
        gender: String? = nil,
        phone: String? = nil,
        address: String? = nil,
        nationalIdIssuedAt: String? = nil,
        nationalIdIssuedPlace: String? = nil,
        allowWithoutNationalId: Bool = false,
        idempotencyKey: String
    ) async -> MiniBiApiResult<WorkerProfileCreateResult> {
        let rawNationalIdTrimmed = (nationalId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedNationalId: Any
        if allowWithoutNationalId && rawNationalIdTrimmed.isEmpty {
            resolvedNationalId = NSNull()
        } else {
            guard let cccd = DirectEntryContract.normalizeCccd12(rawNationalIdTrimmed) else {
                return .failure(
                    message: BackendHttpClient.codeMessagesVi["WORKER_NATIONAL_ID_INVALID"]
                        ?? "Số CCCD không hợp lệ (phải gồm đúng 12 chữ số hợp lệ).",
                    httpStatus: 400,
                    errorCode: "WORKER_NATIONAL_ID_INVALID"
                )
            }
            resolvedNationalId = cccd
        }
        let cleanName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else {
            return .failure(
                message: "Vui lòng nhập họ và tên người lao động.",
                httpStatus: 400,
                errorCode: "WORKER_DISPLAY_NAME_INVALID"
            )
        }
        let cleanIdemKey = DirectEntryContract.sanitizeIdempotencyKey(idempotencyKey)

        var body: [String: Any] = [
            "national_id": resolvedNationalId,
            "display_name": cleanName
        ]
        if allowWithoutNationalId {
            body["allow_without_national_id"] = true
        }
        if let isoDob = DirectEntryContract.normalizeIsoDate(dateOfBirth) {
            body["date_of_birth"] = isoDob
        }
        if let normalizedGender = DirectEntryContract.normalizeWorkerIdentityGender(gender) {
            body["gender"] = normalizedGender
        }
        if let cleanPhone = phone?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanPhone.isEmpty {
            if cleanPhone.contains("*") {
                return .failure(
                    message: BackendHttpClient.codeMessagesVi["WORKER_PHONE_INVALID"]
                        ?? "Số điện thoại người lao động chưa hợp lệ. Vui lòng nhập đúng SĐT Việt Nam hoặc để trống để giữ nguyên.",
                    httpStatus: 400,
                    errorCode: "WORKER_PHONE_INVALID"
                )
            }
            body["phone"] = cleanPhone
        }
        if let cleanAddress = address?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanAddress.isEmpty {
            body["address"] = cleanAddress
        }
        if let isoIssuedAt = DirectEntryContract.normalizeIsoDate(nationalIdIssuedAt) {
            body["national_id_issued_at"] = isoIssuedAt
        }
        if let cleanIssuedPlace = nationalIdIssuedPlace?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanIssuedPlace.isEmpty {
            body["national_id_issued_place"] = cleanIssuedPlace
        }

        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/worker-profiles",
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": cleanIdemKey]
        )
        if response.isNotFoundEndpoint {
            capabilityCache.markUnavailable(baseUrl: httpClient.baseUrl)
            return .failure(
                message: "Máy chủ chưa kích hoạt tạo hồ sơ gốc NLĐ.",
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }
        guard response.isSuccess, let root = response.jsonObject,
              let profileObj = root["profile"] as? [String: Any] else {
            return .failure(
                message: response.errorMessage ?? "Không thể tạo hồ sơ gốc người lao động.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        capabilityCache.markAvailable(baseUrl: httpClient.baseUrl)

        let outcome = root.optString("outcome", defaultValue: response.statusCode == 201 ? "CREATED" : "EXISTING_PROFILE")
        let created = root.optBool("created", defaultValue: response.statusCode == 201)
        let replayed = root.optBool("replayed", defaultValue: false)
        let profile = Self.parseWorkerProfileSummary(profileObj)
        return .success(
            WorkerProfileCreateResult(outcome: outcome, created: created, replayed: replayed, profile: profile),
            statusCode: response.statusCode
        )
    }

    /// `PATCH /api/direct-entry/worker-profiles/[workerId]` (strictly strips `national_id`, Header-only `Idempotency-Key`, BREAKING #3 masked phone protection).
    public func patchWorkerProfile(
        workerId: String,
        expectedVersion: Int,
        patch: [String: Any],
        idempotencyKey: String,
        originalPhone: String? = nil,
        originalPhoneMasked: Bool = false
    ) async -> MiniBiApiResult<WorkerProfilePatchResult> {
        let cleanWorkerId = workerId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanWorkerId.isEmpty else {
            return .failure(
                message: "Thiếu mã định danh hồ sơ gốc người lao động.",
                httpStatus: 400,
                errorCode: "WORKER_PROFILE_ID_REQUIRED"
            )
        }
        let sanitizedResult = sanitizeProfilePatch(
            patch,
            allowNationalId: false,
            originalPhone: originalPhone,
            originalPhoneMasked: originalPhoneMasked
        )
        if let errCode = sanitizedResult.errorCode {
            return .failure(
                message: sanitizedResult.errorMessage ?? "Số điện thoại người lao động chưa hợp lệ.",
                httpStatus: 400,
                errorCode: errCode
            )
        }
        let sanitizedPatch = sanitizedResult.patch
        guard !sanitizedPatch.isEmpty else {
            return .failure(
                message: "Không có trường thông tin hợp lệ để cập nhật hồ sơ gốc.",
                httpStatus: 400,
                errorCode: "WORKER_PROFILE_PAYLOAD_INVALID"
            )
        }

        let cleanIdemKey = DirectEntryContract.sanitizeIdempotencyKey(idempotencyKey)
        let encodedWorkerId = cleanWorkerId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanWorkerId
        let body: [String: Any] = [
            "expected_version": max(1, expectedVersion),
            "patch": sanitizedPatch
        ]

        let response = await httpClient.request(
            method: "PATCH",
            path: "/api/direct-entry/worker-profiles/\(encodedWorkerId)",
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": cleanIdemKey]
        )
        guard response.isSuccess, let root = response.jsonObject,
              let profileObj = root["profile"] as? [String: Any] else {
            return .failure(
                message: response.errorMessage ?? "Không thể cập nhật hồ sơ gốc người lao động.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        let profile = Self.parseWorkerProfileSummary(profileObj)
        return .success(
            WorkerProfilePatchResult(
                workerId: root.optString("worker_id", defaultValue: profile.workerId),
                version: max(1, root.optInt("version", defaultValue: profile.version)),
                changedFields: root.optStringArray("changed_fields"),
                syncedEntryCount: nil,
                replayed: root.optBool("replayed", defaultValue: false),
                profile: profile
            ),
            statusCode: response.statusCode
        )
    }

    /// `POST /api/direct-entry/worker-profiles/[workerId]/projects` (Step 2 attach; flat `employment_status`, omits bank fields when `state != "provided"`, keeps `recruiter_id` + `collaborator_id` separate, never emits stage IDs, supports PR #101 `TEMPORARY_LOAN`).
    public func attachWorkerProfileToProject(
        workerId: String,
        projectId: String,
        firstWorkDate: String,
        recruiterId: String,
        laborType: String,
        teamId: String? = nil,
        providerType: String? = nil,
        collaboratorId: String? = nil,
        employmentStatus: String = "ON",
        leaveDate: String? = nil,
        leaveReasonText: String? = nil,
        generalNote: String? = nil,
        payment: WorkerAttachPaymentInput? = nil,
        submissionState: String = "SUBMITTED",
        assignmentKind: String? = nil,
        loanHomeEntryId: String? = nil,
        isBorrowedId: Bool = false,
        borrowedHolderFullName: String? = nil,
        borrowedHolderCccd: String? = nil,
        idempotencyKey: String
    ) async -> MiniBiApiResult<WorkerProfileAttachResult> {
        let cleanWorkerId = workerId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanWorkerId.isEmpty else {
            return .failure(
                message: "Thiếu mã định danh hồ sơ gốc người lao động.",
                httpStatus: 400,
                errorCode: "WORKER_PROFILE_ID_REQUIRED"
            )
        }
        let cleanProjectId = projectId.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanRecruiterId = recruiterId.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanLaborType = laborType.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let isoFirstWorkDate = DirectEntryContract.normalizeIsoDate(firstWorkDate),
              !cleanProjectId.isEmpty,
              !cleanRecruiterId.isEmpty,
              !cleanLaborType.isEmpty else {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["ATTACH_PAYLOAD_INVALID"]
                    ?? "Dữ liệu gắn dự án không hợp lệ.",
                httpStatus: 400,
                errorCode: "ATTACH_PAYLOAD_INVALID"
            )
        }

        let normalizedEmpStatus: String = {
            let s = employmentStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            return ["ON", "UNCONFIRMED", "OFF"].contains(s) ? s : "ON"
        }()
        let normalizedSubState: String = {
            let s = submissionState.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            return ["SUBMITTED", "DRAFT"].contains(s) ? s : "SUBMITTED"
        }()

        let normalizedAssignmentKind: String? = {
            guard let raw = assignmentKind?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
                return nil
            }
            return raw.uppercased()
        }()
        if let kind = normalizedAssignmentKind, kind != "STANDARD" && kind != "TEMPORARY_LOAN" {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["ASSIGNMENT_KIND_INVALID"]
                    ?? "Hình thức điều động không hợp lệ hoặc tính năng điều động tăng cường đang tạm ẩn.",
                httpStatus: 400,
                errorCode: "ASSIGNMENT_KIND_INVALID"
            )
        }

        let normalizedProviderLower = providerType?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let cleanCollabTrimmed = collaboratorId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasActiveCollaborator = !cleanCollabTrimmed.isEmpty && cleanCollabTrimmed != "__system_vendor__"
        let cleanLoanHomeEntryId = loanHomeEntryId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if normalizedAssignmentKind == "TEMPORARY_LOAN" {
            if normalizedProviderLower == "vendor"
                || normalizedProviderLower == "ctv"
                || normalizedProviderLower == "hrp_ctv"
                || hasActiveCollaborator {
                return .failure(
                    message: BackendHttpClient.codeMessagesVi["LOAN_INTERNAL_HRP_ONLY"]
                        ?? "Mượn tạm chỉ áp dụng cho người lao động nội bộ HRP.",
                    httpStatus: 400,
                    errorCode: "LOAN_INTERNAL_HRP_ONLY"
                )
            }
            guard normalizedEmpStatus == "ON" else {
                return .failure(
                    message: BackendHttpClient.codeMessagesVi["LOAN_REQUIRES_ACTIVE_STATUS"]
                        ?? "Chỉ có thể tạo đợt mượn tạm khi người lao động đang ở trạng thái Đang làm.",
                    httpStatus: 400,
                    errorCode: "LOAN_REQUIRES_ACTIVE_STATUS"
                )
            }
            guard !cleanLoanHomeEntryId.isEmpty else {
                return .failure(
                    message: BackendHttpClient.codeMessagesVi["LOAN_HOME_ENTRY_REQUIRED"]
                        ?? "Vui lòng chọn hồ sơ dự án gốc đang hoạt động để mượn tạm.",
                    httpStatus: 400,
                    errorCode: "LOAN_HOME_ENTRY_REQUIRED"
                )
            }
        }

        if isBorrowedId {
            if let err = DirectEntryContract.validateBorrowedHolderFields(
                name: borrowedHolderFullName,
                cccd: borrowedHolderCccd
            ) {
                return .failure(
                    message: err.message,
                    httpStatus: 400,
                    errorCode: err.errorCode
                )
            }
        }

        var body: [String: Any] = [
            "project_id": cleanProjectId,
            "first_work_date": isoFirstWorkDate,
            "recruiter_id": cleanRecruiterId,
            "labor_type": cleanLaborType,
            "employment_status": normalizedEmpStatus,
            "submission_state": normalizedSubState
        ]

        if isBorrowedId,
           let normalizedName = DirectEntryContract.normalizeBorrowedHolderName(borrowedHolderFullName),
           let normalizedCccd = DirectEntryContract.normalizeCccd12(borrowedHolderCccd) {
            body["is_borrowed_id"] = true
            body["borrowed_holder_full_name"] = normalizedName
            body["borrowed_holder_cccd"] = normalizedCccd
        }

        if normalizedAssignmentKind == "TEMPORARY_LOAN" {
            body["assignment_kind"] = "TEMPORARY_LOAN"
            body["loan_home_entry_id"] = cleanLoanHomeEntryId
        } else if normalizedAssignmentKind == "STANDARD" {
            body["assignment_kind"] = "STANDARD"
        }

        if let cleanTeamId = teamId?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanTeamId.isEmpty {
            body["team_id"] = cleanTeamId
        }
        if let rawProvider = providerType?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
           ["hrp", "vendor", "ctv"].contains(rawProvider) {
            body["provider_type"] = rawProvider
        }
        if let cleanCollabId = collaboratorId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !cleanCollabId.isEmpty,
           cleanCollabId != "__system_vendor__" {
            body["collaborator_id"] = cleanCollabId
        }
        if normalizedEmpStatus == "OFF" {
            if let isoLeaveDate = DirectEntryContract.normalizeIsoDate(leaveDate) {
                body["leave_date"] = isoLeaveDate
            }
            if let cleanReason = leaveReasonText?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanReason.isEmpty {
                body["leave_reason_text"] = cleanReason
            }
        }
        if let cleanNote = generalNote?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanNote.isEmpty {
            body["general_note"] = cleanNote
        }
        if let payment {
            let cleanState = payment.state.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let validState = ["omitted", "unknown", "intentionally_blank", "provided"].contains(cleanState) ? cleanState : "omitted"
            if validState != "provided" {
                body["payment"] = ["state": validState]
            } else {
                let accNum = payment.accountNumber?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !accNum.isEmpty && !DirectEntryContract.isValidPaymentAccountNumber(accNum) {
                    return .failure(
                        message: DirectEntryContract.invalidPaymentAccountMessageVi,
                        httpStatus: 400,
                        errorCode: "PAYMENT_DETAILS_INVALID"
                    )
                }
                let bankId = payment.bankId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let bankName = payment.bankName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let holder = payment.accountHolderName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if accNum.isEmpty && bankName.isEmpty && holder.isEmpty {
                    body["payment"] = ["state": "omitted"]
                } else {
                    var payDict: [String: Any] = ["state": "provided"]
                    if !accNum.isEmpty { payDict["account_number"] = accNum }
                    if !bankId.isEmpty { payDict["bank_id"] = bankId }
                    if !bankName.isEmpty { payDict["bank_name"] = bankName }
                    if !holder.isEmpty { payDict["account_holder_name"] = holder }
                    body["payment"] = payDict
                }
            }
        }

        let cleanIdemKey = DirectEntryContract.sanitizeIdempotencyKey(idempotencyKey)
        let encodedWorkerId = cleanWorkerId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanWorkerId
        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/worker-profiles/\(encodedWorkerId)/projects",
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": cleanIdemKey]
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: response.errorMessage ?? "Không thể gắn người lao động vào dự án.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(Self.parseWorkerProfileAttachResult(root), statusCode: response.statusCode)
    }

    /// `GET /api/direct-entry/worker-profiles/[workerId]?include_revisions=true|false`.
    public func fetchWorkerProfileDetail(
        workerId: String,
        includeRevisions: Bool = false
    ) async -> MiniBiApiResult<WorkerProfileDetail> {
        let cleanWorkerId = workerId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanWorkerId.isEmpty else {
            return .failure(
                message: "Thiếu mã định danh hồ sơ gốc người lao động.",
                httpStatus: 400,
                errorCode: "WORKER_PROFILE_ID_REQUIRED"
            )
        }
        let encodedWorkerId = cleanWorkerId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanWorkerId
        let response = await httpClient.request(
            method: "GET",
            path: "/api/direct-entry/worker-profiles/\(encodedWorkerId)",
            queryItems: [URLQueryItem(name: "include_revisions", value: includeRevisions ? "true" : "false")]
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: response.errorMessage ?? "Không tải được chi tiết hồ sơ gốc người lao động.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(Self.parseWorkerProfileDetail(root), statusCode: response.statusCode)
    }

    /// `POST /api/direct-entry/worker-profiles/[workerId]/privileged-edit` (Header-only `Idempotency-Key`, BREAKING #3 masked phone protection).
    public func privilegedEditWorkerProfile(
        workerId: String,
        expectedVersion: Int,
        patch: [String: Any],
        reason: String,
        idempotencyKey: String,
        originalPhone: String? = nil,
        originalPhoneMasked: Bool = false
    ) async -> MiniBiApiResult<WorkerProfilePatchResult> {
        let cleanWorkerId = workerId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanWorkerId.isEmpty else {
            return .failure(
                message: "Thiếu mã định danh hồ sơ gốc người lao động.",
                httpStatus: 400,
                errorCode: "WORKER_PROFILE_ID_REQUIRED"
            )
        }
        let cleanReason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanReason.isEmpty else {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["WORKER_EDIT_REASON_REQUIRED"]
                    ?? "Vui lòng nhập lý do chỉnh sửa hồ sơ gốc.",
                httpStatus: 400,
                errorCode: "WORKER_EDIT_REASON_REQUIRED"
            )
        }
        let sanitizedResult = sanitizeProfilePatch(
            patch,
            allowNationalId: true,
            originalPhone: originalPhone,
            originalPhoneMasked: originalPhoneMasked
        )
        if let errCode = sanitizedResult.errorCode {
            return .failure(
                message: sanitizedResult.errorMessage ?? "Số điện thoại người lao động chưa hợp lệ.",
                httpStatus: 400,
                errorCode: errCode
            )
        }
        let sanitizedPatch = sanitizedResult.patch
        guard !sanitizedPatch.isEmpty else {
            return .failure(
                message: "Không có trường thông tin hợp lệ để chỉnh sửa đặc quyền.",
                httpStatus: 400,
                errorCode: "WORKER_PROFILE_PAYLOAD_INVALID"
            )
        }

        let cleanIdemKey = DirectEntryContract.sanitizeIdempotencyKey(idempotencyKey)
        let encodedWorkerId = cleanWorkerId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanWorkerId
        let body: [String: Any] = [
            "expected_version": max(1, expectedVersion),
            "patch": sanitizedPatch,
            "reason": cleanReason
        ]

        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/worker-profiles/\(encodedWorkerId)/privileged-edit",
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": cleanIdemKey]
        )
        guard response.isSuccess, let root = response.jsonObject,
              let profileObj = root["profile"] as? [String: Any] else {
            return .failure(
                message: response.errorMessage ?? "Chỉnh sửa đặc quyền hồ sơ gốc thất bại.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        let profile = Self.parseWorkerProfileSummary(profileObj)
        return .success(
            WorkerProfilePatchResult(
                workerId: root.optString("worker_id", defaultValue: profile.workerId),
                version: max(1, root.optInt("version", defaultValue: profile.version)),
                changedFields: root.optStringArray("changed_fields"),
                syncedEntryCount: root.optNullableInt("synced_entry_count"),
                replayed: root.optBool("replayed", defaultValue: false),
                profile: profile
            ),
            statusCode: response.statusCode
        )
    }

    /// `GET /api/direct-entry/worker-profiles/notifications?include_resolved=true|false&limit=1..100` (caches 404 per `baseUrl`).
    public func fetchTransferNotifications(
        includeResolved: Bool = false,
        limit: Int = 30
    ) async -> MiniBiApiResult<(items: [WorkerTransferNotificationItem], unreadCount: Int)> {
        let baseUrl = httpClient.baseUrl
        if capabilityCache.isUnavailable(baseUrl: baseUrl) {
            return .failure(
                message: "Máy chủ chưa kích hoạt thông báo điều chuyển NLĐ.",
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }

        let clampedLimit = min(max(limit, 1), 100)
        let response = await httpClient.request(
            method: "GET",
            path: "/api/direct-entry/worker-profiles/notifications",
            queryItems: [
                URLQueryItem(name: "include_resolved", value: includeResolved ? "true" : "false"),
                URLQueryItem(name: "limit", value: String(clampedLimit))
            ]
        )
        if response.isNotFoundEndpoint {
            capabilityCache.markUnavailable(baseUrl: baseUrl)
            return .failure(
                message: "Máy chủ chưa kích hoạt thông báo điều chuyển NLĐ.",
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: response.errorMessage ?? "Không tải được thông báo điều chuyển người lao động.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        capabilityCache.markAvailable(baseUrl: baseUrl)

        let items = root.optObjectArray("items").map { Self.parseWorkerTransferNotificationItem($0) }
        let unreadCount = root.optInt("unread_count", defaultValue: items.filter { !$0.isRead }.count)
        return .success((items: items, unreadCount: unreadCount), statusCode: response.statusCode)
    }

    /// `POST /api/direct-entry/worker-profiles/notifications` with exact 1-key body `{ "notification_id": "<uuid>" }`.
    public func markTransferNotificationRead(notificationId: String) async -> MiniBiApiResult<Int> {
        let cleanId = notificationId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else {
            return .failure(
                message: "Thiếu mã thông báo cần đánh dấu đã đọc.",
                httpStatus: 400,
                errorCode: "WORKER_NOTIFICATION_PAYLOAD_INVALID"
            )
        }
        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/worker-profiles/notifications",
            jsonBody: ["notification_id": cleanId]
        )
        if response.isNotFoundEndpoint {
            capabilityCache.markUnavailable(baseUrl: httpClient.baseUrl)
            return .failure(
                message: "Máy chủ chưa kích hoạt thông báo điều chuyển NLĐ.",
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Không thể đánh dấu đã đọc thông báo điều chuyển.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        let updatedCount = response.jsonObject?.optInt("updated_count", defaultValue: 0) ?? 0
        return .success(updatedCount, statusCode: response.statusCode)
    }

    /// `POST /api/direct-entry/worker-profiles/notifications` with exact 1-key body `{ "mark_all": true }`.
    public func markAllTransferNotificationsRead() async -> MiniBiApiResult<Int> {
        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/worker-profiles/notifications",
            jsonBody: ["mark_all": true]
        )
        if response.isNotFoundEndpoint {
            capabilityCache.markUnavailable(baseUrl: httpClient.baseUrl)
            return .failure(
                message: "Máy chủ chưa kích hoạt thông báo điều chuyển NLĐ.",
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }
        guard response.isSuccess else {
            return .failure(
                message: response.errorMessage ?? "Không thể đánh dấu tất cả thông báo điều chuyển đã đọc.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        let updatedCount = response.jsonObject?.optInt("updated_count", defaultValue: 0) ?? 0
        return .success(updatedCount, statusCode: response.statusCode)
    }

    /// `POST /api/direct-entry/entries/{targetEntryId}/temporary-loan/decision` (PR #101).
    /// Header-only `Idempotency-Key`; strict `z.strictObject` body `{ "decision": "APPROVE" | "REJECT", "note"?: "<trimmed>" }`
    /// with ZERO `"idempotency_key"` in body. Never marks Worker Identity unavailable on domain 404 (`LOAN_TARGET_NOT_FOUND`).
    public func submitTemporaryLoanDecision(
        targetEntryId: String,
        decision: String,
        note: String? = nil,
        idempotencyKey: String
    ) async -> MiniBiApiResult<TemporaryLoanDecisionResult> {
        let cleanTargetEntryId = targetEntryId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTargetEntryId.isEmpty else {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["LOAN_TARGET_ENTRY_INVALID"]
                    ?? "Hồ sơ dự án mượn tạm cần xác nhận không hợp lệ.",
                httpStatus: 400,
                errorCode: "LOAN_TARGET_ENTRY_INVALID"
            )
        }

        let normalizedDecision = decision.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard normalizedDecision == "APPROVE" || normalizedDecision == "REJECT" else {
            return .failure(
                message: BackendHttpClient.codeMessagesVi["LOAN_DECISION_INVALID"]
                    ?? "Quyết định xử lý yêu cầu mượn tạm không hợp lệ.",
                httpStatus: 400,
                errorCode: "LOAN_DECISION_INVALID"
            )
        }

        var body: [String: Any] = [
            "decision": normalizedDecision
        ]
        if let rawNote = note {
            let trimmedNote = rawNote.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedNote.isEmpty {
                let hasControlChars = trimmedNote.unicodeScalars.contains { $0.value < 0x20 || $0.value == 0x7F }
                if trimmedNote.count > 1000 || hasControlChars {
                    return .failure(
                        message: BackendHttpClient.codeMessagesVi["LOAN_NOTE_INVALID"]
                            ?? "Ghi chú xử lý mượn tạm không hợp lệ hoặc vượt quá độ dài cho phép.",
                        httpStatus: 400,
                        errorCode: "LOAN_NOTE_INVALID"
                    )
                }
                body["note"] = trimmedNote
            }
        }

        let cleanIdemKey = DirectEntryContract.sanitizeIdempotencyKey(idempotencyKey)
        let encodedTargetId = cleanTargetEntryId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanTargetEntryId
        let response = await httpClient.request(
            method: "POST",
            path: "/api/direct-entry/entries/\(encodedTargetId)/temporary-loan/decision",
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": cleanIdemKey]
        )
        // NEVER mark Worker Identity unavailable on domain 404 (`LOAN_TARGET_NOT_FOUND`).
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: response.errorMessage ?? "Không thể xử lý yêu cầu mượn tạm người lao động.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(Self.parseTemporaryLoanDecisionResult(root), statusCode: response.statusCode)
    }

    /// `GET /api/direct-entry/session` — parses `actor.can_manage_worker_review_holds` (default `false`) and canonical session metadata.
    public func fetchDirectEntrySession() async -> MiniBiApiResult<(
        appUserId: String,
        allowedWorkerTabs: [String],
        canManageWorkerReviewHolds: Bool,
        capabilities: [String],
        selfRecruiterSuggestion: String?
    )> {
        let response = await httpClient.request(method: "GET", path: "/api/direct-entry/session")
        guard response.isSuccess, let root = response.jsonObject,
              let actorObj = root["actor"] as? [String: Any] else {
            return .failure(
                message: response.errorMessage ?? "Không tải được phiên Direct Entry.",
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        let appUserId = actorObj.optString("app_user_id")
        let allowedTabs = MiniBiUser.sanitizeAllowedWorkerTabs(actorObj.optStringArray("allowed_worker_tabs"))
        let canManageHolds = actorObj.optBool("can_manage_worker_review_holds", defaultValue: false)
        let capabilities = actorObj.optStringArray("capabilities")
        let suggestion = actorObj.optNullableString("self_recruiter_suggestion")
        return .success(
            (
                appUserId: appUserId,
                allowedWorkerTabs: allowedTabs,
                canManageWorkerReviewHolds: canManageHolds,
                capabilities: capabilities,
                selfRecruiterSuggestion: suggestion
            ),
            statusCode: response.statusCode
        )
    }

    // MARK: - Phase 4 Worker Identity & PR #101 Temporary Loan Parsers

    public static func parseLoanHomeCandidates(_ obj: [String: Any]) -> [WorkerLoanHomeCandidate] {
        obj.optObjectArray("loan_home_candidates").compactMap { item in
            let entryId = item.optString("entry_id", "id")
            guard !entryId.isEmpty else { return nil }
            return WorkerLoanHomeCandidate(
                entryId: entryId,
                employeeCode: item.optString("employee_code", "ma_nld"),
                projectId: item.optString("project_id"),
                projectName: item.optString("project_name", "project_display"),
                firstWorkDate: item.optString("first_work_date")
            )
        }
    }

    public static func parseTemporaryLoanDecisionResult(_ root: [String: Any]) -> TemporaryLoanDecisionResult {
        let obj = (root["data"] as? [String: Any]) ?? root
        return TemporaryLoanDecisionResult(
            decision: obj.optString("decision").uppercased(),
            changed: obj.optBool("changed", defaultValue: false),
            replayed: obj.optBool("replayed", defaultValue: false),
            alreadyConfirmed: Self.optNullableBool(obj, "already_confirmed"),
            alreadyRejected: Self.optNullableBool(obj, "already_rejected"),
            targetEntryId: obj.optString("target_entry_id"),
            homeEntryId: obj.optString("home_entry_id"),
            homeProjectName: obj.optString("home_project_name"),
            targetProjectName: obj.optString("target_project_name"),
            intakeConfirmationStatus: obj.optString("intake_confirmation_status", defaultValue: "CONFIRMED").uppercased(),
            countsForRecruitmentKpi: obj.optBool("counts_for_recruitment_kpi", defaultValue: false),
            duplicateKpiSuppressed: obj.optBool("duplicate_kpi_suppressed", defaultValue: false),
            notificationsResolvedCount: obj.optInt("notifications_resolved_count", defaultValue: 0)
        )
    }

    public static func parseWorkerProfileEpisodeSummary(_ obj: [String: Any]) -> WorkerProfileEpisodeSummary {
        WorkerProfileEpisodeSummary(
            entryId: obj.optString("entry_id", "id"),
            employeeCode: obj.optString("employee_code", "ma_nld"),
            projectId: obj.optString("project_id"),
            projectName: obj.optString("project_name", "project_display"),
            firstWorkDate: obj.optString("first_work_date"),
            submissionId: obj.optString("submission_id"),
            submissionState: obj.optString("submission_state", defaultValue: "SUBMITTED"),
            employmentStatus: obj.optString("employment_status", defaultValue: "ON").uppercased(),
            laborType: obj.optString("labor_type"),
            providerType: obj.optString("provider_type", defaultValue: "hrp"),
            recruiterId: obj.optString("recruiter_id"),
            teamId: obj.optNullableString("team_id"),
            version: max(1, obj.optInt("version", defaultValue: 1)),
            createdAt: obj.optString("created_at"),
            isBorrowedId: obj.optBool("is_borrowed_id", defaultValue: false),
            borrowedHolderFullName: obj.optNullableString("borrowed_holder_full_name"),
            borrowedHolderCccdMasked: obj.optNullableString("borrowed_holder_cccd_masked")
        )
    }

    public static func parseWorkerProfileSummary(_ obj: [String: Any]) -> WorkerProfileSummary {
        let actionsObj = obj["allowed_actions"] as? [String: Any]
        let allowedActions = WorkerIdentityAllowedActions(
            canIntakeEdit: actionsObj?.optBool("can_intake_edit", defaultValue: false) ?? false,
            canPrivilegedEdit: actionsObj?.optBool("can_privileged_edit", defaultValue: false) ?? false,
            canPrivilegedEditCccd: actionsObj?.optBool("can_privileged_edit_cccd", defaultValue: false) ?? false,
            canAttachProject: actionsObj?.optBool("can_attach_project", defaultValue: false) ?? false
        )
        let activeEpisodes = obj.optObjectArray("active_episodes").map { Self.parseWorkerProfileEpisodeSummary($0) }
        let phone = obj.optNullableString("phone")
        let phoneMasked = HrpMaskedPhone.isMasked(
            phone,
            phoneMaskedFlag: obj.optBool("phone_masked", "phoneMasked", defaultValue: false)
        )
        let loanHomeCandidates = Self.parseLoanHomeCandidates(obj)
        return WorkerProfileSummary(
            workerId: obj.optString("worker_id", "id"),
            workerCode: obj.optString("worker_code"),
            identityStatus: obj.optString("identity_status", defaultValue: "VERIFIED"),
            displayName: obj.optString("display_name"),
            dateOfBirth: obj.optNullableString("date_of_birth"),
            gender: obj.optNullableString("gender"),
            phone: phone,
            phoneMasked: phoneMasked,
            address: obj.optNullableString("address"),
            nationalIdKind: obj.optNullableString("national_id_kind"),
            nationalId: obj.optNullableString("national_id"),
            nationalIdMasked: obj.optNullableString("national_id_masked"),
            cccdRef: obj.optNullableString("cccd_ref"),
            nationalIdIssuedAt: obj.optNullableString("national_id_issued_at"),
            nationalIdIssuedPlace: obj.optNullableString("national_id_issued_place"),
            version: max(1, obj.optInt("version", defaultValue: 1)),
            cccdLocked: obj.optBool("cccd_locked", defaultValue: false),
            createdAt: obj.optString("created_at"),
            updatedAt: obj.optString("updated_at"),
            allowedActions: allowedActions,
            episodeCount: obj.optInt("episode_count", defaultValue: activeEpisodes.count),
            activeEpisodes: activeEpisodes,
            loanHomeCandidates: loanHomeCandidates,
            piiRedacted: obj.optBool("pii_redacted", "piiRedacted", defaultValue: false),
            createdByDisplayName: obj.optNullableString("created_by_display_name", "createdByDisplayName")
        )
    }

    private static func flattenSnapshotDict(_ raw: Any?) -> [String: String] {
        guard let dict = raw as? [String: Any] else { return [:] }
        var result: [String: String] = [:]
        for (k, v) in dict {
            if v is NSNull { continue }
            if let s = v as? String {
                result[k] = s
            } else if let b = v as? Bool {
                result[k] = b ? "true" : "false"
            } else if let n = v as? NSNumber {
                result[k] = n.stringValue
            }
        }
        return result
    }

    public static func parseWorkerProfileRevision(_ obj: [String: Any]) -> WorkerProfileRevision {
        WorkerProfileRevision(
            revisionId: obj.optString("revision_id", "id"),
            version: max(1, obj.optInt("version", "revision_no", defaultValue: 1)),
            sourceFlow: obj.optString("source_flow", "edit_channel"),
            actorUserId: obj.optNullableString("actor_user_id", "actor_app_user_id"),
            actorDisplayName: obj.optNullableString("actor_display_name"),
            changedFields: obj.optStringArray("changed_fields"),
            beforeSnapshot: flattenSnapshotDict(obj["before_snapshot"]),
            afterSnapshot: flattenSnapshotDict(obj["after_snapshot"]),
            reasonId: obj.optNullableString("reason_id"),
            reasonNote: obj.optNullableString("reason_note", "reason"),
            createdAt: obj.optString("created_at")
        )
    }

    public static func parseWorkerProfileDetail(_ root: [String: Any]) -> WorkerProfileDetail {
        let obj = (root["profile"] as? [String: Any])
            ?? (root["data"] as? [String: Any])
            ?? root
        let actionsObj = obj["allowed_actions"] as? [String: Any]
        let allowedActions = WorkerIdentityAllowedActions(
            canIntakeEdit: actionsObj?.optBool("can_intake_edit", defaultValue: false) ?? false,
            canPrivilegedEdit: actionsObj?.optBool("can_privileged_edit", defaultValue: false) ?? false,
            canPrivilegedEditCccd: actionsObj?.optBool("can_privileged_edit_cccd", defaultValue: false) ?? false,
            canAttachProject: actionsObj?.optBool("can_attach_project", defaultValue: false) ?? false
        )
        let episodes = obj.optObjectArray("episodes").map { Self.parseWorkerProfileEpisodeSummary($0) }
        let revisions: [WorkerProfileRevision]? = {
            guard let rawRevs = obj["revisions"], !(rawRevs is NSNull), let arr = rawRevs as? [[String: Any]] else {
                return nil
            }
            return arr.map { Self.parseWorkerProfileRevision($0) }
        }()
        let workerId = obj.optString("worker_id", "id")
        let phone = obj.optNullableString("phone")
        let phoneMasked = HrpMaskedPhone.isMasked(
            phone,
            phoneMaskedFlag: obj.optBool("phone_masked", "phoneMasked", defaultValue: false)
        )
        let loanHomeCandidates = Self.parseLoanHomeCandidates(obj)
        return WorkerProfileDetail(
            workerId: workerId,
            requestedWorkerId: obj.optNullableString("requested_worker_id") ?? workerId,
            mergedFromWorkerId: obj.optNullableString("merged_from_worker_id"),
            workerCode: obj.optString("worker_code"),
            identityStatus: obj.optString("identity_status", defaultValue: "VERIFIED"),
            displayName: obj.optString("display_name"),
            dateOfBirth: obj.optNullableString("date_of_birth"),
            gender: obj.optNullableString("gender"),
            phone: phone,
            phoneMasked: phoneMasked,
            address: obj.optNullableString("address"),
            nationalIdKind: obj.optNullableString("national_id_kind"),
            nationalId: obj.optNullableString("national_id"),
            nationalIdMasked: obj.optNullableString("national_id_masked"),
            cccdRef: obj.optNullableString("cccd_ref"),
            nationalIdIssuedAt: obj.optNullableString("national_id_issued_at"),
            nationalIdIssuedPlace: obj.optNullableString("national_id_issued_place"),
            version: max(1, obj.optInt("version", defaultValue: 1)),
            cccdLocked: obj.optBool("cccd_locked", defaultValue: false),
            createdAt: obj.optString("created_at"),
            updatedAt: obj.optString("updated_at"),
            allowedActions: allowedActions,
            episodeCount: obj.optInt("episode_count", defaultValue: episodes.count),
            episodes: episodes,
            revisions: revisions,
            loanHomeCandidates: loanHomeCandidates,
            piiRedacted: obj.optBool("pii_redacted", "piiRedacted", defaultValue: false),
            createdByDisplayName: obj.optNullableString("created_by_display_name", "createdByDisplayName")
        )
    }

    public static func parseWorkerSearchHit(_ obj: [String: Any]) -> WorkerSearchHit {
        let linked: Bool? = (obj["worker_account_linked"] as? Bool)
        let canReset: Bool? = (obj["can_reset_worker_password"] as? Bool)
        let phone = obj.optNullableString("phone")
        let phoneMasked = HrpMaskedPhone.isMasked(
            phone,
            phoneMaskedFlag: obj.optBool("phone_masked", "phoneMasked", defaultValue: false)
        )
        return WorkerSearchHit(
            workerId: obj.optString("worker_id", "id"),
            workerCode: obj.optString("worker_code"),
            identityStatus: obj.optString("identity_status", defaultValue: "VERIFIED"),
            displayName: obj.optString("display_name"),
            dateOfBirth: obj.optNullableString("date_of_birth"),
            gender: obj.optNullableString("gender"),
            phone: phone,
            phoneMasked: phoneMasked,
            address: obj.optNullableString("address"),
            nationalIdKind: obj.optNullableString("national_id_kind"),
            nationalId: obj.optNullableString("national_id"),
            nationalIdMasked: obj.optNullableString("national_id_masked"),
            cccdRef: obj.optNullableString("cccd_ref"),
            version: max(1, obj.optInt("version", defaultValue: 1)),
            cccdLocked: obj.optBool("cccd_locked", defaultValue: false),
            workerAccountId: obj.optNullableString("worker_account_id"),
            workerAccountLinked: linked,
            canResetWorkerPassword: canReset,
            workerAccountState: obj.optNullableString("worker_account_state"),
            episodeCount: obj.optInt("episode_count", defaultValue: 0),
            activeEpisodeCount: obj.optNullableInt("active_episode_count"),
            offEpisodeCount: obj.optNullableInt("off_episode_count"),
            matchedVia: obj.optString("matched_via", defaultValue: "NAME").uppercased(),
            matchedEntryId: obj.optNullableString("matched_entry_id"),
            createdAt: obj.optString("created_at"),
            updatedAt: obj.optString("updated_at")
        )
    }

    public static func parseWorkerTransferNotificationItem(_ obj: [String: Any]) -> WorkerTransferNotificationItem {
        WorkerTransferNotificationItem(
            notificationId: obj.optString("notification_id", "id"),
            eventKey: obj.optString("event_key"),
            workerId: obj.optString("worker_id"),
            workerDisplayName: obj.optString("worker_display_name"),
            sourceEntryId: obj.optString("source_entry_id"),
            sourceProjectId: obj.optString("source_project_id"),
            sourceProjectName: obj.optString("source_project_name"),
            targetEntryId: obj.optString("target_entry_id"),
            targetProjectId: obj.optString("target_project_id"),
            actionSummary: obj.optString("action_summary"),
            deepLinkPath: obj.optString("deep_link_path"),
            channelState: obj.optString("channel_state"),
            readAt: obj.optNullableString("read_at"),
            resolvedAt: obj.optNullableString("resolved_at"),
            resolutionReason: obj.optNullableString("resolution_reason"),
            createdAt: obj.optString("created_at"),
            notificationKind: obj.optNullableString("notification_kind"),
            targetProjectName: obj.optNullableString("target_project_name"),
            targetFirstWorkDate: DirectEntryContract.normalizeValidCalendarIsoDate(obj.optNullableString("target_first_work_date"))
        )
    }

    public static func parseWorkerProfileAttachResult(_ root: [String: Any]) -> WorkerProfileAttachResult {
        let conflictObj = root["conflicting_episode"] as? [String: Any]
        let conflictingEpisode: WorkerAttachConflictingEpisode? = conflictObj.map { c in
            WorkerAttachConflictingEpisode(
                entryId: c.optString("entry_id"),
                projectId: c.optString("project_id"),
                projectName: c.optString("project_name")
            )
        }
        return WorkerProfileAttachResult(
            outcome: root.optString("outcome", defaultValue: "CREATED"),
            created: root.optBool("created", defaultValue: false),
            replayed: root.optBool("replayed", defaultValue: false),
            workerId: root.optString("worker_id"),
            workerCode: root.optString("worker_code"),
            entryId: root.optNullableString("entry_id"),
            employeeCode: root.optNullableString("employee_code"),
            submissionId: root.optNullableString("submission_id"),
            submissionState: root.optString("submission_state", defaultValue: "SUBMITTED"),
            projectId: root.optString("project_id"),
            firstWorkDate: root.optString("first_work_date"),
            visible: root.optBool("visible", defaultValue: true),
            intakeConfirmationStatus: root.optNullableString("intake_confirmation_status")?.uppercased(),
            intakeConfirmedAt: root.optNullableString("intake_confirmed_at"),
            transferSourceEntryId: root.optNullableString("transfer_source_entry_id"),
            conflictingEpisode: conflictingEpisode,
            reconciliationHoldId: root.optNullableString("reconciliation_hold_id"),
            assignmentKind: root.optNullableString("assignment_kind"),
            loanHomeEntryId: root.optNullableString("loan_home_entry_id"),
            loanHomeProjectName: root.optNullableString("loan_home_project_name"),
            countsForRecruitmentKpi: Self.optNullableBool(root, "counts_for_recruitment_kpi"),
            activeLoanOutProjectName: root.optNullableString("active_loan_out_project_name"),
            pendingLoanTargetEntryId: root.optNullableString("pending_loan_target_entry_id"),
            pendingLoanTargetProjectName: root.optNullableString("pending_loan_target_project_name"),
            isBorrowedId: root.optBool("is_borrowed_id", defaultValue: false),
            borrowedHolderFullName: root.optNullableString("borrowed_holder_full_name"),
            borrowedHolderCccdMasked: root.optNullableString("borrowed_holder_cccd_masked")
        )
    }

    // MARK: - Parser

    public static func parseCccdReviewItem(_ obj: [String: Any], fallbackIndex: Int) -> CccdReviewItem {
        let entryIdUuid = obj.optString("entry_id", "id")
        let entryId = obj.optInt64("entry_id", "id") ?? Int64(fallbackIndex + 1)
        let entryVersion = obj.optInt("entry_version", "version", defaultValue: 1)
        let rawEmp = obj.optString("employee_code", "ma_nld", "worker_code")
        let maNld = WorkerItem.isUuidLike(rawEmp) ? "" : rawEmp
        let hoTen = obj.optString("ho_ten", "entered_display_name", "display_name", "full_name")
        let duAn = obj.optString("du_an", "project_display", "project_name")
        let quanLy = obj.optString("quan_ly", "manager_name")
        let nguoiTuyen = obj.optString("nguoi_tuyen", "recruiter_display", "recruiter_name")
        let reviewStatus = obj.optString("review_status", "reconciliation_status", "status", defaultValue: "PENDING_QR")
        let enteredCccd = obj.optString("entered_cccd", "entered_national_id", "so_cccd")
        let qrObj = obj["qr_extracted_payload"] as? [String: Any]
        let qrCccd = obj.optString("qr_cccd", "qr_national_id", defaultValue: qrObj?.optString("cccd_12", "national_id") ?? "")
        let frontUrl = obj.optNullableString("front_preview_url", "cccd_front_preview_path", "cccd_front_url")
        let backUrl = obj.optNullableString("back_preview_url", "cccd_back_preview_path", "cccd_back_url")

        let compRaw = obj.optObjectArray("comparisons").ifEmpty(obj.optObjectArray("comparison"))
        var comparisons: [CccdComparisonRow] = compRaw.map { c in
            CccdComparisonRow(
                field: c.optString("field", "key", defaultValue: UUID().uuidString),
                label: c.optString("label", "title", defaultValue: "Trường thông tin"),
                enteredValue: c.optString("entered_value", "entered"),
                qrValue: c.optString("qr_value", "qr"),
                status: c.optString("status", defaultValue: "MATCH")
            )
        }

        if comparisons.isEmpty {
            comparisons = [
                CccdComparisonRow(
                    field: "so_cccd",
                    label: "Số CCCD",
                    enteredValue: enteredCccd,
                    qrValue: qrCccd,
                    status: (!enteredCccd.isEmpty && enteredCccd == qrCccd) ? "MATCH" : "DIFFERENT"
                ),
                CccdComparisonRow(
                    field: "ho_ten",
                    label: "Họ và tên",
                    enteredValue: hoTen,
                    qrValue: qrObj?.optString("full_name", "display_name") ?? "",
                    status: "MATCH"
                )
            ]
        }

        return CccdReviewItem(
            entryId: entryId,
            entryIdUuid: entryIdUuid.isEmpty ? String(entryId) : entryIdUuid,
            entryVersion: entryVersion,
            maNld: maNld,
            hoTen: hoTen,
            duAn: duAn,
            quanLy: quanLy,
            nguoiTuyen: nguoiTuyen,
            reviewStatus: reviewStatus,
            enteredCccd: enteredCccd,
            qrCccd: qrCccd,
            frontPreviewUrl: frontUrl,
            backPreviewUrl: backUrl,
            comparisons: comparisons
        )
    }
}

private extension String {
    func ifEmpty(_ fallback: @autoclosure () -> String) -> String {
        isEmpty ? fallback() : self
    }
}

private extension Array {
    func ifEmpty(_ fallback: @autoclosure () -> [Element]) -> [Element] {
        isEmpty ? fallback() : self
    }
}
