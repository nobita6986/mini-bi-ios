import Foundation

// MARK: - Backend HTTP Response & Client
// Mirrors Android's `data/BackendHttpClient.kt` 100%

public struct BackendHttpResponse: @unchecked Sendable {
    public let statusCode: Int
    public let headers: [AnyHashable: Any]
    public let rawData: Data
    public let rawBody: String
    public let jsonObject: [String: Any]?
    public let errorCode: String?
    public let errorMessage: String?

    public var isSuccess: Bool {
        (200...299).contains(statusCode)
    }

    /// True when HTTP 404 indicates an unimplemented or disabled endpoint
    /// (including `text/html` 404 where `errorCode == nil`), distinct from domain 404s like
    /// `CARE_CYCLE_NOT_FOUND`, `CONVERSATION_NOT_FOUND`, `CHANNEL_ACCOUNT_NOT_FOUND`, `CONTACT_NOT_FOUND`,
    /// `LOAN_TARGET_NOT_FOUND`, `DISPUTE_NOT_FOUND`, `PERSON_NOT_FOUND`, or `WORKER_PROFILE_NOT_FOUND`.
    public var isNotFoundEndpoint: Bool {
        statusCode == 404 && (
            errorCode == nil
                || errorCode!.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || errorCode!.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "NOT_FOUND"
        )
    }

    /// True when HTTP 403 indicates Partner/CTV account closure on the internal HRP BI app.
    public var isPartnerClosureForbidden: Bool {
        statusCode == 403 && ["ACCOUNT_NOT_AVAILABLE", "AUTH_LOGIN_MODE_MISMATCH"].contains(
            (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        )
    }

    public init(
        statusCode: Int,
        headers: [AnyHashable: Any] = [:],
        rawData: Data = Data(),
        rawBody: String = "",
        jsonObject: [String: Any]? = nil,
        errorCode: String? = nil,
        errorMessage: String? = nil
    ) {
        self.statusCode = statusCode
        self.headers = headers
        self.rawData = rawData
        self.rawBody = rawBody
        self.jsonObject = jsonObject
        self.errorCode = errorCode
        self.errorMessage = errorMessage
    }
}

public final class BackendHttpClient: @unchecked Sendable {
    public static let shared = BackendHttpClient()

    public let cookieStore: KeychainCookieStore
    public let sseSession: URLSession
    private let apiSession: URLSession
    private let presignedSession: URLSession
    private let redirectDelegate = CrossOriginRedirectSanitizingDelegate()
    private let lock = NSLock()
    private var baseUrlInternal: String
    private let enforceHttps: Bool

    /// Client-forged authority headers that must NEVER be emitted to the backend.
    public static let forbiddenAuthorityHeaders: Set<String> = [
        "x-app-user-id",
        "x-actor-id",
        "x-auth-subject",
        "x-user-id",
        "x-capabilities",
        "x-scope",
        "x-authority-source",
        "x-department-id",
        "x-department-key",
        "x-approver-id"
    ]

    /// Strips any forbidden authority headers (and `Content-Type` on bodyless `DELETE` requests).
    public static func sanitizeAdditionalHeaders(
        _ headers: [String: String],
        method: String = "GET",
        hasBody: Bool = false
    ) -> [String: String] {
        let stripContentType = method.uppercased() == "DELETE" && !hasBody
        var sanitized: [String: String] = [:]
        for (key, value) in headers {
            let normalized = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !normalized.isEmpty, !forbiddenAuthorityHeaders.contains(normalized) else {
                continue
            }
            if stripContentType && normalized == "content-type" {
                continue
            }
            sanitized[key] = value
        }
        return sanitized
    }

    public static let codeMessagesVi: [String: String] = [
        "UNAUTHENTICATED": "Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.",
        "AUTH_UNAUTHENTICATED": "Phiên đăng nhập không hợp lệ hoặc đã hết hạn.",
        "AUTH_REQUEST_INVALID": "Vui lòng nhập đầy đủ tài khoản (email) và mật khẩu hợp lệ.",
        "AUTH_INVALID_CREDENTIALS": "Sai thông tin đăng nhập. Vui lòng kiểm tra lại tài khoản và mật khẩu.",
        "AUTH_LOGIN_MODE_MISMATCH": "Ứng dụng HRP BI chỉ hỗ trợ tài khoản nhân sự nội bộ HRP. Tài khoản Đối tác (Vendor/CTV) không còn đăng nhập được tại đây.",
        "ACCOUNT_NOT_AVAILABLE": "Tài khoản không còn khả dụng trên ứng dụng HRP BI. Vui lòng kiểm tra lại tài khoản nhân sự nội bộ HRP.",
        "AUTH_UNAVAILABLE": "Hệ thống xác thực tạm thời không khả dụng. Vui lòng thử lại sau.",
        "SESSION_EXPIRED": "Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.",
        "ACTOR_NOT_AVAILABLE": "Tài khoản hiện không khả dụng hoặc chưa được kích hoạt.",
        "CSRF_ORIGIN_MISMATCH": "Yêu cầu bị từ chối do không hợp lệ nguồn gốc phiên. Vui lòng tải lại.",
        "INVALID_CREDENTIALS": "Thông tin đăng nhập không hợp lệ.",
        "PENDING_ACCESS": "Tài khoản đang chờ cấp quyền truy cập hệ thống.",
        "ACCOUNT_INACTIVE": "Tài khoản hiện không hoạt động.",
        "FORBIDDEN": "Bạn không có quyền thực hiện thao tác này.",
        "INSUFFICIENT_SCOPE": "Tài khoản không có phạm vi dữ liệu cho thao tác này.",
        "ORIGIN_MISMATCH": "Yêu cầu bị từ chối do sai nguồn Origin.",
        "CSRF_REJECTED": "Yêu cầu bị từ chối do kiểm tra bảo mật Origin/CSRF.",
        "VERSION_CONFLICT": "Dữ liệu đã được cập nhật bởi phiên khác. Vui lòng tải lại.",
        "OPTIMISTIC_LOCK_CONFLICT": "Phiên bản hồ sơ đã thay đổi trên máy chủ. Đã tải lại bản mới nhất.",
        "WORK_REPORT_VERSION_CONFLICT": "Báo cáo đã được cập nhật ở phiên làm việc khác. Đã tải lại phiên bản mới nhất.",
        "WORK_REPORT_DEADLINE_PASSED": "Đã quá hạn nộp báo cáo.",
        "WORK_REPORT_ACCESS_DENIED": "Kỳ báo cáo này không còn ở trạng thái hiệu lực nộp (đợt giao đã thu hồi) hoặc bạn không có quyền thực hiện thao tác này.",
        "WORK_REPORT_SUBMISSION_DENIED": "Kỳ báo cáo này thuộc đợt giao đã thu hồi hoặc không còn hiệu lực nộp.",
        "WORK_REPORT_CAPABILITY_DENIED": "Tài khoản không có quyền thực hiện thao tác báo cáo công việc này.",
        "WORK_REPORT_SCOPE_DENIED": "Tài khoản không có phạm vi dữ liệu cho nhóm hoặc nhân sự này.",
        "WORKER_DIRECTORY_DENIED": "Tài khoản chưa được phân quyền xem danh sách người lao động ở phạm vi này.",
        "DUPLICATE_CCCD_CONFIRMATION_REQUIRED": "Phát hiện CCCD đã tồn tại trên hệ thống. Vui lòng xác nhận trước khi gửi chính thức.",
        "INVALID_NATIONAL_ID": "Số CCCD phải gồm đúng 12 chữ số hợp lệ.",
        "NATIONAL_ID_INVALID": "Số CCCD/CMND phải gồm đúng 9 hoặc 12 chữ số.",
        "NATIONAL_ID_DUPLICATE": "Số CCCD/CMND bị trùng trong cùng nhóm dòng nhập.",
        "WORKER_ACTIVE_EPISODE_EXISTS": "CCCD đã có hồ sơ làm việc đang hoạt động. Hãy kết thúc hồ sơ cũ trước khi tạo đợt làm việc mới.",
        "WORKER_EPISODE_REOPEN_FORBIDDEN": "Không thể mở lại hồ sơ đã kết thúc. Hãy tạo một đợt làm việc mới.",
        "PORTRAIT_PROMOTION_PENDING": "Tệp đính kèm đang được máy chủ đồng bộ hoàn tất. Hãy bấm Lưu lại một lần nữa (không tạo trùng hồ sơ).",
        "RECRUITER_MEMBERSHIP_INVALID": "Người tuyển chưa có nhóm/nguồn tuyển hợp lệ cho ngày bắt đầu làm việc.",
        "PROJECT_NOT_ACTIVE": "Dự án đã chọn không còn hoạt động trong danh mục máy chủ.",
        "RECRUITER_NOT_ACTIVE": "Người tuyển đã chọn không còn hoạt động trong danh mục máy chủ.",
        "BANK_NOT_ACTIVE": "Ngân hàng đã chọn không còn hoạt động trong danh mục máy chủ.",
        "OFF_REQUIRES_DATE_AND_REASON": "Trạng thái Đã nghỉ bắt buộc có ngày nghỉ và lý do nghỉ việc.",
        "GENDER_VOCABULARY_INVALID": "Giới tính không thuộc danh mục cho phép.",
        "BATCH_INVALID": "Máy chủ từ chối dữ liệu hồ sơ. Vui lòng kiểm tra lại các trường bắt buộc và danh mục.",
        "PHOTO_INVALID": "Ảnh chụp từ camera chưa đúng chuẩn hệ thống. Vui lòng bấm Chấm công để chụp lại ảnh và thử lại.",
        "PHOTO_HASH_MISMATCH": "Ảnh chấm công bị lỗi dữ liệu khi gửi qua mạng. Vui lòng chụp lại ảnh và bấm chấm công thử lại.",
        "BODY_TOO_LARGE": "Ảnh chấm công có dung lượng quá lớn. Vui lòng chụp lại ảnh và bấm chấm công thử lại.",
        "CAPTURED_AT_FUTURE": "Giờ ghi nhận trên máy đang nhanh hơn giờ máy chủ. Vui lòng bấm làm mới giờ chuẩn rồi chấm công thử lại.",
        "CAPTURED_AT_INVALID": "Thời điểm chụp ảnh chưa hợp lệ. Vui lòng chụp lại ảnh và bấm chấm công thử lại.",
        "ATTENDANCE_TIME_TOKEN_INVALID": "Mốc giờ chuẩn cần được làm mới. Vui lòng bấm làm mới giờ chuẩn phía trên rồi chấm công thử lại.",
        "ATTENDANCE_TIME_TOKEN_EXPIRED": "Mốc giờ chuẩn đã hết hạn. Vui lòng bấm làm mới giờ chuẩn phía trên rồi chấm công thử lại.",
        "ATTENDANCE_TIME_TOKEN_ACTOR_MISMATCH": "Phiên giờ chuẩn không khớp tài khoản hiện tại. Vui lòng bấm làm mới giờ chuẩn rồi chấm công thử lại.",
        "ATTENDANCE_TIME_ELAPSED_INVALID": "Ảnh chụp đã để chờ quá 24 giờ chưa gửi. Vui lòng chụp ảnh mới và bấm chấm công thử lại.",
        "ATTENDANCE_TIME_MISMATCH": "Đồng hồ thiết bị lệch so với giờ chuẩn máy chủ. Vui lòng bấm làm mới giờ chuẩn rồi chấm công thử lại.",
        "ATTENDANCE_SYNC_WINDOW_EXPIRED": "Lượt chấm công ngoại tuyến này đã quá hạn 7 ngày đồng bộ. Vui lòng chấm công lượt mới và thử lại.",
        "GPS_COORDINATES_INVALID": "Tín hiệu vị trí GPS chưa ổn định. Vui lòng bấm làm mới GPS rồi chấm công thử lại.",
        "GPS_ACCURACY_INVALID": "Độ chính xác GPS chưa đạt yêu cầu. Vui lòng bấm làm mới GPS ở nơi thoáng sóng rồi thử lại.",
        "IDEMPOTENCY_KEY_INVALID": "Mã định danh phiên gửi không hợp lệ. Vui lòng thử lại.",
        "IDEMPOTENCY_CONFLICT": "Phiên gửi bị trùng mã định danh với dữ liệu khác. Vui lòng thử lại.",
        "CONTENT_TYPE_INVALID": "Dữ liệu ảnh gửi lên bị gián đoạn. Vui lòng chụp lại ảnh và bấm chấm công thử lại.",
        "ATTENDANCE_REQUEST_INVALID": "Dữ liệu chấm công gửi lên chưa đầy đủ. Vui lòng chụp lại ảnh, kiểm tra GPS và thử lại.",
        "ATTENDANCE_CONFIG_REQUIRED": "Hệ thống chấm công trên máy chủ đang bảo trì cấu hình. Vui lòng thử lại sau ít phút.",
        "ATTENDANCE_UNAVAILABLE": "Hệ thống chấm công đang bận tạm thời. Vui lòng thử lại sau ít phút.",
        "FILE_TOO_LARGE": "Tệp đính kèm vượt quá dung lượng tối đa 10 MB.",
        "UNSUPPORTED_MEDIA_TYPE": "Định dạng tệp không được hỗ trợ (chỉ nhận JPG, PNG, WEBP hoặc PDF).",
        "LEAVE_SHARED_ACCOUNT_FORBIDDEN": "Tài khoản dùng chung (như tài khoản Marketing chung) không thuộc đối tượng quản lý nghỉ phép cá nhân.",
        "LEAVE_IDEMPOTENCY_KEY_INVALID": "Mã định danh yêu cầu không hợp lệ. Vui lòng thử lại.",
        "LEAVE_IDEMPOTENCY_FINGERPRINT_MISMATCH": "Yêu cầu bị trùng mã phiên cũ với nội dung khác. Vui lòng thử lại.",
        "LEAVE_REASON_INVALID": "Lý do hoặc ghi chú không hợp lệ (tối đa 2.000 ký tự).",
        "LEAVE_REASON_REQUIRED": "Lý do hoặc ghi chú không hợp lệ (tối đa 2.000 ký tự).",
        "LEAVE_REQUEST_DAYS_INVALID": "Danh sách ngày xin nghỉ không hợp lệ. Vui lòng chọn từ 1 đến 120 dòng ngày/buổi nghỉ hợp lệ.",
        "LEAVE_REQUEST_YEAR_OUT_OF_RANGE": "Ngày xin nghỉ phải thuộc năm nghiệp vụ hiện hành.",
        "LEAVE_REQUEST_DUPLICATE_DATE": "Không được chọn trùng cùng ngày và buổi nghỉ trong cùng một đơn xin nghỉ.",
        "LEAVE_DATE_SESSION_CONFLICT": "Trong cùng một ngày chỉ được tách tối đa 1 buổi Sáng + 1 buổi Chiều với 2 loại nghỉ khác nhau (hoặc chọn Cả ngày nếu cùng loại nghỉ).",
        "LEAVE_TYPE_INVALID": "Loại ngày nghỉ không hợp lệ.",
        "LEAVE_TYPE_LIMIT_EXCEEDED": "Số ngày nghỉ theo loại đã chọn vượt giới hạn tối đa cho phép trên mỗi đơn (Nghỉ tang/cưới tối đa 3 ngày/đơn; Nghỉ ốm/không lương tối đa 7 ngày/đơn).",
        "LEAVE_REQUEST_OVERLAP": "Ngày hoặc buổi xin nghỉ bị trùng với một đơn đang chờ duyệt hoặc đã được duyệt.",
        "LEAVE_INSUFFICIENT_BALANCE": "Số dư Phép năm khả dụng không đủ cho các ngày đăng ký loại Phép năm. Vui lòng chuyển phần ngày vượt sang Nghỉ không lương hoặc loại nghỉ phù hợp.",
        "LEAVE_REQUEST_NOT_FOUND": "Không tìm thấy đơn xin nghỉ phép.",
        "LEAVE_REQUEST_OWNERSHIP_FORBIDDEN": "Bạn chỉ được phép rút đơn xin nghỉ phép của chính mình.",
        "LEAVE_ROW_VERSION_CONFLICT": "Dữ liệu vừa được cập nhật bởi thao tác khác. Hệ thống đã làm mới, vui lòng kiểm tra và thử lại.",
        "LEAVE_INVALID_STATE_TRANSITION": "Trạng thái đơn hiện tại không cho phép thực hiện thao tác này.",
        "LEAVE_APPROVAL_FORBIDDEN": "Bạn không có thẩm quyền duyệt hoặc xử lý đơn nghỉ phép này.",
        "LEAVE_SELF_APPROVAL_FORBIDDEN": "Người duyệt không được tự duyệt hoặc tự hủy đơn nghỉ phép của chính mình.",
        "LEAVE_DECISION_INVALID": "Quyết định xử lý đơn không hợp lệ.",
        "LEAVE_FILTER_INVALID": "Bộ lọc truy vấn không hợp lệ.",
        "LEAVE_ADMIN_FORBIDDEN": "Bạn không có quyền truy cập khu vực cấu hình quản trị nghỉ phép.",
        "LEAVE_POLICY_ADMIN_FORBIDDEN": "Chỉ Admin hoặc Ban Giám đốc mới có quyền cập nhật chính sách nghỉ phép.",
        "LEAVE_POLICY_EXPIRY_INVALID": "Ngày/tháng hết hạn phép tồn năm trước không hợp lệ (tháng 1–12, ngày 1–31).",
        "LEAVE_TARGET_USER_NOT_FOUND": "Không tìm thấy tài khoản nhân sự cần cấu hình.",
        "LEAVE_PROFILE_INVALID": "Thông tin cấu hình hồ sơ nghỉ phép không hợp lệ.",
        "LEAVE_PROFILE_WORK_START_DATE_REQUIRED": "Nhân sự Thử việc hoặc Chính thức bắt buộc phải có Ngày bắt đầu làm việc.",
        "LEAVE_PROFILE_OFFICIAL_DATE_INVALID": "Ngày lên chính thức không hợp lệ (phải từ ngày bắt đầu làm việc trở đi).",
        "LEAVE_SENIORITY_CONFIG_FORBIDDEN": "Chỉ Admin hoặc Ban Giám đốc mới được cấu hình ngày và số phép tăng thâm niên tiếp theo.",
        "LEAVE_DEPARTMENT_APPROVER_ADMIN_FORBIDDEN": "Chỉ Admin hoặc Ban Giám đốc mới được cấu hình người duyệt bộ phận Marketing / IT / Kế toán.",
        "LEAVE_UNIT_KIND_INVALID": "Đơn vị / bộ phận không hợp lệ.",
        "LEAVE_APPROVER_USER_NOT_FOUND": "Không tìm thấy tài khoản người duyệt hoặc tài khoản đang bị vô hiệu hóa.",
        "LEAVE_MODULE_GRANT_ADMIN_FORBIDDEN": "Chỉ Full Admin mới có quyền cấp hoặc thu hồi quyền nội bộ phân hệ nghỉ phép.",
        "LEAVE_MODULE_GRANT_INVALID": "Thông tin cấp quyền nội bộ không hợp lệ.",
        "LEAVE_MODULE_GRANT_NOT_FOUND": "Không tìm thấy bản ghi quyền nội bộ đang hiệu lực để thu hồi.",
        "LEAVE_YEAR_INVALID": "Năm nghiệp vụ nghỉ phép không hợp lệ.",
        "LEAVE_OPENING_ROWS_INVALID": "Danh sách dòng số dư đầu kỳ không hợp lệ (tối đa 300 dòng mỗi lần áp dụng).",
        "LEAVE_CARRY_OVER_EXPIRY_NOT_CONFIGURED": "Chưa cấu hình ngày hết hạn phép chuyển năm. Vui lòng cấu hình Chính sách nghỉ phép trước khi nhập phép tồn năm trước.",
        "LEAVE_OPENING_BATCH_VALIDATION_FAILED": "Lô số dư đầu kỳ còn dòng lỗi. Vui lòng xem trước và xử lý hết lỗi trước khi áp dụng.",
        "LEAVE_REPORT_FORBIDDEN": "Bạn không có quyền xem hoặc xuất Báo cáo chốt công & phép tháng.",
        "LEAVE_REPORT_YEAR_MONTH_INVALID": "Kỳ báo cáo tháng không hợp lệ (định dạng YYYY-MM).",
        "LEAVE_REPORT_EXPORT_LIMIT_EXCEEDED": "Số lượng dòng báo cáo vượt quá giới hạn xuất một lần (5.000 nhân sự). Vui lòng lọc theo bộ phận hoặc từ khóa.",
        "LEAVE_REPORT_EXPORT_INCOMPLETE": "Dữ liệu báo cáo thay đổi trong lúc xuất. Vui lòng thử xuất lại.",
        "LEAVE_UNAVAILABLE": "Hệ thống quản lý nghỉ phép tạm thời không khả dụng. Vui lòng thử lại sau.",
        "ATTENDANCE_EXPLANATION_ACCESS_DENIED": "Tài khoản không thuộc diện gửi hoặc tra cứu giải trình chấm công.",
        "ATTENDANCE_EXPLANATION_SUBMIT_DENIED": "Tài khoản không có quyền gửi giải trình chấm công.",
        "ATTENDANCE_EXPLANATION_APPROVAL_ACCESS_DENIED": "Bạn không có quyền truy cập hộp thư duyệt giải trình chấm công.",
        "ATTENDANCE_EXPLANATION_DECIDE_DENIED": "Bạn không thuộc thẩm quyền duyệt giải trình này.",
        "ATTENDANCE_EXPLANATION_DECISION_DENIED": "Bạn không có quyền xử lý giải trình chấm công này.",
        "ATTENDANCE_EXPLANATION_SELF_APPROVAL_FORBIDDEN": "Không được tự duyệt giải trình chấm công của chính mình.",
        "ATTENDANCE_EXPLANATION_NOT_FOUND": "Không tìm thấy giải trình chấm công tương ứng.",
        "ATTENDANCE_EXPLANATION_ALREADY_SUBMITTED": "Mốc chấm công này đã có giải trình. Mỗi mốc chỉ được gửi giải trình một lần.",
        "ATTENDANCE_EXPLANATION_ALREADY_EXISTS": "Mốc chấm công này đã có giải trình (mỗi mốc trong ngày chỉ được gửi 1 giải trình).",
        "ATTENDANCE_EXPLANATION_SLOT_NOT_ELIGIBLE": "Mốc chấm công này không ở trạng thái thiếu chấm hoặc ngoài khung cho phép để gửi giải trình.",
        "ATTENDANCE_EXPLANATION_SLOT_INVALID": "Mốc chấm công cần giải trình không hợp lệ.",
        "ATTENDANCE_EXPLANATION_DATE_INVALID": "Ngày nghiệp vụ giải trình không hợp lệ.",
        "ATTENDANCE_EXPLANATION_DATE_FUTURE": "Chưa thể gửi giải trình cho ngày làm việc trong tương lai.",
        "ATTENDANCE_EXPLANATION_FUTURE_DATE_NOT_ALLOWED": "Không thể gửi giải trình cho ngày trong tương lai.",
        "ATTENDANCE_EXPLANATION_APPROVER_UNCONFIGURED": "Chưa cấu hình người duyệt cho bộ phận/nhóm của bạn. Vui lòng liên hệ Nhân sự hoặc Admin.",
        "ATTENDANCE_EXPLANATION_REASON_INVALID": "Lý do giải trình phải từ 3 đến 500 ký tự.",
        "ATTENDANCE_EXPLANATION_NOTE_INVALID": "Ghi chú phản hồi không được vượt quá 500 ký tự.",
        "ATTENDANCE_EXPLANATION_DECISION_INVALID": "Quyết định duyệt giải trình không hợp lệ.",
        "ATTENDANCE_EXPLANATION_VERSION_CONFLICT": "Giải trình đã được cập nhật bởi phiên làm việc khác. Dữ liệu đã được tải lại.",
        "ATTENDANCE_EXPLANATION_STATE_INVALID": "Giải trình đã được xử lý trước đó và không còn ở trạng thái chờ duyệt.",
        "ATTENDANCE_EXPLANATION_ALREADY_DECIDED": "Giải trình đã được xử lý trước đó và không còn ở trạng thái chờ duyệt.",
        "ATTENDANCE_REPORT_UNAVAILABLE": "Dịch vụ giải trình chấm công tạm thời gián đoạn. Vui lòng thử lại sau.",
        "WORKER_NATIONAL_ID_INVALID": "Số CCCD không hợp lệ (phải gồm đúng 12 chữ số hợp lệ).",
        "BORROWED_HOLDER_NAME_REQUIRED": "Vui lòng nhập họ tên người cho mượn CCCD.",
        "BORROWED_HOLDER_CCCD_INVALID": "Số CCCD người cho mượn phải gồm đúng 12 chữ số hợp lệ (giữ nguyên số 0 ở đầu).",
        "WORKER_PROFILE_ACCESS_DENIED": "Hồ sơ gốc này thuộc dự án khác nên bạn chưa thể xem chi tiết hoặc chỉnh sửa thông tin cá nhân tại bước này. Hãy gắn người lao động vào dự án trước rồi cập nhật sau nếu cần.",
        "WORKER_IDENTITY_ACCESS_DENIED": "Tài khoản không có quyền tra cứu định danh người lao động.",
        "WORKER_IDENTITY_INTAKE_DENIED": "Tài khoản không có quyền tạo hoặc cập nhật hồ sơ gốc trong luồng cấp mới.",
        "WORKER_IDENTITY_REVIEW_REQUIRED": "Hồ sơ CCCD này đang cần rà soát/đối soát trước khi tiếp tục.",
        "WORKER_DUPLICATE_EPISODE": "Người lao động đã có đợt làm việc trùng dự án và ngày bắt đầu này.",
        "WORKER_CCCD_IMMUTABLE_IN_INTAKE": "Không thể sửa số CCCD trong luồng cấp mới. Vui lòng dùng quyền chỉnh sửa đặc quyền.",
        "WORKER_CCCD_LOCKED_BY_ACCOUNT": "Số CCCD đã gắn với tài khoản người lao động và đang bị khóa chỉnh sửa.",
        "WORKER_PROFILE_MULTI_EPISODE_EDIT_DENIED": "Hồ sơ gốc đã có nhiều đợt làm việc; bạn không có quyền sửa trực tiếp thông tin định danh.",
        "WORKER_IDENTITY_DUPLICATE_CCCD": "Số CCCD này đã thuộc về một hồ sơ gốc người lao động khác.",
        "WORKER_PRIVILEGED_EDIT_DENIED": "Bạn không có quyền chỉnh sửa đặc quyền hồ sơ gốc người lao động.",
        "WORKER_EDIT_REASON_REQUIRED": "Vui lòng nhập lý do khi khôi phục hoặc chỉnh sửa trạng thái nghỉ việc.",
        "WORKER_PROFILE_NOT_FOUND": "Không tìm thấy hồ sơ gốc người lao động tương ứng.",
        "ATTACH_PAYLOAD_INVALID": "Dữ liệu gắn dự án không hợp lệ. Vui lòng kiểm tra lại các trường bắt buộc.",
        "PROJECT_SCOPE_DENIED": "Bạn không có phạm vi thao tác trên dự án đã chọn.",
        "CLIENT_AUTHORITY_FIELD_FORBIDDEN": "Yêu cầu chứa trường phân quyền không hợp lệ từ ứng dụng.",
        "COLLABORATOR_REQUIRED": "Nguồn tuyển CTV bắt buộc phải chọn Cộng tác viên.",
        "PAYMENT_DETAILS_INVALID": "Thông tin tài khoản ngân hàng không hợp lệ.",
        "WORKER_PROFILE_PAYLOAD_INVALID": "Dữ liệu hồ sơ gốc người lao động không hợp lệ.",
        "WORKER_SEARCH_QUERY_INVALID": "Từ khóa tìm kiếm người lao động không hợp lệ.",
        "WORKER_IDENTITY_SERVICE_UNAVAILABLE": "Dịch vụ định danh người lao động tạm thời gián đoạn. Vui lòng thử lại sau.",
        "WORKER_NOTIFICATION_QUERY_INVALID": "Tham số truy vấn thông báo điều chuyển không hợp lệ.",
        "WORKER_NOTIFICATION_PAYLOAD_INVALID": "Dữ liệu đánh dấu thông báo điều chuyển không hợp lệ.",
        // CRM PR #99
        "TARGET_PROJECT_REQUIRED": "Vui lòng chọn dự án mục tiêu trước khi bàn giao hoặc ghi nhận hồ sơ.",
        "HANDOFF_NOT_PENDING": "Phiếu bàn giao này không còn ở trạng thái chờ xử lý. Hệ thống đã cập nhật trạng thái mới nhất.",
        "MISMATCH_NOT_PENDING": "Báo sai lệch hồ sơ này đã được xử lý trước đó và không còn chờ duyệt.",
        "DISPUTE_OPEN_CANNOT_ACKNOWLEDGE": "Hồ sơ đang có tranh chấp đang mở, chưa thể xác nhận hoàn tất bàn giao.",
        "DISPUTE_QLDA_ALREADY_RESPONDED": "Quản lý dự án đã phản hồi tranh chấp này trước đó.",
        "CRM_VALIDATION_ERROR": "Dữ liệu CRM chưa hợp lệ. Vui lòng kiểm tra lại các trường bắt buộc.",
        "CRM_FORBIDDEN": "Bạn không có quyền thực hiện thao tác CRM này.",
        "CRM_NOT_FOUND": "Không tìm thấy dữ liệu CRM tương ứng.",
        "DISALLOWED_AUTHORITY_HEADER": "Yêu cầu chứa tiêu đề phân quyền không hợp lệ từ ứng dụng.",
        "PAYLOAD_TOO_LARGE": "Dữ liệu gửi lên vượt quá dung lượng cho phép.",
        "CARE_CYCLE_NOT_FOUND": "Không tìm thấy hồ sơ chăm sóc CRM tương ứng.",
        "DISPUTE_NOT_FOUND": "Không tìm thấy hồ sơ tranh chấp CRM tương ứng.",
        "PERSON_NOT_FOUND": "Không tìm thấy hồ sơ ứng viên/cá nhân CRM tương ứng.",
        "INVALID_QUERY": "Tham số lọc hoặc tìm kiếm không hợp lệ. Vui lòng kiểm tra lại.",
        // Masked Phone & Temporary Loan PR #101
        "WORKER_PHONE_INVALID": "Số điện thoại người lao động chưa hợp lệ. Vui lòng nhập đúng SĐT Việt Nam hoặc để trống để giữ nguyên.",
        "ASSIGNMENT_KIND_INVALID": "Hình thức điều động không hợp lệ hoặc tính năng điều động tăng cường đang tạm ẩn.",
        "LOAN_HOME_ENTRY_INVALID": "Hồ sơ dự án gốc dùng để mượn tạm không hợp lệ.",
        "LOAN_INTERNAL_HRP_ONLY": "Mượn tạm chỉ áp dụng cho người lao động nội bộ HRP.",
        "LOAN_REQUIRES_ACTIVE_STATUS": "Chỉ có thể tạo đợt mượn tạm khi người lao động đang ở trạng thái Đang làm.",
        "LOAN_HOME_ENTRY_REQUIRED": "Vui lòng chọn hồ sơ dự án gốc đang hoạt động để mượn tạm.",
        "LOAN_HOME_ENTRY_NOT_ACTIVE": "Hồ sơ dự án gốc không còn ở trạng thái Đang làm nên không thể mượn tạm.",
        "LOAN_HOME_ENTRY_AMBIGUOUS": "Người lao động có nhiều hồ sơ gốc đang hoạt động. Vui lòng chọn rõ dự án gốc muốn mượn tạm.",
        "LOAN_ALREADY_ACTIVE_AT_PROJECT": "Người lao động hiện đã có hồ sơ đang làm tại dự án này.",
        "LOAN_TARGET_ENTRY_INVALID": "Hồ sơ dự án mượn tạm cần xác nhận không hợp lệ.",
        "LOAN_DECISION_INVALID": "Quyết định xử lý yêu cầu mượn tạm không hợp lệ.",
        "LOAN_NOTE_INVALID": "Ghi chú xử lý mượn tạm không hợp lệ hoặc vượt quá độ dài cho phép.",
        "LOAN_APPROVAL_DENIED": "Bạn không có thẩm quyền duyệt hoặc từ chối yêu cầu mượn tạm này.",
        "LOAN_TARGET_NOT_FOUND": "Không tìm thấy yêu cầu mượn tạm tương ứng.",
        "LOAN_ALREADY_CONFIRMED": "Yêu cầu mượn tạm này đã được xác nhận trước đó.",
        "LOAN_ALREADY_REJECTED": "Yêu cầu mượn tạm này đã bị từ chối trước đó.",
        // PR #104 forward-compat & Mục 10.4
        "WORKER_CLOSED_EPISODE_OVERLAP": "Khoảng thời gian làm việc bị trùng với một đợt đã nghỉ việc trước đó của người lao động.",
        "CRM_ADS_LOCKED": "Trạng thái nguồn Ads của hồ sơ này đã bị khóa chỉnh sửa.",
        "RECRUITMENT_POST_ACTOR_PHONE_REQUIRED": "Bạn cần cập nhật Số điện thoại trong Hồ sơ cá nhân trước khi đăng tin tuyển dụng.",
        "LOAN_ZERO_KPI_RECRUITER_LOCKED": "Người tuyển của đợt mượn tạm đã được khóa (không tính KPI).",
        "INTAKE_PENDING_CANNOT_OFFBOARD": "Hồ sơ cấp mới đang chờ xác nhận, chưa thể cho nghỉ việc.",
        "WORKER_EXPORT_ROW_LIMIT_EXCEEDED": "Số lượng dòng xuất danh sách người lao động vượt quá giới hạn cho phép. Vui lòng thu hẹp bộ lọc.",
        "SALARY_ADVANCE_QUERY_INVALID": "Tham số lọc danh sách tạm ứng chưa hợp lệ.",
        "SALARY_ADVANCE_BANK_ACCOUNT_MISSING": "Người lao động chưa có thông tin tài khoản ngân hàng.",
        "SALARY_ADVANCE_BANK_ACCOUNT_NOT_SELF_OWNED": "Chủ tài khoản ngân hàng không trùng khớp với họ tên người lao động.",
        "SALARY_ADVANCE_WORKER_INELIGIBLE_STATUS": "Trạng thái làm việc của người lao động không đủ điều kiện tạm ứng.",
        "SALARY_ADVANCE_WORKER_MULTI_PROJECT_ON": "Người lao động đang có nhiều đợt làm việc hoạt động đồng thời.",
        "SALARY_ADVANCE_WORKER_DUPLICATE_CCCD": "Số CCCD của người lao động đang bị trùng hoặc cần đối soát.",
        "SALARY_ADVANCE_WORKER_VENDOR_RECRUITED": "Tạm ứng không áp dụng cho người lao động thuộc nguồn đối tác (Vendor).",
        "SALARY_ADVANCE_PROJECT_INACTIVE": "Dự án này hiện không còn hoạt động để tạo đơn tạm ứng.",
        "SALARY_ADVANCE_PROJECT_ACCOUNTANT_UNASSIGNED": "Dự án chưa được phân công kế toán xử lý tạm ứng.",
        "SALARY_ADVANCE_STATE_CONFLICT": "Trạng thái đơn tạm ứng đã thay đổi trước đó. Vui lòng tải lại để cập nhật.",
        "SALARY_ADVANCE_VERSION_CONFLICT": "Đơn tạm ứng vừa được cập nhật ở phiên khác. Vui lòng tải lại.",
        "SALARY_ADVANCE_EVIDENCE_MIME_INVALID": "Định dạng ảnh chứng từ chuyển khoản không hợp lệ (chỉ hỗ trợ JPG, PNG, WEBP).",
        "SALARY_ADVANCE_EVIDENCE_SIZE_INVALID": "Dung lượng ảnh chứng từ vượt quá giới hạn cho phép.",
        "SALARY_ADVANCE_EVIDENCE_CHECKSUM_INVALID": "Mã kiểm tra (checksum) của ảnh chứng từ không khớp. Vui lòng tải lại.",
        "SALARY_ADVANCE_EVIDENCE_CONTENT_INVALID": "Nội dung tệp chứng từ không hợp lệ hoặc bị hỏng.",
        "SALARY_ADVANCE_WORKER_PORTRAIT_MISSING": "Người lao động chưa có ảnh chân dung theo yêu cầu tạm ứng.",
        "SALARY_ADVANCE_EXPORT_LIMIT_EXCEEDED": "Số lượng đơn tạm ứng vượt quá giới hạn xuất một lần. Vui lòng thu hẹp bộ lọc.",
        // CRM Mobile Đợt 2 — Omnichannel Inbox Zalo OA & Fanpage
        "CRM_WINDOW_EXPIRED": "Đã hết cửa sổ chat tự do (7 ngày). Vui lòng gửi lời mời ZNS để mở lại hội thoại.",
        "ZNS_TEMPLATE_NOT_CONFIGURED": "Kênh Zalo OA chưa cấu hình Mã mẫu ZNS mời tư vấn.",
        "ZNS_PHONE_NOT_AVAILABLE": "Hồ sơ chưa có số điện thoại hợp lệ để gửi lời mời ZNS.",
        "CRM_CONVERSATION_MESSAGE_IMMUTABLE": "Tin nhắn đã ghi nhận không thể chỉnh sửa hoặc xóa.",
        "CHANNEL_ACCOUNT_NOT_FOUND": "Không tìm thấy kênh kết nối Zalo OA / Fanpage.",
        "CONVERSATION_NOT_FOUND": "Không tìm thấy hội thoại.",
        "CONTACT_NOT_FOUND": "Không tìm thấy thông tin liên hệ khách hàng.",
        "CHANNEL_ACCOUNT_CONFLICT": "Kênh này đã tồn tại.",
        "CONVERSATION_ALREADY_CLAIMED": "Hội thoại này vừa được nhân sự khác nhận xử lý.",
        "CONVERSATION_ALREADY_ASSIGNED": "Hội thoại này đã được giao cho nhân sự khác.",
        "CHANNEL_INACTIVE": "Kênh Zalo OA / Fanpage này đang bị tạm dừng.",
        "ZALO_CS_SEND_FAILED": "Zalo OA từ chối tin nhắn. Vui lòng kiểm tra cửa sổ chat hoặc token.",
        "ZALO_ZNS_SEND_FAILED": "Gửi thẻ ZNS qua Zalo OA thất bại. Vui lòng kiểm tra mẫu ZNS hoặc SĐT.",
        "FACEBOOK_SEND_FAILED": "Facebook Messenger từ chối tin nhắn. Vui lòng kiểm tra cửa sổ chat hoặc Page Token.",
        "CHANNEL_TRANSPORT_ERROR": "Không kết nối được tới máy chủ Zalo OA / Facebook.",
        "CHANNEL_SEND_FAILED": "Gửi tin nhắn qua kênh thất bại. Vui lòng thử lại.",
        "CHANNEL_TOKEN_MISSING": "Kênh chưa được cấu hình Access Token.",
        "CRM_TOKEN_CRYPTO_NOT_CONFIGURED": "Máy chủ chưa cấu hình khóa mã hóa token kênh.",
        "CRM_TOKEN_DECRYPT_FAILED": "Không giải mã được token kênh. Vui lòng liên hệ Quản trị viên.",
        // PR #142 — BoD/Admin Episode Deletion, Asset Handover & Self-Approver Skip Reason
        "EPISODE_HAS_SALARY_ADVANCES": "Không thể xóa đợt làm việc đã phát sinh yêu cầu ứng lương.",
        "EPISODE_HAS_ACTIVE_LOAN": "Không thể xóa đợt làm việc đang có điều động tăng cường hoạt động.",
        "EPISODE_HAS_PAYROLL_RECORDS": "Không thể xóa đợt làm việc đã phát sinh dữ liệu chấm công hoặc bảng lương.",
        "EPISODE_DELETE_REASON_INVALID": "Vui lòng nhập lý do xóa đợt làm việc từ 3 đến 500 ký tự.",
        "EPISODE_DELETE_FORBIDDEN": "Bạn không có quyền xóa đợt làm việc này.",
        "EPISODE_ALREADY_DELETED": "Đợt làm việc này đã được xóa trước đó.",
        "EPISODE_VERSION_CONFLICT": "Dữ liệu đợt làm việc vừa thay đổi. Hệ thống đã tải lại phiên bản mới nhất.",
        "EPISODE_NOT_FOUND": "Không tìm thấy đợt làm việc cần xóa hoặc đợt làm việc không còn tồn tại.",
        "EPISODE_NOT_SUBMITTED": "Chỉ có thể xóa đợt làm việc đã hoàn tất gửi lên hệ thống.",
        "EPISODE_DELETE_INVALID_INPUT": "Thông tin yêu cầu xóa đợt làm việc không hợp lệ. Vui lòng kiểm tra lại lý do xóa.",
        "EPISODE_DELETE_UNAVAILABLE": "Chức năng xóa đợt làm việc hiện chưa khả dụng. Vui lòng thử lại sau.",
        "SALARY_ADVANCE_MESSAGE_REQUIRED": "Vui lòng nhập nội dung yêu cầu bổ sung thông tin (1–2.000 ký tự).",
        "SALARY_ADVANCE_REASON_REQUIRED": "Vui lòng nhập lý do từ chối hoặc yêu cầu chụp lại chứng từ (1–1.000 ký tự).",
        "SALARY_ADVANCE_REASON_TOO_LONG": "Lý do không được vượt quá 1.000 ký tự.",
        "SALARY_ADVANCE_WORKER_PORTRAIT_MISSING": "Hồ sơ NLĐ hiện chưa có ảnh chân dung để đối chiếu chứng từ tiền mặt. Vui lòng cập nhật ảnh chân dung NLĐ trước khi xác nhận đã đối chiếu.",
        "SALARY_ADVANCE_PORTRAIT_LOCK_INVALID": "Thông tin đối chiếu ảnh chân dung NLĐ không hợp lệ với loại chứng từ đã tải lên.",
        "SELF_REQUESTER_IS_APPROVER": "Người đề xuất là cấp duyệt bước này"
    ]

    public init(
        baseUrl: String? = nil,
        cookieStore: KeychainCookieStore = KeychainCookieStore(),
        enforceHttps: Bool = AppEnvironmentConfig.current.enforceHttps,
        protocolClasses: [AnyClass]? = nil
    ) {
        let defaultUrl = baseUrl ?? AppEnvironmentConfig.current.defaultBaseUrl
        self.cookieStore = cookieStore
        self.enforceHttps = enforceHttps
        self.baseUrlInternal = Self.normalizeBaseUrl(defaultUrl, enforceHttps: enforceHttps)
            ?? AppEnvironmentConfig.current.defaultBaseUrl

        let apiConfig = URLSessionConfiguration.ephemeral
        apiConfig.timeoutIntervalForRequest = 30
        apiConfig.timeoutIntervalForResource = 60
        apiConfig.httpShouldSetCookies = false
        if let protocolClasses {
            apiConfig.protocolClasses = protocolClasses
        }
        self.apiSession = URLSession(configuration: apiConfig, delegate: redirectDelegate, delegateQueue: nil)

        let sseConfig = URLSessionConfiguration.ephemeral
        sseConfig.timeoutIntervalForRequest = 300
        sseConfig.timeoutIntervalForResource = 3600
        sseConfig.httpShouldSetCookies = false
        if let protocolClasses {
            sseConfig.protocolClasses = protocolClasses
        }
        self.sseSession = URLSession(configuration: sseConfig)

        let presignedConfig = URLSessionConfiguration.ephemeral
        presignedConfig.timeoutIntervalForRequest = 60
        presignedConfig.timeoutIntervalForResource = 120
        presignedConfig.httpShouldSetCookies = false
        if let protocolClasses {
            presignedConfig.protocolClasses = protocolClasses
        }
        self.presignedSession = URLSession(configuration: presignedConfig)
    }

    public var baseUrl: String {
        lock.lock()
        defer { lock.unlock() }
        return baseUrlInternal
    }

    @discardableResult
    public func setBaseUrl(_ rawUrl: String) -> Bool {
        guard let normalized = Self.normalizeBaseUrl(rawUrl, enforceHttps: enforceHttps) else {
            return false
        }
        lock.lock()
        baseUrlInternal = normalized
        lock.unlock()
        return true
    }

    // MARK: - URL Normalization & Origin Extraction

    public static func normalizeBaseUrl(_ rawInput: String, enforceHttps: Bool = true) -> String? {
        var trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if !trimmed.contains("://") {
            trimmed = "https://\(trimmed)"
        }
        guard let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(),
              !host.isEmpty
        else {
            return nil
        }

        if enforceHttps && scheme != "https" {
            return nil
        }
        if scheme != "https" && scheme != "http" {
            return nil
        }

        var result = "\(scheme)://\(host)"
        if let port = components.port {
            let isDefault = (scheme == "https" && port == 443) || (scheme == "http" && port == 80)
            if !isDefault {
                result += ":\(port)"
            }
        }

        var path = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if path.lowercased() == "api" {
            path = ""
        } else if path.lowercased().hasSuffix("/api") {
            path = String(path.dropLast(4)).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        if !path.isEmpty {
            result += "/\(path)"
        }
        return result
    }

    public static func extractOrigin(from url: URL) -> String? {
        guard let scheme = url.scheme?.lowercased(),
              let host = url.host?.lowercased(),
              !host.isEmpty
        else {
            return nil
        }
        if let port = url.port {
            let isDefault = (scheme == "https" && port == 443) || (scheme == "http" && port == 80)
            if !isDefault {
                return "\(scheme)://\(host):\(port)"
            }
        }
        return "\(scheme)://\(host)"
    }

    public static func resolvedAppClientHeaders(
        infoDictionary: [String: Any]? = Bundle.main.infoDictionary,
        bundleIdentifier: String? = Bundle.main.bundleIdentifier
    ) -> [String: String] {
        let info = infoDictionary ?? [:]
        let displayVersion = (info["APP_DISPLAY_VERSION"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let shortVersion = (info["CFBundleShortVersionString"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let appVersion = (displayVersion?.isEmpty == false ? displayVersion : nil)
            ?? (shortVersion?.isEmpty == false ? shortVersion : nil)
            ?? "1.1.7"

        let bundleVersion = (info["CFBundleVersion"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let appBuild = (bundleVersion?.isEmpty == false ? bundleVersion : nil)
            ?? AppEnvironmentConfig.current.buildNumber

        let rawBundleId = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines)
        let appId = (rawBundleId?.isEmpty == false ? rawBundleId : nil)
            ?? "com.aistudio.minibi.hrpbia"

        return [
            "X-App-Version": appVersion,
            "X-App-Build": appBuild,
            "X-App-Id": appId
        ]
    }

    private func applyAppClientHeaders(to req: inout URLRequest) {
        for (key, value) in Self.resolvedAppClientHeaders() {
            req.setValue(value, forHTTPHeaderField: key)
        }
    }

    /// Strips credential and app identity headers when HTTP redirect crosses to a different origin (e.g. R2).
    public static func sanitizedCrossOriginRedirectRequest(
        originalUrl: URL?,
        redirectedRequest: URLRequest
    ) -> URLRequest {
        let originalOrigin = originalUrl.flatMap { extractOrigin(from: $0) }
        let redirectedOrigin = redirectedRequest.url.flatMap { extractOrigin(from: $0) }
        guard originalOrigin != redirectedOrigin else {
            return redirectedRequest
        }
        var sanitized = redirectedRequest
        let sensitiveHeaders: Set<String> = [
            "cookie",
            "authorization",
            "origin",
            "x-app-version",
            "x-app-build",
            "x-app-id"
        ]
        if let fields = redirectedRequest.allHTTPHeaderFields {
            for key in fields.keys {
                if sensitiveHeaders.contains(key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) {
                    sanitized.setValue(nil, forHTTPHeaderField: key)
                }
            }
        }
        return sanitized
    }

    // MARK: - Core JSON / Raw Request

    public func makeRequest(
        method: String = "GET",
        path: String,
        queryItems: [URLQueryItem] = [],
        jsonBody: Any? = nil,
        additionalHeaders: [String: String] = [:]
    ) -> URLRequest? {
        guard let url = buildUrl(path: path, queryItems: queryItems) else {
            return nil
        }

        var req = URLRequest(url: url)
        let upperMethod = method.uppercased()
        req.httpMethod = upperMethod
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        applyAppClientHeaders(to: &req)

        if let cookieHeader = cookieStore.cookieHeader(for: url) {
            req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        }

        if ["POST", "PUT", "PATCH", "DELETE"].contains(upperMethod),
           let origin = Self.extractOrigin(from: url) {
            req.setValue(origin, forHTTPHeaderField: "Origin")
        }

        if let jsonBody {
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.httpBody = try? JSONSerialization.data(withJSONObject: jsonBody, options: [])
        } else if upperMethod == "DELETE" {
            req.setValue(nil, forHTTPHeaderField: "Content-Type")
        }

        let safeHeaders = Self.sanitizeAdditionalHeaders(
            additionalHeaders,
            method: upperMethod,
            hasBody: jsonBody != nil
        )
        for (k, v) in safeHeaders {
            req.setValue(v, forHTTPHeaderField: k)
        }
        return req
    }

    public func request(
        method: String = "GET",
        path: String,
        queryItems: [URLQueryItem] = [],
        jsonBody: Any? = nil,
        additionalHeaders: [String: String] = [:]
    ) async -> BackendHttpResponse {
        guard let req = makeRequest(
            method: method,
            path: path,
            queryItems: queryItems,
            jsonBody: jsonBody,
            additionalHeaders: additionalHeaders
        ) else {
            return BackendHttpResponse(
                statusCode: 0,
                errorCode: "INVALID_URL",
                errorMessage: "Đường dẫn máy chủ không hợp lệ."
            )
        }

        return await executeRequest(req, session: apiSession, saveCookies: true)
    }

    /// Sends a pre-built `URLRequest` (e.g. best-effort `DELETE /api/push/devices` snapshotted before host switch / 401 cookie clear).
    public func sendPreparedRequest(_ request: URLRequest, saveCookies: Bool = false) async -> BackendHttpResponse {
        await executeRequest(request, session: apiSession, saveCookies: saveCookies)
    }

    private static let binaryPreviewCache = NSCache<NSString, NSData>()

    public func fetchBinaryData(path: String, useCache: Bool = true) async -> BackendHttpResponse {
        let cacheKey = "\(baseUrl)|\(path)" as NSString
        if useCache, let cached = Self.binaryPreviewCache.object(forKey: cacheKey) {
            return BackendHttpResponse(statusCode: 200, rawData: Data(referencing: cached))
        }
        let response = await request(
            method: "GET",
            path: path,
            additionalHeaders: ["Accept": "image/*, application/pdf, application/octet-stream, */*"]
        )
        if response.isSuccess && !response.rawData.isEmpty {
            Self.binaryPreviewCache.setObject(response.rawData as NSData, forKey: cacheKey)
        }
        return response
    }

    public func invalidateBinaryCache() {
        Self.binaryPreviewCache.removeAllObjects()
    }

    // MARK: - Multipart File Upload (`POST /api/workers/{ma_nld}/contract-file`, etc.)

    public func uploadMultipart(
        path: String,
        fieldName: String = "file",
        fileName: String,
        mimeType: String,
        fileData: Data,
        extraFields: [String: String] = [:],
        additionalHeaders: [String: String] = [:]
    ) async -> BackendHttpResponse {
        guard let url = buildUrl(path: path, queryItems: []) else {
            return BackendHttpResponse(
                statusCode: 0,
                errorCode: "INVALID_URL",
                errorMessage: "Đường dẫn tải tệp không hợp lệ."
            )
        }

        let boundary = "Boundary-HRPBI-\(UUID().uuidString)"
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        applyAppClientHeaders(to: &req)

        if let origin = Self.extractOrigin(from: url) {
            req.setValue(origin, forHTTPHeaderField: "Origin")
        }
        if let cookieHeader = cookieStore.cookieHeader(for: url) {
            req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        }
        for (k, v) in Self.sanitizeAdditionalHeaders(additionalHeaders, method: "POST", hasBody: true) {
            req.setValue(v, forHTTPHeaderField: k)
        }

        var body = Data()
        for (k, v) in extraFields {
            body.append(Data("--\(boundary)\r\n".utf8))
            body.append(Data("Content-Disposition: form-data; name=\"\(k)\"\r\n\r\n".utf8))
            body.append(Data("\(v)\r\n".utf8))
        }
        let safeFileName = fileName.replacingOccurrences(of: "\"", with: "_")
        body.append(Data("--\(boundary)\r\n".utf8))
        body.append(Data("Content-Disposition: form-data; name=\"\(fieldName)\"; filename=\"\(safeFileName)\"\r\n".utf8))
        body.append(Data("Content-Type: \(mimeType)\r\n\r\n".utf8))
        body.append(fileData)
        body.append(Data("\r\n--\(boundary)--\r\n".utf8))
        req.httpBody = body

        return await executeRequest(req, session: apiSession, saveCookies: true)
    }

    // MARK: - Presigned R2 PUT Upload (Cookie-free & Origin-free)

    public func makePresignedPutRequest(
        uploadUrl: String,
        fileData: Data,
        contentType: String,
        additionalHeaders: [String: String] = [:]
    ) -> URLRequest? {
        guard let url = URL(string: uploadUrl) else {
            return nil
        }

        var req = URLRequest(url: url)
        req.httpMethod = "PUT"
        req.setValue(contentType, forHTTPHeaderField: "Content-Type")
        for (k, v) in Self.sanitizeAdditionalHeaders(additionalHeaders, method: "PUT", hasBody: true) {
            req.setValue(v, forHTTPHeaderField: k)
        }
        req.httpBody = fileData
        return req
    }

    public func putPresignedUrl(
        uploadUrl: String,
        fileData: Data,
        contentType: String,
        additionalHeaders: [String: String] = [:]
    ) async -> BackendHttpResponse {
        guard let req = makePresignedPutRequest(
            uploadUrl: uploadUrl,
            fileData: fileData,
            contentType: contentType,
            additionalHeaders: additionalHeaders
        ) else {
            return BackendHttpResponse(
                statusCode: 0,
                errorCode: "INVALID_PRESIGNED_URL",
                errorMessage: "Đường dẫn tải tệp lên kho lưu trữ không hợp lệ."
            )
        }

        return await executeRequest(req, session: presignedSession, saveCookies: false)
    }

    // MARK: - Real-time SSE Stream Request (`GET /api/notifications/stream`)

    public func makeSseRequest(path: String = "/api/notifications/stream") throws -> URLRequest {
        guard let url = buildUrl(path: path, queryItems: []) else {
            throw URLError(.badURL)
        }
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        applyAppClientHeaders(to: &req)
        if let cookieHeader = cookieStore.cookieHeader(for: url) {
            req.setValue(cookieHeader, forHTTPHeaderField: "Cookie")
        }
        return req
    }

    // MARK: - Internal Helpers

    private func buildUrl(path: String, queryItems: [URLQueryItem]) -> URL? {
        let currentBase = baseUrl
        let cleanPath = path.hasPrefix("/") ? path : "/\(path)"
        let fullStr = (path.hasPrefix("https://") || path.hasPrefix("http://"))
            ? path
            : "\(currentBase)\(cleanPath)"
        guard var components = URLComponents(string: fullStr) else {
            return nil
        }
        if !queryItems.isEmpty {
            var existing = components.queryItems ?? []
            existing.append(contentsOf: queryItems)
            components.queryItems = existing
        }
        return components.url
    }

    private func executeRequest(
        _ request: URLRequest,
        session: URLSession,
        saveCookies: Bool
    ) async -> BackendHttpResponse {
        do {
            let (data, urlResponse) = try await session.data(for: request)
            guard let httpResp = urlResponse as? HTTPURLResponse else {
                return BackendHttpResponse(
                    statusCode: 0,
                    errorCode: "NON_HTTP_RESPONSE",
                    errorMessage: "Phản hồi từ máy chủ không hợp lệ."
                )
            }

            let respOrigin = httpResp.url.flatMap { Self.extractOrigin(from: $0) }
            let reqOrigin = request.url.flatMap { Self.extractOrigin(from: $0) }
            if saveCookies, let url = request.url, (httpResp.url == nil || respOrigin == reqOrigin) {
                var stringHeaders: [String: String] = [:]
                for (k, v) in httpResp.allHeaderFields {
                    if let ks = k as? String, let vs = v as? String {
                        stringHeaders[ks] = vs
                    }
                }
                cookieStore.saveFromResponseHeaders(stringHeaders, for: url)
            }

            let rawBody = String(data: data, encoding: .utf8) ?? ""
            var parsedDict: [String: Any]?
            if !data.isEmpty,
               let json = try? JSONSerialization.jsonObject(with: data, options: []) {
                if let dict = json as? [String: Any] {
                    parsedDict = dict
                } else if let arr = json as? [[String: Any]] {
                    parsedDict = ["items": arr]
                }
            }

            let isSuccess = (200...299).contains(httpResp.statusCode)
            let (errCode, errMsg) = isSuccess
                ? (nil, nil)
                : Self.extractErrorDetails(statusCode: httpResp.statusCode, jsonObject: parsedDict, rawBody: rawBody)

            return BackendHttpResponse(
                statusCode: httpResp.statusCode,
                headers: httpResp.allHeaderFields,
                rawData: data,
                rawBody: rawBody,
                jsonObject: parsedDict,
                errorCode: errCode,
                errorMessage: errMsg
            )
        } catch {
            let nsError = error as NSError
            if (error as? URLError)?.code == .cancelled
                || error is CancellationError
                || (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled) {
                return BackendHttpResponse(
                    statusCode: 0,
                    errorCode: "REQUEST_CANCELLED",
                    errorMessage: nil
                )
            }
            return BackendHttpResponse(
                statusCode: 0,
                errorCode: "NETWORK_ERROR",
                errorMessage: "Không thể kết nối máy chủ (\(error.localizedDescription))."
            )
        }
    }

    public static func extractErrorDetails(
        statusCode: Int,
        jsonObject: [String: Any]?,
        rawBody: String
    ) -> (code: String?, message: String?) {
        var code: String?
        var serverMsg: String?

        if let jsonObject {
            if let errDict = jsonObject["error"] as? [String: Any] {
                code = errDict.optNullableString("code", "error_code")
                    ?? jsonObject.optNullableString("code", "error_code")
                serverMsg = errDict.optNullableString("message", "detail")
                    ?? jsonObject.optNullableString("message", "detail")
            } else {
                code = jsonObject.optNullableString("code", "error_code")
                serverMsg = jsonObject.optNullableString("message", "detail")
                    ?? (jsonObject["error"] as? String)
            }
        }

        let normalizedCode = code?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if (statusCode == 503 || normalizedCode == "MAINTENANCE_MODE"),
           let serverMsg, !serverMsg.isEmpty {
            return (normalizedCode, serverMsg)
        }
        if let normalizedCode, let mapped = codeMessagesVi[normalizedCode] {
            return (normalizedCode, mapped)
        }
        if let serverMsg, !serverMsg.isEmpty {
            return (normalizedCode, serverMsg)
        }
        return (normalizedCode, "Yêu cầu thất bại (HTTP \(statusCode)).")
    }
}

private final class CrossOriginRedirectSanitizingDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        let sanitized = BackendHttpClient.sanitizedCrossOriginRedirectRequest(
            originalUrl: task.originalRequest?.url ?? task.currentRequest?.url,
            redirectedRequest: request
        )
        completionHandler(sanitized)
    }
}
