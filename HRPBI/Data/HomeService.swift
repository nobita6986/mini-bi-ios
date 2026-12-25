import CryptoKit
import Foundation

// MARK: - Universal BI Home Workspace, Card 0 Profile & Smart Quick-Launch (`5afc75b1`)
// Mirrors BI `src/lib/home/home-contract.ts`, `src/lib/home/home-repository.ts`,
// `src/lib/hrp-profile/hrp-profile-contract.ts`, `src/components/home/smart-quick-launch.tsx`,
// and Android `V1.0.4.12122026`.
// Security & Contract Invariants:
// 1. Zero Web-only vendor finance API calls (Card 6 opens `/finance/vendors` via SFSafariViewController).
// 2. Zero client-forged authority headers (`BackendHttpClient` sanitizes headers; no `x-*` headers emitted).
// 3. `/api/hrp-profiles/me` strictly decodes top-level `"profile"` envelope (NEVER `"data"`).
// 4. `/api/home/summary` strictly validates `{ "ok": true, "data": <HomeSummaryPayload> }` and rejects stub `{ "ok": true, "data": {} }`.
// 5. Card 8 (`card_bod_0pii`) enforces strict zero PII — never parses/exposes phone/CCCD/email/worker names or forbidden copy.
// 6. Per-host 404 cache activates ONLY on `response.isNotFoundEndpoint` (`404 text/html` or `404 NOT_FOUND`), NEVER on 401/403/503/network/domain 404.

// MARK: - Home Card Identifiers, Status & Urgency

public enum HomeBusinessCardId: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable {
    case cardCrmOperate = "card_crm_operate"
    case cardCrmManage = "card_crm_manage"
    case cardRecruitOps = "card_recruit_ops"
    case cardManagerPeople = "card_manager_people"
    case cardAttendanceSelf = "card_attendance_self"
    case cardPartnerFinance = "card_partner_finance"
    case cardAdmin = "card_admin"
    case cardBod0Pii = "card_bod_0pii"

    public var id: String { rawValue }

    public var homeCardId: HomeCardId {
        switch self {
        case .cardCrmOperate: return .cardCrmOperate
        case .cardCrmManage: return .cardCrmManage
        case .cardRecruitOps: return .cardRecruitOps
        case .cardManagerPeople: return .cardManagerPeople
        case .cardAttendanceSelf: return .cardAttendanceSelf
        case .cardPartnerFinance: return .cardPartnerFinance
        case .cardAdmin: return .cardAdmin
        case .cardBod0Pii: return .cardBod0Pii
        }
    }

    /// Clean Vietnamese title for each card (never leaks internal wire tokens or forbidden labels).
    public var titleVi: String {
        switch self {
        case .cardCrmOperate: return "Hồ sơ & Hội thoại của tôi"
        case .cardCrmManage: return "Quản lý CRM"
        case .cardRecruitOps: return "Tuyển dụng & Dự án"
        case .cardManagerPeople: return "Duyệt & Quản lý Tổ/Phòng"
        case .cardAttendanceSelf: return "Công việc & Cá nhân"
        case .cardPartnerFinance: return "Ứng lương & Công nợ Đối tác"
        case .cardAdmin: return "Quản trị Hệ thống"
        case .cardBod0Pii: return "Điều hành Toàn công ty"
        }
    }

    /// Canonical tie-breaker order matching BI `CANONICAL_CARD_ORDER` (`home-contract.ts`).
    public var canonicalOrder: Int {
        switch self {
        case .cardBod0Pii: return 0
        case .cardManagerPeople: return 1
        case .cardCrmManage: return 2
        case .cardCrmOperate: return 3
        case .cardRecruitOps: return 4
        case .cardPartnerFinance: return 5
        case .cardAdmin: return 6
        case .cardAttendanceSelf: return 7
        }
    }
}

public enum HomeCardId: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable {
    case profileBanner = "profile_banner"
    case cardCrmOperate = "card_crm_operate"
    case cardCrmManage = "card_crm_manage"
    case cardRecruitOps = "card_recruit_ops"
    case cardManagerPeople = "card_manager_people"
    case cardAttendanceSelf = "card_attendance_self"
    case cardPartnerFinance = "card_partner_finance"
    case cardAdmin = "card_admin"
    case cardBod0Pii = "card_bod_0pii"

    public var id: String { rawValue }

    public var businessCardId: HomeBusinessCardId? {
        HomeBusinessCardId(rawValue: rawValue)
    }
}

public enum HomeCardStatus: String, CaseIterable, Equatable, Hashable, Sendable {
    case ok = "ok"
    case degraded = "degraded"
    case disabled = "disabled"

    public static func parse(_ raw: String?) -> HomeCardStatus? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !trimmed.isEmpty
        else {
            return nil
        }
        return HomeCardStatus(rawValue: trimmed)
    }
}

public enum HomeUrgencyTier: String, CaseIterable, Equatable, Hashable, Sendable, Comparable {
    case p0 = "P0"
    case p1 = "P1"
    case p2 = "P2"

    public var sortOrder: Int {
        switch self {
        case .p0: return 0
        case .p1: return 1
        case .p2: return 2
        }
    }

    public static func < (lhs: HomeUrgencyTier, rhs: HomeUrgencyTier) -> Bool {
        lhs.sortOrder < rhs.sortOrder
    }
}

public struct HomeRankedCard: Identifiable, Equatable, Hashable, Sendable {
    public let id: HomeBusinessCardId
    public let tier: HomeUrgencyTier
    public let priorityScore: Int
    public let urgentCount: Int
    public let activeCount: Int
    public let status: HomeCardStatus
    /// True when the card has no urgent/active work and may collapse into "Không có việc tồn đọng".
    /// `card_attendance_self` and `card_bod_0pii` are NEVER marked quiet/collapsed.
    public let quiet: Bool

    public init(
        id: HomeBusinessCardId,
        tier: HomeUrgencyTier,
        priorityScore: Int,
        urgentCount: Int,
        activeCount: Int,
        status: HomeCardStatus,
        quiet: Bool
    ) {
        self.id = id
        self.tier = tier
        self.priorityScore = priorityScore
        self.urgentCount = urgentCount
        self.activeCount = activeCount
        self.status = status
        self.quiet = quiet
    }
}

public struct HomeMobileCardSections: Equatable, Sendable {
    /// Cards rendered expanded in priority order (`P0 -> card_bod_0pii -> P1 -> card_attendance_self`).
    public let primary: [HomeRankedCard]
    /// Quiet P2 operational cards collapsed under "Không có việc tồn đọng" (never includes `card_attendance_self` or `card_bod_0pii`).
    public let quietCollapsed: [HomeRankedCard]
    /// True when the user only has `card_attendance_self` (office personal-only mode).
    public let isOfficePersonalOnly: Bool

    public init(
        primary: [HomeRankedCard],
        quietCollapsed: [HomeRankedCard],
        isOfficePersonalOnly: Bool
    ) {
        self.primary = primary
        self.quietCollapsed = quietCollapsed
        self.isOfficePersonalOnly = isOfficePersonalOnly
    }
}

// MARK: - Vietnamese Display Labels & Formatting Helpers

public enum HomeHeroSubtitleState: Equatable, Sendable {
    case bio(String)
    case addBioPrompt
    case hidden
}

public enum HomeLabels {
    public static let readOnlyProfileNotice = "Chế độ chỉ đọc — liên hệ Quản trị viên để cập nhật"
    public static let selfEditableProfileNotice = "Cập nhật Bio & thông tin liên hệ cá nhân"
    public static let openOnWebAction = "Mở trên Web"
    public static let quietSectionHeading = "Không có việc tồn đọng"
    public static let overviewModeHomeLabel = "Không gian của tôi"
    public static let overviewModeReportingLabel = "Báo cáo chuyên sâu"

    public static func resolveHeroSubtitle(banner: HomeProfileBanner?) -> HomeHeroSubtitleState {
        if let title = banner?.jobTitle?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            return .bio(title)
        }
        if let banner, !banner.readOnly, !banner.isUnlinked {
            return .addBioPrompt
        }
        return .hidden
    }

    public static func profileMissingFieldLabel(_ fieldKey: String) -> String {
        switch fieldKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "phone": return "Số điện thoại"
        case "contact_email": return "Email liên hệ"
        case "address": return "Địa chỉ"
        case "job_title": return "Chức danh"
        case "joined_on": return "Ngày vào làm"
        case "leave_official_effective_date": return "Ngày chính thức"
        case "date_of_birth": return "Ngày sinh"
        case "national_id": return "Số CCCD"
        case "department_id", "department": return "Phòng ban"
        default: return "Thông tin bổ sung"
        }
    }

    public static func recruitIssueLabel(_ issueKind: String) -> String {
        switch issueKind.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "TEMPORARY_LOAN_NOTIFICATION": return "Tăng cường chờ xác nhận"
        case "TRANSFER_NOTIFICATION": return "Điều chuyển cần cho nghỉ"
        case "PENDING_CONFIRMATION": return "Chờ xác nhận đầu vào"
        case "CCCD_MISMATCH": return "Lệch thông tin CCCD"
        case "CCCD_QR_UNREADABLE": return "Chưa đọc được QR CCCD"
        case "CCCD_PENDING": return "Chờ rà soát CCCD"
        default: return "Cần xử lý"
        }
    }

    public static func crmStageLabel(_ stage: String) -> String {
        switch stage.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "NEW": return "Mới tiếp nhận"
        case "CONTACTING": return "Đang chăm sóc"
        case "INTERVIEW_SCHEDULED": return "Hẹn phỏng vấn"
        case "PENDING_INTAKE": return "Chờ dự án tiếp nhận"
        case "CONVERTED": return "Đã chuyển đổi"
        case "CLOSED_NO_CONVERT": return "Đã đóng"
        default: return "Đang theo dõi"
        }
    }

    public static func protectionKindLabel(_ kind: String?) -> String? {
        switch (kind ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "OFFBOARDING": return "Bảo hộ NLĐ nghỉ"
        case "WEB": return "Bảo hộ đơn Web"
        default: return nil
        }
    }

    public static func workReportStateLabel(_ state: String) -> String {
        switch state.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "REJECTED": return "Bị từ chối · Cần sửa lại"
        case "DRAFT": return "Bản nháp"
        case "NOT_STARTED": return "Chưa nộp"
        case "SUBMITTED": return "Đã nộp"
        case "APPROVED": return "Đã duyệt"
        default: return "Đang xử lý"
        }
    }

    public static func salaryAdvanceStateLabel(requestState: String, evidenceState: String) -> String {
        let req = requestState.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let ev = evidenceState.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if req == "NEEDS_INFO" { return "Cần bổ sung thông tin" }
        if ev == "RETAKE_REQUIRED" { return "Cần chụp lại chứng từ" }
        if req == "APPROVED" && ev == "NOT_UPLOADED" { return "Chờ tải ảnh nhận tiền" }
        if ev == "PENDING_REVIEW" { return "Chờ đối chiếu chứng từ" }
        if req == "OPEN" { return "Chờ quyết định" }
        return "Đang xử lý"
    }

    public static func employmentStatusLabel(_ status: String) -> String {
        switch status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "OFFICIAL": return "Chính thức"
        case "PROBATION": return "Thử việc"
        case "UNCONFIGURED": return "Chưa cấu hình"
        default: return "Chưa cập nhật"
        }
    }

    public static func qldaDisputeResponseStatusLabel(_ status: String?) -> String {
        switch (status ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "PENDING": return "Chờ QL dự án phản hồi"
        case "HANDLED": return "QL dự án đã tiếp nhận"
        case "DECLINED": return "QL dự án từ chối"
        default: return "Đang xử lý"
        }
    }

    public static func contractTypeLabel(_ contractType: String) -> String {
        switch contractType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "SEASONAL": return "Thời vụ"
        case "OFFICIAL": return "Chính thức"
        default: return "Chưa phân loại"
        }
    }

    public static func bodChannelLabel(_ channelKey: String) -> String {
        switch channelKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "hrp_direct": return "HRP Trực tiếp"
        case "hrp_ctv": return "HRP Cộng tác viên"
        case "vendor": return "Đối tác cung ứng"
        default: return "Khác"
        }
    }

    public static func formatVnd(_ amount: Int64?) -> String {
        guard let amount else { return "—" }
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = "."
        formatter.decimalSeparator = ","
        let formatted = formatter.string(from: NSNumber(value: amount)) ?? String(amount)
        return "\(formatted) ₫"
    }

    public static func formatHalfDays(_ units: Int) -> String {
        let safeUnits = max(0, units)
        if safeUnits % 2 == 0 {
            return String(safeUnits / 2)
        }
        return "\(safeUnits / 2),5"
    }

    public static func formatIsoDate(_ raw: String?, placeholder: String = "—") -> String {
        HrpDateFormatting.isoToDisplay(raw, placeholder: placeholder)
    }

    public static func formatIsoDateTime(_ raw: String?, placeholder: String = "—") -> String {
        HrpDateFormatting.isoToDisplayDateTime(raw, placeholder: placeholder)
    }
}

// MARK: - Home Summary DTOs (`GET /api/home/summary`)

public struct HomeActorSummary: Equatable, Sendable {
    public let appUserId: String
    public let displayName: String
    public let personId: String?
    public let recruiterId: String?
    public let employeeCode: String?

    public init(
        appUserId: String,
        displayName: String,
        personId: String? = nil,
        recruiterId: String? = nil,
        employeeCode: String? = nil
    ) {
        self.appUserId = appUserId
        self.displayName = displayName
        self.personId = personId
        self.recruiterId = recruiterId
        self.employeeCode = employeeCode
    }
}

public struct HomeCapabilitiesSummary: Equatable, Sendable {
    public let hasRecruitmentReportingScope: Bool
    public let recruitmentReportingAudience: String?
    public let isFullAdmin: Bool
    public let isBod: Bool
    public let canOperateCrm: Bool
    public let canManageCrm: Bool
    public let canResolveCrmDisputes: Bool
    public let canAdminCrm: Bool
    public let canViewCrmBodAnalytics: Bool
    public let canDirectEntry: Bool
    public let isProjectManager: Bool
    public let isProjectAccountant: Bool
    public let canApproveLeaveAndExplanations: Bool
    public let canReviewWorkReports: Bool
    public let canViewAttendanceReport: Bool
    public let canViewLeaveAdmin: Bool
    public let canViewVendorFinance: Bool
    public let canViewVendorFinanceAll: Bool
    public let canRecordVendorFinance: Bool
    public let canReconcileVendorFinance: Bool
    public let canViewBod0Pii: Bool
    public let canViewAdmin: Bool
    public let hasWorkReportObligations: Bool
    public let canAccessLeave: Bool
    public let allowedWorkerTabs: [String]

    public var hasAnyCrmAccess: Bool {
        canOperateCrm || canManageCrm || canResolveCrmDisputes || canAdminCrm || canViewCrmBodAnalytics
    }

    public init(
        hasRecruitmentReportingScope: Bool = false,
        recruitmentReportingAudience: String? = nil,
        isFullAdmin: Bool = false,
        isBod: Bool = false,
        canOperateCrm: Bool = false,
        canManageCrm: Bool = false,
        canResolveCrmDisputes: Bool = false,
        canAdminCrm: Bool = false,
        canViewCrmBodAnalytics: Bool = false,
        canDirectEntry: Bool = false,
        isProjectManager: Bool = false,
        isProjectAccountant: Bool = false,
        canApproveLeaveAndExplanations: Bool = false,
        canReviewWorkReports: Bool = false,
        canViewAttendanceReport: Bool = false,
        canViewLeaveAdmin: Bool = false,
        canViewVendorFinance: Bool = false,
        canViewVendorFinanceAll: Bool = false,
        canRecordVendorFinance: Bool = false,
        canReconcileVendorFinance: Bool = false,
        canViewBod0Pii: Bool = false,
        canViewAdmin: Bool = false,
        hasWorkReportObligations: Bool = false,
        canAccessLeave: Bool = false,
        allowedWorkerTabs: [String] = []
    ) {
        self.hasRecruitmentReportingScope = hasRecruitmentReportingScope
        self.recruitmentReportingAudience = recruitmentReportingAudience
        self.isFullAdmin = isFullAdmin
        self.isBod = isBod
        self.canOperateCrm = canOperateCrm
        self.canManageCrm = canManageCrm
        self.canResolveCrmDisputes = canResolveCrmDisputes
        self.canAdminCrm = canAdminCrm
        self.canViewCrmBodAnalytics = canViewCrmBodAnalytics
        self.canDirectEntry = canDirectEntry
        self.isProjectManager = isProjectManager
        self.isProjectAccountant = isProjectAccountant
        self.canApproveLeaveAndExplanations = canApproveLeaveAndExplanations
        self.canReviewWorkReports = canReviewWorkReports
        self.canViewAttendanceReport = canViewAttendanceReport
        self.canViewLeaveAdmin = canViewLeaveAdmin
        self.canViewVendorFinance = canViewVendorFinance
        self.canViewVendorFinanceAll = canViewVendorFinanceAll
        self.canRecordVendorFinance = canRecordVendorFinance
        self.canReconcileVendorFinance = canReconcileVendorFinance
        self.canViewBod0Pii = canViewBod0Pii
        self.canViewAdmin = canViewAdmin
        self.hasWorkReportObligations = hasWorkReportObligations
        self.canAccessLeave = canAccessLeave
        self.allowedWorkerTabs = allowedWorkerTabs
    }
}

// MARK: Card 0 Banner (`profile_banner`)

public struct HomeProfileBanner: Equatable, Sendable {
    public let profileState: String
    public let readOnly: Bool
    public let href: String
    public let missingFields: [String]
    public let missingCount: Int
    public let isComplete: Bool
    public let personId: String?
    public let employeeCode: String?
    public let jobTitle: String?

    public var isUnlinked: Bool {
        profileState.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "UNLINKED_ACCOUNT"
    }

    public var missingFieldLabelsVi: [String] {
        missingFields.map { HomeLabels.profileMissingFieldLabel($0) }
    }

    public init(
        profileState: String = "LINKED",
        readOnly: Bool = true,
        href: String = "/profile",
        missingFields: [String] = [],
        missingCount: Int? = nil,
        isComplete: Bool? = nil,
        personId: String? = nil,
        employeeCode: String? = nil,
        jobTitle: String? = nil
    ) {
        self.profileState = profileState
        self.readOnly = readOnly
        self.href = href
        self.missingFields = missingFields
        let resolvedMissingCount = missingCount ?? missingFields.count
        self.missingCount = max(0, resolvedMissingCount)
        self.isComplete = isComplete ?? (resolvedMissingCount == 0 && profileState.uppercased() != "UNLINKED_ACCOUNT")
        self.personId = personId
        self.employeeCode = employeeCode
        self.jobTitle = jobTitle
    }
}

// MARK: Card 1 (`card_crm_operate`)

public struct HomeCrmOperateItem: Identifiable, Equatable, Sendable {
    public var id: String { careCycleId }
    public let careCycleId: String
    public let contactId: String
    public let fullName: String
    public let primaryPhone: String?
    public let stage: String
    public let latestSourceChannel: String
    public let assignmentOrigin: String?
    public let protectionKind: String?
    public let protectionExpiresAt: String?
    public let stopCareProposed: Bool
    public let stopCareProposedAt: String?
    public let lastContactAt: String?
    public let nextActionDueAt: String?
    public let hasNewInboundTouch: Bool
    public let targetProjectId: String?
    public let targetProjectName: String?
    public let version: Int

    public var stageLabelVi: String { HomeLabels.crmStageLabel(stage) }
    public var protectionLabelVi: String? { HomeLabels.protectionKindLabel(protectionKind) }
    public var nextActionDueDisplay: String { HomeLabels.formatIsoDateTime(nextActionDueAt) }

    public init(
        careCycleId: String,
        contactId: String = "",
        fullName: String,
        primaryPhone: String? = nil,
        stage: String = "NEW",
        latestSourceChannel: String = "",
        assignmentOrigin: String? = nil,
        protectionKind: String? = nil,
        protectionExpiresAt: String? = nil,
        stopCareProposed: Bool = false,
        stopCareProposedAt: String? = nil,
        lastContactAt: String? = nil,
        nextActionDueAt: String? = nil,
        hasNewInboundTouch: Bool = false,
        targetProjectId: String? = nil,
        targetProjectName: String? = nil,
        version: Int = 1
    ) {
        self.careCycleId = careCycleId
        self.contactId = contactId
        self.fullName = fullName
        self.primaryPhone = primaryPhone
        self.stage = stage
        self.latestSourceChannel = latestSourceChannel
        self.assignmentOrigin = assignmentOrigin
        self.protectionKind = protectionKind
        self.protectionExpiresAt = protectionExpiresAt
        self.stopCareProposed = stopCareProposed
        self.stopCareProposedAt = stopCareProposedAt
        self.lastContactAt = lastContactAt
        self.nextActionDueAt = nextActionDueAt
        self.hasNewInboundTouch = hasNewInboundTouch
        self.targetProjectId = targetProjectId
        self.targetProjectName = targetProjectName
        self.version = version
    }
}

public struct HomeCrmOperateInboxItem: Identifiable, Equatable, Sendable {
    public var id: String { conversationId }
    public let conversationId: String
    public let channelKind: String
    public let externalDisplayName: String?
    public let contactFullName: String?
    public let primaryPhone: String?
    public let slaBreached: Bool
    public let unreadCount: Int
    public let waitingAgentReplySince: String?
    public let lastMessagePreview: String?
    public let lastMessageAt: String?
    public let careCycleId: String?

    public var displayTitle: String {
        if let name = contactFullName, !name.isEmpty { return name }
        if let ext = externalDisplayName, !ext.isEmpty { return ext }
        return "Hội thoại"
    }

    public init(
        conversationId: String,
        channelKind: String = "ZALO_OA",
        externalDisplayName: String? = nil,
        contactFullName: String? = nil,
        primaryPhone: String? = nil,
        slaBreached: Bool = false,
        unreadCount: Int = 0,
        waitingAgentReplySince: String? = nil,
        lastMessagePreview: String? = nil,
        lastMessageAt: String? = nil,
        careCycleId: String? = nil
    ) {
        self.conversationId = conversationId
        self.channelKind = channelKind
        self.externalDisplayName = externalDisplayName
        self.contactFullName = contactFullName
        self.primaryPhone = primaryPhone
        self.slaBreached = slaBreached
        self.unreadCount = unreadCount
        self.waitingAgentReplySince = waitingAgentReplySince
        self.lastMessagePreview = lastMessagePreview
        self.lastMessageAt = lastMessageAt
        self.careCycleId = careCycleId
    }
}

public struct HomeCrmManagedProjectAppointment: Identifiable, Equatable, Sendable {
    public var id: String { appointmentId }
    public let appointmentId: String
    public let careCycleId: String
    public let contactId: String
    public let fullName: String
    public let phoneNormalized: String?
    public let workerCode: String?
    public let scheduledAt: String
    public let projectId: String?
    public let projectName: String?
    public let assignedAppUserId: String?
    public let assignedDisplayName: String?
    public let locationText: String?

    public var scheduledAtDisplay: String { HomeLabels.formatIsoDateTime(scheduledAt) }

    public init(
        appointmentId: String,
        careCycleId: String,
        contactId: String = "",
        fullName: String,
        phoneNormalized: String? = nil,
        workerCode: String? = nil,
        scheduledAt: String = "",
        projectId: String? = nil,
        projectName: String? = nil,
        assignedAppUserId: String? = nil,
        assignedDisplayName: String? = nil,
        locationText: String? = nil
    ) {
        self.appointmentId = appointmentId
        self.careCycleId = careCycleId
        self.contactId = contactId
        self.fullName = fullName
        self.phoneNormalized = phoneNormalized
        self.workerCode = workerCode
        self.scheduledAt = scheduledAt
        self.projectId = projectId
        self.projectName = projectName
        self.assignedAppUserId = assignedAppUserId
        self.assignedDisplayName = assignedDisplayName
        self.locationText = locationText
    }
}

public struct HomeCrmAdvisorDisputeAttentionItem: Identifiable, Equatable, Sendable {
    public var id: String {
        "\(itemKind)::\(disputeId ?? careCycleId ?? entryId ?? createdAt)"
    }
    public let itemKind: String
    public let disputeId: String?
    public let careCycleId: String?
    public let entryId: String?
    public let workerCode: String?
    public let employeeCode: String?
    public let fullName: String
    public let projectName: String?
    public let targetProjectName: String?
    public let actualRecruiterName: String?
    public let qldaResponseStatus: String?
    public let qldaResponseNote: String?
    public let reason: String?
    public let createdAt: String

    public var isOpenDispute: Bool { itemKind.uppercased() == "OPEN_DISPUTE" }
    public var isIntakeMismatch: Bool { itemKind.uppercased() == "INTAKE_MISMATCH" }
    public var qldaResponseStatusLabelVi: String {
        HomeLabels.qldaDisputeResponseStatusLabel(qldaResponseStatus)
    }

    public init(
        itemKind: String,
        disputeId: String? = nil,
        careCycleId: String? = nil,
        entryId: String? = nil,
        workerCode: String? = nil,
        employeeCode: String? = nil,
        fullName: String,
        projectName: String? = nil,
        targetProjectName: String? = nil,
        actualRecruiterName: String? = nil,
        qldaResponseStatus: String? = nil,
        qldaResponseNote: String? = nil,
        reason: String? = nil,
        createdAt: String = ""
    ) {
        self.itemKind = itemKind
        self.disputeId = disputeId
        self.careCycleId = careCycleId
        self.entryId = entryId
        self.workerCode = workerCode
        self.employeeCode = employeeCode
        self.fullName = fullName
        self.projectName = projectName
        self.targetProjectName = targetProjectName
        self.actualRecruiterName = actualRecruiterName
        self.qldaResponseStatus = qldaResponseStatus
        self.qldaResponseNote = qldaResponseNote
        self.reason = reason
        self.createdAt = createdAt
    }
}

public struct HomeCardCrmOperate: Equatable, Sendable {
    public let scopeMode: String
    public let overdueCount: Int
    public let dueTodayCount: Int
    public let todayAppointmentsCount: Int
    public let slaBreachedCount: Int
    public let totalActiveCount: Int
    public let mismatchOrDisputeCount: Int
    public let items: [HomeCrmOperateItem]
    public let inboxItems: [HomeCrmOperateInboxItem]
    public let managedProjectAppointments: [HomeCrmManagedProjectAppointment]
    public let disputeAttentionItems: [HomeCrmAdvisorDisputeAttentionItem]

    public init(
        scopeMode: String = "MINE",
        overdueCount: Int = 0,
        dueTodayCount: Int = 0,
        todayAppointmentsCount: Int = 0,
        slaBreachedCount: Int = 0,
        totalActiveCount: Int = 0,
        mismatchOrDisputeCount: Int = 0,
        items: [HomeCrmOperateItem] = [],
        inboxItems: [HomeCrmOperateInboxItem] = [],
        managedProjectAppointments: [HomeCrmManagedProjectAppointment] = [],
        disputeAttentionItems: [HomeCrmAdvisorDisputeAttentionItem] = []
    ) {
        self.scopeMode = scopeMode
        self.overdueCount = max(0, overdueCount)
        self.dueTodayCount = max(0, dueTodayCount)
        self.todayAppointmentsCount = max(0, todayAppointmentsCount)
        self.slaBreachedCount = max(0, slaBreachedCount)
        self.totalActiveCount = max(0, totalActiveCount)
        self.mismatchOrDisputeCount = max(0, mismatchOrDisputeCount)
        self.items = items
        self.inboxItems = inboxItems
        self.managedProjectAppointments = managedProjectAppointments
        self.disputeAttentionItems = disputeAttentionItems
    }
}

// MARK: Card 2 (`card_crm_manage`)

public struct HomeCrmManageReconcileItem: Identifiable, Equatable, Sendable {
    public var id: String { conversionId }
    public let conversionId: String
    public let careCycleId: String
    public let fullName: String
    public let workerCode: String?
    public let targetProjectId: String?
    public let targetProjectName: String?
    public let matchTier: String
    public let createdAt: String

    public init(
        conversionId: String,
        careCycleId: String,
        fullName: String,
        workerCode: String? = nil,
        targetProjectId: String? = nil,
        targetProjectName: String? = nil,
        matchTier: String = "",
        createdAt: String = ""
    ) {
        self.conversionId = conversionId
        self.careCycleId = careCycleId
        self.fullName = fullName
        self.workerCode = workerCode
        self.targetProjectId = targetProjectId
        self.targetProjectName = targetProjectName
        self.matchTier = matchTier
        self.createdAt = createdAt
    }
}

public struct HomeCrmManageOpenDisputeItem: Identifiable, Equatable, Sendable {
    public var id: String { disputeId }
    public let disputeId: String
    public let careCycleId: String?
    public let entryId: String
    public let workerCode: String?
    public let employeeCode: String
    public let fullName: String
    public let projectName: String?
    public let claimantDisplayName: String
    public let liveEntryRecruiterName: String?
    public let qldaResponseStatus: String
    public let qldaResponseNote: String?
    public let reason: String
    public let version: Int
    public let createdAt: String

    public var qldaResponseStatusLabelVi: String {
        HomeLabels.qldaDisputeResponseStatusLabel(qldaResponseStatus)
    }

    public init(
        disputeId: String,
        careCycleId: String? = nil,
        entryId: String,
        workerCode: String? = nil,
        employeeCode: String = "",
        fullName: String,
        projectName: String? = nil,
        claimantDisplayName: String = "",
        liveEntryRecruiterName: String? = nil,
        qldaResponseStatus: String = "PENDING",
        qldaResponseNote: String? = nil,
        reason: String = "",
        version: Int = 1,
        createdAt: String = ""
    ) {
        self.disputeId = disputeId
        self.careCycleId = careCycleId
        self.entryId = entryId
        self.workerCode = workerCode
        self.employeeCode = employeeCode
        self.fullName = fullName
        self.projectName = projectName
        self.claimantDisplayName = claimantDisplayName
        self.liveEntryRecruiterName = liveEntryRecruiterName
        self.qldaResponseStatus = qldaResponseStatus
        self.qldaResponseNote = qldaResponseNote
        self.reason = reason
        self.version = version
        self.createdAt = createdAt
    }
}

public struct HomeCrmManageUnassignedInboxItem: Identifiable, Equatable, Sendable {
    public var id: String { conversationId }
    public let conversationId: String
    public let channelKind: String
    public let externalDisplayName: String?
    public let contactFullName: String?
    public let slaBreached: Bool
    public let waitingAgentReplySince: String?
    public let lastMessageAt: String?

    public init(
        conversationId: String,
        channelKind: String = "ZALO_OA",
        externalDisplayName: String? = nil,
        contactFullName: String? = nil,
        slaBreached: Bool = false,
        waitingAgentReplySince: String? = nil,
        lastMessageAt: String? = nil
    ) {
        self.conversationId = conversationId
        self.channelKind = channelKind
        self.externalDisplayName = externalDisplayName
        self.contactFullName = contactFullName
        self.slaBreached = slaBreached
        self.waitingAgentReplySince = waitingAgentReplySince
        self.lastMessageAt = lastMessageAt
    }
}

public struct HomeCardCrmManage: Equatable, Sendable {
    public let resolverOnlyMode: Bool
    public let commonPoolQueued: Int
    public let vendorQueuedAvailable: Int
    public let stopCareProposedCount: Int
    public let pendingReconcileCount: Int
    public let openDisputesCount: Int
    public let inboxNeedsAssignmentCount: Int
    public let inboxSlaBreachedCount: Int
    public let reconcileItems: [HomeCrmManageReconcileItem]
    public let openDisputeItems: [HomeCrmManageOpenDisputeItem]
    public let unassignedInboxItems: [HomeCrmManageUnassignedInboxItem]

    public init(
        resolverOnlyMode: Bool = false,
        commonPoolQueued: Int = 0,
        vendorQueuedAvailable: Int = 0,
        stopCareProposedCount: Int = 0,
        pendingReconcileCount: Int = 0,
        openDisputesCount: Int = 0,
        inboxNeedsAssignmentCount: Int = 0,
        inboxSlaBreachedCount: Int = 0,
        reconcileItems: [HomeCrmManageReconcileItem] = [],
        openDisputeItems: [HomeCrmManageOpenDisputeItem] = [],
        unassignedInboxItems: [HomeCrmManageUnassignedInboxItem] = []
    ) {
        self.resolverOnlyMode = resolverOnlyMode
        self.commonPoolQueued = max(0, commonPoolQueued)
        self.vendorQueuedAvailable = max(0, vendorQueuedAvailable)
        self.stopCareProposedCount = max(0, stopCareProposedCount)
        self.pendingReconcileCount = max(0, pendingReconcileCount)
        self.openDisputesCount = max(0, openDisputesCount)
        self.inboxNeedsAssignmentCount = max(0, inboxNeedsAssignmentCount)
        self.inboxSlaBreachedCount = max(0, inboxSlaBreachedCount)
        self.reconcileItems = reconcileItems
        self.openDisputeItems = openDisputeItems
        self.unassignedInboxItems = unassignedInboxItems
    }
}

// MARK: Card 3 (`card_recruit_ops`)

public struct HomeRecruitOpsPendingItem: Identifiable, Equatable, Sendable {
    public var id: String {
        "\(issueKind)::\(notificationId ?? targetEntryId ?? entryId)"
    }
    public let entryId: String
    public let employeeCode: String
    public let workerName: String
    public let projectId: String
    public let projectName: String?
    public let sourceProjectName: String?
    public let targetEntryId: String?
    public let targetProjectId: String?
    public let targetProjectName: String?
    public let notificationKind: String?
    public let deepLinkPath: String?
    public let issueKind: String
    public let notificationId: String?
    public let firstWorkDate: String?

    public var isTemporaryLoanNotification: Bool {
        issueKind.uppercased() == "TEMPORARY_LOAN_NOTIFICATION"
            || (notificationKind ?? "").uppercased() == "TEMPORARY_LOAN"
    }

    public var isTransferNotification: Bool {
        issueKind.uppercased() == "TRANSFER_NOTIFICATION"
    }

    public var issueLabelVi: String {
        HomeLabels.recruitIssueLabel(issueKind)
    }

    public var firstWorkDateDisplay: String {
        HomeLabels.formatIsoDate(firstWorkDate)
    }

    public init(
        entryId: String,
        employeeCode: String = "",
        workerName: String,
        projectId: String = "",
        projectName: String? = nil,
        sourceProjectName: String? = nil,
        targetEntryId: String? = nil,
        targetProjectId: String? = nil,
        targetProjectName: String? = nil,
        notificationKind: String? = nil,
        deepLinkPath: String? = nil,
        issueKind: String = "PENDING_CONFIRMATION",
        notificationId: String? = nil,
        firstWorkDate: String? = nil
    ) {
        self.entryId = entryId
        self.employeeCode = employeeCode
        self.workerName = workerName
        self.projectId = projectId
        self.projectName = projectName
        self.sourceProjectName = sourceProjectName
        self.targetEntryId = targetEntryId
        self.targetProjectId = targetProjectId
        self.targetProjectName = targetProjectName
        self.notificationKind = notificationKind
        self.deepLinkPath = deepLinkPath
        self.issueKind = issueKind
        self.notificationId = notificationId
        self.firstWorkDate = firstWorkDate
    }
}

public struct HomeQldaSalaryAdvanceAttentionItem: Identifiable, Equatable, Sendable {
    public var id: String { requestId }
    public let requestId: String
    public let projectId: String
    public let projectName: String?
    public let workerName: String
    public let requestedAmountVnd: Int64
    public let requestState: String
    public let evidenceReviewState: String
    public let paymentMethod: String?
    public let version: Int

    public var stateLabelVi: String {
        HomeLabels.salaryAdvanceStateLabel(requestState: requestState, evidenceState: evidenceReviewState)
    }

    public init(
        requestId: String,
        projectId: String = "",
        projectName: String? = nil,
        workerName: String,
        requestedAmountVnd: Int64 = 0,
        requestState: String = "",
        evidenceReviewState: String = "",
        paymentMethod: String? = nil,
        version: Int = 1
    ) {
        self.requestId = requestId
        self.projectId = projectId
        self.projectName = projectName
        self.workerName = workerName
        self.requestedAmountVnd = requestedAmountVnd
        self.requestState = requestState
        self.evidenceReviewState = evidenceReviewState
        self.paymentMethod = paymentMethod
        self.version = version
    }
}

public struct HomeQldaSalaryAdvanceAttention: Equatable, Sendable {
    public let needsInfoCount: Int
    public let retakeRequiredCount: Int
    public let notUploadedCount: Int
    public let items: [HomeQldaSalaryAdvanceAttentionItem]

    public var totalAttentionCount: Int {
        needsInfoCount + retakeRequiredCount + notUploadedCount
    }

    public init(
        needsInfoCount: Int = 0,
        retakeRequiredCount: Int = 0,
        notUploadedCount: Int = 0,
        items: [HomeQldaSalaryAdvanceAttentionItem] = []
    ) {
        self.needsInfoCount = max(0, needsInfoCount)
        self.retakeRequiredCount = max(0, retakeRequiredCount)
        self.notUploadedCount = max(0, notUploadedCount)
        self.items = items
    }
}

public struct HomeWorkerAttendanceAnomalies: Equatable, Sendable {
    public let openCount: Int
    public let missingCheckoutCount: Int
    public let projectChangedMidShiftCount: Int

    public init(
        openCount: Int = 0,
        missingCheckoutCount: Int = 0,
        projectChangedMidShiftCount: Int = 0
    ) {
        self.openCount = max(0, openCount)
        self.missingCheckoutCount = max(0, missingCheckoutCount)
        self.projectChangedMidShiftCount = max(0, projectChangedMidShiftCount)
    }
}

public struct HomeCrmPendingHandoffItem: Identifiable, Equatable, Sendable {
    public var id: String { conversionId }
    public let conversionId: String
    public let careCycleId: String
    public let workerId: String
    public let workerCode: String
    public let fullName: String
    public let phone: String?
    public let targetProjectId: String
    public let targetProjectName: String
    public let advisorAppUserId: String?
    public let advisorDisplayName: String
    public let advisorRecruiterId: String?
    public let handoffNote: String?
    public let createdAt: String

    public var createdAtDisplay: String { HomeLabels.formatIsoDateTime(createdAt) }

    public init(
        conversionId: String,
        careCycleId: String,
        workerId: String,
        workerCode: String = "",
        fullName: String,
        phone: String? = nil,
        targetProjectId: String,
        targetProjectName: String = "",
        advisorAppUserId: String? = nil,
        advisorDisplayName: String = "",
        advisorRecruiterId: String? = nil,
        handoffNote: String? = nil,
        createdAt: String = ""
    ) {
        self.conversionId = conversionId
        self.careCycleId = careCycleId
        self.workerId = workerId
        self.workerCode = workerCode
        self.fullName = fullName
        self.phone = phone
        self.targetProjectId = targetProjectId
        self.targetProjectName = targetProjectName
        self.advisorAppUserId = advisorAppUserId
        self.advisorDisplayName = advisorDisplayName
        self.advisorRecruiterId = advisorRecruiterId
        self.handoffNote = handoffNote
        self.createdAt = createdAt
    }
}

public struct HomeQldaPendingDisputeItem: Identifiable, Equatable, Sendable {
    public var id: String { disputeId }
    public let disputeId: String
    public let entryId: String
    public let careCycleId: String?
    public let workerId: String?
    public let workerCode: String?
    public let employeeCode: String
    public let fullName: String
    public let workerName: String?
    public let projectId: String
    public let projectName: String
    public let targetProjectId: String?
    public let targetProjectName: String?
    public let firstWorkDate: String
    public let liveEntryRecruiterName: String?
    public let claimantAppUserId: String
    public let claimantDisplayName: String
    public let reason: String
    public let qldaResponseStatus: String
    public let version: Int
    public let createdAt: String

    public var displayWorkerName: String {
        if let wn = workerName, !wn.isEmpty { return wn }
        return fullName
    }

    public var firstWorkDateDisplay: String {
        HomeLabels.formatIsoDate(firstWorkDate)
    }

    public init(
        disputeId: String,
        entryId: String,
        careCycleId: String? = nil,
        workerId: String? = nil,
        workerCode: String? = nil,
        employeeCode: String = "",
        fullName: String,
        workerName: String? = nil,
        projectId: String = "",
        projectName: String = "",
        targetProjectId: String? = nil,
        targetProjectName: String? = nil,
        firstWorkDate: String = "",
        liveEntryRecruiterName: String? = nil,
        claimantAppUserId: String = "",
        claimantDisplayName: String = "",
        reason: String = "",
        qldaResponseStatus: String = "PENDING",
        version: Int = 1,
        createdAt: String = ""
    ) {
        self.disputeId = disputeId
        self.entryId = entryId
        self.careCycleId = careCycleId
        self.workerId = workerId
        self.workerCode = workerCode
        self.employeeCode = employeeCode
        self.fullName = fullName
        self.workerName = workerName
        self.projectId = projectId
        self.projectName = projectName
        self.targetProjectId = targetProjectId
        self.targetProjectName = targetProjectName
        self.firstWorkDate = firstWorkDate
        self.liveEntryRecruiterName = liveEntryRecruiterName
        self.claimantAppUserId = claimantAppUserId
        self.claimantDisplayName = claimantDisplayName
        self.reason = reason
        self.qldaResponseStatus = qldaResponseStatus
        self.version = version
        self.createdAt = createdAt
    }
}

public struct HomeCrmPendingHandoffs: Equatable, Sendable {
    public let totalCount: Int
    public let items: [HomeCrmPendingHandoffItem]
    public let qldaDisputesCount: Int
    public let qldaDisputes: [HomeQldaPendingDisputeItem]
    public let actionableTotalCount: Int

    public init(
        totalCount: Int = 0,
        items: [HomeCrmPendingHandoffItem] = [],
        qldaDisputesCount: Int = 0,
        qldaDisputes: [HomeQldaPendingDisputeItem] = [],
        actionableTotalCount: Int? = nil
    ) {
        self.totalCount = max(0, totalCount)
        self.items = items
        self.qldaDisputesCount = max(0, qldaDisputesCount)
        self.qldaDisputes = qldaDisputes
        self.actionableTotalCount = max(0, actionableTotalCount ?? (max(0, totalCount) + max(0, qldaDisputesCount)))
    }
}

public struct HomeCardRecruitOps: Equatable, Sendable {
    public let isProjectManager: Bool
    public let myHiredWeekCount: Int
    public let myHiredMonthCount: Int
    public let pendingConfirmationCount: Int
    public let cccdNeedsReviewCount: Int
    public let openPostsCount: Int
    public let myOpenPostsCount: Int
    public let transferUnreadCount: Int
    public let pendingItems: [HomeRecruitOpsPendingItem]
    public let qldaSalaryAdvanceAttention: HomeQldaSalaryAdvanceAttention?
    public let workerAttendanceAnomalies: HomeWorkerAttendanceAnomalies?
    public let crmPendingHandoffs: HomeCrmPendingHandoffs?

    public init(
        isProjectManager: Bool = false,
        myHiredWeekCount: Int = 0,
        myHiredMonthCount: Int = 0,
        pendingConfirmationCount: Int = 0,
        cccdNeedsReviewCount: Int = 0,
        openPostsCount: Int = 0,
        myOpenPostsCount: Int = 0,
        transferUnreadCount: Int = 0,
        pendingItems: [HomeRecruitOpsPendingItem] = [],
        qldaSalaryAdvanceAttention: HomeQldaSalaryAdvanceAttention? = nil,
        workerAttendanceAnomalies: HomeWorkerAttendanceAnomalies? = nil,
        crmPendingHandoffs: HomeCrmPendingHandoffs? = nil
    ) {
        self.isProjectManager = isProjectManager
        self.myHiredWeekCount = max(0, myHiredWeekCount)
        self.myHiredMonthCount = max(0, myHiredMonthCount)
        self.pendingConfirmationCount = max(0, pendingConfirmationCount)
        self.cccdNeedsReviewCount = max(0, cccdNeedsReviewCount)
        self.openPostsCount = max(0, openPostsCount)
        self.myOpenPostsCount = max(0, myOpenPostsCount)
        self.transferUnreadCount = max(0, transferUnreadCount)
        self.pendingItems = pendingItems
        self.qldaSalaryAdvanceAttention = qldaSalaryAdvanceAttention
        self.workerAttendanceAnomalies = workerAttendanceAnomalies
        self.crmPendingHandoffs = crmPendingHandoffs
    }
}

// MARK: Card 4 (`card_manager_people`)

public struct HomeManagerLeaveItem: Identifiable, Equatable, Sendable {
    public var id: String { requestId }
    public let requestId: String
    public let employeeName: String
    public let employeeCode: String?
    public let requestedUnits: Int
    public let payTreatment: String
    public let startDate: String?
    public let endDate: String?
    public let submittedAt: String
    public let rowVersion: Int

    public var startDateDisplay: String { HrpDateFormatting.isoToDisplay(startDate, placeholder: "—") }
    public var endDateDisplay: String { HrpDateFormatting.isoToDisplay(endDate, placeholder: "—") }
    public var requestedDaysDisplay: String { HomeLabels.formatHalfDays(requestedUnits) }

    public init(
        requestId: String,
        employeeName: String,
        employeeCode: String? = nil,
        requestedUnits: Int = 0,
        payTreatment: String = "PAID",
        startDate: String? = nil,
        endDate: String? = nil,
        submittedAt: String = "",
        rowVersion: Int = 1
    ) {
        self.requestId = requestId
        self.employeeName = employeeName
        self.employeeCode = employeeCode
        self.requestedUnits = max(0, requestedUnits)
        self.payTreatment = payTreatment
        self.startDate = startDate
        self.endDate = endDate
        self.submittedAt = submittedAt
        self.rowVersion = rowVersion
    }
}

public struct HomeManagerExplanationItem: Identifiable, Equatable, Sendable {
    public var id: String { explanationId }
    public let explanationId: String
    public let employeeName: String
    public let employeeCode: String?
    public let businessDate: String
    public let slotCode: String
    public let slotLabel: String
    public let targetTime: String
    public let originalSlotStatus: String
    public let submittedAt: String
    public let rowVersion: Int

    public var businessDateDisplay: String {
        HrpDateFormatting.isoToDisplay(businessDate, placeholder: "—")
    }

    public init(
        explanationId: String,
        employeeName: String,
        employeeCode: String? = nil,
        businessDate: String = "",
        slotCode: String = "",
        slotLabel: String = "",
        targetTime: String = "",
        originalSlotStatus: String = "",
        submittedAt: String = "",
        rowVersion: Int = 1
    ) {
        self.explanationId = explanationId
        self.employeeName = employeeName
        self.employeeCode = employeeCode
        self.businessDate = businessDate
        self.slotCode = slotCode
        self.slotLabel = slotLabel
        self.targetTime = targetTime
        self.originalSlotStatus = originalSlotStatus
        self.submittedAt = submittedAt
        self.rowVersion = rowVersion
    }
}

public struct HomeManagerWorkReportItem: Identifiable, Equatable, Sendable {
    public var id: String { submissionId.isEmpty ? obligationId : submissionId }
    public let obligationId: String
    public let submissionId: String
    public let templateName: String
    public let assigneeName: String
    public let teamName: String?
    public let periodKey: String
    public let submittedAt: String
    public let isLate: Bool
    public let version: Int

    /// Formats ISO date `period_key` (`YYYY-MM-DD`) to `dd/MM/yyyy` via `HrpDateFormatting.isoToDisplay`.
    public var periodKeyDisplay: String {
        HrpDateFormatting.isoToDisplay(periodKey, placeholder: "—")
    }

    public var submittedAtDisplay: String {
        HrpDateFormatting.isoToDisplayDateTime(submittedAt, placeholder: "—")
    }

    public var submittedDateDisplay: String {
        HrpDateFormatting.isoToDisplay(submittedAt, placeholder: "—")
    }

    public init(
        obligationId: String,
        submissionId: String = "",
        templateName: String,
        assigneeName: String,
        teamName: String? = nil,
        periodKey: String = "",
        submittedAt: String = "",
        isLate: Bool = false,
        version: Int = 1
    ) {
        self.obligationId = obligationId
        self.submissionId = submissionId
        self.templateName = templateName
        self.assigneeName = assigneeName
        self.teamName = teamName
        self.periodKey = periodKey
        self.submittedAt = submittedAt
        self.isLate = isLate
        self.version = version
    }
}

public struct HomeManagerTodayAttendancePreviewItem: Identifiable, Equatable, Sendable {
    public var id: String { checkinId }
    public let checkinId: String
    public let appUserId: String
    public let employeeName: String
    public let employeeCode: String?
    public let sequenceInDay: Int
    public let capturedAt: String
    public let distanceStatus: String?

    public var capturedAtDisplay: String {
        HrpDateFormatting.isoToDisplayDateTime(capturedAt, placeholder: "—")
    }

    public init(
        checkinId: String,
        appUserId: String = "",
        employeeName: String,
        employeeCode: String? = nil,
        sequenceInDay: Int = 1,
        capturedAt: String = "",
        distanceStatus: String? = nil
    ) {
        self.checkinId = checkinId
        self.appUserId = appUserId
        self.employeeName = employeeName
        self.employeeCode = employeeCode
        self.sequenceInDay = sequenceInDay
        self.capturedAt = capturedAt
        self.distanceStatus = distanceStatus
    }
}

public struct HomeManagerTodayAttendance: Equatable, Sendable {
    public let businessDate: String
    public let scopeKind: String
    public let checkedInEmployeesCount: Int
    public let totalCheckinsCount: Int
    public let approvedLeaveTodayCount: Int
    public let pendingLeaveTodayCount: Int
    public let previewItems: [HomeManagerTodayAttendancePreviewItem]

    public var businessDateDisplay: String {
        HrpDateFormatting.isoToDisplay(businessDate, placeholder: "—")
    }

    public init(
        businessDate: String = "",
        scopeKind: String = "",
        checkedInEmployeesCount: Int = 0,
        totalCheckinsCount: Int = 0,
        approvedLeaveTodayCount: Int = 0,
        pendingLeaveTodayCount: Int = 0,
        previewItems: [HomeManagerTodayAttendancePreviewItem] = []
    ) {
        self.businessDate = businessDate
        self.scopeKind = scopeKind
        self.checkedInEmployeesCount = max(0, checkedInEmployeesCount)
        self.totalCheckinsCount = max(0, totalCheckinsCount)
        self.approvedLeaveTodayCount = max(0, approvedLeaveTodayCount)
        self.pendingLeaveTodayCount = max(0, pendingLeaveTodayCount)
        self.previewItems = previewItems
    }
}

public struct HomeCardManagerPeople: Equatable, Sendable {
    public let canApproveLeave: Bool
    public let canApproveExplanations: Bool
    public let canReviewWorkReports: Bool
    public let canViewAttendanceReport: Bool
    public let canViewLeaveAdmin: Bool
    public let leavePendingCount: Int
    public let leavePendingItems: [HomeManagerLeaveItem]
    public let explanationPendingCount: Int
    public let explanationPendingItems: [HomeManagerExplanationItem]
    public let workReportPendingCount: Int
    public let workReportPendingItems: [HomeManagerWorkReportItem]
    public let todayAttendance: HomeManagerTodayAttendance?

    public init(
        canApproveLeave: Bool = false,
        canApproveExplanations: Bool = false,
        canReviewWorkReports: Bool = false,
        canViewAttendanceReport: Bool = false,
        canViewLeaveAdmin: Bool = false,
        leavePendingCount: Int = 0,
        leavePendingItems: [HomeManagerLeaveItem] = [],
        explanationPendingCount: Int = 0,
        explanationPendingItems: [HomeManagerExplanationItem] = [],
        workReportPendingCount: Int = 0,
        workReportPendingItems: [HomeManagerWorkReportItem] = [],
        todayAttendance: HomeManagerTodayAttendance? = nil
    ) {
        self.canApproveLeave = canApproveLeave
        self.canApproveExplanations = canApproveExplanations
        self.canReviewWorkReports = canReviewWorkReports
        self.canViewAttendanceReport = canViewAttendanceReport
        self.canViewLeaveAdmin = canViewLeaveAdmin
        self.leavePendingCount = max(0, leavePendingCount)
        self.leavePendingItems = leavePendingItems
        self.explanationPendingCount = max(0, explanationPendingCount)
        self.explanationPendingItems = explanationPendingItems
        self.workReportPendingCount = max(0, workReportPendingCount)
        self.workReportPendingItems = workReportPendingItems
        self.todayAttendance = todayAttendance
    }
}

// MARK: Card 5 (`card_attendance_self`)

public struct HomeSelfTodayCheckin: Equatable, Sendable {
    public let checkedIn: Bool
    public let checkinCount: Int
    public let firstCheckinAt: String?
    public let lastCheckinAt: String?

    public var firstCheckinDisplay: String {
        HrpDateFormatting.isoToDisplayDateTime(firstCheckinAt, placeholder: "—")
    }

    public init(
        checkedIn: Bool = false,
        checkinCount: Int = 0,
        firstCheckinAt: String? = nil,
        lastCheckinAt: String? = nil
    ) {
        self.checkedIn = checkedIn
        self.checkinCount = max(0, checkinCount)
        self.firstCheckinAt = firstCheckinAt
        self.lastCheckinAt = lastCheckinAt
    }
}

public struct HomeSelfMonthAttendance: Equatable, Sendable {
    public let yearMonth: String
    public let checkedInDays: Int
    public let totalCheckins: Int
    public let approvedLeaveDaysUnits: Int
    public let approvedExplanationsCount: Int

    public var approvedLeaveDaysDisplay: String {
        HomeLabels.formatHalfDays(approvedLeaveDaysUnits)
    }

    public init(
        yearMonth: String = "",
        checkedInDays: Int = 0,
        totalCheckins: Int = 0,
        approvedLeaveDaysUnits: Int = 0,
        approvedExplanationsCount: Int = 0
    ) {
        self.yearMonth = yearMonth
        self.checkedInDays = max(0, checkedInDays)
        self.totalCheckins = max(0, totalCheckins)
        self.approvedLeaveDaysUnits = max(0, approvedLeaveDaysUnits)
        self.approvedExplanationsCount = max(0, approvedExplanationsCount)
    }
}

public struct HomeSelfLeaveSummary: Equatable, Sendable {
    public let profileConfigured: Bool
    public let employmentStatus: String
    public let availableUnits: Int
    public let reservedUnits: Int
    public let pendingRequestsCount: Int
    public let carryOverUnits: Int
    public let carryOverExpiresAfterDate: String?

    public var availableDaysDisplay: String { HomeLabels.formatHalfDays(availableUnits) }
    public var carryOverDaysDisplay: String { HomeLabels.formatHalfDays(carryOverUnits) }
    public var carryOverExpiresDisplay: String {
        HrpDateFormatting.isoToDisplay(carryOverExpiresAfterDate, placeholder: "—")
    }

    public init(
        profileConfigured: Bool = false,
        employmentStatus: String = "UNCONFIGURED",
        availableUnits: Int = 0,
        reservedUnits: Int = 0,
        pendingRequestsCount: Int = 0,
        carryOverUnits: Int = 0,
        carryOverExpiresAfterDate: String? = nil
    ) {
        self.profileConfigured = profileConfigured
        self.employmentStatus = employmentStatus
        self.availableUnits = max(0, availableUnits)
        self.reservedUnits = max(0, reservedUnits)
        self.pendingRequestsCount = max(0, pendingRequestsCount)
        self.carryOverUnits = max(0, carryOverUnits)
        self.carryOverExpiresAfterDate = carryOverExpiresAfterDate
    }
}

public struct HomeSelfExplanationsSummary: Equatable, Sendable {
    public let pendingCount: Int
    public let todayEligibleMissingOrLateCount: Int

    public init(pendingCount: Int = 0, todayEligibleMissingOrLateCount: Int = 0) {
        self.pendingCount = max(0, pendingCount)
        self.todayEligibleMissingOrLateCount = max(0, todayEligibleMissingOrLateCount)
    }
}

public struct HomeSelfWorkReportItem: Identifiable, Equatable, Sendable {
    public var id: String { obligationId }
    public let obligationId: String
    public let templateName: String
    public let periodKey: String
    public let dueAt: String
    public let submissionState: String
    public let isOverdue: Bool

    public var periodKeyDisplay: String {
        HrpDateFormatting.isoToDisplay(periodKey, placeholder: "—")
    }

    public var dueDateDisplay: String {
        HrpDateFormatting.isoToDisplay(dueAt, placeholder: "—")
    }

    public var dueAtDisplay: String {
        HrpDateFormatting.isoToDisplayDateTime(dueAt, placeholder: "—")
    }

    public var submissionStateLabelVi: String {
        HomeLabels.workReportStateLabel(submissionState)
    }

    public init(
        obligationId: String,
        templateName: String,
        periodKey: String = "",
        dueAt: String = "",
        submissionState: String = "NOT_STARTED",
        isOverdue: Bool = false
    ) {
        self.obligationId = obligationId
        self.templateName = templateName
        self.periodKey = periodKey
        self.dueAt = dueAt
        self.submissionState = submissionState
        self.isOverdue = isOverdue
    }
}

public struct HomeSelfWorkReportsSummary: Equatable, Sendable {
    public let hasObligations: Bool
    public let activeCount: Int
    public let overdueCount: Int
    public let rejectedCount: Int
    public let items: [HomeSelfWorkReportItem]

    public init(
        hasObligations: Bool = false,
        activeCount: Int = 0,
        overdueCount: Int = 0,
        rejectedCount: Int = 0,
        items: [HomeSelfWorkReportItem] = []
    ) {
        self.hasObligations = hasObligations
        self.activeCount = max(0, activeCount)
        self.overdueCount = max(0, overdueCount)
        self.rejectedCount = max(0, rejectedCount)
        self.items = items
    }
}

public struct HomeSelfBulletinItem: Identifiable, Equatable, Sendable {
    public var id: String { bulletinId }
    public let bulletinId: String
    public let title: String
    public let category: String
    public let isPinned: Bool
    public let isUnread: Bool
    public let publishedAt: String?

    public var publishedAtDisplay: String {
        HrpDateFormatting.isoToDisplay(publishedAt, placeholder: "—")
    }

    public init(
        bulletinId: String,
        title: String,
        category: String = "GENERAL",
        isPinned: Bool = false,
        isUnread: Bool = false,
        publishedAt: String? = nil
    ) {
        self.bulletinId = bulletinId
        self.title = title
        self.category = category
        self.isPinned = isPinned
        self.isUnread = isUnread
        self.publishedAt = publishedAt
    }
}

public struct HomeSelfBulletinsSummary: Equatable, Sendable {
    public let unreadCount: Int
    public let items: [HomeSelfBulletinItem]

    public init(unreadCount: Int = 0, items: [HomeSelfBulletinItem] = []) {
        self.unreadCount = max(0, unreadCount)
        self.items = items
    }
}

public struct HomeCardAttendanceSelf: Equatable, Sendable {
    public let todayVn: String
    public let todayCheckin: HomeSelfTodayCheckin
    public let monthAttendance: HomeSelfMonthAttendance
    public let leave: HomeSelfLeaveSummary
    public let myExplanations: HomeSelfExplanationsSummary
    public let myWorkReports: HomeSelfWorkReportsSummary
    public let bulletins: HomeSelfBulletinsSummary

    public var todayDisplay: String {
        HrpDateFormatting.isoToDisplay(todayVn, placeholder: "—")
    }

    public init(
        todayVn: String = "",
        todayCheckin: HomeSelfTodayCheckin = HomeSelfTodayCheckin(),
        monthAttendance: HomeSelfMonthAttendance = HomeSelfMonthAttendance(),
        leave: HomeSelfLeaveSummary = HomeSelfLeaveSummary(),
        myExplanations: HomeSelfExplanationsSummary = HomeSelfExplanationsSummary(),
        myWorkReports: HomeSelfWorkReportsSummary = HomeSelfWorkReportsSummary(),
        bulletins: HomeSelfBulletinsSummary = HomeSelfBulletinsSummary()
    ) {
        self.todayVn = todayVn
        self.todayCheckin = todayCheckin
        self.monthAttendance = monthAttendance
        self.leave = leave
        self.myExplanations = myExplanations
        self.myWorkReports = myWorkReports
        self.bulletins = bulletins
    }
}

// MARK: Card 6 (`card_partner_finance`) — Summary Only; Opens Web `/finance/vendors` via SFSafariViewController

public struct HomeHotSubledgerItem: Identifiable, Equatable, Sendable {
    public var id: String {
        "\(partnerKind)::\(partnerId)::\(projectId ?? "all")::\(contractType)"
    }
    public let partnerKind: String
    public let partnerId: String
    public let partnerDisplayName: String
    public let projectId: String?
    public let projectDisplayName: String?
    public let contractType: String
    public let currentBalanceMinor: Int64
    public let overduePayableMinor: Int64
    public let dueTodayPayableMinor: Int64
    public let dueStatus: String

    public var contractTypeLabelVi: String {
        HomeLabels.contractTypeLabel(contractType)
    }

    public init(
        partnerKind: String = "VENDOR",
        partnerId: String,
        partnerDisplayName: String,
        projectId: String? = nil,
        projectDisplayName: String? = nil,
        contractType: String = "UNSPECIFIED",
        currentBalanceMinor: Int64 = 0,
        overduePayableMinor: Int64 = 0,
        dueTodayPayableMinor: Int64 = 0,
        dueStatus: String = "PAYABLE"
    ) {
        self.partnerKind = partnerKind
        self.partnerId = partnerId
        self.partnerDisplayName = partnerDisplayName
        self.projectId = projectId
        self.projectDisplayName = projectDisplayName
        self.contractType = contractType
        self.currentBalanceMinor = currentBalanceMinor
        self.overduePayableMinor = overduePayableMinor
        self.dueTodayPayableMinor = dueTodayPayableMinor
        self.dueStatus = dueStatus
    }
}

public struct HomeVendorFinanceSummary: Equatable, Sendable {
    public let overduePayableMinor: Int64
    public let overdueEntryCount: Int
    public let partnersWithOverdueCount: Int
    public let dueTodayPayableMinor: Int64
    public let dueTodayEntryCount: Int
    public let sharedAdvanceBalanceMinor: Int64
    public let uninitializedVendorCount: Int
    public let hotSubledgers: [HomeHotSubledgerItem]

    public init(
        overduePayableMinor: Int64 = 0,
        overdueEntryCount: Int = 0,
        partnersWithOverdueCount: Int = 0,
        dueTodayPayableMinor: Int64 = 0,
        dueTodayEntryCount: Int = 0,
        sharedAdvanceBalanceMinor: Int64 = 0,
        uninitializedVendorCount: Int = 0,
        hotSubledgers: [HomeHotSubledgerItem] = []
    ) {
        self.overduePayableMinor = overduePayableMinor
        self.overdueEntryCount = max(0, overdueEntryCount)
        self.partnersWithOverdueCount = max(0, partnersWithOverdueCount)
        self.dueTodayPayableMinor = dueTodayPayableMinor
        self.dueTodayEntryCount = max(0, dueTodayEntryCount)
        self.sharedAdvanceBalanceMinor = sharedAdvanceBalanceMinor
        self.uninitializedVendorCount = max(0, uninitializedVendorCount)
        self.hotSubledgers = hotSubledgers
    }
}

public struct HomeAccountantSalaryAdvanceItem: Identifiable, Equatable, Sendable {
    public var id: String { requestId }
    public let requestId: String
    public let projectId: String
    public let projectName: String?
    public let workerName: String
    public let pmDisplayName: String?
    public let requestedAmountVnd: Int64
    public let requestState: String
    public let evidenceReviewState: String
    public let paymentMethod: String?
    public let hasValidatedPortrait: Bool
    public let canDecide: Bool
    public let version: Int

    public var stateLabelVi: String {
        HomeLabels.salaryAdvanceStateLabel(requestState: requestState, evidenceState: evidenceReviewState)
    }

    public init(
        requestId: String,
        projectId: String = "",
        projectName: String? = nil,
        workerName: String,
        pmDisplayName: String? = nil,
        requestedAmountVnd: Int64 = 0,
        requestState: String = "",
        evidenceReviewState: String = "",
        paymentMethod: String? = nil,
        hasValidatedPortrait: Bool = false,
        canDecide: Bool = false,
        version: Int = 1
    ) {
        self.requestId = requestId
        self.projectId = projectId
        self.projectName = projectName
        self.workerName = workerName
        self.pmDisplayName = pmDisplayName
        self.requestedAmountVnd = requestedAmountVnd
        self.requestState = requestState
        self.evidenceReviewState = evidenceReviewState
        self.paymentMethod = paymentMethod
        self.hasValidatedPortrait = hasValidatedPortrait
        self.canDecide = canDecide
        self.version = version
    }
}

public struct HomeAccountantSalaryAdvanceSummary: Equatable, Sendable {
    public let openCount: Int
    public let openAmountVnd: Int64
    public let pendingReviewCount: Int
    public let waitingPmCount: Int
    public let items: [HomeAccountantSalaryAdvanceItem]

    public init(
        openCount: Int = 0,
        openAmountVnd: Int64 = 0,
        pendingReviewCount: Int = 0,
        waitingPmCount: Int = 0,
        items: [HomeAccountantSalaryAdvanceItem] = []
    ) {
        self.openCount = max(0, openCount)
        self.openAmountVnd = openAmountVnd
        self.pendingReviewCount = max(0, pendingReviewCount)
        self.waitingPmCount = max(0, waitingPmCount)
        self.items = items
    }
}

public struct HomeCardPartnerFinance: Equatable, Sendable {
    /// Web routes opened via `SFSafariViewController` ("Mở trên Web"); mobile NEVER calls Web-only finance APIs.
    public static let webVendorFinancePath = "/finance/vendors"
    public static let webFinanceReportsPath = "/finance/reports"

    public let canViewVendorFinance: Bool
    public let canRecordVendorFinance: Bool
    public let canReconcileVendorFinance: Bool
    public let canViewSharedAdvance: Bool
    public let visibilityScope: String?
    public let vendorFinance: HomeVendorFinanceSummary?
    public let salaryAdvanceAccountant: HomeAccountantSalaryAdvanceSummary?

    public init(
        canViewVendorFinance: Bool = false,
        canRecordVendorFinance: Bool = false,
        canReconcileVendorFinance: Bool = false,
        canViewSharedAdvance: Bool = false,
        visibilityScope: String? = nil,
        vendorFinance: HomeVendorFinanceSummary? = nil,
        salaryAdvanceAccountant: HomeAccountantSalaryAdvanceSummary? = nil
    ) {
        self.canViewVendorFinance = canViewVendorFinance
        self.canRecordVendorFinance = canRecordVendorFinance
        self.canReconcileVendorFinance = canReconcileVendorFinance
        self.canViewSharedAdvance = canViewSharedAdvance
        self.visibilityScope = visibilityScope
        self.vendorFinance = vendorFinance
        self.salaryAdvanceAccountant = salaryAdvanceAccountant
    }
}

// MARK: Card 7 (`card_admin`) — Opens `/admin/**` via SFSafariViewController

public struct HomeAdminMaintenanceState: Equatable, Sendable {
    public let biEnabled: Bool
    public let biMessage: String
    public let portalEnabled: Bool
    public let portalMessage: String
    public let version: Int

    public var hasAnyMaintenanceActive: Bool { biEnabled || portalEnabled }

    public init(
        biEnabled: Bool = false,
        biMessage: String = "",
        portalEnabled: Bool = false,
        portalMessage: String = "",
        version: Int = 1
    ) {
        self.biEnabled = biEnabled
        self.biMessage = biMessage
        self.portalEnabled = portalEnabled
        self.portalMessage = portalMessage
        self.version = version
    }
}

public struct HomeCardAdmin: Equatable, Sendable {
    public static let webAdminPersonsPath = "/admin/organization/persons"
    public static let webAdminGroupsPath = "/admin/access/groups"
    public static let webAdminMaintenancePath = "/admin/settings/maintenance"
    public static let webAdminAppearancePath = "/admin/settings/appearance"

    public let maintenance: HomeAdminMaintenanceState
    public let openReviewHoldsCount: Int
    public let cccdNeedsReviewCount: Int
    public let totalUsersCount: Int
    public let activeUsersCount: Int
    public let disabledUsersCount: Int
    public let activePersonsCount: Int
    public let unlinkedActiveUsersCount: Int

    public init(
        maintenance: HomeAdminMaintenanceState = HomeAdminMaintenanceState(),
        openReviewHoldsCount: Int = 0,
        cccdNeedsReviewCount: Int = 0,
        totalUsersCount: Int = 0,
        activeUsersCount: Int = 0,
        disabledUsersCount: Int = 0,
        activePersonsCount: Int = 0,
        unlinkedActiveUsersCount: Int = 0
    ) {
        self.maintenance = maintenance
        self.openReviewHoldsCount = max(0, openReviewHoldsCount)
        self.cccdNeedsReviewCount = max(0, cccdNeedsReviewCount)
        self.totalUsersCount = max(0, totalUsersCount)
        self.activeUsersCount = max(0, activeUsersCount)
        self.disabledUsersCount = max(0, disabledUsersCount)
        self.activePersonsCount = max(0, activePersonsCount)
        self.unlinkedActiveUsersCount = max(0, unlinkedActiveUsersCount)
    }
}

// MARK: Card 8 (`card_bod_0pii`) — Strictly Aggregate Executive Metrics (Zero Personal Identifiers)

public struct HomeBodWorkforceChannel: Identifiable, Equatable, Sendable {
    public var id: String { channelKey }
    public let channelKey: String
    public let hired30d: Int
    public let workingOn: Int

    public var labelVi: String { HomeLabels.bodChannelLabel(channelKey) }

    public init(channelKey: String, hired30d: Int = 0, workingOn: Int = 0) {
        self.channelKey = channelKey
        self.hired30d = max(0, hired30d)
        self.workingOn = max(0, workingOn)
    }
}

public struct HomeBodWorkforce3Channels: Equatable, Sendable {
    public let hired30dTotal: Int
    public let workingOnCount: Int
    public let waitingPendingCount: Int
    public let offTotalCount: Int
    public let d7RetentionPct: Double?
    public let channels: [HomeBodWorkforceChannel]

    public init(
        hired30dTotal: Int = 0,
        workingOnCount: Int = 0,
        waitingPendingCount: Int = 0,
        offTotalCount: Int = 0,
        d7RetentionPct: Double? = nil,
        channels: [HomeBodWorkforceChannel] = []
    ) {
        self.hired30dTotal = max(0, hired30dTotal)
        self.workingOnCount = max(0, workingOnCount)
        self.waitingPendingCount = max(0, waitingPendingCount)
        self.offTotalCount = max(0, offTotalCount)
        self.d7RetentionPct = d7RetentionPct
        self.channels = channels
    }
}

public struct HomeBodOmnichannelSummary: Equatable, Sendable {
    public let totalConversations30d: Int
    public let zaloConversations30d: Int
    public let facebookConversations30d: Int
    public let phoneCaptured30d: Int
    public let slaBreachedOpenCount: Int
    public let avgFirstResponseSeconds: Int?

    public init(
        totalConversations30d: Int = 0,
        zaloConversations30d: Int = 0,
        facebookConversations30d: Int = 0,
        phoneCaptured30d: Int = 0,
        slaBreachedOpenCount: Int = 0,
        avgFirstResponseSeconds: Int? = nil
    ) {
        self.totalConversations30d = max(0, totalConversations30d)
        self.zaloConversations30d = max(0, zaloConversations30d)
        self.facebookConversations30d = max(0, facebookConversations30d)
        self.phoneCaptured30d = max(0, phoneCaptured30d)
        self.slaBreachedOpenCount = max(0, slaBreachedOpenCount)
        self.avgFirstResponseSeconds = avgFirstResponseSeconds
    }
}

public struct HomeBodCrm30dAndOmnichannel: Equatable, Sendable {
    public let totalCycles30d: Int
    public let contacted30d: Int
    public let interviewScheduled30d: Int
    public let converted30d: Int
    public let conversionRatePct: Double
    public let pendingReconcileCount: Int
    public let canEditDispatchWeights: Bool
    public let omnichannel: HomeBodOmnichannelSummary

    public init(
        totalCycles30d: Int = 0,
        contacted30d: Int = 0,
        interviewScheduled30d: Int = 0,
        converted30d: Int = 0,
        conversionRatePct: Double = 0,
        pendingReconcileCount: Int = 0,
        canEditDispatchWeights: Bool = false,
        omnichannel: HomeBodOmnichannelSummary = HomeBodOmnichannelSummary()
    ) {
        self.totalCycles30d = max(0, totalCycles30d)
        self.contacted30d = max(0, contacted30d)
        self.interviewScheduled30d = max(0, interviewScheduled30d)
        self.converted30d = max(0, converted30d)
        self.conversionRatePct = conversionRatePct
        self.pendingReconcileCount = max(0, pendingReconcileCount)
        self.canEditDispatchWeights = canEditDispatchWeights
        self.omnichannel = omnichannel
    }
}

public struct HomeBodSalaryAdvanceSupervisory: Equatable, Sendable {
    public let readOnly: Bool
    public let openCount: Int
    public let needsInfoCount: Int
    public let pendingReviewCount: Int
    public let approvedMonthAmountVnd: Int64
    public let reviewedMonthAmountVnd: Int64

    public init(
        readOnly: Bool = true,
        openCount: Int = 0,
        needsInfoCount: Int = 0,
        pendingReviewCount: Int = 0,
        approvedMonthAmountVnd: Int64 = 0,
        reviewedMonthAmountVnd: Int64 = 0
    ) {
        self.readOnly = readOnly
        self.openCount = max(0, openCount)
        self.needsInfoCount = max(0, needsInfoCount)
        self.pendingReviewCount = max(0, pendingReviewCount)
        self.approvedMonthAmountVnd = approvedMonthAmountVnd
        self.reviewedMonthAmountVnd = reviewedMonthAmountVnd
    }
}

public struct HomeBodVendorFinanceOverdue: Equatable, Sendable {
    public let totalOverduePayableMinor: Int64
    public let overdueEntryCount: Int
    public let partnersWithOverdueCount: Int

    public init(
        totalOverduePayableMinor: Int64 = 0,
        overdueEntryCount: Int = 0,
        partnersWithOverdueCount: Int = 0
    ) {
        self.totalOverduePayableMinor = totalOverduePayableMinor
        self.overdueEntryCount = max(0, overdueEntryCount)
        self.partnersWithOverdueCount = max(0, partnersWithOverdueCount)
    }
}

public struct HomeCardBod0Pii: Equatable, Sendable {
    public let strictZeroPii: Bool
    public let workforce3Channels: HomeBodWorkforce3Channels?
    public let crm30dAndOmnichannel: HomeBodCrm30dAndOmnichannel?
    public let salaryAdvanceSupervisory: HomeBodSalaryAdvanceSupervisory?
    public let vendorFinanceOverdue: HomeBodVendorFinanceOverdue?

    public init(
        strictZeroPii: Bool = true,
        workforce3Channels: HomeBodWorkforce3Channels? = nil,
        crm30dAndOmnichannel: HomeBodCrm30dAndOmnichannel? = nil,
        salaryAdvanceSupervisory: HomeBodSalaryAdvanceSupervisory? = nil,
        vendorFinanceOverdue: HomeBodVendorFinanceOverdue? = nil
    ) {
        self.strictZeroPii = strictZeroPii
        self.workforce3Channels = workforce3Channels
        self.crm30dAndOmnichannel = crm30dAndOmnichannel
        self.salaryAdvanceSupervisory = salaryAdvanceSupervisory
        self.vendorFinanceOverdue = vendorFinanceOverdue
    }
}

// MARK: Top-Level `HomeSummaryPayload`

public struct HomeMyAssetsSummary: Equatable, Sendable, Codable {
    public let activeCount: Int
    public let unacknowledgedCount: Int
    public let totalEstimatedValueVnd: Double

    public var hasVisibleAssetsOrPending: Bool {
        activeCount > 0 || unacknowledgedCount > 0
    }

    enum CodingKeys: String, CodingKey {
        case activeCount = "active_count"
        case unacknowledgedCount = "unacknowledged_count"
        case totalEstimatedValueVnd = "total_estimated_value_vnd"
    }

    public init(
        activeCount: Int = 0,
        unacknowledgedCount: Int = 0,
        totalEstimatedValueVnd: Double = 0
    ) {
        self.activeCount = max(0, activeCount)
        self.unacknowledgedCount = max(0, unacknowledgedCount)
        self.totalEstimatedValueVnd = max(0, totalEstimatedValueVnd)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let active = (try? c.decodeIfPresent(Int.self, forKey: .activeCount)) ?? 0
        let unack = (try? c.decodeIfPresent(Int.self, forKey: .unacknowledgedCount)) ?? 0
        let val: Double = {
            if let d = try? c.decodeIfPresent(Double.self, forKey: .totalEstimatedValueVnd) { return d }
            if let i = try? c.decodeIfPresent(Int64.self, forKey: .totalEstimatedValueVnd) { return Double(i) }
            if let s = try? c.decodeIfPresent(String.self, forKey: .totalEstimatedValueVnd),
               let parsed = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return parsed
            }
            return 0
        }()
        self.init(activeCount: active, unacknowledgedCount: unack, totalEstimatedValueVnd: val)
    }
}

public struct HomeSummaryPayload: Equatable, Sendable {
    public let generatedAt: String
    public let todayVn: String
    public let actor: HomeActorSummary
    public let capabilities: HomeCapabilitiesSummary
    public let cardsStatus: [HomeCardId: HomeCardStatus]
    public let rawPriorityHighCount: Int?
    public let profileBanner: HomeProfileBanner?
    public let myAssetsSummary: HomeMyAssetsSummary?
    public let cardCrmOperate: HomeCardCrmOperate?
    public let cardCrmManage: HomeCardCrmManage?
    public let cardRecruitOps: HomeCardRecruitOps?
    public let cardManagerPeople: HomeCardManagerPeople?
    public let cardAttendanceSelf: HomeCardAttendanceSelf?
    public let cardPartnerFinance: HomeCardPartnerFinance?
    public let cardAdmin: HomeCardAdmin?
    public let cardBod0Pii: HomeCardBod0Pii?

    /// Alias for `todayVn` matching `as_of_date` callers.
    public var asOfDate: String { todayVn }

    /// Vietnamese formatted date (`dd/MM/yyyy`).
    public var todayDisplay: String {
        HrpDateFormatting.isoToDisplay(todayVn, placeholder: "—")
    }

    public var priorityHighCount: Int {
        if let raw = rawPriorityHighCount, raw >= 0 {
            return raw
        }
        return rankedCards().filter { $0.tier == .p0 }.count
    }

    public var degradedCardsCount: Int {
        rankedCards().filter { $0.status == .degraded }.count
    }

    public var totalUrgentItemsCount: Int {
        rankedCards().reduce(0) { $0 + $1.urgentCount }
    }

    public func cardStatus(for cardId: HomeCardId) -> HomeCardStatus {
        if let explicit = cardsStatus[cardId] {
            return explicit
        }
        return hasCardPayload(for: cardId) ? .ok : .disabled
    }

    public func hasCardPayload(for cardId: HomeCardId) -> Bool {
        switch cardId {
        case .profileBanner: return profileBanner != nil
        case .cardCrmOperate: return cardCrmOperate != nil
        case .cardCrmManage: return cardCrmManage != nil
        case .cardRecruitOps: return cardRecruitOps != nil
        case .cardManagerPeople: return cardManagerPeople != nil
        case .cardAttendanceSelf: return cardAttendanceSelf != nil
        case .cardPartnerFinance: return cardPartnerFinance != nil
        case .cardAdmin: return cardAdmin != nil
        case .cardBod0Pii: return cardBod0Pii != nil
        }
    }

    public func rankedCards() -> [HomeRankedCard] {
        HomeService.rankHomeCards(self)
    }

    public func mobileCardSections() -> HomeMobileCardSections {
        HomeService.partitionCardsForMobile(rankedCards())
    }

    public func activeQuickLaunchCardIds() -> [HomeCardId] {
        var ids = rankedCards().map { $0.id.homeCardId }
        if profileBanner != nil {
            ids.append(.profileBanner)
        }
        return ids
    }

    public init(
        generatedAt: String = "",
        todayVn: String = "",
        actor: HomeActorSummary,
        capabilities: HomeCapabilitiesSummary = HomeCapabilitiesSummary(),
        cardsStatus: [HomeCardId: HomeCardStatus] = [:],
        rawPriorityHighCount: Int? = nil,
        profileBanner: HomeProfileBanner? = nil,
        myAssetsSummary: HomeMyAssetsSummary? = nil,
        cardCrmOperate: HomeCardCrmOperate? = nil,
        cardCrmManage: HomeCardCrmManage? = nil,
        cardRecruitOps: HomeCardRecruitOps? = nil,
        cardManagerPeople: HomeCardManagerPeople? = nil,
        cardAttendanceSelf: HomeCardAttendanceSelf? = nil,
        cardPartnerFinance: HomeCardPartnerFinance? = nil,
        cardAdmin: HomeCardAdmin? = nil,
        cardBod0Pii: HomeCardBod0Pii? = nil
    ) {
        self.generatedAt = generatedAt
        self.todayVn = todayVn
        self.actor = actor
        self.capabilities = capabilities
        self.cardsStatus = cardsStatus
        self.rawPriorityHighCount = rawPriorityHighCount
        self.profileBanner = profileBanner
        self.myAssetsSummary = myAssetsSummary
        self.cardCrmOperate = cardCrmOperate
        self.cardCrmManage = cardCrmManage
        self.cardRecruitOps = cardRecruitOps
        self.cardManagerPeople = cardManagerPeople
        self.cardAttendanceSelf = cardAttendanceSelf
        self.cardPartnerFinance = cardPartnerFinance
        self.cardAdmin = cardAdmin
        self.cardBod0Pii = cardBod0Pii
    }

    public func updatingProfileBanner(jobTitle: String?, missingFields: [String]? = nil) -> HomeSummaryPayload {
        guard let banner = profileBanner else { return self }
        let trimmedTitle = jobTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedTitle = (trimmedTitle?.isEmpty == false) ? trimmedTitle : nil
        let resolvedMissing = missingFields ?? banner.missingFields
        let updatedBanner = HomeProfileBanner(
            profileState: banner.profileState,
            readOnly: banner.readOnly,
            href: banner.href,
            missingFields: resolvedMissing,
            missingCount: resolvedMissing.count,
            isComplete: resolvedMissing.isEmpty && !banner.isUnlinked,
            personId: banner.personId,
            employeeCode: banner.employeeCode,
            jobTitle: resolvedTitle
        )
        return HomeSummaryPayload(
            generatedAt: generatedAt,
            todayVn: todayVn,
            actor: actor,
            capabilities: capabilities,
            cardsStatus: cardsStatus,
            rawPriorityHighCount: rawPriorityHighCount,
            profileBanner: updatedBanner,
            myAssetsSummary: myAssetsSummary,
            cardCrmOperate: cardCrmOperate,
            cardCrmManage: cardCrmManage,
            cardRecruitOps: cardRecruitOps,
            cardManagerPeople: cardManagerPeople,
            cardAttendanceSelf: cardAttendanceSelf,
            cardPartnerFinance: cardPartnerFinance,
            cardAdmin: cardAdmin,
            cardBod0Pii: cardBod0Pii
        )
    }
}

public struct HrpProfilePatchResult: Equatable, Sendable {
    public let replayed: Bool
    public let personId: String
    public let version: Int
    public let phone: String?
    public let contactEmail: String?
    public let address: String?
    public let jobTitle: String?
    public let updatedAt: String
    public let auditEventId: String?

    public init(
        replayed: Bool = false,
        personId: String,
        version: Int,
        phone: String? = nil,
        contactEmail: String? = nil,
        address: String? = nil,
        jobTitle: String? = nil,
        updatedAt: String = "",
        auditEventId: String? = nil
    ) {
        self.replayed = replayed
        self.personId = personId
        self.version = version
        self.phone = phone
        self.contactEmail = contactEmail
        self.address = address
        self.jobTitle = jobTitle
        self.updatedAt = updatedAt
        self.auditEventId = auditEventId
    }
}

// MARK: - Card 0 Full Profile DTOs (`GET /api/hrp-profiles/me` — top-level `"profile"` envelope)

public struct HrpProfilePeriod: Equatable, Sendable {
    public let fromDate: String
    public let toDate: String
    public let asOfDate: String

    public init(fromDate: String = "", toDate: String = "", asOfDate: String = "") {
        self.fromDate = fromDate
        self.toDate = toDate
        self.asOfDate = asOfDate
    }
}

public struct HrpProfilePerson: Equatable, Sendable {
    public let personId: String
    public let employeeCode: String
    public let fullName: String
    public let status: String
    public let joinedOn: String?
    public let phone: String?
    public let contactEmail: String?
    public let address: String?
    public let jobTitle: String?
    public let recruiterId: String?
    public let version: Int
    public let updatedAt: String
    public let missingFields: [String]

    public init(
        personId: String = "",
        employeeCode: String = "",
        fullName: String = "",
        status: String = "ACTIVE",
        joinedOn: String? = nil,
        phone: String? = nil,
        contactEmail: String? = nil,
        address: String? = nil,
        jobTitle: String? = nil,
        recruiterId: String? = nil,
        version: Int = 1,
        updatedAt: String = "",
        missingFields: [String] = []
    ) {
        self.personId = personId
        self.employeeCode = employeeCode
        self.fullName = fullName
        self.status = status
        self.joinedOn = joinedOn
        self.phone = phone
        self.contactEmail = contactEmail
        self.address = address
        self.jobTitle = jobTitle
        self.recruiterId = recruiterId
        self.version = version
        self.updatedAt = updatedAt
        self.missingFields = missingFields
    }
}

public struct HrpProfileEmploymentDates: Equatable, Sendable {
    public let joinedOn: String?
    public let orgJoinedOn: String?
    public let leaveWorkStartDate: String?
    public let leaveOfficialEffectiveDate: String?
    public let leaveEmploymentStatus: String
    public let dateSyncStatus: String

    public var effectiveJoinedOn: String? {
        joinedOn ?? orgJoinedOn ?? leaveWorkStartDate
    }

    public init(
        joinedOn: String? = nil,
        orgJoinedOn: String? = nil,
        leaveWorkStartDate: String? = nil,
        leaveOfficialEffectiveDate: String? = nil,
        leaveEmploymentStatus: String = "UNCONFIGURED",
        dateSyncStatus: String = "BOTH_MISSING"
    ) {
        self.joinedOn = joinedOn
        self.orgJoinedOn = orgJoinedOn
        self.leaveWorkStartDate = leaveWorkStartDate
        self.leaveOfficialEffectiveDate = leaveOfficialEffectiveDate
        self.leaveEmploymentStatus = leaveEmploymentStatus
        self.dateSyncStatus = dateSyncStatus
    }
}

public struct HrpProfileAccount: Equatable, Sendable {
    public let appUserId: String
    public let loginId: String?
    public let displayName: String?
    public let enabled: Bool
    public let startedAt: String?
    public let sourceKind: String?
    public let accountCreatedAt: String

    public init(
        appUserId: String = "",
        loginId: String? = nil,
        displayName: String? = nil,
        enabled: Bool = true,
        startedAt: String? = nil,
        sourceKind: String? = nil,
        accountCreatedAt: String = ""
    ) {
        self.appUserId = appUserId
        self.loginId = loginId
        self.displayName = displayName
        self.enabled = enabled
        self.startedAt = startedAt
        self.sourceKind = sourceKind
        self.accountCreatedAt = accountCreatedAt
    }
}

public struct HrpProfileTeamItem: Identifiable, Equatable, Sendable {
    public var id: String { membershipId.isEmpty ? teamId : membershipId }
    public let membershipId: String
    public let teamId: String
    public let teamCode: String
    public let teamName: String
    public let validFrom: String
    public let validTo: String?
    public let isCurrent: Bool

    public init(
        membershipId: String = "",
        teamId: String = "",
        teamCode: String = "",
        teamName: String = "",
        validFrom: String = "",
        validTo: String? = nil,
        isCurrent: Bool = true
    ) {
        self.membershipId = membershipId
        self.teamId = teamId
        self.teamCode = teamCode
        self.teamName = teamName
        self.validFrom = validFrom
        self.validTo = validTo
        self.isCurrent = isCurrent
    }
}

public struct HrpProfileProjectAssignmentItem: Identifiable, Equatable, Sendable {
    public var id: String { assignmentId.isEmpty ? projectId : assignmentId }
    public let assignmentId: String
    public let projectId: String
    public let projectName: String
    public let projectActive: Bool
    public let validFrom: String
    public let validTo: String?
    public let isCurrent: Bool
    public let runtimeEffective: Bool

    public init(
        assignmentId: String = "",
        projectId: String = "",
        projectName: String = "",
        projectActive: Bool = true,
        validFrom: String = "",
        validTo: String? = nil,
        isCurrent: Bool = true,
        runtimeEffective: Bool = true
    ) {
        self.assignmentId = assignmentId
        self.projectId = projectId
        self.projectName = projectName
        self.projectActive = projectActive
        self.validFrom = validFrom
        self.validTo = validTo
        self.isCurrent = isCurrent
        self.runtimeEffective = runtimeEffective
    }
}

public struct HrpProfileAuthzGroupItem: Identifiable, Equatable, Sendable {
    public var id: String { membershipId.isEmpty ? groupId : membershipId }
    public let membershipId: String
    public let groupId: String
    public let groupCode: String
    public let groupName: String
    public let departmentName: String
    public let teamName: String?
    public let isSystemAdmin: Bool

    public init(
        membershipId: String = "",
        groupId: String = "",
        groupCode: String = "",
        groupName: String = "",
        departmentName: String = "",
        teamName: String? = nil,
        isSystemAdmin: Bool = false
    ) {
        self.membershipId = membershipId
        self.groupId = groupId
        self.groupCode = groupCode
        self.groupName = groupName
        self.departmentName = departmentName
        self.teamName = teamName
        self.isSystemAdmin = isSystemAdmin
    }
}

public struct HrpProfileOrganizationSummary: Equatable, Sendable {
    public let activeDepartmentCode: String?
    public let activeDepartmentName: String?
    public let activeDepartmentSystemKey: String?
    public let recruiterDisplayName: String?
    public let recruiterPersonnelCode: String?
    public let recruiterPosition: String?
    public let currentTeams: [HrpProfileTeamItem]
    public let managedProjects: [HrpProfileProjectAssignmentItem]
    public let accountantProjects: [HrpProfileProjectAssignmentItem]
    public let businessRoles: [String]
    public let authzGroups: [HrpProfileAuthzGroupItem]

    public init(
        activeDepartmentCode: String? = nil,
        activeDepartmentName: String? = nil,
        activeDepartmentSystemKey: String? = nil,
        recruiterDisplayName: String? = nil,
        recruiterPersonnelCode: String? = nil,
        recruiterPosition: String? = nil,
        currentTeams: [HrpProfileTeamItem] = [],
        managedProjects: [HrpProfileProjectAssignmentItem] = [],
        accountantProjects: [HrpProfileProjectAssignmentItem] = [],
        businessRoles: [String] = [],
        authzGroups: [HrpProfileAuthzGroupItem] = []
    ) {
        self.activeDepartmentCode = activeDepartmentCode
        self.activeDepartmentName = activeDepartmentName
        self.activeDepartmentSystemKey = activeDepartmentSystemKey
        self.recruiterDisplayName = recruiterDisplayName
        self.recruiterPersonnelCode = recruiterPersonnelCode
        self.recruiterPosition = recruiterPosition
        self.currentTeams = currentTeams
        self.managedProjects = managedProjects
        self.accountantProjects = accountantProjects
        self.businessRoles = businessRoles
        self.authzGroups = authzGroups
    }
}

public struct HrpProfileRecruitmentKpiSummary: Equatable, Sendable {
    public let hasRecruiterProfile: Bool
    public let hiredConfirmedCount: Int
    public let hiredDirectCount: Int
    public let hiredCtvCount: Int
    public let pendingTransferCount: Int

    public init(
        hasRecruiterProfile: Bool = false,
        hiredConfirmedCount: Int = 0,
        hiredDirectCount: Int = 0,
        hiredCtvCount: Int = 0,
        pendingTransferCount: Int = 0
    ) {
        self.hasRecruiterProfile = hasRecruiterProfile
        self.hiredConfirmedCount = max(0, hiredConfirmedCount)
        self.hiredDirectCount = max(0, hiredDirectCount)
        self.hiredCtvCount = max(0, hiredCtvCount)
        self.pendingTransferCount = max(0, pendingTransferCount)
    }
}

public struct HrpProfileApprovalResponsibility: Identifiable, Equatable, Sendable {
    public var id: String { "\(code)::\(label)" }
    public let code: String
    public let label: String
    public let scopeSummary: String
    public let deepLink: String

    public init(code: String = "", label: String, scopeSummary: String = "", deepLink: String = "") {
        self.code = code
        self.label = label
        self.scopeSummary = scopeSummary
        self.deepLink = deepLink
    }
}

public struct HrpProfileAttendanceLeaveWorkSummary: Equatable, Sendable {
    public let leaveProfileConfigured: Bool
    public let leaveEmploymentStatus: String
    public let leaveYear: Int
    public let leaveAvailableUnits: Int
    public let leaveReservedUnits: Int
    public let leaveConsumedUnits: Int
    public let leaveCarryOverUnits: Int
    public let attendanceBranchName: String
    public let attendanceSlotPolicyName: String
    public let periodCheckinDaysCount: Int
    public let pendingExplanationsCount: Int
    public let approvedExplanationsCount: Int
    public let activeWorkReportObligationsCount: Int
    public let overdueWorkReportObligationsCount: Int
    public let submittedWorkReportsCount: Int
    public let approvalResponsibilities: [HrpProfileApprovalResponsibility]

    public var leaveAvailableDaysDisplay: String { HomeLabels.formatHalfDays(leaveAvailableUnits) }

    public init(
        leaveProfileConfigured: Bool = false,
        leaveEmploymentStatus: String = "UNCONFIGURED",
        leaveYear: Int = 0,
        leaveAvailableUnits: Int = 0,
        leaveReservedUnits: Int = 0,
        leaveConsumedUnits: Int = 0,
        leaveCarryOverUnits: Int = 0,
        attendanceBranchName: String = "",
        attendanceSlotPolicyName: String = "",
        periodCheckinDaysCount: Int = 0,
        pendingExplanationsCount: Int = 0,
        approvedExplanationsCount: Int = 0,
        activeWorkReportObligationsCount: Int = 0,
        overdueWorkReportObligationsCount: Int = 0,
        submittedWorkReportsCount: Int = 0,
        approvalResponsibilities: [HrpProfileApprovalResponsibility] = []
    ) {
        self.leaveProfileConfigured = leaveProfileConfigured
        self.leaveEmploymentStatus = leaveEmploymentStatus
        self.leaveYear = leaveYear
        self.leaveAvailableUnits = max(0, leaveAvailableUnits)
        self.leaveReservedUnits = max(0, leaveReservedUnits)
        self.leaveConsumedUnits = max(0, leaveConsumedUnits)
        self.leaveCarryOverUnits = max(0, leaveCarryOverUnits)
        self.attendanceBranchName = attendanceBranchName
        self.attendanceSlotPolicyName = attendanceSlotPolicyName
        self.periodCheckinDaysCount = max(0, periodCheckinDaysCount)
        self.pendingExplanationsCount = max(0, pendingExplanationsCount)
        self.approvedExplanationsCount = max(0, approvedExplanationsCount)
        self.activeWorkReportObligationsCount = max(0, activeWorkReportObligationsCount)
        self.overdueWorkReportObligationsCount = max(0, overdueWorkReportObligationsCount)
        self.submittedWorkReportsCount = max(0, submittedWorkReportsCount)
        self.approvalResponsibilities = approvalResponsibilities
    }
}

public struct HrpProfilePayload: Equatable, Sendable {
    public let profileState: String
    public let viewerMode: String
    public let canEditFields: Bool
    public let readOnly: Bool
    public let readOnlyNotice: String
    public let guidance: String?
    public let period: HrpProfilePeriod?
    public let person: HrpProfilePerson?
    public let employmentDates: HrpProfileEmploymentDates?
    public let account: HrpProfileAccount?
    public let organization: HrpProfileOrganizationSummary
    public let recruitmentKpi: HrpProfileRecruitmentKpiSummary?
    public let attendanceLeaveWork: HrpProfileAttendanceLeaveWorkSummary?
    public let isFallbackFromBanner: Bool
    private let fallbackMissingFields: [String]
    private let fallbackDisplayName: String?
    private let fallbackEmployeeCode: String?
    private let fallbackDepartment: String?
    private let fallbackPosition: String?

    public var isUnlinked: Bool {
        profileState.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "UNLINKED_ACCOUNT"
    }

    public var displayName: String {
        if let name = person?.fullName, !name.isEmpty { return name }
        if let accName = account?.displayName, !accName.isEmpty { return accName }
        if let fb = fallbackDisplayName, !fb.isEmpty { return fb }
        return ""
    }

    public var employeeCode: String? {
        if let code = person?.employeeCode, !code.isEmpty { return code }
        return fallbackEmployeeCode
    }

    public var department: String? {
        if let dept = organization.activeDepartmentName, !dept.isEmpty { return dept }
        return fallbackDepartment
    }

    public var position: String? {
        if let title = person?.jobTitle, !title.isEmpty { return title }
        if let recPos = organization.recruiterPosition, !recPos.isEmpty { return recPos }
        return fallbackPosition
    }

    public var phone: String? { person?.phone }
    public var contactEmail: String? { person?.contactEmail }
    public var address: String? { person?.address }

    public var joinedOn: String? {
        employmentDates?.effectiveJoinedOn ?? person?.joinedOn
    }

    public var joinedOnDisplay: String {
        HrpDateFormatting.isoToDisplay(joinedOn, placeholder: "—")
    }

    public var officialEffectiveDateDisplay: String {
        HrpDateFormatting.isoToDisplay(employmentDates?.leaveOfficialEffectiveDate, placeholder: "—")
    }

    public var employmentStatusLabelVi: String {
        HomeLabels.employmentStatusLabel(
            employmentDates?.leaveEmploymentStatus
                ?? attendanceLeaveWork?.leaveEmploymentStatus
                ?? "UNCONFIGURED"
        )
    }

    public var missingFields: [String] {
        if let personMissing = person?.missingFields, !personMissing.isEmpty {
            return personMissing
        }
        return fallbackMissingFields
    }

    public var missingFieldLabelsVi: [String] {
        missingFields.map { HomeLabels.profileMissingFieldLabel($0) }
    }

    public init(
        profileState: String = "LINKED",
        viewerMode: String = "SELF",
        canEditFields: Bool = false,
        readOnly: Bool = true,
        readOnlyNotice: String = HomeLabels.readOnlyProfileNotice,
        guidance: String? = nil,
        period: HrpProfilePeriod? = nil,
        person: HrpProfilePerson? = nil,
        employmentDates: HrpProfileEmploymentDates? = nil,
        account: HrpProfileAccount? = nil,
        organization: HrpProfileOrganizationSummary = HrpProfileOrganizationSummary(),
        recruitmentKpi: HrpProfileRecruitmentKpiSummary? = nil,
        attendanceLeaveWork: HrpProfileAttendanceLeaveWorkSummary? = nil,
        isFallbackFromBanner: Bool = false,
        fallbackMissingFields: [String] = [],
        fallbackDisplayName: String? = nil,
        fallbackEmployeeCode: String? = nil,
        fallbackDepartment: String? = nil,
        fallbackPosition: String? = nil
    ) {
        self.profileState = profileState
        self.viewerMode = viewerMode
        self.canEditFields = canEditFields
        self.readOnly = readOnly
        self.readOnlyNotice = readOnlyNotice
        self.guidance = guidance
        self.period = period
        self.person = person
        self.employmentDates = employmentDates
        self.account = account
        self.organization = organization
        self.recruitmentKpi = recruitmentKpi
        self.attendanceLeaveWork = attendanceLeaveWork
        self.isFallbackFromBanner = isFallbackFromBanner
        self.fallbackMissingFields = fallbackMissingFields
        self.fallbackDisplayName = fallbackDisplayName
        self.fallbackEmployeeCode = fallbackEmployeeCode
        self.fallbackDepartment = fallbackDepartment
        self.fallbackPosition = fallbackPosition
    }

    /// Clean read-only fallback constructed from `profile_banner` when `GET /api/hrp-profiles/me` returns 404.
    public static func fallback(
        from banner: HomeProfileBanner,
        actor: HomeActorSummary? = nil,
        user: MiniBiUser? = nil
    ) -> HrpProfilePayload {
        let resolvedName: String = {
            if let name = actor?.displayName.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                return name
            }
            if let full = user?.fullName.trimmingCharacters(in: .whitespacesAndNewlines), !full.isEmpty {
                return full
            }
            return user?.username ?? ""
        }()
        let resolvedCode = banner.employeeCode ?? actor?.employeeCode
        let resolvedPosition = banner.jobTitle ?? {
            let roleLabel = user?.roleLabel.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return roleLabel.isEmpty ? nil : roleLabel
        }()
        let resolvedDepartment: String? = {
            let team = user?.teamName.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return team.isEmpty ? nil : team
        }()
        let userPhone: String? = {
            let p = user?.phone.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return p.isEmpty ? nil : p
        }()
        let userEmail: String? = {
            let e = user?.email.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return e.isEmpty ? nil : e
        }()

        let personStub: HrpProfilePerson? = banner.isUnlinked ? nil : HrpProfilePerson(
            personId: banner.personId ?? actor?.personId ?? "",
            employeeCode: resolvedCode ?? "",
            fullName: resolvedName,
            status: "ACTIVE",
            phone: userPhone,
            contactEmail: userEmail,
            jobTitle: resolvedPosition,
            recruiterId: actor?.recruiterId,
            missingFields: banner.missingFields
        )

        let accountStub: HrpProfileAccount? = (actor != nil || user != nil) ? HrpProfileAccount(
            appUserId: actor?.appUserId ?? user?.id ?? "",
            loginId: user?.username,
            displayName: resolvedName,
            enabled: true
        ) : nil

        return HrpProfilePayload(
            profileState: banner.profileState,
            viewerMode: "SELF",
            canEditFields: false,
            readOnly: true,
            readOnlyNotice: HomeLabels.readOnlyProfileNotice,
            guidance: banner.isUnlinked
                ? "Tài khoản chưa liên kết hồ sơ nhân sự nội bộ. Vui lòng liên hệ Quản trị viên."
                : nil,
            person: personStub,
            account: accountStub,
            organization: HrpProfileOrganizationSummary(activeDepartmentName: resolvedDepartment),
            isFallbackFromBanner: true,
            fallbackMissingFields: banner.missingFields,
            fallbackDisplayName: resolvedName,
            fallbackEmployeeCode: resolvedCode,
            fallbackDepartment: resolvedDepartment,
            fallbackPosition: resolvedPosition
        )
    }

    public func applyingPatch(_ result: HrpProfilePatchResult) -> HrpProfilePayload {
        guard let existingPerson = person else { return self }
        let editableFieldKeys: Set<String> = ["phone", "contact_email", "address", "job_title"]
        var updatedMissing = existingPerson.missingFields.filter { !editableFieldKeys.contains($0) }
        if (result.phone ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            updatedMissing.append("phone")
        }
        if (result.contactEmail ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            updatedMissing.append("contact_email")
        }
        if (result.address ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            updatedMissing.append("address")
        }
        if (result.jobTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            updatedMissing.append("job_title")
        }
        let updatedPerson = HrpProfilePerson(
            personId: result.personId.isEmpty ? existingPerson.personId : result.personId,
            employeeCode: existingPerson.employeeCode,
            fullName: existingPerson.fullName,
            status: existingPerson.status,
            joinedOn: existingPerson.joinedOn,
            phone: result.phone,
            contactEmail: result.contactEmail,
            address: result.address,
            jobTitle: result.jobTitle,
            recruiterId: existingPerson.recruiterId,
            version: max(1, result.version),
            updatedAt: result.updatedAt.isEmpty ? existingPerson.updatedAt : result.updatedAt,
            missingFields: updatedMissing
        )
        return HrpProfilePayload(
            profileState: profileState,
            viewerMode: viewerMode,
            canEditFields: canEditFields,
            readOnly: readOnly,
            readOnlyNotice: readOnlyNotice,
            guidance: guidance,
            period: period,
            person: updatedPerson,
            employmentDates: employmentDates,
            account: account,
            organization: organization,
            recruitmentKpi: recruitmentKpi,
            attendanceLeaveWork: attendanceLeaveWork,
            isFallbackFromBanner: isFallbackFromBanner,
            fallbackMissingFields: [],
            fallbackDisplayName: fallbackDisplayName,
            fallbackEmployeeCode: fallbackEmployeeCode,
            fallbackDepartment: fallbackDepartment,
            fallbackPosition: fallbackPosition
        )
    }
}

// MARK: - Per-Host 404 Availability Cache

/// Per-`baseUrl` capability cache detecting HTTP 404 endpoint-not-found (`404 text/html` or `404 NOT_FOUND`)
/// separately for `/api/home/summary` and `/api/hrp-profiles/me`.
/// NEVER caches unavailable on 401/403/503/network or domain 404s (`PERSON_NOT_FOUND`, etc.).
public final class HomeEndpointCapabilityCache: @unchecked Sendable {
    public static let shared = HomeEndpointCapabilityCache()

    private let lock = NSLock()
    private var homeSummaryUnavailableHosts: Set<String> = []
    private var hrpProfileUnavailableHosts: Set<String> = []

    public init() {}

    public static func normalizedKey(_ rawBaseUrl: String) -> String {
        rawBaseUrl
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            .lowercased()
    }

    public func isHomeSummaryUnavailable(baseUrl: String) -> Bool {
        let key = Self.normalizedKey(baseUrl)
        lock.lock()
        defer { lock.unlock() }
        return homeSummaryUnavailableHosts.contains(key)
    }

    public func markHomeSummaryUnavailable(baseUrl: String) {
        let key = Self.normalizedKey(baseUrl)
        guard !key.isEmpty else { return }
        lock.lock()
        homeSummaryUnavailableHosts.insert(key)
        lock.unlock()
    }

    public func markHomeSummaryAvailable(baseUrl: String) {
        let key = Self.normalizedKey(baseUrl)
        guard !key.isEmpty else { return }
        lock.lock()
        homeSummaryUnavailableHosts.remove(key)
        lock.unlock()
    }

    public func isHrpProfileUnavailable(baseUrl: String) -> Bool {
        let key = Self.normalizedKey(baseUrl)
        lock.lock()
        defer { lock.unlock() }
        return hrpProfileUnavailableHosts.contains(key)
    }

    public func markHrpProfileUnavailable(baseUrl: String) {
        let key = Self.normalizedKey(baseUrl)
        guard !key.isEmpty else { return }
        lock.lock()
        hrpProfileUnavailableHosts.insert(key)
        lock.unlock()
    }

    public func markHrpProfileAvailable(baseUrl: String) {
        let key = Self.normalizedKey(baseUrl)
        guard !key.isEmpty else { return }
        lock.lock()
        hrpProfileUnavailableHosts.remove(key)
        lock.unlock()
    }

    public func reset() {
        lock.lock()
        homeSummaryUnavailableHosts.removeAll()
        hrpProfileUnavailableHosts.removeAll()
        lock.unlock()
    }
}

// MARK: - Home Service (`GET /api/home/summary`, `GET /api/hrp-profiles/me`, Ranking Engine)

public final class HomeService: @unchecked Sendable {
    public static let shared = HomeService()

    public static let bodExecutivePriorityScore = 10_000

    private let httpClient: BackendHttpClient
    private let capabilityCache: HomeEndpointCapabilityCache

    public init(
        httpClient: BackendHttpClient = .shared,
        capabilityCache: HomeEndpointCapabilityCache = .shared
    ) {
        self.httpClient = httpClient
        self.capabilityCache = capabilityCache
    }

    public var homeSummaryUnavailableForHost: Bool {
        capabilityCache.isHomeSummaryUnavailable(baseUrl: httpClient.baseUrl)
    }

    public var hrpProfileUnavailableForHost: Bool {
        capabilityCache.isHrpProfileUnavailable(baseUrl: httpClient.baseUrl)
    }

    public func isHomeSummaryUnavailable(for baseUrl: String) -> Bool {
        capabilityCache.isHomeSummaryUnavailable(baseUrl: baseUrl)
    }

    public func isHrpProfileUnavailable(for baseUrl: String) -> Bool {
        capabilityCache.isHrpProfileUnavailable(baseUrl: baseUrl)
    }

    public func resetCapabilityCache() {
        capabilityCache.reset()
    }

    public static func resetCapabilityCache() {
        HomeEndpointCapabilityCache.shared.reset()
    }

    /// Builds a validated HTTPS/HTTP web URL relative to the active BI server host for `SFSafariViewController` ("Mở trên Web").
    public func buildWebUrl(relativePath: String) -> URL? {
        let trimmed = relativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let normalizedPath = trimmed.hasPrefix("/") ? trimmed : "/\(trimmed)"
        let full = "\(httpClient.baseUrl)\(normalizedPath)"
        guard let url = URL(string: full),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http"
        else {
            return nil
        }
        return url
    }

    // MARK: 1. Fetch Universal BI Home Summary (`GET /api/home/summary` / `?fresh=1`)

    public func fetchHomeSummary(fresh: Bool = false) async -> MiniBiApiResult<HomeSummaryPayload> {
        let baseUrl = httpClient.baseUrl
        if capabilityCache.isHomeSummaryUnavailable(baseUrl: baseUrl) {
            return .failure(
                message: "Máy chủ chưa hỗ trợ trang Không gian làm việc tổng hợp.",
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }

        let queryItems: [URLQueryItem] = fresh ? [URLQueryItem(name: "fresh", value: "1")] : []
        let response = await httpClient.request(
            method: "GET",
            path: "/api/home/summary",
            queryItems: queryItems
        )

        if response.errorCode == "REQUEST_CANCELLED" {
            return .failure(message: "", httpStatus: 0, errorCode: "REQUEST_CANCELLED")
        }

        if response.isNotFoundEndpoint {
            capabilityCache.markHomeSummaryUnavailable(baseUrl: baseUrl)
            return .failure(
                message: "Máy chủ chưa hỗ trợ trang Không gian làm việc tổng hợp.",
                httpStatus: 404,
                errorCode: "NOT_FOUND",
                rawBody: response.rawBody
            )
        }

        guard response.isSuccess, let root = response.jsonObject else {
            return Self.failureFromResponse(
                response,
                fallbackMessage: "Dữ liệu không gian làm việc tạm thời gián đoạn. Vui lòng thử lại sau."
            )
        }

        let parsed = Self.parseHomeSummaryResponse(root, statusCode: response.statusCode)
        if case .success = parsed {
            capabilityCache.markHomeSummaryAvailable(baseUrl: baseUrl)
        }
        return parsed
    }

    // MARK: 2. Fetch Card 0 Personal Profile (`GET /api/hrp-profiles/me`)

    public func fetchMyHrpProfile(
        fromDate: String? = nil,
        toDate: String? = nil,
        asOfDate: String? = nil
    ) async -> MiniBiApiResult<HrpProfilePayload> {
        let baseUrl = httpClient.baseUrl
        if capabilityCache.isHrpProfileUnavailable(baseUrl: baseUrl) {
            return .failure(
                message: "Máy chủ chưa kích hoạt hồ sơ nhân sự chi tiết.",
                httpStatus: 404,
                errorCode: "NOT_FOUND"
            )
        }

        var queryItems: [URLQueryItem] = []
        if let f = Self.validIsoDateQueryValue(fromDate) {
            queryItems.append(URLQueryItem(name: "from", value: f))
        }
        if let t = Self.validIsoDateQueryValue(toDate) {
            queryItems.append(URLQueryItem(name: "to", value: t))
        }
        if let a = Self.validIsoDateQueryValue(asOfDate) {
            queryItems.append(URLQueryItem(name: "as_of", value: a))
        }

        let response = await httpClient.request(
            method: "GET",
            path: "/api/hrp-profiles/me",
            queryItems: queryItems
        )

        if response.errorCode == "REQUEST_CANCELLED" {
            return .failure(message: "", httpStatus: 0, errorCode: "REQUEST_CANCELLED")
        }

        if response.isNotFoundEndpoint {
            capabilityCache.markHrpProfileUnavailable(baseUrl: baseUrl)
            return .failure(
                message: "Máy chủ chưa kích hoạt hồ sơ nhân sự chi tiết.",
                httpStatus: 404,
                errorCode: "NOT_FOUND",
                rawBody: response.rawBody
            )
        }

        guard response.isSuccess, let root = response.jsonObject else {
            return Self.failureFromResponse(
                response,
                fallbackMessage: "Chưa tải được hồ sơ nhân sự cá nhân. Vui lòng thử lại sau."
            )
        }

        let parsed = Self.parseHrpProfileResponse(root, statusCode: response.statusCode)
        if case .success = parsed {
            capabilityCache.markHrpProfileAvailable(baseUrl: baseUrl)
        }
        return parsed
    }

    /// Fetches `/api/hrp-profiles/me` and cleanly falls back to `profile_banner` when the endpoint returns 404.
    /// Propagates 401/403/503/network errors untouched.
    public func fetchMyHrpProfileWithBannerFallback(
        banner: HomeProfileBanner?,
        actor: HomeActorSummary? = nil,
        user: MiniBiUser? = nil
    ) async -> MiniBiApiResult<HrpProfilePayload> {
        let result = await fetchMyHrpProfile()
        if case let .failure(_, httpStatus, errorCode, _) = result {
            let normalizedCode = (errorCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let isEndpointNotFound = httpStatus == 404 && (normalizedCode.isEmpty || normalizedCode == "NOT_FOUND")
            if isEndpointNotFound, let banner {
                return .success(
                    HrpProfilePayload.fallback(from: banner, actor: actor, user: user),
                    statusCode: 200
                )
            }
        }
        return result
    }

    // MARK: 3. Self-Edit Personal Profile (`PATCH /api/hrp-profiles/{personId}`)

    public static let defaultSelfEditReason = "Tự cập nhật thông tin cá nhân"

    public static func validateHrpProfileSelfEditInput(
        phone: String?,
        contactEmail: String?,
        address: String?,
        jobTitle: String?
    ) -> String? {
        for raw in [phone, contactEmail, address, jobTitle] {
            if let raw,
               raw.unicodeScalars.contains(where: { $0.value <= 0x1F || $0.value == 0x7F }) {
                return "Dữ liệu nhập không được chứa ký tự điều khiển hoặc xuống dòng."
            }
        }

        let cleanTitle = (jobTitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanTitle.isEmpty && cleanTitle.count > 120 {
            return "Bio / Chức danh không được vượt quá 120 ký tự."
        }

        let cleanPhone = (phone ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanPhone.isEmpty {
            let digits = cleanPhone.filter { $0.isASCII && $0.isNumber }
            let validChars = cleanPhone.range(of: #"^[0-9+() .-]+$"#, options: .regularExpression) != nil
            if cleanPhone.count < 8 || cleanPhone.count > 32 || !validChars || digits.count < 8 {
                return "Số điện thoại không hợp lệ (8–32 ký tự, ít nhất 8 chữ số)."
            }
        }

        let cleanEmail = (contactEmail ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanEmail.isEmpty {
            let validEmail = cleanEmail.range(of: #"^[^@\s]+@[^@\s]+\.[^@\s]+$"#, options: .regularExpression) != nil
            if cleanEmail.count < 3 || cleanEmail.count > 254 || !validEmail {
                return "Email liên hệ không đúng định dạng."
            }
        }

        let cleanAddress = (address ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanAddress.isEmpty && cleanAddress.count > 400 {
            return "Địa chỉ không được vượt quá 400 ký tự."
        }

        return nil
    }

    public func patchHrpProfileFields(
        personId: String,
        expectedVersion: Int,
        phone: String?,
        contactEmail: String?,
        address: String?,
        jobTitle: String?,
        reason: String? = nil,
        idempotencyKey: String
    ) async -> MiniBiApiResult<HrpProfilePatchResult> {
        let cleanPersonId = personId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPersonId.isEmpty else {
            return .failure(
                message: "Thiếu mã nhân sự để cập nhật hồ sơ.",
                httpStatus: 400,
                errorCode: "HRP_PROFILE_VALIDATION_ERROR"
            )
        }
        if let validationError = Self.validateHrpProfileSelfEditInput(
            phone: phone,
            contactEmail: contactEmail,
            address: address,
            jobTitle: jobTitle
        ) {
            return .failure(
                message: validationError,
                httpStatus: 400,
                errorCode: "HRP_PROFILE_VALIDATION_ERROR"
            )
        }

        func nullableField(_ raw: String?) -> Any {
            let trimmed = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? NSNull() : trimmed
        }

        let trimmedReason = (reason ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedReason = trimmedReason.isEmpty ? Self.defaultSelfEditReason : trimmedReason
        let cleanIdemKey = DirectEntryContract.sanitizeIdempotencyKey(idempotencyKey)
        let encodedPersonId = cleanPersonId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanPersonId

        let body: [String: Any] = [
            "expected_version": max(1, expectedVersion),
            "phone": nullableField(phone),
            "contact_email": nullableField(contactEmail),
            "address": nullableField(address),
            "job_title": nullableField(jobTitle),
            "reason": resolvedReason,
            "idempotency_key": cleanIdemKey
        ]

        let response = await httpClient.request(
            method: "PATCH",
            path: "/api/hrp-profiles/\(encodedPersonId)",
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": cleanIdemKey]
        )

        if response.errorCode == "REQUEST_CANCELLED" {
            return .failure(message: "", httpStatus: 0, errorCode: "REQUEST_CANCELLED")
        }

        guard response.isSuccess, let root = response.jsonObject, (root["ok"] as? Bool) != false else {
            let codeUpper = response.errorCode?
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .uppercased()
            if response.statusCode == 503 || codeUpper == "MAINTENANCE_MODE" {
                return Self.failureFromResponse(
                    response,
                    fallbackMessage: "Hệ thống đang bảo trì. Vui lòng thử lại sau."
                )
            }
            if codeUpper == "VERSION_CONFLICT" || response.statusCode == 409 {
                return .failure(
                    message: "Hồ sơ đã được cập nhật bởi phiên khác. Đã tải lại phiên bản mới nhất, vui lòng kiểm tra và lưu lại.",
                    httpStatus: response.statusCode,
                    errorCode: codeUpper ?? "VERSION_CONFLICT",
                    rawBody: response.rawBody
                )
            }
            if codeUpper == "HRP_PROFILE_VALIDATION_ERROR" {
                let serverMsg = response.errorMessage?.trimmingCharacters(in: .whitespacesAndNewlines)
                return .failure(
                    message: (serverMsg?.isEmpty == false) ? serverMsg! : "Thông tin cập nhật chưa hợp lệ. Vui lòng kiểm tra lại.",
                    httpStatus: response.statusCode,
                    errorCode: codeUpper,
                    rawBody: response.rawBody
                )
            }
            if codeUpper == "HRP_PROFILE_ACCESS_DENIED" {
                return .failure(
                    message: "Bạn không có quyền tự chỉnh sửa hồ sơ này.",
                    httpStatus: response.statusCode,
                    errorCode: codeUpper,
                    rawBody: response.rawBody
                )
            }
            if codeUpper == "HRP_PROFILE_NOT_FOUND" {
                return .failure(
                    message: "Không tìm thấy hồ sơ nhân sự để cập nhật.",
                    httpStatus: response.statusCode,
                    errorCode: codeUpper,
                    rawBody: response.rawBody
                )
            }
            return Self.failureFromResponse(
                response,
                fallbackMessage: "Không thể cập nhật thông tin cá nhân. Vui lòng thử lại."
            )
        }

        let personObj = root["person"] as? [String: Any]
        let parsed = HrpProfilePatchResult(
            replayed: root.optBool("replayed", defaultValue: false),
            personId: root.optNullableString("person_id")
                ?? personObj?.optNullableString("person_id")
                ?? cleanPersonId,
            version: max(1, root.optInt("version", defaultValue: personObj?.optInt("version", defaultValue: expectedVersion) ?? expectedVersion)),
            phone: root.optNullableString("phone") ?? personObj?.optNullableString("phone"),
            contactEmail: root.optNullableString("contact_email") ?? personObj?.optNullableString("contact_email"),
            address: root.optNullableString("address") ?? personObj?.optNullableString("address"),
            jobTitle: root.optNullableString("job_title") ?? personObj?.optNullableString("job_title"),
            updatedAt: root.optNullableString("updated_at") ?? personObj?.optNullableString("updated_at") ?? "",
            auditEventId: root.optNullableString("audit_event_id")
        )
        return .success(parsed, statusCode: response.statusCode)
    }

    // MARK: - Error Mapping Helpers

    private static let homeErrorMessagesVi: [String: String] = [
        "UNAUTHENTICATED": "Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.",
        "ACTOR_NOT_AVAILABLE": "Tài khoản chưa được kích hoạt đầy đủ trên hệ thống BI.",
        "EXTERNAL_ACCOUNT_FORBIDDEN": "Tài khoản cổng ngoài không sử dụng không gian làm việc nội bộ.",
        "HOME_FORBIDDEN": "Bạn chưa được cấp quyền truy cập không gian làm việc này.",
        "HOME_UNAVAILABLE": "Dữ liệu tổng hợp tạm thời gián đoạn. Vui lòng thử lại sau ít giây.",
        "HRP_PROFILE_UNAVAILABLE": "Dịch vụ hồ sơ nhân sự tạm thời gián đoạn. Vui lòng thử lại sau ít giây.",
        "PERSON_NOT_FOUND": "Không tìm thấy hồ sơ nhân sự tương ứng."
    ]

    private static func failureFromResponse<T>(
        _ response: BackendHttpResponse,
        fallbackMessage: String
    ) -> MiniBiApiResult<T> {
        let normalizedCode = response.errorCode?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .uppercased()

        // 503 MAINTENANCE_MODE: ALWAYS surface server message verbatim!
        if response.statusCode == 503 || normalizedCode == "MAINTENANCE_MODE" {
            let serverMessage = response.errorMessage?.trimmingCharacters(in: .whitespacesAndNewlines)
                ?? extractServerMessage(from: response.jsonObject)
            let resolved = (serverMessage?.isEmpty == false) ? serverMessage! : fallbackMessage
            return .failure(
                message: resolved,
                httpStatus: response.statusCode,
                errorCode: normalizedCode,
                rawBody: response.rawBody
            )
        }

        // 403 Partner closure (`ACCOUNT_NOT_AVAILABLE` / `AUTH_LOGIN_MODE_MISMATCH`): propagate cleanly!
        if response.isPartnerClosureForbidden {
            let mapped = normalizedCode.flatMap { BackendHttpClient.codeMessagesVi[$0] }
                ?? response.errorMessage
                ?? fallbackMessage
            return .failure(
                message: mapped,
                httpStatus: response.statusCode,
                errorCode: normalizedCode,
                rawBody: response.rawBody
            )
        }

        if let normalizedCode, let homeMsg = homeErrorMessagesVi[normalizedCode] {
            return .failure(
                message: homeMsg,
                httpStatus: response.statusCode,
                errorCode: normalizedCode,
                rawBody: response.rawBody
            )
        }

        let resolvedMessage: String = {
            if let errMsg = response.errorMessage?.trimmingCharacters(in: .whitespacesAndNewlines), !errMsg.isEmpty {
                return errMsg
            }
            return fallbackMessage
        }()

        return .failure(
            message: resolvedMessage,
            httpStatus: response.statusCode,
            errorCode: normalizedCode,
            rawBody: response.rawBody
        )
    }

    private static func extractServerMessage(from jsonObject: [String: Any]?) -> String? {
        guard let jsonObject else { return nil }
        if let errDict = jsonObject["error"] as? [String: Any],
           let msg = errDict.optNullableString("message", "detail") {
            return msg
        }
        return jsonObject.optNullableString("message", "detail")
    }

    private static func validIsoDateQueryValue(_ raw: String?) -> String? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              trimmed.count == 10
        else {
            return nil
        }
        let parts = trimmed.split(separator: "-")
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.allSatisfy(\.isNumber) })
        else {
            return nil
        }
        return trimmed
    }

    // MARK: - Strict Parsers (`GET /api/home/summary`)

    public static func parseHomeSummaryResponse(
        _ root: [String: Any],
        statusCode: Int = 200
    ) -> MiniBiApiResult<HomeSummaryPayload> {
        guard let okFlag = root["ok"] as? Bool else {
            return .failure(
                message: "Phản hồi không gian làm việc từ máy chủ không hợp lệ.",
                httpStatus: statusCode,
                errorCode: "HOME_SUMMARY_INVALID"
            )
        }
        if !okFlag {
            let errObj = root["error"] as? [String: Any]
            let code = (errObj?.optNullableString("code", "error_code")
                ?? root.optNullableString("code", "error_code"))?.uppercased()
            let serverMsg = errObj?.optNullableString("message", "detail")
                ?? root.optNullableString("message", "detail")
            if statusCode == 503 || code == "MAINTENANCE_MODE", let serverMsg, !serverMsg.isEmpty {
                return .failure(message: serverMsg, httpStatus: statusCode, errorCode: code)
            }
            let message = code.flatMap { homeErrorMessagesVi[$0] ?? BackendHttpClient.codeMessagesVi[$0] }
                ?? serverMsg
                ?? "Dữ liệu không gian làm việc tạm thời không khả dụng."
            return .failure(message: message, httpStatus: statusCode, errorCode: code)
        }

        // Strict stub rejection: `{ "ok": true, "data": {} }` MUST fail cleanly.
        guard let dataObj = root["data"] as? [String: Any], !dataObj.isEmpty else {
            return .failure(
                message: "Dữ liệu không gian làm việc chưa sẵn sàng trên máy chủ.",
                httpStatus: statusCode,
                errorCode: "HOME_SUMMARY_INVALID"
            )
        }

        guard let actorObj = (dataObj["actor"] as? [String: Any]) ?? (dataObj["user"] as? [String: Any]) else {
            return .failure(
                message: "Dữ liệu tài khoản trong không gian làm việc không hợp lệ.",
                httpStatus: statusCode,
                errorCode: "HOME_SUMMARY_INVALID"
            )
        }

        let appUserId = actorObj.optString("app_user_id", "id")
        let displayName = actorObj.optString("display_name", "full_name", "name")
        guard !appUserId.isEmpty || !displayName.isEmpty else {
            return .failure(
                message: "Dữ liệu định danh người dùng trong không gian làm việc bị trống.",
                httpStatus: statusCode,
                errorCode: "HOME_SUMMARY_INVALID"
            )
        }

        guard let capsObj = dataObj["capabilities"] as? [String: Any] else {
            return .failure(
                message: "Thiếu thông tin phân quyền không gian làm việc từ máy chủ.",
                httpStatus: statusCode,
                errorCode: "HOME_SUMMARY_INVALID"
            )
        }

        let todayVn = dataObj.optString("today_vn", "as_of_date")
        let cardsStatusRaw = dataObj["cards_status"] as? [String: Any]
        let hasAnyCardObject = HomeCardId.allCases.contains { cardId in
            dataObj[cardId.rawValue] is [String: Any]
        } || (dataObj["my_assets_summary"] is [String: Any])
        guard (cardsStatusRaw?.isEmpty == false) || !todayVn.isEmpty || hasAnyCardObject else {
            return .failure(
                message: "Dữ liệu tổng hợp không gian làm việc từ máy chủ chưa đầy đủ.",
                httpStatus: statusCode,
                errorCode: "HOME_SUMMARY_INVALID"
            )
        }

        let actor = HomeActorSummary(
            appUserId: appUserId,
            displayName: displayName.isEmpty ? appUserId : displayName,
            personId: actorObj.optNullableString("person_id"),
            recruiterId: actorObj.optNullableString("recruiter_id"),
            employeeCode: actorObj.optNullableString("employee_code")
        )

        let capabilities = parseCapabilities(capsObj)

        var cardsStatus: [HomeCardId: HomeCardStatus] = [:]
        if let cardsStatusRaw {
            for cardId in HomeCardId.allCases {
                if let parsedStatus = HomeCardStatus.parse(cardsStatusRaw.optNullableString(cardId.rawValue)) {
                    cardsStatus[cardId] = parsedStatus
                }
            }
        }

        let profileBanner = (dataObj["profile_banner"] as? [String: Any]).map(parseProfileBanner)
        let rawMyAssetsObj = (dataObj["my_assets_summary"] as? [String: Any])
            ?? ((dataObj["card_attendance_self"] as? [String: Any])?["my_assets_summary"] as? [String: Any])
        let myAssetsSummary: HomeMyAssetsSummary? = rawMyAssetsObj.map { obj in
            HomeMyAssetsSummary(
                activeCount: obj.optInt("active_count"),
                unacknowledgedCount: obj.optInt("unacknowledged_count"),
                totalEstimatedValueVnd: obj.optDouble("total_estimated_value_vnd")
            )
        }
        let cardCrmOperate = (dataObj["card_crm_operate"] as? [String: Any]).map(parseCardCrmOperate)
        let cardCrmManage = (dataObj["card_crm_manage"] as? [String: Any]).map(parseCardCrmManage)
        let cardRecruitOps = (dataObj["card_recruit_ops"] as? [String: Any]).map(parseCardRecruitOps)
        let cardManagerPeople = (dataObj["card_manager_people"] as? [String: Any]).map(parseCardManagerPeople)
        let cardAttendanceSelf = (dataObj["card_attendance_self"] as? [String: Any]).map(parseCardAttendanceSelf)
        let cardPartnerFinance = (dataObj["card_partner_finance"] as? [String: Any]).map(parseCardPartnerFinance)
        let cardAdmin = (dataObj["card_admin"] as? [String: Any]).map(parseCardAdmin)
        let cardBod0Pii = (dataObj["card_bod_0pii"] as? [String: Any]).flatMap(parseCardBod0Pii)

        let payload = HomeSummaryPayload(
            generatedAt: dataObj.optString("generated_at"),
            todayVn: todayVn,
            actor: actor,
            capabilities: capabilities,
            cardsStatus: cardsStatus,
            rawPriorityHighCount: dataObj.optNullableInt("priority_high_count"),
            profileBanner: profileBanner,
            myAssetsSummary: myAssetsSummary,
            cardCrmOperate: cardCrmOperate,
            cardCrmManage: cardCrmManage,
            cardRecruitOps: cardRecruitOps,
            cardManagerPeople: cardManagerPeople,
            cardAttendanceSelf: cardAttendanceSelf,
            cardPartnerFinance: cardPartnerFinance,
            cardAdmin: cardAdmin,
            cardBod0Pii: cardBod0Pii
        )

        return .success(payload, statusCode: statusCode)
    }

    private static func parseCapabilities(_ obj: [String: Any]) -> HomeCapabilitiesSummary {
        HomeCapabilitiesSummary(
            hasRecruitmentReportingScope: obj.optBool("has_recruitment_reporting_scope"),
            recruitmentReportingAudience: obj.optNullableString("recruitment_reporting_audience"),
            isFullAdmin: obj.optBool("is_full_admin"),
            isBod: obj.optBool("is_bod"),
            canOperateCrm: obj.optBool("can_operate_crm"),
            canManageCrm: obj.optBool("can_manage_crm"),
            canResolveCrmDisputes: obj.optBool("can_resolve_crm_disputes"),
            canAdminCrm: obj.optBool("can_admin_crm"),
            canViewCrmBodAnalytics: obj.optBool("can_view_crm_bod_analytics"),
            canDirectEntry: obj.optBool("can_direct_entry"),
            isProjectManager: obj.optBool("is_project_manager"),
            isProjectAccountant: obj.optBool("is_project_accountant"),
            canApproveLeaveAndExplanations: obj.optBool("can_approve_leave_and_explanations"),
            canReviewWorkReports: obj.optBool("can_review_work_reports"),
            canViewAttendanceReport: obj.optBool("can_view_attendance_report"),
            canViewLeaveAdmin: obj.optBool("can_view_leave_admin"),
            canViewVendorFinance: obj.optBool("can_view_vendor_finance"),
            canViewVendorFinanceAll: obj.optBool("can_view_vendor_finance_all"),
            canRecordVendorFinance: obj.optBool("can_record_vendor_finance"),
            canReconcileVendorFinance: obj.optBool("can_reconcile_vendor_finance"),
            canViewBod0Pii: obj.optBool("can_view_bod_0pii"),
            canViewAdmin: obj.optBool("can_view_admin"),
            hasWorkReportObligations: obj.optBool("has_work_report_obligations"),
            canAccessLeave: obj.optBool("can_access_leave"),
            allowedWorkerTabs: obj.optStringArray("allowed_worker_tabs")
        )
    }

    private static func parseProfileBanner(_ obj: [String: Any]) -> HomeProfileBanner {
        let missingFields = obj.optStringArray("missing_fields")
        let profileState = obj.optString("profile_state", defaultValue: "LINKED")
        return HomeProfileBanner(
            profileState: profileState,
            readOnly: obj.optBool("read_only", defaultValue: true),
            href: obj.optString("href", defaultValue: "/profile"),
            missingFields: missingFields,
            missingCount: obj.optNullableInt("missing_count") ?? missingFields.count,
            isComplete: obj["is_complete"] != nil ? obj.optBool("is_complete") : nil,
            personId: obj.optNullableString("person_id"),
            employeeCode: obj.optNullableString("employee_code"),
            jobTitle: obj.optNullableString("job_title")
        )
    }

    private static func parseCardCrmOperate(_ obj: [String: Any]) -> HomeCardCrmOperate {
        let items = obj.optObjectArray("items").compactMap { row -> HomeCrmOperateItem? in
            let cycleId = row.optString("care_cycle_id")
            guard !cycleId.isEmpty else { return nil }
            return HomeCrmOperateItem(
                careCycleId: cycleId,
                contactId: row.optString("contact_id"),
                fullName: row.optString("full_name", defaultValue: "Ứng viên"),
                primaryPhone: row.optNullableString("primary_phone"),
                stage: row.optString("stage", defaultValue: "NEW"),
                latestSourceChannel: row.optString("latest_source_channel"),
                assignmentOrigin: row.optNullableString("assignment_origin"),
                protectionKind: row.optNullableString("protection_kind"),
                protectionExpiresAt: row.optNullableString("protection_expires_at"),
                stopCareProposed: row.optBool("stop_care_proposed"),
                stopCareProposedAt: row.optNullableString("stop_care_proposed_at"),
                lastContactAt: row.optNullableString("last_contact_at"),
                nextActionDueAt: row.optNullableString("next_action_due_at"),
                hasNewInboundTouch: row.optBool("has_new_inbound_touch"),
                targetProjectId: row.optNullableString("target_project_id"),
                targetProjectName: row.optNullableString("target_project_name"),
                version: max(1, row.optInt("version", defaultValue: 1))
            )
        }

        let inboxItems = obj.optObjectArray("inbox_items").compactMap { row -> HomeCrmOperateInboxItem? in
            let convId = row.optString("conversation_id")
            guard !convId.isEmpty else { return nil }
            return HomeCrmOperateInboxItem(
                conversationId: convId,
                channelKind: row.optString("channel_kind", defaultValue: "ZALO_OA"),
                externalDisplayName: row.optNullableString("external_display_name"),
                contactFullName: row.optNullableString("contact_full_name"),
                primaryPhone: row.optNullableString("primary_phone"),
                slaBreached: row.optBool("sla_breached"),
                unreadCount: max(0, row.optInt("unread_count")),
                waitingAgentReplySince: row.optNullableString("waiting_agent_reply_since"),
                lastMessagePreview: row.optNullableString("last_message_preview"),
                lastMessageAt: row.optNullableString("last_message_at"),
                careCycleId: row.optNullableString("care_cycle_id")
            )
        }

        let appointments = obj.optObjectArray("managed_project_appointments").compactMap { row -> HomeCrmManagedProjectAppointment? in
            let appId = row.optString("appointment_id")
            guard !appId.isEmpty else { return nil }
            return HomeCrmManagedProjectAppointment(
                appointmentId: appId,
                careCycleId: row.optString("care_cycle_id"),
                contactId: row.optString("contact_id"),
                fullName: row.optString("full_name", defaultValue: "Ứng viên"),
                phoneNormalized: row.optNullableString("phone_normalized"),
                workerCode: row.optNullableString("worker_code"),
                scheduledAt: row.optString("scheduled_at"),
                projectId: row.optNullableString("project_id"),
                projectName: row.optNullableString("project_name"),
                assignedAppUserId: row.optNullableString("assigned_app_user_id"),
                assignedDisplayName: row.optNullableString("assigned_display_name"),
                locationText: row.optNullableString("location_text")
            )
        }

        let disputeAttention = obj.optObjectArray("dispute_attention_items").map { row in
            HomeCrmAdvisorDisputeAttentionItem(
                itemKind: row.optString("item_kind", defaultValue: "OPEN_DISPUTE"),
                disputeId: row.optNullableString("dispute_id"),
                careCycleId: row.optNullableString("care_cycle_id"),
                entryId: row.optNullableString("entry_id"),
                workerCode: row.optNullableString("worker_code"),
                employeeCode: row.optNullableString("employee_code"),
                fullName: row.optString("full_name", defaultValue: "Ứng viên"),
                projectName: row.optNullableString("project_name"),
                targetProjectName: row.optNullableString("target_project_name"),
                actualRecruiterName: row.optNullableString("actual_recruiter_name"),
                qldaResponseStatus: row.optNullableString("qlda_response_status"),
                qldaResponseNote: row.optNullableString("qlda_response_note"),
                reason: row.optNullableString("reason"),
                createdAt: row.optString("created_at")
            )
        }

        return HomeCardCrmOperate(
            scopeMode: obj.optString("scope_mode", defaultValue: "MINE"),
            overdueCount: obj.optInt("overdue_count"),
            dueTodayCount: obj.optInt("due_today_count"),
            todayAppointmentsCount: obj.optInt("today_appointments_count"),
            slaBreachedCount: obj.optInt("sla_breached_count"),
            totalActiveCount: obj.optInt("total_active_count"),
            mismatchOrDisputeCount: obj.optInt("mismatch_or_dispute_count", defaultValue: disputeAttention.count),
            items: items,
            inboxItems: inboxItems,
            managedProjectAppointments: appointments,
            disputeAttentionItems: disputeAttention
        )
    }

    private static func parseCardCrmManage(_ obj: [String: Any]) -> HomeCardCrmManage {
        let reconcileItems = obj.optObjectArray("reconcile_items").compactMap { row -> HomeCrmManageReconcileItem? in
            let convId = row.optString("conversion_id")
            guard !convId.isEmpty else { return nil }
            return HomeCrmManageReconcileItem(
                conversionId: convId,
                careCycleId: row.optString("care_cycle_id"),
                fullName: row.optString("full_name", defaultValue: "Ứng viên"),
                workerCode: row.optNullableString("worker_code"),
                targetProjectId: row.optNullableString("target_project_id"),
                targetProjectName: row.optNullableString("target_project_name"),
                matchTier: row.optString("match_tier"),
                createdAt: row.optString("created_at")
            )
        }

        let openDisputeItems = obj.optObjectArray("open_dispute_items").compactMap { row -> HomeCrmManageOpenDisputeItem? in
            let disputeId = row.optString("dispute_id")
            guard !disputeId.isEmpty else { return nil }
            return HomeCrmManageOpenDisputeItem(
                disputeId: disputeId,
                careCycleId: row.optNullableString("care_cycle_id"),
                entryId: row.optString("entry_id"),
                workerCode: row.optNullableString("worker_code"),
                employeeCode: row.optString("employee_code"),
                fullName: row.optString("full_name", defaultValue: "Người lao động"),
                projectName: row.optNullableString("project_name"),
                claimantDisplayName: row.optString("claimant_display_name"),
                liveEntryRecruiterName: row.optNullableString("live_entry_recruiter_name"),
                qldaResponseStatus: row.optString("qlda_response_status", defaultValue: "PENDING"),
                qldaResponseNote: row.optNullableString("qlda_response_note"),
                reason: row.optString("reason"),
                version: max(1, row.optInt("version", defaultValue: 1)),
                createdAt: row.optString("created_at")
            )
        }

        let unassignedInbox = obj.optObjectArray("unassigned_inbox_items").compactMap { row -> HomeCrmManageUnassignedInboxItem? in
            let convId = row.optString("conversation_id")
            guard !convId.isEmpty else { return nil }
            return HomeCrmManageUnassignedInboxItem(
                conversationId: convId,
                channelKind: row.optString("channel_kind", defaultValue: "ZALO_OA"),
                externalDisplayName: row.optNullableString("external_display_name"),
                contactFullName: row.optNullableString("contact_full_name"),
                slaBreached: row.optBool("sla_breached"),
                waitingAgentReplySince: row.optNullableString("waiting_agent_reply_since"),
                lastMessageAt: row.optNullableString("last_message_at")
            )
        }

        return HomeCardCrmManage(
            resolverOnlyMode: obj.optBool("resolver_only_mode"),
            commonPoolQueued: obj.optInt("common_pool_queued"),
            vendorQueuedAvailable: obj.optInt("vendor_queued_available"),
            stopCareProposedCount: obj.optInt("stop_care_proposed_count"),
            pendingReconcileCount: obj.optInt("pending_reconcile_count"),
            openDisputesCount: obj.optInt("open_disputes_count"),
            inboxNeedsAssignmentCount: obj.optInt("inbox_needs_assignment_count"),
            inboxSlaBreachedCount: obj.optInt("inbox_sla_breached_count"),
            reconcileItems: reconcileItems,
            openDisputeItems: openDisputeItems,
            unassignedInboxItems: unassignedInbox
        )
    }

    private static func parseCardRecruitOps(_ obj: [String: Any]) -> HomeCardRecruitOps {
        let pendingItems = obj.optObjectArray("pending_items").compactMap { row -> HomeRecruitOpsPendingItem? in
            let entryId = row.optString("entry_id")
            guard !entryId.isEmpty else { return nil }
            return HomeRecruitOpsPendingItem(
                entryId: entryId,
                employeeCode: row.optString("employee_code"),
                workerName: row.optString("worker_name", defaultValue: "Người lao động"),
                projectId: row.optString("project_id"),
                projectName: row.optNullableString("project_name"),
                sourceProjectName: row.optNullableString("source_project_name"),
                targetEntryId: row.optNullableString("target_entry_id"),
                targetProjectId: row.optNullableString("target_project_id"),
                targetProjectName: row.optNullableString("target_project_name"),
                notificationKind: row.optNullableString("notification_kind"),
                deepLinkPath: row.optNullableString("deep_link_path"),
                issueKind: row.optString("issue_kind", defaultValue: "PENDING_CONFIRMATION"),
                notificationId: row.optNullableString("notification_id"),
                firstWorkDate: row.optNullableString("first_work_date")
            )
        }

        let salaryAdvanceAttention: HomeQldaSalaryAdvanceAttention? = (obj["qlda_salary_advance_attention"] as? [String: Any]).map { advObj in
            let items = advObj.optObjectArray("items").compactMap { row -> HomeQldaSalaryAdvanceAttentionItem? in
                let reqId = row.optString("request_id")
                guard !reqId.isEmpty else { return nil }
                return HomeQldaSalaryAdvanceAttentionItem(
                    requestId: reqId,
                    projectId: row.optString("project_id"),
                    projectName: row.optNullableString("project_name"),
                    workerName: row.optString("worker_name", defaultValue: "Người lao động"),
                    requestedAmountVnd: parseSafeInt64(row, keys: "requested_amount_vnd"),
                    requestState: row.optString("request_state"),
                    evidenceReviewState: row.optString("evidence_review_state"),
                    paymentMethod: row.optNullableString("payment_method"),
                    version: max(1, row.optInt("version", defaultValue: 1))
                )
            }
            return HomeQldaSalaryAdvanceAttention(
                needsInfoCount: advObj.optInt("needs_info_count"),
                retakeRequiredCount: advObj.optInt("retake_required_count"),
                notUploadedCount: advObj.optInt("not_uploaded_count"),
                items: items
            )
        }

        let anomalies: HomeWorkerAttendanceAnomalies? = (obj["worker_attendance_anomalies"] as? [String: Any]).map { anObj in
            HomeWorkerAttendanceAnomalies(
                openCount: anObj.optInt("open_count"),
                missingCheckoutCount: anObj.optInt("missing_checkout_count"),
                projectChangedMidShiftCount: anObj.optInt("project_changed_mid_shift_count")
            )
        }

        let crmPendingHandoffs: HomeCrmPendingHandoffs? = (obj["crm_pending_handoffs"] as? [String: Any]).map { hObj in
            let handoffItems = hObj.optObjectArray("items").compactMap { row -> HomeCrmPendingHandoffItem? in
                let convId = row.optString("conversion_id")
                guard !convId.isEmpty else { return nil }
                return HomeCrmPendingHandoffItem(
                    conversionId: convId,
                    careCycleId: row.optString("care_cycle_id"),
                    workerId: row.optString("worker_id"),
                    workerCode: row.optString("worker_code"),
                    fullName: row.optString("full_name", defaultValue: "Ứng viên"),
                    phone: row.optNullableString("phone"),
                    targetProjectId: row.optString("target_project_id"),
                    targetProjectName: row.optString("target_project_name"),
                    advisorAppUserId: row.optNullableString("advisor_app_user_id"),
                    advisorDisplayName: row.optString("advisor_display_name"),
                    advisorRecruiterId: row.optNullableString("advisor_recruiter_id"),
                    handoffNote: row.optNullableString("handoff_note"),
                    createdAt: row.optString("created_at")
                )
            }
            let qldaDisputes = hObj.optObjectArray("qlda_disputes").compactMap { row -> HomeQldaPendingDisputeItem? in
                let dispId = row.optString("dispute_id")
                guard !dispId.isEmpty else { return nil }
                return HomeQldaPendingDisputeItem(
                    disputeId: dispId,
                    entryId: row.optString("entry_id"),
                    careCycleId: row.optNullableString("care_cycle_id"),
                    workerId: row.optNullableString("worker_id"),
                    workerCode: row.optNullableString("worker_code"),
                    employeeCode: row.optString("employee_code"),
                    fullName: row.optString("full_name", "worker_name", defaultValue: "Người lao động"),
                    workerName: row.optNullableString("worker_name"),
                    projectId: row.optString("project_id"),
                    projectName: row.optString("project_name"),
                    targetProjectId: row.optNullableString("target_project_id"),
                    targetProjectName: row.optNullableString("target_project_name"),
                    firstWorkDate: row.optString("first_work_date"),
                    liveEntryRecruiterName: row.optNullableString("live_entry_recruiter_name"),
                    claimantAppUserId: row.optString("claimant_app_user_id"),
                    claimantDisplayName: row.optString("claimant_display_name"),
                    reason: row.optString("reason"),
                    qldaResponseStatus: row.optString("qlda_response_status", defaultValue: "PENDING"),
                    version: max(1, row.optInt("version", defaultValue: 1)),
                    createdAt: row.optString("created_at")
                )
            }
            let totalCount = hObj.optInt("total_count", defaultValue: handoffItems.count)
            let qldaDisputesCount = hObj.optInt("qlda_disputes_count", defaultValue: qldaDisputes.count)
            return HomeCrmPendingHandoffs(
                totalCount: totalCount,
                items: handoffItems,
                qldaDisputesCount: qldaDisputesCount,
                qldaDisputes: qldaDisputes,
                actionableTotalCount: hObj.optNullableInt("actionable_total_count")
            )
        }

        return HomeCardRecruitOps(
            isProjectManager: obj.optBool("is_project_manager"),
            myHiredWeekCount: obj.optInt("my_hired_week_count"),
            myHiredMonthCount: obj.optInt("my_hired_month_count"),
            pendingConfirmationCount: obj.optInt("pending_confirmation_count"),
            cccdNeedsReviewCount: obj.optInt("cccd_needs_review_count"),
            openPostsCount: obj.optInt("open_posts_count"),
            myOpenPostsCount: obj.optInt("my_open_posts_count"),
            transferUnreadCount: obj.optInt("transfer_unread_count"),
            pendingItems: pendingItems,
            qldaSalaryAdvanceAttention: salaryAdvanceAttention,
            workerAttendanceAnomalies: anomalies,
            crmPendingHandoffs: crmPendingHandoffs
        )
    }

    private static func parseCardManagerPeople(_ obj: [String: Any]) -> HomeCardManagerPeople {
        let leaveItems = obj.optObjectArray("leave_pending_items").compactMap { row -> HomeManagerLeaveItem? in
            let reqId = row.optString("request_id")
            guard !reqId.isEmpty else { return nil }
            return HomeManagerLeaveItem(
                requestId: reqId,
                employeeName: row.optString("employee_name", defaultValue: "Nhân sự"),
                employeeCode: row.optNullableString("employee_code"),
                requestedUnits: row.optInt("requested_units"),
                payTreatment: row.optString("pay_treatment", defaultValue: "PAID"),
                startDate: row.optNullableString("start_date"),
                endDate: row.optNullableString("end_date"),
                submittedAt: row.optString("submitted_at"),
                rowVersion: max(1, row.optInt("row_version", defaultValue: 1))
            )
        }

        let explanationItems = obj.optObjectArray("explanation_pending_items").compactMap { row -> HomeManagerExplanationItem? in
            let expId = row.optString("explanation_id")
            guard !expId.isEmpty else { return nil }
            return HomeManagerExplanationItem(
                explanationId: expId,
                employeeName: row.optString("employee_name", defaultValue: "Nhân sự"),
                employeeCode: row.optNullableString("employee_code"),
                businessDate: row.optString("business_date"),
                slotCode: row.optString("slot_code"),
                slotLabel: row.optString("slot_label"),
                targetTime: row.optString("target_time"),
                originalSlotStatus: row.optString("original_slot_status"),
                submittedAt: row.optString("submitted_at"),
                rowVersion: max(1, row.optInt("row_version", defaultValue: 1))
            )
        }

        let workReportItems = obj.optObjectArray("work_report_pending_items").compactMap { row -> HomeManagerWorkReportItem? in
            let obId = row.optString("obligation_id")
            let subId = row.optString("submission_id")
            guard !obId.isEmpty || !subId.isEmpty else { return nil }
            return HomeManagerWorkReportItem(
                obligationId: obId,
                submissionId: subId,
                templateName: row.optString("template_name", defaultValue: "Báo cáo công việc"),
                assigneeName: row.optString("assignee_name", defaultValue: "Nhân sự"),
                teamName: row.optNullableString("team_name"),
                periodKey: row.optString("period_key"),
                submittedAt: row.optString("submitted_at"),
                isLate: row.optBool("is_late"),
                version: max(1, row.optInt("version", defaultValue: 1))
            )
        }

        let todayAttendance: HomeManagerTodayAttendance? = (obj["today_attendance"] as? [String: Any]).map { attObj in
            let previews = attObj.optObjectArray("preview_items").compactMap { row -> HomeManagerTodayAttendancePreviewItem? in
                let chkId = row.optString("checkin_id")
                guard !chkId.isEmpty else { return nil }
                return HomeManagerTodayAttendancePreviewItem(
                    checkinId: chkId,
                    appUserId: row.optString("app_user_id"),
                    employeeName: row.optString("employee_name", defaultValue: "Nhân sự"),
                    employeeCode: row.optNullableString("employee_code"),
                    sequenceInDay: max(1, row.optInt("sequence_in_day", defaultValue: 1)),
                    capturedAt: row.optString("captured_at"),
                    distanceStatus: row.optNullableString("distance_status")
                )
            }
            return HomeManagerTodayAttendance(
                businessDate: attObj.optString("business_date"),
                scopeKind: attObj.optString("scope_kind"),
                checkedInEmployeesCount: attObj.optInt("checked_in_employees_count"),
                totalCheckinsCount: attObj.optInt("total_checkins_count"),
                approvedLeaveTodayCount: attObj.optInt("approved_leave_today_count"),
                pendingLeaveTodayCount: attObj.optInt("pending_leave_today_count"),
                previewItems: previews
            )
        }

        return HomeCardManagerPeople(
            canApproveLeave: obj.optBool("can_approve_leave"),
            canApproveExplanations: obj.optBool("can_approve_explanations"),
            canReviewWorkReports: obj.optBool("can_review_work_reports"),
            canViewAttendanceReport: obj.optBool("can_view_attendance_report"),
            canViewLeaveAdmin: obj.optBool("can_view_leave_admin"),
            leavePendingCount: obj.optInt("leave_pending_count"),
            leavePendingItems: leaveItems,
            explanationPendingCount: obj.optInt("explanation_pending_count"),
            explanationPendingItems: explanationItems,
            workReportPendingCount: obj.optInt("work_report_pending_count"),
            workReportPendingItems: workReportItems,
            todayAttendance: todayAttendance
        )
    }

    private static func parseCardAttendanceSelf(_ obj: [String: Any]) -> HomeCardAttendanceSelf {
        let checkinObj = (obj["today_checkin"] as? [String: Any]) ?? [:]
        let monthObj = (obj["month_attendance"] as? [String: Any]) ?? [:]
        let leaveObj = (obj["leave"] as? [String: Any]) ?? [:]
        let expObj = (obj["my_explanations"] as? [String: Any]) ?? [:]
        let wrObj = (obj["my_work_reports"] as? [String: Any]) ?? [:]
        let bulObj = (obj["bulletins"] as? [String: Any]) ?? [:]

        let wrItems = wrObj.optObjectArray("items").compactMap { row -> HomeSelfWorkReportItem? in
            let obId = row.optString("obligation_id")
            guard !obId.isEmpty else { return nil }
            return HomeSelfWorkReportItem(
                obligationId: obId,
                templateName: row.optString("template_name", defaultValue: "Báo cáo công việc"),
                periodKey: row.optString("period_key"),
                dueAt: row.optString("due_at"),
                submissionState: row.optString("submission_state", defaultValue: "NOT_STARTED"),
                isOverdue: row.optBool("is_overdue")
            )
        }

        let bulItems = bulObj.optObjectArray("items").compactMap { row -> HomeSelfBulletinItem? in
            let bulId = row.optString("bulletin_id")
            guard !bulId.isEmpty else { return nil }
            return HomeSelfBulletinItem(
                bulletinId: bulId,
                title: row.optString("title"),
                category: row.optString("category", defaultValue: "GENERAL"),
                isPinned: row.optBool("is_pinned"),
                isUnread: row.optBool("is_unread"),
                publishedAt: row.optNullableString("published_at")
            )
        }

        return HomeCardAttendanceSelf(
            todayVn: obj.optString("today_vn"),
            todayCheckin: HomeSelfTodayCheckin(
                checkedIn: checkinObj.optBool("checked_in"),
                checkinCount: checkinObj.optInt("checkin_count"),
                firstCheckinAt: checkinObj.optNullableString("first_checkin_at"),
                lastCheckinAt: checkinObj.optNullableString("last_checkin_at")
            ),
            monthAttendance: HomeSelfMonthAttendance(
                yearMonth: monthObj.optString("year_month"),
                checkedInDays: monthObj.optInt("checked_in_days"),
                totalCheckins: monthObj.optInt("total_checkins"),
                approvedLeaveDaysUnits: monthObj.optInt("approved_leave_days_units"),
                approvedExplanationsCount: monthObj.optInt("approved_explanations_count")
            ),
            leave: HomeSelfLeaveSummary(
                profileConfigured: leaveObj.optBool("profile_configured"),
                employmentStatus: leaveObj.optString("employment_status", defaultValue: "UNCONFIGURED"),
                availableUnits: leaveObj.optInt("available_units"),
                reservedUnits: leaveObj.optInt("reserved_units"),
                pendingRequestsCount: leaveObj.optInt("pending_requests_count"),
                carryOverUnits: leaveObj.optInt("carry_over_units"),
                carryOverExpiresAfterDate: leaveObj.optNullableString("carry_over_expires_after_date")
            ),
            myExplanations: HomeSelfExplanationsSummary(
                pendingCount: expObj.optInt("pending_count"),
                todayEligibleMissingOrLateCount: expObj.optInt("today_eligible_missing_or_late_count")
            ),
            myWorkReports: HomeSelfWorkReportsSummary(
                hasObligations: wrObj.optBool("has_obligations"),
                activeCount: wrObj.optInt("active_count"),
                overdueCount: wrObj.optInt("overdue_count"),
                rejectedCount: wrObj.optInt("rejected_count"),
                items: wrItems
            ),
            bulletins: HomeSelfBulletinsSummary(
                unreadCount: bulObj.optInt("unread_count"),
                items: bulItems
            )
        )
    }

    private static func parseCardPartnerFinance(_ obj: [String: Any]) -> HomeCardPartnerFinance {
        let vendorFinance: HomeVendorFinanceSummary? = (obj["vendor_finance"] as? [String: Any]).map { vfObj in
            let hotLedgers = vfObj.optObjectArray("hot_subledgers").compactMap { row -> HomeHotSubledgerItem? in
                let partnerId = row.optString("partner_id")
                guard !partnerId.isEmpty else { return nil }
                return HomeHotSubledgerItem(
                    partnerKind: row.optString("partner_kind", defaultValue: "VENDOR"),
                    partnerId: partnerId,
                    partnerDisplayName: row.optString("partner_display_name", defaultValue: "Đối tác"),
                    projectId: row.optNullableString("project_id"),
                    projectDisplayName: row.optNullableString("project_display_name"),
                    contractType: row.optString("contract_type", defaultValue: "UNSPECIFIED"),
                    currentBalanceMinor: parseSafeInt64(row, keys: "current_balance_minor"),
                    overduePayableMinor: parseSafeInt64(row, keys: "overdue_payable_minor"),
                    dueTodayPayableMinor: parseSafeInt64(row, keys: "due_today_payable_minor"),
                    dueStatus: row.optString("due_status", defaultValue: "PAYABLE")
                )
            }
            return HomeVendorFinanceSummary(
                overduePayableMinor: parseSafeInt64(vfObj, keys: "overdue_payable_minor"),
                overdueEntryCount: vfObj.optInt("overdue_entry_count"),
                partnersWithOverdueCount: vfObj.optInt("partners_with_overdue_count"),
                dueTodayPayableMinor: parseSafeInt64(vfObj, keys: "due_today_payable_minor"),
                dueTodayEntryCount: vfObj.optInt("due_today_entry_count"),
                sharedAdvanceBalanceMinor: parseSafeInt64(vfObj, keys: "shared_advance_balance_minor"),
                uninitializedVendorCount: vfObj.optInt("uninitialized_vendor_count"),
                hotSubledgers: hotLedgers
            )
        }

        let salaryAdvanceAcc: HomeAccountantSalaryAdvanceSummary? = (obj["salary_advance_accountant"] as? [String: Any]).map { saObj in
            let items = saObj.optObjectArray("items").compactMap { row -> HomeAccountantSalaryAdvanceItem? in
                let reqId = row.optString("request_id")
                guard !reqId.isEmpty else { return nil }
                return HomeAccountantSalaryAdvanceItem(
                    requestId: reqId,
                    projectId: row.optString("project_id"),
                    projectName: row.optNullableString("project_name"),
                    workerName: row.optString("worker_name", defaultValue: "Người lao động"),
                    pmDisplayName: row.optNullableString("pm_display_name"),
                    requestedAmountVnd: parseSafeInt64(row, keys: "requested_amount_vnd"),
                    requestState: row.optString("request_state"),
                    evidenceReviewState: row.optString("evidence_review_state"),
                    paymentMethod: row.optNullableString("payment_method"),
                    hasValidatedPortrait: row.optBool("has_validated_portrait"),
                    canDecide: row.optBool("can_decide"),
                    version: max(1, row.optInt("version", defaultValue: 1))
                )
            }
            return HomeAccountantSalaryAdvanceSummary(
                openCount: saObj.optInt("open_count"),
                openAmountVnd: parseSafeInt64(saObj, keys: "open_amount_vnd"),
                pendingReviewCount: saObj.optInt("pending_review_count"),
                waitingPmCount: saObj.optInt("waiting_pm_count"),
                items: items
            )
        }

        return HomeCardPartnerFinance(
            canViewVendorFinance: obj.optBool("can_view_vendor_finance"),
            canRecordVendorFinance: obj.optBool("can_record_vendor_finance"),
            canReconcileVendorFinance: obj.optBool("can_reconcile_vendor_finance"),
            canViewSharedAdvance: obj.optBool("can_view_shared_advance"),
            visibilityScope: obj.optNullableString("visibility_scope"),
            vendorFinance: vendorFinance,
            salaryAdvanceAccountant: salaryAdvanceAcc
        )
    }

    private static func parseCardAdmin(_ obj: [String: Any]) -> HomeCardAdmin {
        let maintObj = (obj["maintenance"] as? [String: Any]) ?? [:]
        return HomeCardAdmin(
            maintenance: HomeAdminMaintenanceState(
                biEnabled: maintObj.optBool("bi_enabled"),
                biMessage: maintObj.optString("bi_message"),
                portalEnabled: maintObj.optBool("portal_enabled"),
                portalMessage: maintObj.optString("portal_message"),
                version: max(1, maintObj.optInt("version", defaultValue: 1))
            ),
            openReviewHoldsCount: obj.optInt("open_review_holds_count"),
            cccdNeedsReviewCount: obj.optInt("cccd_needs_review_count"),
            totalUsersCount: obj.optInt("total_users_count"),
            activeUsersCount: obj.optInt("active_users_count"),
            disabledUsersCount: obj.optInt("disabled_users_count"),
            activePersonsCount: obj.optInt("active_persons_count"),
            unlinkedActiveUsersCount: obj.optInt("unlinked_active_users_count")
        )
    }

    private static func parseCardBod0Pii(_ obj: [String: Any]) -> HomeCardBod0Pii? {
        // Strictly enforce zero PII: reject card if server ever sets strict_zero_pii = false.
        let strictZeroPii = obj.optBool("strict_zero_pii", defaultValue: true)
        guard strictZeroPii else { return nil }

        let wf: HomeBodWorkforce3Channels? = (obj["workforce_3_channels"] as? [String: Any]).map { wfObj in
            let channels = wfObj.optObjectArray("channels").compactMap { row -> HomeBodWorkforceChannel? in
                let key = row.optString("channel_key")
                guard !key.isEmpty else { return nil }
                return HomeBodWorkforceChannel(
                    channelKey: key,
                    hired30d: row.optInt("hired_30d"),
                    workingOn: row.optInt("working_on")
                )
            }
            return HomeBodWorkforce3Channels(
                hired30dTotal: wfObj.optInt("hired_30d_total"),
                workingOnCount: wfObj.optInt("working_on_count"),
                waitingPendingCount: wfObj.optInt("waiting_pending_count"),
                offTotalCount: wfObj.optInt("off_total_count"),
                d7RetentionPct: parseSafeNullableDouble(wfObj, key: "d7_retention_pct"),
                channels: channels
            )
        }

        let crm: HomeBodCrm30dAndOmnichannel? = (obj["crm_30d_and_omnichannel"] as? [String: Any]).map { crmObj in
            let omniObj = (crmObj["omnichannel"] as? [String: Any]) ?? [:]
            return HomeBodCrm30dAndOmnichannel(
                totalCycles30d: crmObj.optInt("total_cycles_30d"),
                contacted30d: crmObj.optInt("contacted_30d"),
                interviewScheduled30d: crmObj.optInt("interview_scheduled_30d"),
                converted30d: crmObj.optInt("converted_30d"),
                conversionRatePct: parseSafeNullableDouble(crmObj, key: "conversion_rate_pct") ?? 0,
                pendingReconcileCount: crmObj.optInt("pending_reconcile_count"),
                canEditDispatchWeights: crmObj.optBool("can_edit_dispatch_weights"),
                omnichannel: HomeBodOmnichannelSummary(
                    totalConversations30d: omniObj.optInt("total_conversations_30d"),
                    zaloConversations30d: omniObj.optInt("zalo_conversations_30d"),
                    facebookConversations30d: omniObj.optInt("facebook_conversations_30d"),
                    phoneCaptured30d: omniObj.optInt("phone_captured_30d"),
                    slaBreachedOpenCount: omniObj.optInt("sla_breached_open_count"),
                    avgFirstResponseSeconds: omniObj.optNullableInt("avg_first_response_seconds")
                )
            )
        }

        let salAdv: HomeBodSalaryAdvanceSupervisory? = (obj["salary_advance_supervisory"] as? [String: Any]).map { saObj in
            HomeBodSalaryAdvanceSupervisory(
                readOnly: saObj.optBool("read_only", defaultValue: true),
                openCount: saObj.optInt("open_count"),
                needsInfoCount: saObj.optInt("needs_info_count"),
                pendingReviewCount: saObj.optInt("pending_review_count"),
                approvedMonthAmountVnd: parseSafeInt64(saObj, keys: "approved_month_amount_vnd"),
                reviewedMonthAmountVnd: parseSafeInt64(saObj, keys: "reviewed_month_amount_vnd")
            )
        }

        let vfOverdue: HomeBodVendorFinanceOverdue? = (obj["vendor_finance_overdue"] as? [String: Any]).map { vfObj in
            HomeBodVendorFinanceOverdue(
                totalOverduePayableMinor: parseSafeInt64(vfObj, keys: "total_overdue_payable_minor"),
                overdueEntryCount: vfObj.optInt("overdue_entry_count"),
                partnersWithOverdueCount: vfObj.optInt("partners_with_overdue_count")
            )
        }

        return HomeCardBod0Pii(
            strictZeroPii: true,
            workforce3Channels: wf,
            crm30dAndOmnichannel: crm,
            salaryAdvanceSupervisory: salAdv,
            vendorFinanceOverdue: vfOverdue
        )
    }

    // MARK: - Strict Parser (`GET /api/hrp-profiles/me` — top-level `"profile"` key!)

    public static func parseHrpProfileResponse(
        _ root: [String: Any],
        statusCode: Int = 200
    ) -> MiniBiApiResult<HrpProfilePayload> {
        guard let okFlag = root["ok"] as? Bool else {
            return .failure(
                message: "Phản hồi hồ sơ nhân sự từ máy chủ không hợp lệ.",
                httpStatus: statusCode,
                errorCode: "HRP_PROFILE_INVALID"
            )
        }
        if !okFlag {
            let errObj = root["error"] as? [String: Any]
            let code = (errObj?.optNullableString("code", "error_code")
                ?? root.optNullableString("code", "error_code"))?.uppercased()
            let serverMsg = errObj?.optNullableString("message", "detail")
                ?? root.optNullableString("message", "detail")
            if statusCode == 503 || code == "MAINTENANCE_MODE", let serverMsg, !serverMsg.isEmpty {
                return .failure(message: serverMsg, httpStatus: statusCode, errorCode: code)
            }
            let message = code.flatMap { homeErrorMessagesVi[$0] ?? BackendHttpClient.codeMessagesVi[$0] }
                ?? serverMsg
                ?? "Không thể tải hồ sơ nhân sự cá nhân."
            return .failure(message: message, httpStatus: statusCode, errorCode: code)
        }

        // CRITICAL: `/api/hrp-profiles/me` MUST read top-level `"profile"` key, NEVER `"data"`.
        guard let profileObj = root["profile"] as? [String: Any], !profileObj.isEmpty else {
            return .failure(
                message: "Dữ liệu hồ sơ nhân sự cá nhân không hợp lệ.",
                httpStatus: statusCode,
                errorCode: "HRP_PROFILE_INVALID"
            )
        }

        let profileState = profileObj.optString("profile_state", defaultValue: "LINKED")
        let viewerMode = profileObj.optString("viewer_mode", defaultValue: "SELF")
        let canEditFields = profileObj.optBool("can_edit_fields", defaultValue: false)
        let readOnly = profileObj["read_only"] != nil
            ? profileObj.optBool("read_only", defaultValue: !canEditFields)
            : !canEditFields
        let readOnlyNotice = profileObj.optNullableString("read_only_notice")
            ?? HomeLabels.readOnlyProfileNotice
        let guidance = profileObj.optNullableString("guidance")

        let period: HrpProfilePeriod? = (profileObj["period"] as? [String: Any]).map { pObj in
            HrpProfilePeriod(
                fromDate: pObj.optString("from_date"),
                toDate: pObj.optString("to_date"),
                asOfDate: pObj.optString("as_of_date")
            )
        }

        let personObj = profileObj["person"] as? [String: Any]
        let person: HrpProfilePerson? = personObj.map { pObj in
            HrpProfilePerson(
                personId: pObj.optString("person_id"),
                employeeCode: pObj.optString("employee_code"),
                fullName: pObj.optString("full_name", "display_name"),
                status: pObj.optString("status", defaultValue: "ACTIVE"),
                joinedOn: pObj.optNullableString("joined_on"),
                phone: pObj.optNullableString("phone"),
                contactEmail: pObj.optNullableString("contact_email"),
                address: pObj.optNullableString("address"),
                jobTitle: pObj.optNullableString("job_title", "position"),
                recruiterId: pObj.optNullableString("recruiter_id"),
                version: max(1, pObj.optInt("version", defaultValue: 1)),
                updatedAt: pObj.optString("updated_at"),
                missingFields: pObj.optStringArray("missing_fields")
            )
        }

        let employmentDates: HrpProfileEmploymentDates? = (profileObj["employment_dates"] as? [String: Any]).map { dObj in
            let joined = dObj.optNullableString("joined_on")
            let orgJoined = dObj.optNullableString("org_joined_on")
            let leaveStart = dObj.optNullableString("leave_work_start_date")
            return HrpProfileEmploymentDates(
                joinedOn: joined ?? orgJoined ?? leaveStart,
                orgJoinedOn: orgJoined,
                leaveWorkStartDate: leaveStart,
                leaveOfficialEffectiveDate: dObj.optNullableString("leave_official_effective_date"),
                leaveEmploymentStatus: dObj.optString("leave_employment_status", defaultValue: "UNCONFIGURED"),
                dateSyncStatus: dObj.optString("date_sync_status", defaultValue: "BOTH_MISSING")
            )
        }

        let account: HrpProfileAccount? = (profileObj["account"] as? [String: Any]).map { aObj in
            HrpProfileAccount(
                appUserId: aObj.optString("app_user_id"),
                loginId: aObj.optNullableString("login_id"),
                displayName: aObj.optNullableString("display_name"),
                enabled: aObj.optBool("enabled", defaultValue: true),
                startedAt: aObj.optNullableString("started_at"),
                sourceKind: aObj.optNullableString("source_kind"),
                accountCreatedAt: aObj.optString("account_created_at", "created_at")
            )
        }

        let orgObj = (profileObj["organization_and_projects"] as? [String: Any]) ?? [:]
        let activeDeptObj = orgObj["active_department"] as? [String: Any]
        let recruiterObj = orgObj["recruiter"] as? [String: Any]
        let currentTeams = (recruiterObj?.optObjectArray("current_teams") ?? []).map { row in
            HrpProfileTeamItem(
                membershipId: row.optString("membership_id"),
                teamId: row.optString("team_id"),
                teamCode: row.optString("team_code"),
                teamName: row.optString("team_name"),
                validFrom: row.optString("valid_from"),
                validTo: row.optNullableString("valid_to"),
                isCurrent: row.optBool("is_current", defaultValue: true)
            )
        }
        let managedProjects = orgObj.optObjectArray("project_manager_assignments").map { row in
            HrpProfileProjectAssignmentItem(
                assignmentId: row.optString("assignment_id"),
                projectId: row.optString("project_id"),
                projectName: row.optString("project_name"),
                projectActive: row.optBool("project_active", defaultValue: true),
                validFrom: row.optString("valid_from"),
                validTo: row.optNullableString("valid_to"),
                isCurrent: row.optBool("is_current", defaultValue: true),
                runtimeEffective: row.optBool("runtime_effective", defaultValue: true)
            )
        }
        let accountantProjects = orgObj.optObjectArray("project_accountant_assignments").map { row in
            HrpProfileProjectAssignmentItem(
                assignmentId: row.optString("assignment_id"),
                projectId: row.optString("project_id"),
                projectName: row.optString("project_name"),
                projectActive: row.optBool("project_active", defaultValue: true),
                validFrom: row.optString("valid_from"),
                validTo: row.optNullableString("valid_to"),
                isCurrent: row.optBool("is_current", defaultValue: true),
                runtimeEffective: row.optBool("runtime_effective", defaultValue: true)
            )
        }
        let authzGroups = orgObj.optObjectArray("app_authz_groups").map { row in
            HrpProfileAuthzGroupItem(
                membershipId: row.optString("membership_id"),
                groupId: row.optString("group_id"),
                groupCode: row.optString("group_code"),
                groupName: row.optString("group_name"),
                departmentName: row.optString("department_name"),
                teamName: row.optNullableString("team_name"),
                isSystemAdmin: row.optBool("is_system_admin")
            )
        }

        let organization = HrpProfileOrganizationSummary(
            activeDepartmentCode: activeDeptObj?.optNullableString("code"),
            activeDepartmentName: activeDeptObj?.optNullableString("name")
                ?? profileObj.optNullableString("department"),
            activeDepartmentSystemKey: activeDeptObj?.optNullableString("system_key"),
            recruiterDisplayName: recruiterObj?.optNullableString("display_name"),
            recruiterPersonnelCode: recruiterObj?.optNullableString("personnel_code"),
            recruiterPosition: recruiterObj?.optNullableString("personnel_position"),
            currentTeams: currentTeams,
            managedProjects: managedProjects,
            accountantProjects: accountantProjects,
            businessRoles: orgObj.optStringArray("business_roles"),
            authzGroups: authzGroups
        )

        let recruitmentKpi: HrpProfileRecruitmentKpiSummary? = (profileObj["recruitment_kpi"] as? [String: Any]).map { kObj in
            HrpProfileRecruitmentKpiSummary(
                hasRecruiterProfile: kObj.optBool("has_recruiter_profile"),
                hiredConfirmedCount: kObj.optInt("hired_confirmed_count"),
                hiredDirectCount: kObj.optInt("hired_direct_count"),
                hiredCtvCount: kObj.optInt("hired_ctv_count"),
                pendingTransferCount: kObj.optInt("pending_transfer_count")
            )
        }

        let attendanceLeaveWork: HrpProfileAttendanceLeaveWorkSummary? = (profileObj["attendance_leave_work"] as? [String: Any]).map { alwObj in
            let leaveObj = (alwObj["leave"] as? [String: Any]) ?? [:]
            let balObj = (leaveObj["balance"] as? [String: Any]) ?? [:]
            let attObj = (alwObj["attendance"] as? [String: Any]) ?? [:]
            let wrObj = (alwObj["work_reports"] as? [String: Any]) ?? [:]
            let approvals = alwObj.optObjectArray("approval_responsibilities").map { row in
                HrpProfileApprovalResponsibility(
                    code: row.optString("code"),
                    label: row.optString("label"),
                    scopeSummary: row.optString("scope_summary"),
                    deepLink: row.optString("deep_link")
                )
            }
            return HrpProfileAttendanceLeaveWorkSummary(
                leaveProfileConfigured: leaveObj.optBool("profile_configured"),
                leaveEmploymentStatus: leaveObj.optString("employment_status", defaultValue: "UNCONFIGURED"),
                leaveYear: balObj.optInt("year"),
                leaveAvailableUnits: balObj.optInt("available_units"),
                leaveReservedUnits: balObj.optInt("reserved_units"),
                leaveConsumedUnits: balObj.optInt("consumed_units"),
                leaveCarryOverUnits: balObj.optInt("carry_over_units"),
                attendanceBranchName: attObj.optString("branch_name"),
                attendanceSlotPolicyName: attObj.optString("slot_policy_name"),
                periodCheckinDaysCount: attObj.optInt("period_checkin_days_count"),
                pendingExplanationsCount: attObj.optInt("pending_explanations_count"),
                approvedExplanationsCount: attObj.optInt("approved_explanations_count"),
                activeWorkReportObligationsCount: wrObj.optInt("active_obligations_count"),
                overdueWorkReportObligationsCount: wrObj.optInt("overdue_obligations_count"),
                submittedWorkReportsCount: wrObj.optInt("submitted_in_period_count"),
                approvalResponsibilities: approvals
            )
        }

        let topLevelMissing = profileObj.optStringArray("missing_fields")
        let topLevelDisplayName = profileObj.optNullableString("display_name", "full_name")
        let topLevelEmployeeCode = profileObj.optNullableString("employee_code")
        let topLevelDepartment = profileObj.optNullableString("department")
        let topLevelPosition = profileObj.optNullableString("position", "job_title")

        let synthesizedPerson: HrpProfilePerson? = {
            if let person { return person }
            guard profileState.uppercased() != "UNLINKED_ACCOUNT" else { return nil }
            let hasFlatIdentity = topLevelDisplayName != nil || topLevelEmployeeCode != nil
            guard hasFlatIdentity else { return nil }
            return HrpProfilePerson(
                personId: profileObj.optString("person_id"),
                employeeCode: topLevelEmployeeCode ?? "",
                fullName: topLevelDisplayName ?? "",
                status: profileObj.optString("status", defaultValue: "ACTIVE"),
                joinedOn: profileObj.optNullableString("joined_on"),
                phone: profileObj.optNullableString("phone"),
                contactEmail: profileObj.optNullableString("contact_email"),
                address: profileObj.optNullableString("address"),
                jobTitle: topLevelPosition,
                missingFields: topLevelMissing
            )
        }()

        let payload = HrpProfilePayload(
            profileState: profileState,
            viewerMode: viewerMode,
            canEditFields: canEditFields,
            readOnly: readOnly,
            readOnlyNotice: readOnlyNotice,
            guidance: guidance,
            period: period,
            person: synthesizedPerson,
            employmentDates: employmentDates,
            account: account,
            organization: organization,
            recruitmentKpi: recruitmentKpi,
            attendanceLeaveWork: attendanceLeaveWork,
            isFallbackFromBanner: false,
            fallbackMissingFields: topLevelMissing,
            fallbackDisplayName: topLevelDisplayName,
            fallbackEmployeeCode: topLevelEmployeeCode,
            fallbackDepartment: topLevelDepartment,
            fallbackPosition: topLevelPosition
        )

        return .success(payload, statusCode: statusCode)
    }

    // MARK: - Priority Ranking Engine (`P0 -> card_bod_0pii (10_000) -> P1 -> P2`)

    /// Pure P0 / P1 / P2 ranking engine mirroring BI `rankHomeCards` (`home-contract.ts`) and Android `V1.0.4.12122026`.
    /// - `disabled` cards are omitted.
    /// - `degraded` cards stay in `P1` (or `10_000` for `card_bod_0pii`) so retry states stay visible.
    /// - `card_bod_0pii` ranks directly after `P0` with `priorityScore = 10_000` and never collapses to `P2`.
    /// - `card_attendance_self` NEVER collapses into quiet ("Không có việc tồn đọng").
    public static func rankHomeCards(_ summary: HomeSummaryPayload) -> [HomeRankedCard] {
        var ranked: [HomeRankedCard] = []

        for cardId in HomeBusinessCardId.allCases {
            let status = summary.cardStatus(for: cardId.homeCardId)
            if status == .disabled { continue }

            if status == .degraded {
                ranked.append(
                    HomeRankedCard(
                        id: cardId,
                        tier: .p1,
                        priorityScore: cardId == .cardBod0Pii ? bodExecutivePriorityScore : 10,
                        urgentCount: 0,
                        activeCount: 0,
                        status: .degraded,
                        quiet: false
                    )
                )
                continue
            }

            guard summary.hasCardPayload(for: cardId.homeCardId) else { continue }

            let signals = evaluateBusinessCardSignals(summary: summary, cardId: cardId)
            let tier: HomeUrgencyTier
            if cardId == .cardBod0Pii {
                tier = .p1
            } else if signals.urgentCount > 0 {
                tier = .p0
            } else if signals.activeCount > 0 {
                tier = .p1
            } else {
                tier = .p2
            }

            // `card_attendance_self` and `card_bod_0pii` are NEVER collapsed into "Không có việc tồn đọng".
            let isQuiet = (tier == .p2) && (cardId != .cardAttendanceSelf) && (cardId != .cardBod0Pii)

            ranked.append(
                HomeRankedCard(
                    id: cardId,
                    tier: tier,
                    priorityScore: signals.weight,
                    urgentCount: signals.urgentCount,
                    activeCount: signals.activeCount,
                    status: status,
                    quiet: isQuiet
                )
            )
        }

        ranked.sort { lhs, rhs in
            // P0 always precedes `card_bod_0pii`; `card_bod_0pii` precedes every non-P0 card.
            if lhs.id == .cardBod0Pii && rhs.id != .cardBod0Pii && rhs.tier != .p0 {
                return true
            }
            if rhs.id == .cardBod0Pii && lhs.id != .cardBod0Pii && lhs.tier != .p0 {
                return false
            }
            if lhs.tier != rhs.tier {
                return lhs.tier < rhs.tier
            }
            if lhs.priorityScore != rhs.priorityScore {
                return lhs.priorityScore > rhs.priorityScore
            }
            return lhs.id.canonicalOrder < rhs.id.canonicalOrder
        }

        return ranked
    }

    /// Partitions ranked cards for mobile display while strictly guaranteeing:
    /// 1. `card_attendance_self` and `card_bod_0pii` are ALWAYS in `primary` (never collapsed into "Không có việc tồn đọng").
    /// 2. `primary` is never empty if at least one enabled card exists.
    public static func partitionCardsForMobile(_ rankedCards: [HomeRankedCard]) -> HomeMobileCardSections {
        guard !rankedCards.isEmpty else {
            return HomeMobileCardSections(primary: [], quietCollapsed: [], isOfficePersonalOnly: false)
        }

        if rankedCards.allSatisfy({ $0.id == .cardAttendanceSelf }) {
            let expanded = rankedCards.map { card in
                HomeRankedCard(
                    id: card.id,
                    tier: card.tier,
                    priorityScore: card.priorityScore,
                    urgentCount: card.urgentCount,
                    activeCount: card.activeCount,
                    status: card.status,
                    quiet: false
                )
            }
            return HomeMobileCardSections(primary: expanded, quietCollapsed: [], isOfficePersonalOnly: true)
        }

        var primary: [HomeRankedCard] = []
        var quietCollapsed: [HomeRankedCard] = []

        for card in rankedCards {
            if card.id == .cardAttendanceSelf || card.id == .cardBod0Pii || !card.quiet {
                primary.append(
                    HomeRankedCard(
                        id: card.id,
                        tier: card.tier,
                        priorityScore: card.priorityScore,
                        urgentCount: card.urgentCount,
                        activeCount: card.activeCount,
                        status: card.status,
                        quiet: false
                    )
                )
            } else {
                quietCollapsed.append(card)
            }
        }

        if primary.isEmpty, let firstQuiet = quietCollapsed.first {
            quietCollapsed.removeFirst()
            primary.append(
                HomeRankedCard(
                    id: firstQuiet.id,
                    tier: firstQuiet.tier,
                    priorityScore: firstQuiet.priorityScore,
                    urgentCount: firstQuiet.urgentCount,
                    activeCount: firstQuiet.activeCount,
                    status: firstQuiet.status,
                    quiet: false
                )
            )
        }

        return HomeMobileCardSections(
            primary: primary,
            quietCollapsed: quietCollapsed,
            isOfficePersonalOnly: false
        )
    }

    private static func evaluateBusinessCardSignals(
        summary: HomeSummaryPayload,
        cardId: HomeBusinessCardId
    ) -> (urgentCount: Int, activeCount: Int, weight: Int) {
        switch cardId {
        case .cardCrmOperate:
            guard let c = summary.cardCrmOperate else { return (0, 0, 0) }
            let sla = max(0, c.slaBreachedCount)
            let overdue = max(0, c.overdueCount)
            let disputes = max(0, c.mismatchOrDisputeCount)
            let active = max(0, c.dueTodayCount) + max(0, c.todayAppointmentsCount) + max(0, c.totalActiveCount)
            return (sla + overdue + disputes, active, sla * 100 + disputes * 85 + overdue * 60 + active)

        case .cardCrmManage:
            guard let c = summary.cardCrmManage else { return (0, 0, 0) }
            let needsAssign = max(0, c.inboxNeedsAssignmentCount)
            let sla = max(0, c.inboxSlaBreachedCount)
            let reconcile = max(0, c.pendingReconcileCount) + max(0, c.openDisputesCount)
            let stopCare = max(0, c.stopCareProposedCount)
            let active = max(0, c.commonPoolQueued) + max(0, c.vendorQueuedAvailable)
            return (
                needsAssign + sla + reconcile + stopCare,
                active,
                needsAssign * 100 + sla * 95 + reconcile * 65 + stopCare * 45 + active
            )

        case .cardRecruitOps:
            guard let c = summary.cardRecruitOps else { return (0, 0, 0) }
            let transfer = max(0, c.transferUnreadCount)
            let crmHandoffs = max(0, c.crmPendingHandoffs?.totalCount ?? 0)
            let qldaDisputes = max(0, c.crmPendingHandoffs?.qldaDisputesCount ?? 0)
            let adv = max(0, c.qldaSalaryAdvanceAttention?.totalAttentionCount ?? 0)
            let cccd = max(0, c.cccdNeedsReviewCount)
            let anomalies = max(0, c.workerAttendanceAnomalies?.openCount ?? 0)
            let active = max(0, c.pendingConfirmationCount) + max(0, c.myOpenPostsCount)
            return (
                transfer + crmHandoffs + qldaDisputes + adv + cccd + anomalies,
                active,
                qldaDisputes * 95 + transfer * 90 + crmHandoffs * 85 + adv * 80 + cccd * 55 + anomalies * 40 + active
            )

        case .cardManagerPeople:
            guard let c = summary.cardManagerPeople else { return (0, 0, 0) }
            let leave = max(0, c.leavePendingCount)
            let exp = max(0, c.explanationPendingCount)
            let reports = max(0, c.workReportPendingCount)
            let todayPendingLeave = max(0, c.todayAttendance?.pendingLeaveTodayCount ?? 0)
            return (
                leave + exp + reports,
                todayPendingLeave,
                leave * 75 + exp * 70 + reports * 55 + todayPendingLeave * 20
            )

        case .cardAttendanceSelf:
            guard let c = summary.cardAttendanceSelf else { return (0, 0, 0) }
            let rejectedOrOverdue = max(0, c.myWorkReports.rejectedCount) + max(0, c.myWorkReports.overdueCount)
            let active = max(0, c.myExplanations.todayEligibleMissingOrLateCount)
                + max(0, c.myWorkReports.activeCount)
                + max(0, c.bulletins.unreadCount)
                + max(0, c.leave.pendingRequestsCount)
            return (rejectedOrOverdue, active, rejectedOrOverdue * 50 + active)

        case .cardPartnerFinance:
            guard let c = summary.cardPartnerFinance else { return (0, 0, 0) }
            let advOpen = max(0, c.salaryAdvanceAccountant?.openCount ?? 0)
            let advReview = max(0, c.salaryAdvanceAccountant?.pendingReviewCount ?? 0)
            let overdue = max(0, c.vendorFinance?.overdueEntryCount ?? 0)
            let active = max(0, c.vendorFinance?.dueTodayEntryCount ?? 0)
                + max(0, c.vendorFinance?.uninitializedVendorCount ?? 0)
                + max(0, c.salaryAdvanceAccountant?.waitingPmCount ?? 0)
            return (advOpen + advReview + overdue, active, (advOpen + advReview) * 80 + overdue * 60 + active)

        case .cardAdmin:
            guard let c = summary.cardAdmin else { return (0, 0, 0) }
            let maint = c.maintenance.hasAnyMaintenanceActive ? 1 : 0
            let holds = max(0, c.openReviewHoldsCount)
            let cccd = max(0, c.cccdNeedsReviewCount)
            let unlinked = max(0, c.unlinkedActiveUsersCount)
            return (maint + holds + cccd, unlinked, maint * 90 + holds * 55 + cccd * 40 + unlinked)

        case .cardBod0Pii:
            return (0, 1, bodExecutivePriorityScore)
        }
    }

    // MARK: - Strict Numeric Parsing Helpers (Never Hash Non-Numeric Strings)

    private static func parseSafeInt64(_ dict: [String: Any], keys: String..., defaultValue: Int64 = 0) -> Int64 {
        for key in keys {
            guard let raw = dict[key], !(raw is NSNull), !(raw is Bool) else { continue }
            if let i64 = raw as? Int64 { return i64 }
            if let i = raw as? Int { return Int64(i) }
            if let d = raw as? Double, d.isFinite { return Int64(d) }
            if let n = raw as? NSNumber { return n.int64Value }
            if let s = raw as? String {
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if let parsed = Int64(trimmed) { return parsed }
                if let parsedDouble = Double(trimmed), parsedDouble.isFinite {
                    return Int64(parsedDouble)
                }
            }
        }
        return defaultValue
    }

    private static func parseSafeNullableDouble(_ dict: [String: Any], key: String) -> Double? {
        guard let raw = dict[key], !(raw is NSNull), !(raw is Bool) else { return nil }
        if let d = raw as? Double, d.isFinite { return d }
        if let i = raw as? Int { return Double(i) }
        if let n = raw as? NSNumber, n.doubleValue.isFinite { return n.doubleValue }
        if let s = raw as? String,
           let parsed = Double(s.trimmingCharacters(in: .whitespacesAndNewlines)),
           parsed.isFinite {
            return parsed
        }
        return nil
    }
}

// MARK: - Smart Quick-Launch Store (23-Item Zero-Leak RBAC Catalog, 14-Day Half-Life, 30s Dedupe, Max 5/2)

public enum HomeQuickLaunchSlotSource: String, Codable, Equatable, Hashable, Sendable {
    case pinned = "pinned"
    case recent = "recent"
    case coldStart = "cold_start"
}

public enum HomeQuickLaunchRouteKind: Equatable, Hashable, Sendable {
    case native(MiniBiNavDestination, subTab: String? = nil)
    case bulletinSheet
    case myAssetsSheet
    case web(relativePath: String)
}

public struct HomeQuickLaunchCatalogItem: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { entryId }
    public let entryId: String
    public let cardId: HomeCardId
    public let shortLabel: String
    public let path: String
    public let defaultOrder: Int
    public let sfSymbolName: String
    public let routeKind: HomeQuickLaunchRouteKind

    public init(
        entryId: String,
        cardId: HomeCardId,
        shortLabel: String,
        path: String,
        defaultOrder: Int,
        sfSymbolName: String,
        routeKind: HomeQuickLaunchRouteKind
    ) {
        self.entryId = entryId
        self.cardId = cardId
        self.shortLabel = shortLabel
        self.path = path
        self.defaultOrder = defaultOrder
        self.sfSymbolName = sfSymbolName
        self.routeKind = routeKind
    }
}

public struct HomeQuickLaunchNavEntry: Identifiable, Equatable, Hashable, Sendable {
    public let id: String
    public let label: String
    public let path: String

    public init(id: String, label: String, path: String) {
        self.id = id
        self.label = label
        self.path = path
    }
}

public struct HomeQuickLaunchUsageRecord: Codable, Equatable, Sendable {
    /// Decayed visit score (`s`).
    public let score: Double
    /// Epoch milliseconds of last recorded visit (`t`).
    public let lastLaunchMs: Int64

    private enum CodingKeys: String, CodingKey {
        case score = "s"
        case lastLaunchMs = "t"
    }

    public init(score: Double, lastLaunchMs: Int64) {
        self.score = score
        self.lastLaunchMs = lastLaunchMs
    }
}

public struct HomeQuickLaunchStoredState: Codable, Equatable, Sendable {
    public var pinnedIds: [String]
    public var usageMap: [String: HomeQuickLaunchUsageRecord]

    public init(pinnedIds: [String] = [], usageMap: [String: HomeQuickLaunchUsageRecord] = [:]) {
        self.pinnedIds = pinnedIds
        self.usageMap = usageMap
    }
}

public struct HomeQuickLaunchSlot: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { entryId }
    public let entryId: String
    public let label: String
    public let shortLabel: String
    public let path: String
    public let sfSymbolName: String
    public let routeKind: HomeQuickLaunchRouteKind
    public let source: HomeQuickLaunchSlotSource
    public let pinned: Bool
    public let score: Double

    public init(
        entryId: String,
        label: String,
        shortLabel: String,
        path: String,
        sfSymbolName: String,
        routeKind: HomeQuickLaunchRouteKind,
        source: HomeQuickLaunchSlotSource,
        pinned: Bool,
        score: Double
    ) {
        self.entryId = entryId
        self.label = label
        self.shortLabel = shortLabel
        self.path = path
        self.sfSymbolName = sfSymbolName
        self.routeKind = routeKind
        self.source = source
        self.pinned = pinned
        self.score = score
    }
}

public final class HomeQuickLaunchStore: @unchecked Sendable {
    public static let storageKeyPrefix = "bi:home-ql:v1:"
    public static let maxDisplayedSlots = 5
    public static let maxPinnedItems = 2
    /// 14-day half-life in milliseconds (`14 * 86_400_000`).
    public static let halfLifeMs: Double = 1_209_600_000.0
    /// 30-second per-item dedupe window in milliseconds.
    public static let dedupeWindowMs: Int64 = 30_000
    /// Decayed score prune threshold (`> 0.01`).
    public static let pruneThreshold: Double = 0.01

    /// Strictly blocked paths (Zero-Leak / retired / duplicate Home routes).
    public static let forbiddenPaths: Set<String> = [
        "/",
        "/crm",
        "/crm/re-engagement",
        "/finance/opening-balance"
    ]

    /// Strictly blocked retired/duplicate shortcut IDs.
    public static let forbiddenEntryIds: Set<String> = [
        "crm-today",
        "crm-re-engagement",
        "opening-balance",
        "finance-opening-balance",
        "workforce-offboarding"
    ]

    /// Exact 23-item catalog matching BI `5afc75b1` (`QUICK_LAUNCH_CATALOG_META`) & Android `V1.0.4.12122026`.
    public static let catalog: [HomeQuickLaunchCatalogItem] = [
        HomeQuickLaunchCatalogItem(
            entryId: "direct-entry",
            cardId: .cardRecruitOps,
            shortLabel: "Nhập hồ sơ",
            path: "/direct-entry",
            defaultOrder: 1,
            sfSymbolName: "person.badge.plus",
            routeKind: .native(.newEntry)
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "crm-leads",
            cardId: .cardCrmOperate,
            shortLabel: "Hồ sơ & CS",
            path: "/crm/leads",
            defaultOrder: 2,
            sfSymbolName: "person.2.wave.2.fill",
            routeKind: .native(.crm, subTab: "leads")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "crm-inbox",
            cardId: .cardCrmOperate,
            shortLabel: "Hộp thư OA/FB",
            path: "/crm/inbox",
            defaultOrder: 3,
            sfSymbolName: "bubble.left.and.bubble.right.fill",
            routeKind: .native(.crm, subTab: "inbox")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "salary-advances",
            cardId: .cardPartnerFinance,
            shortLabel: "Ứng lương NLĐ",
            path: "/salary-advances",
            defaultOrder: 4,
            sfSymbolName: "banknote.fill",
            routeKind: .native(.workers, subTab: "salary_advances")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "worker-operations",
            cardId: .cardRecruitOps,
            shortLabel: "Danh sách NLĐ",
            path: "/direct-entry/workers",
            defaultOrder: 5,
            sfSymbolName: "person.3.fill",
            routeKind: .native(.workers, subTab: "list")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "recruitment-posts",
            cardId: .cardRecruitOps,
            shortLabel: "Tin tuyển dụng",
            path: "/recruitment-posts",
            defaultOrder: 6,
            sfSymbolName: "megaphone.fill",
            routeKind: .native(.recruitment)
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "cccd-review",
            cardId: .cardRecruitOps,
            shortLabel: "Rà soát CCCD",
            path: "/dashboard?tab=cccd-review",
            defaultOrder: 7,
            sfSymbolName: "person.text.rectangle.fill",
            routeKind: .native(.workers, subTab: "cccd_review")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "worker-attendance-report",
            cardId: .cardRecruitOps,
            shortLabel: "Chấm công NLĐ",
            path: "/attendance/workers",
            defaultOrder: 8,
            sfSymbolName: "calendar.badge.clock",
            routeKind: .web(relativePath: "/attendance/workers")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "crm-management",
            cardId: .cardCrmManage,
            shortLabel: "Quản lý CRM",
            path: "/crm/management",
            defaultOrder: 9,
            sfSymbolName: "slider.horizontal.3",
            routeKind: .native(.crm, subTab: "disputes")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "leave-approvals",
            cardId: .cardManagerPeople,
            shortLabel: "Duyệt phép",
            path: "/leave?tab=approvals",
            defaultOrder: 10,
            sfSymbolName: "checkmark.seal.fill",
            routeKind: .native(.attendance, subTab: "leave_approvals")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "attendance-report",
            cardId: .cardManagerPeople,
            shortLabel: "Chấm công HRP",
            path: "/admin/attendance",
            defaultOrder: 11,
            sfSymbolName: "clock.badge.checkmark",
            routeKind: .web(relativePath: "/admin/attendance")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "work-report-reviews",
            cardId: .cardManagerPeople,
            shortLabel: "Duyệt báo cáo",
            path: "/work-reports/reviews",
            defaultOrder: 12,
            sfSymbolName: "doc.badge.gearshape.fill",
            routeKind: .native(.workReports, subTab: "reviews")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "finance",
            cardId: .cardPartnerFinance,
            shortLabel: "Công nợ đối tác",
            path: "/finance/vendors",
            defaultOrder: 13,
            sfSymbolName: "wallet.pass.fill",
            routeKind: .web(relativePath: "/finance/vendors")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "finance-reports",
            cardId: .cardPartnerFinance,
            shortLabel: "Báo cáo công nợ",
            path: "/finance/reports",
            defaultOrder: 14,
            sfSymbolName: "chart.bar.doc.horizontal.fill",
            routeKind: .web(relativePath: "/finance/reports")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "dashboard",
            cardId: .cardBod0Pii,
            shortLabel: "Báo cáo tuyển dụng",
            path: "/dashboard",
            defaultOrder: 15,
            sfSymbolName: "chart.bar.xaxis",
            routeKind: .native(.dashboard, subTab: "reporting")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "work-report-analytics",
            cardId: .cardBod0Pii,
            shortLabel: "Theo dõi báo cáo",
            path: "/work-reports/analytics",
            defaultOrder: 16,
            sfSymbolName: "chart.xyaxis.line",
            routeKind: .web(relativePath: "/work-reports/analytics")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "work-reports",
            cardId: .cardAttendanceSelf,
            shortLabel: "Báo cáo của tôi",
            path: "/work-reports",
            defaultOrder: 17,
            sfSymbolName: "doc.text.fill",
            routeKind: .native(.workReports, subTab: "mine")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "leave",
            cardId: .cardAttendanceSelf,
            shortLabel: "Nghỉ phép của tôi",
            path: "/leave",
            defaultOrder: 18,
            sfSymbolName: "calendar.badge.minus",
            routeKind: .native(.attendance, subTab: "leave")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "attendance-explanations",
            cardId: .cardAttendanceSelf,
            shortLabel: "Giải trình công",
            path: "/leave?tab=explanations",
            defaultOrder: 19,
            sfSymbolName: "text.bubble.fill",
            routeKind: .native(.attendance, subTab: "explanations")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "bulletins",
            cardId: .profileBanner,
            shortLabel: "Bản tin HRP",
            path: "/bulletins",
            defaultOrder: 20,
            sfSymbolName: "newspaper.fill",
            routeKind: .bulletinSheet
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "admin-users",
            cardId: .cardAdmin,
            shortLabel: "Người dùng",
            path: "/admin/organization/persons",
            defaultOrder: 21,
            sfSymbolName: "person.crop.rectangle.stack.fill",
            routeKind: .web(relativePath: "/admin/organization/persons")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "admin-permission-groups",
            cardId: .cardAdmin,
            shortLabel: "Nhóm quyền",
            path: "/admin/access/groups",
            defaultOrder: 22,
            sfSymbolName: "lock.shield.fill",
            routeKind: .web(relativePath: "/admin/access/groups")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "admin-settings-appearance",
            cardId: .cardAdmin,
            shortLabel: "Cài đặt",
            path: "/admin/settings/appearance",
            defaultOrder: 23,
            sfSymbolName: "gearshape.fill",
            routeKind: .web(relativePath: "/admin/settings/appearance")
        ),
        HomeQuickLaunchCatalogItem(
            entryId: "my-assets",
            cardId: .cardAttendanceSelf,
            shortLabel: "Tài sản của tôi",
            path: "/assets?tab=my-holdings",
            defaultOrder: 24,
            sfSymbolName: "desktopcomputer",
            routeKind: .myAssetsSheet
        )
    ]

    public static let catalogById: [String: HomeQuickLaunchCatalogItem] = Dictionary(
        uniqueKeysWithValues: catalog.map { ($0.entryId, $0) }
    )

    public static let coldStartByCard: [HomeCardId: [String]] = [
        .cardCrmOperate: ["crm-leads", "crm-inbox"],
        .cardCrmManage: ["crm-management", "crm-inbox"],
        .cardRecruitOps: [
            "direct-entry",
            "worker-operations",
            "recruitment-posts",
            "cccd-review",
            "salary-advances",
            "worker-attendance-report"
        ],
        .cardManagerPeople: ["leave-approvals", "attendance-report", "work-report-reviews"],
        .cardAttendanceSelf: ["work-reports", "leave", "attendance-explanations", "bulletins", "my-assets"],
        .cardPartnerFinance: ["finance", "finance-reports", "salary-advances"],
        .cardAdmin: ["admin-users", "admin-permission-groups", "admin-settings-appearance"],
        .cardBod0Pii: ["dashboard", "crm-management", "work-report-analytics", "salary-advances"],
        .profileBanner: ["work-reports", "leave", "attendance-explanations", "bulletins"]
    ]

    private let appUserId: String
    private let userDefaults: UserDefaults
    private let nowProvider: @Sendable () -> Date
    private let lock = NSLock()

    public var storageKey: String {
        Self.storageKey(for: appUserId)
    }

    public init(
        appUserId: String,
        userDefaults: UserDefaults = .standard,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.appUserId = appUserId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self.userDefaults = userDefaults
        self.nowProvider = now
    }

    /// Deterministic non-PII `UserDefaults` key using CryptoKit SHA-256 (`"bi:home-ql:v1:\(sha256HexPrefix16)"`).
    /// Never contains raw email, display name, or raw UUID.
    public static func storageKey(for appUserId: String) -> String {
        let normalized = appUserId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let digest = SHA256.hash(data: Data("bi-home-ql:\(normalized)".utf8))
        let hexPrefix16 = digest.prefix(8).map { String(format: "%02x", $0) }.joined()
        return "\(storageKeyPrefix)\(hexPrefix16)"
    }

    public static func isForbiddenPath(_ rawPath: String) -> Bool {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return true }
        let baseRaw = String(trimmed.split(separator: "?", maxSplits: 1).first ?? "")
        let normalizedBase: String = {
            if baseRaw == "/" { return "/" }
            return baseRaw.trimmingCharacters(in: CharacterSet(charactersIn: "/")).isEmpty
                ? "/"
                : "/" + baseRaw.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        }()
        return forbiddenPaths.contains(trimmed.lowercased()) || forbiddenPaths.contains(normalizedBase)
    }

    public static func isForbiddenEntryId(_ entryId: String) -> Bool {
        let normalized = entryId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized.isEmpty || forbiddenEntryIds.contains(normalized)
    }

    /// Zero-Leak RBAC capability check matching BI `isCatalogEntryAllowedByCapabilities` (`smart-quick-launch.tsx`).
    public static func isCatalogEntryAllowed(
        entryId: String,
        capabilities caps: HomeCapabilitiesSummary
    ) -> Bool {
        let cleanId = entryId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !isForbiddenEntryId(cleanId) else { return false }

        switch cleanId {
        case "direct-entry":
            return caps.canDirectEntry
        case "worker-operations":
            return caps.canDirectEntry || caps.isProjectManager || !caps.allowedWorkerTabs.isEmpty
        case "recruitment-posts":
            return caps.canDirectEntry || caps.isProjectManager || caps.isFullAdmin || caps.isBod
        case "cccd-review":
            return caps.canDirectEntry || caps.isFullAdmin || caps.isBod
        case "worker-attendance-report":
            return caps.isProjectManager || caps.isFullAdmin || caps.isBod
        case "crm-leads":
            return caps.canOperateCrm
        case "crm-inbox":
            return caps.canOperateCrm || caps.canManageCrm
        case "crm-management":
            return caps.canManageCrm || caps.canViewCrmBodAnalytics
        case "leave-approvals":
            return caps.canApproveLeaveAndExplanations
        case "attendance-report":
            return caps.canViewAttendanceReport
        case "work-report-reviews":
            return caps.canReviewWorkReports
        case "finance", "finance-reports":
            return caps.canViewVendorFinance
        case "salary-advances":
            return caps.isProjectManager || caps.isProjectAccountant || caps.isBod || caps.isFullAdmin
        case "work-report-analytics":
            return caps.isBod || caps.isFullAdmin
        case "work-reports":
            return caps.hasWorkReportObligations
        case "leave", "attendance-explanations":
            return caps.canAccessLeave
        case "bulletins", "my-assets":
            return true
        case "admin-users", "admin-permission-groups", "admin-settings-appearance":
            return caps.canViewAdmin || caps.isFullAdmin
        case "dashboard", "crm-today":
            // Blocked from Quick-Launch bar (Home already exposes OverviewModeSwitcher for reporting).
            return false
        default:
            return false
        }
    }

    /// Zero-Leak RBAC filter intersecting optional server nav entries with live capabilities
    /// and strictly stripping `/`, `/crm`, `crm-today`, `/crm/re-engagement`, `/finance/opening-balance`.
    public static func filterZeroLeakEntries(
        capabilities: HomeCapabilitiesSummary,
        serverAllowedEntries: [HomeQuickLaunchNavEntry]? = nil
    ) -> [HomeQuickLaunchCatalogItem] {
        if let serverAllowedEntries, !serverAllowedEntries.isEmpty {
            var out: [HomeQuickLaunchCatalogItem] = []
            var seen: Set<String> = []
            for entry in serverAllowedEntries {
                guard !isForbiddenEntryId(entry.id),
                      !isForbiddenPath(entry.path),
                      let meta = catalogById[entry.id],
                      !isForbiddenPath(meta.path),
                      isCatalogEntryAllowed(entryId: entry.id, capabilities: capabilities),
                      !seen.contains(entry.id)
                else {
                    continue
                }
                seen.insert(entry.id)
                out.append(meta)
            }
            return out
        }

        return catalog
            .sorted { $0.defaultOrder < $1.defaultOrder }
            .filter { item in
                !isForbiddenEntryId(item.entryId)
                    && !isForbiddenPath(item.path)
                    && isCatalogEntryAllowed(entryId: item.entryId, capabilities: capabilities)
            }
    }

    /// 14-day half-life exponential decay: `score * pow(0.5, elapsedMs / 1_209_600_000.0)`.
    public static func computeDecayedScore(score: Double, elapsedMs: Double) -> Double {
        guard score.isFinite, score > 0 else { return 0 }
        guard elapsedMs.isFinite, elapsedMs > 0 else { return score }
        return score * pow(0.5, elapsedMs / halfLifeMs)
    }

    // MARK: Persistence & Mutations

    public func loadState() -> HomeQuickLaunchStoredState {
        lock.lock()
        defer { lock.unlock() }
        return readStateLocked()
    }

    public func clear() {
        lock.lock()
        defer { lock.unlock() }
        userDefaults.removeObject(forKey: storageKey)
    }

    public func pinnedIds(allowedIds: Set<String>? = nil) -> [String] {
        let state = loadState()
        return Self.sanitizePinnedIds(state.pinnedIds, allowedIds: allowedIds)
    }

    public func isPinned(_ id: String) -> Bool {
        loadState().pinnedIds.contains(id)
    }

    /// Toggles pin status for `id`, strictly enforcing max 2 pinned items (`maxPinnedItems`).
    /// Returns `true` when the pin list changed, or `false` if blocked (already at max 2 or disallowed).
    @discardableResult
    public func togglePin(id: String, allowedIds: Set<String>? = nil) -> Bool {
        let cleanId = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !Self.isForbiddenEntryId(cleanId), Self.catalogById[cleanId] != nil else {
            return false
        }

        lock.lock()
        defer { lock.unlock() }

        var state = readStateLocked()
        var sanitized = Self.sanitizePinnedIds(state.pinnedIds, allowedIds: allowedIds)

        if let existingIdx = sanitized.firstIndex(of: cleanId) {
            sanitized.remove(at: existingIdx)
            state.pinnedIds = sanitized
            writeStateLocked(state)
            return true
        }

        if let allowedIds, !allowedIds.contains(cleanId) {
            return false
        }
        guard sanitized.count < Self.maxPinnedItems else {
            return false
        }

        sanitized.append(cleanId)
        state.pinnedIds = sanitized
        writeStateLocked(state)
        return true
    }

    /// Records a shortcut launch with 30-second per-item dedupe (`30_000ms`), 14-day half-life decay,
    /// and automatic pruning of decayed scores `<= 0.01`.
    /// Returns `true` if a new launch was recorded, or `false` if deduped/invalid.
    @discardableResult
    public func recordLaunch(id: String, now: Date? = nil) -> Bool {
        let cleanId = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !Self.isForbiddenEntryId(cleanId),
              let item = Self.catalogById[cleanId],
              !Self.isForbiddenPath(item.path)
        else {
            return false
        }

        let nowDate = now ?? nowProvider()
        let nowMs = Int64((nowDate.timeIntervalSince1970 * 1000.0).rounded())

        lock.lock()
        defer { lock.unlock() }

        var state = readStateLocked()
        if let existing = state.usageMap[cleanId] {
            let elapsedMs = nowMs - existing.lastLaunchMs
            if elapsedMs < Self.dedupeWindowMs {
                return false
            }
        }

        let decayedExisting: Double = {
            guard let existing = state.usageMap[cleanId] else { return 0 }
            let elapsedMs = Double(max(0, nowMs - existing.lastLaunchMs))
            return Self.computeDecayedScore(score: existing.score, elapsedMs: elapsedMs)
        }()

        // Prune stale entries whose decayed score has dropped to or below 0.01.
        var prunedMap: [String: HomeQuickLaunchUsageRecord] = [:]
        for (key, rec) in state.usageMap where key != cleanId {
            let elapsedMs = Double(max(0, nowMs - rec.lastLaunchMs))
            let decayed = Self.computeDecayedScore(score: rec.score, elapsedMs: elapsedMs)
            if decayed > Self.pruneThreshold {
                prunedMap[key] = rec
            }
        }

        let nextScore = ((decayedExisting + 1.0) * 10_000.0).rounded() / 10_000.0
        prunedMap[cleanId] = HomeQuickLaunchUsageRecord(score: nextScore, lastLaunchMs: nowMs)
        state.usageMap = prunedMap
        writeStateLocked(state)
        return true
    }

    /// Resolves up to `maxSlots` (default 5) Quick-Launch slots via 3-tier hybrid ranking
    /// (Pinned max 2 -> Time-decayed Recent `> 0.01` -> Cold-start by active cards & catalog order)
    /// strictly enforcing Zero-Leak RBAC against `capabilities`.
    public func resolvedSlots(
        capabilities: HomeCapabilitiesSummary,
        activeCardIds: [HomeCardId],
        serverAllowedEntries: [HomeQuickLaunchNavEntry]? = nil,
        maxSlots: Int = HomeQuickLaunchStore.maxDisplayedSlots,
        now: Date? = nil
    ) -> [HomeQuickLaunchSlot] {
        let state = loadState()
        let nowDate = now ?? nowProvider()
        let nowMs = Int64((nowDate.timeIntervalSince1970 * 1000.0).rounded())
        return Self.resolveSlots(
            capabilities: capabilities,
            activeCardIds: activeCardIds,
            pinnedIds: state.pinnedIds,
            usageMap: state.usageMap,
            serverAllowedEntries: serverAllowedEntries,
            nowMs: nowMs,
            maxSlots: maxSlots
        )
    }

    public static func resolveSlots(
        capabilities: HomeCapabilitiesSummary,
        activeCardIds: [HomeCardId],
        pinnedIds: [String] = [],
        usageMap: [String: HomeQuickLaunchUsageRecord] = [:],
        serverAllowedEntries: [HomeQuickLaunchNavEntry]? = nil,
        nowMs: Int64,
        maxSlots: Int = HomeQuickLaunchStore.maxDisplayedSlots
    ) -> [HomeQuickLaunchSlot] {
        let clampedMax = max(1, min(maxSlots, 12))
        let allowedItems = filterZeroLeakEntries(
            capabilities: capabilities,
            serverAllowedEntries: serverAllowedEntries
        )
        let allowedById = Dictionary(uniqueKeysWithValues: allowedItems.map { ($0.entryId, $0) })

        var picked: Set<String> = []
        var slots: [HomeQuickLaunchSlot] = []

        func pushSlot(_ entryId: String, source: HomeQuickLaunchSlotSource, score: Double) {
            guard slots.count < clampedMax, !picked.contains(entryId) else { return }
            guard let item = allowedById[entryId] else { return }
            picked.insert(entryId)
            slots.append(
                HomeQuickLaunchSlot(
                    entryId: item.entryId,
                    label: item.shortLabel,
                    shortLabel: item.shortLabel,
                    path: item.path,
                    sfSymbolName: item.sfSymbolName,
                    routeKind: item.routeKind,
                    source: source,
                    pinned: source == .pinned,
                    score: score
                )
            )
        }

        // Tier 1: Pinned (max 2, Zero-Leak filtered)
        let effectivePinned = sanitizePinnedIds(pinnedIds, allowedIds: Set(allowedById.keys))
        for id in effectivePinned {
            pushSlot(id, source: .pinned, score: 0)
            if slots.count >= clampedMax { return slots }
        }

        // Tier 2: Time-decayed Recent (`> 0.01`)
        struct RecentCandidate {
            let id: String
            let decayed: Double
            let lastLaunchMs: Int64
        }

        let recentCandidates: [RecentCandidate] = usageMap.compactMap { key, rec in
            guard allowedById[key] != nil, !picked.contains(key) else { return nil }
            let elapsedMs = Double(max(0, nowMs - rec.lastLaunchMs))
            let decayed = computeDecayedScore(score: rec.score, elapsedMs: elapsedMs)
            guard decayed > pruneThreshold else { return nil }
            return RecentCandidate(id: key, decayed: decayed, lastLaunchMs: rec.lastLaunchMs)
        }
        .sorted { lhs, rhs in
            if lhs.decayed != rhs.decayed { return lhs.decayed > rhs.decayed }
            if lhs.lastLaunchMs != rhs.lastLaunchMs { return lhs.lastLaunchMs > rhs.lastLaunchMs }
            return lhs.id < rhs.id
        }

        for candidate in recentCandidates {
            pushSlot(candidate.id, source: .recent, score: candidate.decayed)
            if slots.count >= clampedMax { return slots }
        }

        // Tier 3a: Cold-start ordered by active Home cards
        for cardId in activeCardIds {
            for candidateId in coldStartByCard[cardId] ?? [] {
                pushSlot(candidateId, source: .coldStart, score: 0)
                if slots.count >= clampedMax { return slots }
            }
        }

        // Tier 3b: Remaining allowed catalog entries by canonical defaultOrder
        for item in allowedItems.sorted(by: { $0.defaultOrder < $1.defaultOrder }) {
            pushSlot(item.entryId, source: .coldStart, score: 0)
            if slots.count >= clampedMax { return slots }
        }

        return slots
    }

    // MARK: Private Helpers

    private static func sanitizePinnedIds(
        _ rawPinned: [String],
        allowedIds: Set<String>?
    ) -> [String] {
        var result: [String] = []
        var seen: Set<String> = []
        for id in rawPinned {
            let clean = id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty,
                  !isForbiddenEntryId(clean),
                  catalogById[clean] != nil,
                  !seen.contains(clean)
            else {
                continue
            }
            if let allowedIds, !allowedIds.contains(clean) {
                continue
            }
            seen.insert(clean)
            result.append(clean)
            if result.count >= maxPinnedItems { break }
        }
        return result
    }

    private func readStateLocked() -> HomeQuickLaunchStoredState {
        guard let raw = userDefaults.string(forKey: storageKey),
              let data = raw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(HomeQuickLaunchStoredState.self, from: data)
        else {
            return HomeQuickLaunchStoredState()
        }
        let validPins = Self.sanitizePinnedIds(decoded.pinnedIds, allowedIds: nil)
        var validUsage: [String: HomeQuickLaunchUsageRecord] = [:]
        for (key, rec) in decoded.usageMap {
            guard !Self.isForbiddenEntryId(key),
                  Self.catalogById[key] != nil,
                  rec.score.isFinite, rec.score > 0,
                  rec.lastLaunchMs >= 0
            else {
                continue
            }
            validUsage[key] = rec
        }
        return HomeQuickLaunchStoredState(pinnedIds: validPins, usageMap: validUsage)
    }

    private func writeStateLocked(_ state: HomeQuickLaunchStoredState) {
        guard let data = try? JSONEncoder().encode(state),
              let raw = String(data: data, encoding: .utf8)
        else {
            return
        }
        userDefaults.set(raw, forKey: storageKey)
    }
}
