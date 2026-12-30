import CryptoKit
import Foundation

// MARK: - Salary Advance Models (`Ứng lương` QLDA)

public struct SalaryAdvanceManagedProjectOption: Identifiable, Equatable, Sendable {
    public var id: String { projectId }
    public let projectId: String
    public let displayName: String
    public let active: Bool
    public let hasActiveAccountant: Bool
    public let accountantUserId: String?
    public let accountantDisplayName: String?

    public var accountantDisplayNames: [String] {
        if let name = accountantDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            return [name]
        }
        return []
    }

    public init(
        projectId: String,
        displayName: String,
        active: Bool = true,
        hasActiveAccountant: Bool = true,
        accountantUserId: String? = nil,
        accountantDisplayName: String? = nil
    ) {
        self.projectId = projectId
        self.displayName = displayName
        self.active = active
        self.hasActiveAccountant = hasActiveAccountant
        self.accountantUserId = accountantUserId
        self.accountantDisplayName = accountantDisplayName
    }
}

public struct SalaryAdvanceRequestCreatorOption: Identifiable, Equatable, Sendable, Codable {
    public var id: String { userId }
    public let userId: String
    public let displayName: String

    enum CodingKeys: String, CodingKey {
        case userId = "user_id"
        case displayName = "display_name"
    }

    public init(userId: String, displayName: String) {
        self.userId = userId
        self.displayName = displayName
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let uid = (try c.decodeIfPresent(String.self, forKey: .userId) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let name = (try c.decodeIfPresent(String.self, forKey: .displayName) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        self.userId = uid
        self.displayName = name.isEmpty ? uid : name
    }
}

public struct SalaryAdvanceActorContext: Equatable, Sendable {
    public let appUserId: String
    public let displayName: String
    public let authorizationDate: String
    public let isFullAdmin: Bool
    public let isBod: Bool
    public let isProjectManager: Bool
    public let isProjectAccountant: Bool
    public let isDisbursingAccountant: Bool
    public let isSupervisoryViewer: Bool
    public let managedProjects: [SalaryAdvanceManagedProjectOption]
    public let accountantProjects: [SalaryAdvanceManagedProjectOption]
    public let supervisoryProjects: [SalaryAdvanceManagedProjectOption]
    public let requestCreators: [SalaryAdvanceRequestCreatorOption]

    public var activeManagedProjects: [SalaryAdvanceManagedProjectOption] {
        managedProjects.filter { $0.active && !$0.projectId.isEmpty }
    }

    public var activeAccountantProjects: [SalaryAdvanceManagedProjectOption] {
        accountantProjects.filter { $0.active && !$0.projectId.isEmpty }
    }

    public var activeSupervisoryProjects: [SalaryAdvanceManagedProjectOption] {
        supervisoryProjects.filter { $0.active && !$0.projectId.isEmpty }
    }

    public var filterableProjects: [SalaryAdvanceManagedProjectOption] {
        var seen: Set<String> = []
        var out: [SalaryAdvanceManagedProjectOption] = []
        for item in (activeManagedProjects + activeAccountantProjects + activeSupervisoryProjects) {
            if seen.insert(item.projectId).inserted {
                out.append(item)
            }
        }
        return out
    }

    public init(
        appUserId: String,
        displayName: String,
        authorizationDate: String = "",
        isFullAdmin: Bool = false,
        isBod: Bool = false,
        isProjectManager: Bool = false,
        isProjectAccountant: Bool = false,
        isDisbursingAccountant: Bool = false,
        isSupervisoryViewer: Bool = false,
        managedProjects: [SalaryAdvanceManagedProjectOption] = [],
        accountantProjects: [SalaryAdvanceManagedProjectOption] = [],
        supervisoryProjects: [SalaryAdvanceManagedProjectOption] = [],
        requestCreators: [SalaryAdvanceRequestCreatorOption] = []
    ) {
        self.appUserId = appUserId
        self.displayName = displayName
        self.authorizationDate = authorizationDate
        self.isFullAdmin = isFullAdmin
        self.isBod = isBod
        self.isProjectManager = isProjectManager
        self.isProjectAccountant = isProjectAccountant
        self.isDisbursingAccountant = isDisbursingAccountant
        self.isSupervisoryViewer = isSupervisoryViewer
        self.managedProjects = managedProjects
        self.accountantProjects = accountantProjects
        self.supervisoryProjects = supervisoryProjects
        self.requestCreators = requestCreators
    }
}

public struct SalaryAdvanceWorkerBankAccountSummary: Equatable, Sendable, Codable {
    public let hasBankAccount: Bool
    public let bankId: String?
    public let institutionName: String?
    public let accountNumber: String?
    public let accountHolderName: String?
    public let isSelfOwned: Bool
    public let isQrOnly: Bool

    enum CodingKeys: String, CodingKey {
        case hasBankAccount = "has_bank_account"
        case bankId = "bank_id"
        case institutionName = "institution_name"
        case accountNumber = "account_number"
        case accountHolderName = "account_holder_name"
        case isSelfOwned = "is_self_owned"
        case isQrOnly = "is_qr_only"
    }

    public init(
        hasBankAccount: Bool,
        bankId: String? = nil,
        institutionName: String? = nil,
        accountNumber: String? = nil,
        accountHolderName: String? = nil,
        isSelfOwned: Bool = false,
        isQrOnly: Bool = false
    ) {
        self.hasBankAccount = hasBankAccount
        self.bankId = bankId
        self.institutionName = institutionName
        self.accountNumber = accountNumber
        self.accountHolderName = accountHolderName
        self.isSelfOwned = isSelfOwned
        self.isQrOnly = isQrOnly
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.hasBankAccount = try c.decodeIfPresent(Bool.self, forKey: .hasBankAccount) ?? false
        self.bankId = try c.decodeIfPresent(String.self, forKey: .bankId)
        self.institutionName = try c.decodeIfPresent(String.self, forKey: .institutionName)
        self.accountNumber = try c.decodeIfPresent(String.self, forKey: .accountNumber)
        self.accountHolderName = try c.decodeIfPresent(String.self, forKey: .accountHolderName)
        self.isSelfOwned = try c.decodeIfPresent(Bool.self, forKey: .isSelfOwned) ?? false
        self.isQrOnly = try c.decodeIfPresent(Bool.self, forKey: .isQrOnly) ?? false
    }
}

public struct SalaryAdvanceWorkerRollingAdvanceSummary: Equatable, Sendable, Codable {
    public let windowDays: Int
    public let windowFromDate: String
    public let windowToDate: String
    public let qualifyingRule: String
    public let totalCount: Int
    public let totalAmountVnd: String

    enum CodingKeys: String, CodingKey {
        case windowDays = "window_days"
        case windowFromDate = "window_from_date"
        case windowToDate = "window_to_date"
        case qualifyingRule = "qualifying_rule"
        case totalCount = "total_count"
        case totalAmountVnd = "total_amount_vnd"
    }

    public init(
        windowDays: Int = 30,
        windowFromDate: String = "",
        windowToDate: String = "",
        qualifyingRule: String = SalaryAdvanceContract.qualifyingRuleApproved,
        totalCount: Int = 0,
        totalAmountVnd: String = "0"
    ) {
        self.windowDays = windowDays
        self.windowFromDate = windowFromDate
        self.windowToDate = windowToDate
        self.qualifyingRule = qualifyingRule == SalaryAdvanceContract.qualifyingRuleApprovedAndEvidenceReviewed
            ? SalaryAdvanceContract.qualifyingRuleApprovedAndEvidenceReviewed
            : SalaryAdvanceContract.qualifyingRuleApproved
        self.totalCount = totalCount
        self.totalAmountVnd = totalAmountVnd
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.windowDays = try c.decodeIfPresent(Int.self, forKey: .windowDays) ?? 30
        self.windowFromDate = try c.decodeIfPresent(String.self, forKey: .windowFromDate) ?? ""
        self.windowToDate = try c.decodeIfPresent(String.self, forKey: .windowToDate) ?? ""
        let rawRule = try c.decodeIfPresent(String.self, forKey: .qualifyingRule) ?? SalaryAdvanceContract.qualifyingRuleApproved
        self.qualifyingRule = rawRule == SalaryAdvanceContract.qualifyingRuleApprovedAndEvidenceReviewed
            ? SalaryAdvanceContract.qualifyingRuleApprovedAndEvidenceReviewed
            : SalaryAdvanceContract.qualifyingRuleApproved
        self.totalCount = max(0, try c.decodeIfPresent(Int.self, forKey: .totalCount) ?? 0)
        self.totalAmountVnd = try c.decodeIfPresent(String.self, forKey: .totalAmountVnd) ?? "0"
    }
}

public typealias SalaryAdvanceWorkerEligibilitySummary = SalaryAdvanceWorkerOption

public struct SalaryAdvanceWorkerOption: Identifiable, Equatable, Sendable, Codable {
    public var id: String { workerEntryId }
    public let workerEntryId: String
    public let employeeCode: String
    public let workerCode: String?
    public let displayName: String
    public let employmentStatus: String
    public let firstWorkDate: String
    public let providerType: String
    public let recruiterDisplayName: String?
    public let hasPortrait: Bool
    public let isEligible: Bool
    public let ineligibleReasons: [String]
    public let bankTransferEligible: Bool
    public let bankIneligibleReason: String?
    public let bankAccount: SalaryAdvanceWorkerBankAccountSummary?
    public let advance30dSummary: SalaryAdvanceWorkerRollingAdvanceSummary?
    public let isBorrowedId: Bool
    public let borrowedHolderFullName: String?
    public let borrowedHolderCccdMasked: String?
    public let offLeaveDate: String?
    public let offDaysSinceLeave: Int?
    public let isRecentOffEligible: Bool

    enum CodingKeys: String, CodingKey {
        case workerEntryId = "worker_entry_id"
        case employeeCode = "employee_code"
        case workerCode = "worker_code"
        case displayName = "display_name"
        case employmentStatus = "employment_status"
        case firstWorkDate = "first_work_date"
        case providerType = "provider_type"
        case recruiterDisplayName = "recruiter_display_name"
        case hasPortrait = "has_portrait"
        case isEligible = "is_eligible"
        case ineligibleReasons = "ineligible_reasons"
        case bankTransferEligible = "bank_transfer_eligible"
        case bankIneligibleReason = "bank_ineligible_reason"
        case bankAccount = "bank_account"
        case advance30dSummary = "advance_30d_summary"
        case isBorrowedId = "is_borrowed_id"
        case borrowedHolderFullName = "borrowed_holder_full_name"
        case borrowedHolderCccdMasked = "borrowed_holder_cccd_masked"
        case offLeaveDate = "off_leave_date"
        case offDaysSinceLeave = "off_days_since_leave"
        case isRecentOffEligible = "is_recent_off_eligible"
    }

    public init(
        workerEntryId: String,
        employeeCode: String,
        workerCode: String? = nil,
        displayName: String,
        employmentStatus: String = "ON",
        firstWorkDate: String = "",
        providerType: String = "hrp",
        recruiterDisplayName: String? = nil,
        hasPortrait: Bool = true,
        isEligible: Bool = true,
        ineligibleReasons: [String] = [],
        bankTransferEligible: Bool = false,
        bankIneligibleReason: String? = nil,
        bankAccount: SalaryAdvanceWorkerBankAccountSummary? = nil,
        advance30dSummary: SalaryAdvanceWorkerRollingAdvanceSummary? = nil,
        isBorrowedId: Bool = false,
        borrowedHolderFullName: String? = nil,
        borrowedHolderCccdMasked: String? = nil,
        offLeaveDate: String? = nil,
        offDaysSinceLeave: Int? = nil,
        isRecentOffEligible: Bool = false
    ) {
        self.workerEntryId = workerEntryId
        self.employeeCode = employeeCode
        let cleanWCode = workerCode?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.workerCode = (cleanWCode?.isEmpty == false) ? cleanWCode : nil
        self.displayName = displayName
        self.employmentStatus = employmentStatus
        self.firstWorkDate = firstWorkDate
        self.providerType = providerType
        self.recruiterDisplayName = recruiterDisplayName
        self.hasPortrait = hasPortrait
        self.isEligible = isEligible
        self.ineligibleReasons = ineligibleReasons
        self.bankTransferEligible = bankTransferEligible
        self.bankIneligibleReason = bankIneligibleReason
        self.bankAccount = bankAccount
        self.advance30dSummary = advance30dSummary
        self.isBorrowedId = isBorrowedId
        self.borrowedHolderFullName = borrowedHolderFullName
        self.borrowedHolderCccdMasked = borrowedHolderCccdMasked
        let cleanOffDate = offLeaveDate?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.offLeaveDate = (cleanOffDate?.isEmpty == false) ? cleanOffDate : nil
        self.offDaysSinceLeave = offDaysSinceLeave
        self.isRecentOffEligible = isRecentOffEligible
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.workerEntryId = try c.decodeIfPresent(String.self, forKey: .workerEntryId) ?? ""
        self.employeeCode = try c.decodeIfPresent(String.self, forKey: .employeeCode) ?? ""
        let rawWCode = try c.decodeIfPresent(String.self, forKey: .workerCode)?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.workerCode = (rawWCode?.isEmpty == false) ? rawWCode : nil
        self.displayName = try c.decodeIfPresent(String.self, forKey: .displayName) ?? "(Chưa có họ tên)"
        self.employmentStatus = try c.decodeIfPresent(String.self, forKey: .employmentStatus) ?? "ON"
        self.firstWorkDate = try c.decodeIfPresent(String.self, forKey: .firstWorkDate) ?? ""
        self.providerType = try c.decodeIfPresent(String.self, forKey: .providerType) ?? "hrp"
        self.recruiterDisplayName = try c.decodeIfPresent(String.self, forKey: .recruiterDisplayName)
        self.hasPortrait = try c.decodeIfPresent(Bool.self, forKey: .hasPortrait) ?? false
        self.isEligible = try c.decodeIfPresent(Bool.self, forKey: .isEligible) ?? false
        self.ineligibleReasons = try c.decodeIfPresent([String].self, forKey: .ineligibleReasons) ?? []
        self.bankTransferEligible = try c.decodeIfPresent(Bool.self, forKey: .bankTransferEligible) ?? false
        self.bankIneligibleReason = try c.decodeIfPresent(String.self, forKey: .bankIneligibleReason)
        self.bankAccount = try c.decodeIfPresent(SalaryAdvanceWorkerBankAccountSummary.self, forKey: .bankAccount)
        self.advance30dSummary = try c.decodeIfPresent(SalaryAdvanceWorkerRollingAdvanceSummary.self, forKey: .advance30dSummary)
        self.isBorrowedId = try c.decodeIfPresent(Bool.self, forKey: .isBorrowedId) ?? false
        self.borrowedHolderFullName = try c.decodeIfPresent(String.self, forKey: .borrowedHolderFullName)
        self.borrowedHolderCccdMasked = try c.decodeIfPresent(String.self, forKey: .borrowedHolderCccdMasked)
        let rawOffDate = try c.decodeIfPresent(String.self, forKey: .offLeaveDate)?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.offLeaveDate = (rawOffDate?.isEmpty == false) ? rawOffDate : nil
        self.offDaysSinceLeave = try c.decodeIfPresent(Int.self, forKey: .offDaysSinceLeave)
        self.isRecentOffEligible = try c.decodeIfPresent(Bool.self, forKey: .isRecentOffEligible) ?? false
    }
}

public struct SalaryAdvanceProjectWorkersPage: Equatable, Sendable {
    public let projectId: String
    public let nextCursor: String?
    public let hasMore: Bool
    public let workers: [SalaryAdvanceWorkerOption]

    public init(
        projectId: String,
        nextCursor: String? = nil,
        hasMore: Bool = false,
        workers: [SalaryAdvanceWorkerOption] = []
    ) {
        self.projectId = projectId
        self.nextCursor = nextCursor
        self.hasMore = hasMore
        self.workers = workers
    }
}

public struct SalaryAdvanceWorkerHistoryItem: Identifiable, Equatable, Sendable {
    public var id: String { requestId }
    public let requestId: String
    public let requestState: String
    public let evidenceReviewState: String
    public let projectId: String
    public let projectDisplayName: String
    public let workerEntryId: String
    public let workerEmployeeCode: String
    public let workerDisplayName: String
    public let requestedAmountVnd: String
    public let paymentMethod: String
    public let initialContent: String?
    public let createdByDisplayName: String?
    public let effectiveDate: String
    public let effectiveAt: String
    public let createdAt: String
    public let currentEvidenceVersion: Int?
    public let evidenceKind: String?

    public init(
        requestId: String,
        requestState: String,
        evidenceReviewState: String = "NOT_UPLOADED",
        projectId: String = "",
        projectDisplayName: String = "",
        workerEntryId: String = "",
        workerEmployeeCode: String = "",
        workerDisplayName: String = "",
        requestedAmountVnd: String = "0",
        paymentMethod: String = "CASH",
        initialContent: String? = nil,
        createdByDisplayName: String? = nil,
        effectiveDate: String = "",
        effectiveAt: String = "",
        createdAt: String = "",
        currentEvidenceVersion: Int? = nil,
        evidenceKind: String? = nil
    ) {
        self.requestId = requestId
        self.requestState = requestState
        self.evidenceReviewState = evidenceReviewState
        self.projectId = projectId
        self.projectDisplayName = projectDisplayName
        self.workerEntryId = workerEntryId
        self.workerEmployeeCode = workerEmployeeCode
        self.workerDisplayName = workerDisplayName
        self.requestedAmountVnd = requestedAmountVnd
        self.paymentMethod = paymentMethod
        self.initialContent = initialContent
        self.createdByDisplayName = createdByDisplayName
        self.effectiveDate = effectiveDate
        self.effectiveAt = effectiveAt
        self.createdAt = createdAt
        self.currentEvidenceVersion = (currentEvidenceVersion ?? 0) >= 1 ? currentEvidenceVersion : nil
        let cleanKind = evidenceKind?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.evidenceKind = (cleanKind?.isEmpty == false) ? cleanKind : nil
    }
}

public struct SalaryAdvanceWorkerHistoryResponse: Equatable, Sendable {
    public let workerEntryId: String
    public let workerEmployeeCode: String
    public let workerDisplayName: String
    public let periodMode: String
    public let month: String?
    public let fromDate: String?
    public let toDate: String?
    public let qualifyingRule: String
    public let totalCount: Int
    public let totalAmountVnd: String
    public let nextCursor: String?
    public let hasMore: Bool
    public let items: [SalaryAdvanceWorkerHistoryItem]

    public init(
        workerEntryId: String,
        workerEmployeeCode: String,
        workerDisplayName: String,
        periodMode: String,
        month: String? = nil,
        fromDate: String? = nil,
        toDate: String? = nil,
        qualifyingRule: String = SalaryAdvanceContract.qualifyingRuleApproved,
        totalCount: Int = 0,
        totalAmountVnd: String = "0",
        nextCursor: String? = nil,
        hasMore: Bool = false,
        items: [SalaryAdvanceWorkerHistoryItem] = []
    ) {
        self.workerEntryId = workerEntryId
        self.workerEmployeeCode = workerEmployeeCode
        self.workerDisplayName = workerDisplayName
        self.periodMode = periodMode
        self.month = month
        self.fromDate = fromDate
        self.toDate = toDate
        self.qualifyingRule = qualifyingRule == SalaryAdvanceContract.qualifyingRuleApprovedAndEvidenceReviewed
            ? SalaryAdvanceContract.qualifyingRuleApprovedAndEvidenceReviewed
            : SalaryAdvanceContract.qualifyingRuleApproved
        self.totalCount = totalCount
        self.totalAmountVnd = totalAmountVnd
        self.nextCursor = nextCursor
        self.hasMore = hasMore
        self.items = items
    }
}

public struct SalaryAdvanceTransitionDisbursementUiState: Equatable, Sendable {
    public let showDisbursementSection: Bool
    public let requireDisbursedCheckboxToSubmit: Bool
    public let uploadButtonEnabled: Bool
    public let submitBlockedByCheckbox: Bool
    public let uploadButtonLabel: String
    public let uploadSectionLabel: String
    public let uploadHelperText: String
    public let submitLabel: String
}

public struct SalaryAdvanceEligibilityDescription: Equatable, Sendable {
    public let isEligible: Bool
    public let statusLabel: String
    public let portraitStatusLabel: String
    public let reasonLabels: [String]
    public let blockingMessage: String?
    public let isWarningTone: Bool

    public init(
        isEligible: Bool,
        statusLabel: String,
        portraitStatusLabel: String,
        reasonLabels: [String],
        blockingMessage: String?,
        isWarningTone: Bool = false
    ) {
        self.isEligible = isEligible
        self.statusLabel = statusLabel
        self.portraitStatusLabel = portraitStatusLabel
        self.reasonLabels = reasonLabels
        self.blockingMessage = blockingMessage
        self.isWarningTone = isWarningTone
    }
}

public struct SalaryAdvanceBankStatusDescription: Equatable, Sendable {
    public let canUseBankTransfer: Bool
    public let isSelfOwned: Bool
    public let statusLabel: String
    public let pickerStatusLabel: String
    public let blockingMessage: String?
    public let institutionName: String?
    public let accountNumberDisplay: String?
    public let accountHolderName: String?

    public init(
        canUseBankTransfer: Bool,
        isSelfOwned: Bool = false,
        statusLabel: String,
        pickerStatusLabel: String? = nil,
        blockingMessage: String? = nil,
        institutionName: String? = nil,
        accountNumberDisplay: String? = nil,
        accountHolderName: String? = nil
    ) {
        self.canUseBankTransfer = canUseBankTransfer
        self.isSelfOwned = isSelfOwned
        self.statusLabel = statusLabel
        self.pickerStatusLabel = pickerStatusLabel ?? (canUseBankTransfer ? "Có TK chính chủ" : "Chưa đủ TK chính chủ")
        self.blockingMessage = blockingMessage
        self.institutionName = institutionName
        self.accountNumberDisplay = accountNumberDisplay
        self.accountHolderName = accountHolderName
    }
}

public struct SalaryAdvancePaymentDestinationSnapshot: Equatable, Sendable {
    public let bankId: String?
    public let institutionName: String
    public let accountNumber: String
    public let accountNumberMasked: String
    public let accountHolderName: String

    public var bankShortName: String? { institutionName.isEmpty ? nil : institutionName }
    public var bankCode: String? { bankId }
    public var bankAccountNumber: String? { accountNumberMasked.isEmpty ? (accountNumber.isEmpty ? nil : accountNumber) : accountNumberMasked }
    public var bankAccountHolderName: String? { accountHolderName.isEmpty ? nil : accountHolderName }
}

public struct SalaryAdvanceWorkerPortraitMeta: Equatable, Sendable {
    public let documentId: String
    public let version: Int
    public let mimeType: String
    public let sizeBytes: Int64
    public let checksumSha256: String

    public var available: Bool { !documentId.isEmpty }
}

public struct SalaryAdvanceWorkerBankQrMeta: Equatable, Sendable, Codable {
    public let documentId: String
    public let version: Int
    public let mimeType: String
    public let sizeBytes: Int64

    public var available: Bool { !documentId.isEmpty }

    enum CodingKeys: String, CodingKey {
        case documentId = "document_id"
        case version
        case mimeType = "mime_type"
        case sizeBytes = "size_bytes"
    }

    public init(
        documentId: String,
        version: Int = 1,
        mimeType: String = "image/jpeg",
        sizeBytes: Int64 = 0
    ) {
        self.documentId = documentId
        self.version = max(1, version)
        self.mimeType = mimeType
        self.sizeBytes = max(0, sizeBytes)
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.documentId = try c.decodeIfPresent(String.self, forKey: .documentId) ?? ""
        self.version = max(1, try c.decodeIfPresent(Int.self, forKey: .version) ?? 1)
        self.mimeType = try c.decodeIfPresent(String.self, forKey: .mimeType) ?? "image/jpeg"
        self.sizeBytes = max(0, try c.decodeIfPresent(Int64.self, forKey: .sizeBytes) ?? 0)
    }
}

public struct SalaryAdvanceCurrentEvidenceMeta: Equatable, Sendable {
    public let evidenceVersion: Int
    public let evidenceKind: String
    public let mimeType: String
    public let sizeBytes: Int64
    public let checksumSha256: String
    public let uploadedByUserId: String
    public let uploadedByDisplayName: String
    public let uploadedAt: String
    public let reviewedByUserId: String?
    public let reviewedByDisplayName: String?
    public let reviewedAt: String?
    public let reviewNote: String?
    public let reviewedWorkerPortraitDocumentId: String?
    public let reviewedWorkerPortraitVersion: Int?

    public var version: Int { evidenceVersion }
}

public struct SalaryAdvanceAllowedActions: Equatable, Sendable {
    public let canPostMessage: Bool
    public let canProvideInfo: Bool
    public let canWithdraw: Bool
    public let canUploadEvidence: Bool
    public let canRequestInfo: Bool
    public let canApprove: Bool
    public let canReject: Bool
    public let canMarkHandledExternally: Bool
    public let canReviewEvidence: Bool
    public let canConfirmDisbursed: Bool

    public var canUploadCashEvidence: Bool { canUploadEvidence }

    public init(
        canPostMessage: Bool = false,
        canProvideInfo: Bool = false,
        canWithdraw: Bool = false,
        canUploadEvidence: Bool = false,
        canRequestInfo: Bool = false,
        canApprove: Bool = false,
        canReject: Bool = false,
        canMarkHandledExternally: Bool = false,
        canReviewEvidence: Bool = false,
        canConfirmDisbursed: Bool = false
    ) {
        self.canPostMessage = canPostMessage
        self.canProvideInfo = canProvideInfo
        self.canWithdraw = canWithdraw
        self.canUploadEvidence = canUploadEvidence
        self.canRequestInfo = canRequestInfo
        self.canApprove = canApprove
        self.canReject = canReject
        self.canMarkHandledExternally = canMarkHandledExternally
        self.canReviewEvidence = canReviewEvidence
        self.canConfirmDisbursed = canConfirmDisbursed
    }
}

public struct SalaryAdvanceProjectAccountantActor: Equatable, Sendable {
    public let appUserId: String
    public let displayName: String

    public var userId: String { appUserId }
    public var username: String? { nil }
}

public struct SalaryAdvanceDisbursementBatchBill: Identifiable, Equatable, Sendable {
    public var id: String { billId }
    public let billId: String
    public let billMimeType: String
    public let billSizeBytes: Int64
    public let uploadedAt: String
    public let uploadedByUserId: String
    public let uploadedByDisplayName: String

    public init(
        billId: String,
        billMimeType: String = "image/jpeg",
        billSizeBytes: Int64 = 0,
        uploadedAt: String = "",
        uploadedByUserId: String = "",
        uploadedByDisplayName: String = ""
    ) {
        self.billId = billId
        self.billMimeType = billMimeType
        self.billSizeBytes = max(0, billSizeBytes)
        self.uploadedAt = uploadedAt
        self.uploadedByUserId = uploadedByUserId
        self.uploadedByDisplayName = uploadedByDisplayName
    }
}

public struct SalaryAdvanceDisbursementBatchBadge: Identifiable, Equatable, Sendable {
    public var id: String { batchId }
    public let batchId: String
    public let batchCode: String
    public let recipientUserId: String
    public let recipientDisplayName: String
    public let totalAmountVnd: String
    public let requestCount: Int
    public let hasBill: Bool
    public let billCount: Int
    public let bills: [SalaryAdvanceDisbursementBatchBill]
    public let note: String?
    public let disbursedByUserId: String
    public let disbursedByDisplayName: String
    public let disbursedAt: String

    public init(
        batchId: String,
        batchCode: String,
        recipientUserId: String = "",
        recipientDisplayName: String = "",
        totalAmountVnd: String = "0",
        requestCount: Int = 0,
        hasBill: Bool = false,
        billCount: Int? = nil,
        bills: [SalaryAdvanceDisbursementBatchBill] = [],
        note: String? = nil,
        disbursedByUserId: String = "",
        disbursedByDisplayName: String = "",
        disbursedAt: String = ""
    ) {
        self.batchId = batchId
        self.batchCode = batchCode
        self.recipientUserId = recipientUserId
        self.recipientDisplayName = recipientDisplayName
        self.totalAmountVnd = totalAmountVnd
        self.requestCount = max(0, requestCount)
        self.hasBill = hasBill || !bills.isEmpty
        self.billCount = billCount ?? (bills.isEmpty ? (hasBill ? 1 : 0) : bills.count)
        self.bills = bills
        self.note = note
        self.disbursedByUserId = disbursedByUserId
        self.disbursedByDisplayName = disbursedByDisplayName
        self.disbursedAt = disbursedAt
    }
}

public struct SalaryAdvanceEvidenceStageItem: Identifiable, Equatable, Sendable {
    public var id: Int { evidenceVersion }
    public let evidenceVersion: Int
    public let previewUrl: String
    public let uploadedByDisplayName: String
    public let uploadedAt: String
    public let captionNote: String?
    public let evidenceKind: String
    public let actorRole: String

    public init(
        evidenceVersion: Int,
        previewUrl: String,
        uploadedByDisplayName: String,
        uploadedAt: String,
        captionNote: String? = nil,
        evidenceKind: String = "CASH_HANDOVER_PHOTO",
        actorRole: String
    ) {
        self.evidenceVersion = evidenceVersion
        self.previewUrl = previewUrl
        self.uploadedByDisplayName = uploadedByDisplayName
        self.uploadedAt = uploadedAt
        self.captionNote = captionNote
        self.evidenceKind = evidenceKind
        self.actorRole = actorRole
    }
}

public struct SalaryAdvanceViewerPresentation: Equatable, Sendable {
    public let isCurrentRequestProjectManager: Bool
    public let isPureQldaViewer: Bool
    public let hideRedundantDisburserUploadForm: Bool
}

public enum SalaryAdvanceQueueRoleMode: String, CaseIterable, Equatable, Sendable {
    case disbursingOnly = "DISBURSING_ONLY"
    case projectAccountant = "PROJECT_ACCOUNTANT"
    case projectAccountantAndDisbursing = "PROJECT_ACCOUNTANT_AND_DISBURSING"
    case pm = "PM"
    case supervisory = "SUPERVISORY"
}

public enum SalaryAdvanceCompletionFilter: String, CaseIterable, Equatable, Sendable {
    case pending = "PENDING"
    case completed = "COMPLETED"
    case all = "ALL"
}

public struct SalaryAdvanceCompletionFilterCopy: Equatable, Sendable {
    public let pendingLabel: String
    public let completedLabel: String
    public let allLabel: String
    public let pendingHint: String
}

public struct SalaryAdvanceFilteredRequestsResult: Equatable, Sendable {
    public let pendingCount: Int
    public let completedCount: Int
    public let autoHidingCompleted: Bool
    public let visibleRequests: [SalaryAdvanceRequestSummary]
}

public struct SalaryAdvanceRequestSummary: Identifiable, Equatable, Sendable {
    public var id: String { requestId }
    public let requestId: String
    public let projectId: String
    public let projectDisplayName: String
    public let workerEntryId: String
    public let workerEmployeeCode: String
    public let workerCode: String?
    public let workerDisplayName: String
    public let workerFirstWorkDate: String?
    public let workerRecruiterDisplayName: String?
    public let workerRecruiterCode: String?
    public let workerProviderType: String?
    public let workerPortrait: SalaryAdvanceWorkerPortraitMeta?
    public let workerBankQr: SalaryAdvanceWorkerBankQrMeta?
    public let requestedAmountVnd: String
    public let paymentMethod: String
    public let paymentDestinationSnapshot: SalaryAdvancePaymentDestinationSnapshot?
    public let initialContent: String
    public let requestState: String
    public let evidenceReviewState: String
    public let version: Int
    public let createdByUserId: String
    public let createdByDisplayName: String
    public let decidedByUserId: String?
    public let decidedByDisplayName: String?
    public let decidedAt: String?
    public let decisionNote: String?
    public let handledExternallyByUserId: String?
    public let handledExternallyByDisplayName: String?
    public let handledExternallyAt: String?
    public let handledExternallyNote: String?
    public let withdrawnByUserId: String?
    public let withdrawnByDisplayName: String?
    public let withdrawnAt: String?
    public let withdrawnNote: String?
    public let currentEvidence: SalaryAdvanceCurrentEvidenceMeta?
    public let currentProjectAccountant: SalaryAdvanceProjectAccountantActor?
    public let workerAdvance30dSummary: SalaryAdvanceWorkerRollingAdvanceSummary
    public let allowedActions: SalaryAdvanceAllowedActions
    public let lastActivityAt: String
    public let createdAt: String
    public let updatedAt: String
    public let isBorrowedId: Bool
    public let borrowedHolderFullName: String?
    public let borrowedHolderCccdMasked: String?
    public let canConfirmDisbursed: Bool
    public let disbursedByUserId: String?
    public let disbursedByDisplayName: String?
    public let disbursedAt: String?
    public let disbursedNote: String?
    public let disbursementBatch: SalaryAdvanceDisbursementBatchBadge?

    public init(
        requestId: String,
        projectId: String,
        projectDisplayName: String,
        workerEntryId: String,
        workerEmployeeCode: String,
        workerCode: String? = nil,
        workerDisplayName: String,
        workerFirstWorkDate: String? = nil,
        workerRecruiterDisplayName: String? = nil,
        workerRecruiterCode: String? = nil,
        workerProviderType: String? = nil,
        workerPortrait: SalaryAdvanceWorkerPortraitMeta? = nil,
        workerBankQr: SalaryAdvanceWorkerBankQrMeta? = nil,
        requestedAmountVnd: String,
        paymentMethod: String,
        paymentDestinationSnapshot: SalaryAdvancePaymentDestinationSnapshot? = nil,
        initialContent: String,
        requestState: String,
        evidenceReviewState: String,
        version: Int,
        createdByUserId: String,
        createdByDisplayName: String,
        decidedByUserId: String? = nil,
        decidedByDisplayName: String? = nil,
        decidedAt: String? = nil,
        decisionNote: String? = nil,
        handledExternallyByUserId: String? = nil,
        handledExternallyByDisplayName: String? = nil,
        handledExternallyAt: String? = nil,
        handledExternallyNote: String? = nil,
        withdrawnByUserId: String? = nil,
        withdrawnByDisplayName: String? = nil,
        withdrawnAt: String? = nil,
        withdrawnNote: String? = nil,
        currentEvidence: SalaryAdvanceCurrentEvidenceMeta? = nil,
        currentProjectAccountant: SalaryAdvanceProjectAccountantActor? = nil,
        workerAdvance30dSummary: SalaryAdvanceWorkerRollingAdvanceSummary,
        allowedActions: SalaryAdvanceAllowedActions,
        lastActivityAt: String,
        createdAt: String,
        updatedAt: String,
        isBorrowedId: Bool = false,
        borrowedHolderFullName: String? = nil,
        borrowedHolderCccdMasked: String? = nil,
        canConfirmDisbursed: Bool = false,
        disbursedByUserId: String? = nil,
        disbursedByDisplayName: String? = nil,
        disbursedAt: String? = nil,
        disbursedNote: String? = nil,
        disbursementBatch: SalaryAdvanceDisbursementBatchBadge? = nil
    ) {
        self.requestId = requestId
        self.projectId = projectId
        self.projectDisplayName = projectDisplayName
        self.workerEntryId = workerEntryId
        self.workerEmployeeCode = workerEmployeeCode
        let cleanWCode = workerCode?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.workerCode = (cleanWCode?.isEmpty == false) ? cleanWCode : nil
        self.workerDisplayName = workerDisplayName
        self.workerFirstWorkDate = workerFirstWorkDate
        self.workerRecruiterDisplayName = workerRecruiterDisplayName
        self.workerRecruiterCode = workerRecruiterCode
        self.workerProviderType = workerProviderType
        self.workerPortrait = workerPortrait
        self.workerBankQr = workerBankQr
        self.requestedAmountVnd = requestedAmountVnd
        self.paymentMethod = paymentMethod
        self.paymentDestinationSnapshot = paymentDestinationSnapshot
        self.initialContent = initialContent
        self.requestState = requestState
        self.evidenceReviewState = evidenceReviewState
        self.version = version
        self.createdByUserId = createdByUserId
        self.createdByDisplayName = createdByDisplayName
        self.decidedByUserId = decidedByUserId
        self.decidedByDisplayName = decidedByDisplayName
        self.decidedAt = decidedAt
        self.decisionNote = decisionNote
        self.handledExternallyByUserId = handledExternallyByUserId
        self.handledExternallyByDisplayName = handledExternallyByDisplayName
        self.handledExternallyAt = handledExternallyAt
        self.handledExternallyNote = handledExternallyNote
        self.withdrawnByUserId = withdrawnByUserId
        self.withdrawnByDisplayName = withdrawnByDisplayName
        self.withdrawnAt = withdrawnAt
        self.withdrawnNote = withdrawnNote
        self.currentEvidence = currentEvidence
        self.currentProjectAccountant = currentProjectAccountant
        self.workerAdvance30dSummary = workerAdvance30dSummary
        self.allowedActions = allowedActions
        self.lastActivityAt = lastActivityAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isBorrowedId = isBorrowedId
        self.borrowedHolderFullName = borrowedHolderFullName
        self.borrowedHolderCccdMasked = borrowedHolderCccdMasked
        self.canConfirmDisbursed = canConfirmDisbursed || allowedActions.canConfirmDisbursed
        self.disbursedByUserId = disbursedByUserId
        self.disbursedByDisplayName = disbursedByDisplayName
        self.disbursedAt = disbursedAt
        self.disbursedNote = disbursedNote
        self.disbursementBatch = disbursementBatch
    }

    public var workerStartDate: String? { workerFirstWorkDate }
    public var workerRecruiterUsername: String? { workerRecruiterCode }
    public var createdByUsername: String? { nil }
    public var projectAccountants: [SalaryAdvanceProjectAccountantActor] {
        if let acc = currentProjectAccountant {
            return [acc]
        }
        return []
    }
}

public struct SalaryAdvanceRequestListResponse: Equatable, Sendable {
    public let requests: [SalaryAdvanceRequestSummary]
    public let hasMore: Bool
    public let nextCursor: String?
    public let badgeCount: Int?
    public let badgeCountCapped: Bool
}

public struct SalaryAdvanceEventItem: Identifiable, Equatable, Sendable, Codable {
    public var id: String { eventId }
    public let eventId: String
    public let eventSeq: Int
    public let eventType: String
    public let actorUserId: String
    public let actorDisplayName: String
    public let actorRole: String
    public let fromRequestState: String?
    public let toRequestState: String
    public let fromEvidenceReviewState: String?
    public let toEvidenceReviewState: String
    public let messageText: String?
    public let evidenceVersion: Int?
    public let evidenceKind: String?
    public let evidenceMimeType: String?
    public let evidenceSizeBytes: Int64?
    public let evidenceChecksumSha256: String?
    public let reviewedWorkerPortraitDocumentId: String?
    public let reviewedWorkerPortraitVersion: Int?
    public let createdAt: String

    public var actorUsername: String? { nil }
    public var actorRoleContext: String { actorRole }

    enum CodingKeys: String, CodingKey {
        case eventId = "event_id"
        case eventSeq = "event_seq"
        case eventType = "event_type"
        case actorUserId = "actor_user_id"
        case actorDisplayName = "actor_display_name"
        case actorRole = "actor_role"
        case fromRequestState = "from_request_state"
        case toRequestState = "to_request_state"
        case fromEvidenceReviewState = "from_evidence_review_state"
        case toEvidenceReviewState = "to_evidence_review_state"
        case messageText = "message_text"
        case evidenceVersion = "evidence_version"
        case evidenceKind = "evidence_kind"
        case evidenceMimeType = "evidence_mime_type"
        case evidenceSizeBytes = "evidence_size_bytes"
        case evidenceChecksumSha256 = "evidence_checksum_sha256"
        case reviewedWorkerPortraitDocumentId = "reviewed_worker_portrait_document_id"
        case reviewedWorkerPortraitVersion = "reviewed_worker_portrait_version"
        case createdAt = "created_at"
    }

    public init(
        eventId: String,
        eventSeq: Int = 1,
        eventType: String,
        actorUserId: String = "",
        actorDisplayName: String = "",
        actorRole: String = "",
        fromRequestState: String? = nil,
        toRequestState: String = "",
        fromEvidenceReviewState: String? = nil,
        toEvidenceReviewState: String = "",
        messageText: String? = nil,
        evidenceVersion: Int? = nil,
        evidenceKind: String? = nil,
        evidenceMimeType: String? = nil,
        evidenceSizeBytes: Int64? = nil,
        evidenceChecksumSha256: String? = nil,
        reviewedWorkerPortraitDocumentId: String? = nil,
        reviewedWorkerPortraitVersion: Int? = nil,
        createdAt: String = ""
    ) {
        self.eventId = eventId
        self.eventSeq = eventSeq
        self.eventType = eventType
        self.actorUserId = actorUserId
        self.actorDisplayName = actorDisplayName
        self.actorRole = actorRole
        self.fromRequestState = fromRequestState
        self.toRequestState = toRequestState
        self.fromEvidenceReviewState = fromEvidenceReviewState
        self.toEvidenceReviewState = toEvidenceReviewState
        self.messageText = messageText
        self.evidenceVersion = evidenceVersion
        self.evidenceKind = evidenceKind
        self.evidenceMimeType = evidenceMimeType
        self.evidenceSizeBytes = evidenceSizeBytes
        self.evidenceChecksumSha256 = evidenceChecksumSha256
        self.reviewedWorkerPortraitDocumentId = reviewedWorkerPortraitDocumentId
        self.reviewedWorkerPortraitVersion = reviewedWorkerPortraitVersion
        self.createdAt = createdAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            eventId: try c.decodeIfPresent(String.self, forKey: .eventId) ?? "",
            eventSeq: max(1, try c.decodeIfPresent(Int.self, forKey: .eventSeq) ?? 1),
            eventType: try c.decodeIfPresent(String.self, forKey: .eventType) ?? "",
            actorUserId: try c.decodeIfPresent(String.self, forKey: .actorUserId) ?? "",
            actorDisplayName: try c.decodeIfPresent(String.self, forKey: .actorDisplayName) ?? "",
            actorRole: try c.decodeIfPresent(String.self, forKey: .actorRole) ?? "",
            fromRequestState: try c.decodeIfPresent(String.self, forKey: .fromRequestState),
            toRequestState: try c.decodeIfPresent(String.self, forKey: .toRequestState) ?? "",
            fromEvidenceReviewState: try c.decodeIfPresent(String.self, forKey: .fromEvidenceReviewState),
            toEvidenceReviewState: try c.decodeIfPresent(String.self, forKey: .toEvidenceReviewState) ?? "",
            messageText: try c.decodeIfPresent(String.self, forKey: .messageText),
            evidenceVersion: try c.decodeIfPresent(Int.self, forKey: .evidenceVersion),
            evidenceKind: try c.decodeIfPresent(String.self, forKey: .evidenceKind),
            evidenceMimeType: try c.decodeIfPresent(String.self, forKey: .evidenceMimeType),
            evidenceSizeBytes: try c.decodeIfPresent(Int64.self, forKey: .evidenceSizeBytes),
            evidenceChecksumSha256: try c.decodeIfPresent(String.self, forKey: .evidenceChecksumSha256),
            reviewedWorkerPortraitDocumentId: try c.decodeIfPresent(String.self, forKey: .reviewedWorkerPortraitDocumentId),
            reviewedWorkerPortraitVersion: try c.decodeIfPresent(Int.self, forKey: .reviewedWorkerPortraitVersion),
            createdAt: try c.decodeIfPresent(String.self, forKey: .createdAt) ?? ""
        )
    }
}

public struct SalaryAdvanceEvidenceVersionItem: Identifiable, Equatable, Sendable {
    public var id: Int { evidenceVersion }
    public let evidenceVersion: Int
    public let evidenceKind: String
    public let eventId: String
    public let mimeType: String
    public let sizeBytes: Int64
    public let checksumSha256: String
    public let captionNote: String?
    public let uploadedByUserId: String
    public let uploadedByDisplayName: String
    public let uploadedAt: String

    public var version: Int { evidenceVersion }
}

public struct SalaryAdvanceRequestDetail: Equatable, Sendable {
    public let request: SalaryAdvanceRequestSummary
    public let events: [SalaryAdvanceEventItem]
    public let evidenceVersions: [SalaryAdvanceEvidenceVersionItem]
    public let workerAdvance30dSummary: SalaryAdvanceWorkerRollingAdvanceSummary?
    public let replayed: Bool
}

public struct SalaryAdvanceRequestAttentionView: Equatable, Sendable {
    public let needsPmInfoResponse: Bool
    public let needsPmEvidenceUpload: Bool
    public let needsPmAttention: Bool
    public let pmAttentionReason: String?

    public var pmNeedsAction: Bool { needsPmAttention }
    public var pmReasonLabel: String? { pmAttentionReason }
}

// MARK: - Salary Advance Contract (`SalaryAdvanceContract`)

public enum SalaryAdvanceContract {
    public static let paymentMethodCash = "CASH"
    public static let paymentMethodBankTransfer = "BANK_TRANSFER"
    public static let paymentMethods: [String] = [paymentMethodCash, paymentMethodBankTransfer]
    public static let evidenceMaxBytes: Int = 10 * 1024 * 1024 // 10 MB
    public static let evidenceMaxPhotosPerBatch: Int = 5
    public static let workerPickerMaxVisibleCount: Int = 3
    public static let qualifyingRuleApproved = "APPROVED"
    public static let qualifyingRuleApprovedAndEvidenceReviewed = "APPROVED_AND_EVIDENCE_REVIEWED"
    public static let historyApprovedRuleNoteVi = "Tính tất cả các yêu cầu ứng lương đã được Kế toán chấp thuận (APPROVED), tính theo ngày duyệt ứng (múi giờ Việt Nam)."
    public static let historyApprovedAndReviewedRuleNoteVi = "Tính các yêu cầu ứng lương đã được Kế toán chấp thuận và hoàn tất đối chiếu chứng từ."

    public static func historyQualifyingRuleDescription(_ rule: String?) -> String {
        if rule?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == qualifyingRuleApprovedAndEvidenceReviewed {
            return historyApprovedAndReviewedRuleNoteVi
        }
        return historyApprovedRuleNoteVi
    }

    public static func validateQuickWorkerPortraitFile(
        mimeType: String,
        sizeBytes: Int
    ) -> String? {
        let cleanMime = mimeType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard cleanMime == "image/jpeg" || cleanMime == "image/png" else {
            return "Ảnh chân dung NLĐ chỉ chấp nhận định dạng JPEG hoặc PNG."
        }
        guard sizeBytes >= 1 && sizeBytes <= evidenceMaxBytes else {
            return "Ảnh chân dung NLĐ phải lớn hơn 0 và không vượt quá 10 MB."
        }
        return nil
    }

    public static func resolveSalaryAdvanceQueueRoleMode(
        queue: String?,
        isDisbursingAccountant: Bool = false,
        isProjectAccountant: Bool = false
    ) -> SalaryAdvanceQueueRoleMode {
        let cleanQueue = queue?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
        if cleanQueue == "PM" {
            return .pm
        }
        if cleanQueue == "SUPERVISORY" {
            return .supervisory
        }
        if isDisbursingAccountant && !isProjectAccountant {
            return .disbursingOnly
        }
        if isDisbursingAccountant && isProjectAccountant {
            return .projectAccountantAndDisbursing
        }
        return .projectAccountant
    }

    public static func getSalaryAdvanceCompletionFilterCopy(
        _ roleMode: SalaryAdvanceQueueRoleMode
    ) -> SalaryAdvanceCompletionFilterCopy {
        switch roleMode {
        case .disbursingOnly:
            return SalaryAdvanceCompletionFilterCopy(
                pendingLabel: "Chờ chi tiền",
                completedLabel: "Đã chi xong",
                allLabel: "Tất cả",
                pendingHint: "Tự ẩn đơn đã xác nhận chi tiền (tải bill là tùy chọn)"
            )
        case .pm:
            return SalaryAdvanceCompletionFilterCopy(
                pendingLabel: "Đang xử lý & chờ đối soát",
                completedLabel: "Đã xong",
                allLabel: "Tất cả",
                pendingHint: "Giữ hiện đơn chờ duyệt, chờ chi, chờ up ảnh hoặc chờ đối soát"
            )
        case .projectAccountant, .projectAccountantAndDisbursing:
            return SalaryAdvanceCompletionFilterCopy(
                pendingLabel: "Chờ xử lý & đối soát",
                completedLabel: "Đã xong",
                allLabel: "Tất cả",
                pendingHint: "Giữ hiện đơn chờ duyệt và đơn còn chờ đối soát ảnh"
            )
        case .supervisory:
            return SalaryAdvanceCompletionFilterCopy(
                pendingLabel: "Đang xử lý",
                completedLabel: "Đã xong",
                allLabel: "Tất cả",
                pendingHint: "Hiển thị các phiếu đang trong quy trình duyệt / chi / đối soát"
            )
        }
    }

    public static func hasSalaryAdvanceDisbursementBill(_ request: SalaryAdvanceRequestSummary) -> Bool {
        (request.disbursementBatch?.hasBill == true) || (request.currentEvidence != nil)
    }

    public static func isSalaryAdvanceRequestMissingBill(_ request: SalaryAdvanceRequestSummary) -> Bool {
        let hasDisbursedAt = !(request.disbursedAt?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return hasDisbursedAt && !hasSalaryAdvanceDisbursementBill(request)
    }

    public static func isSalaryAdvanceRequestCompleted(
        _ request: SalaryAdvanceRequestSummary,
        roleMode: SalaryAdvanceQueueRoleMode = .projectAccountantAndDisbursing
    ) -> Bool {
        let stateUpper = request.requestState.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if stateUpper == "REJECTED" || stateUpper == "WITHDRAWN" || stateUpper == "HANDLED_EXTERNALLY" {
            return true
        }
        if stateUpper == "APPROVED" {
            let hasDisbursedAt = !(request.disbursedAt?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
            let isReviewed = request.evidenceReviewState.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "REVIEWED"
            switch roleMode {
            case .disbursingOnly:
                // BI PR #156: Bill upload is optional for Disbursing Accountant.
                // Once disbursed (or legacy REVIEWED), move to "Đã chi xong" while still allowing optional bill upload later.
                return hasDisbursedAt || isReviewed
            case .pm, .projectAccountant, .projectAccountantAndDisbursing, .supervisory:
                // All other roles close the request once evidence is REVIEWED (both CASH and BANK_TRANSFER),
                // regardless of whether Disbursing Accountant uploaded a bill.
                return isReviewed
            }
        }
        return false
    }

    public static func shouldAutoHideCompletedRequests(
        completionFilter: SalaryAdvanceCompletionFilter,
        requestStateFilter: String,
        evidenceStateFilter: String,
        appliedSearch: String
    ) -> Bool {
        guard completionFilter == .pending else { return false }
        let cleanReq = requestStateFilter.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let cleanEv = evidenceStateFilter.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let cleanSearch = appliedSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        return (cleanReq.isEmpty || cleanReq == "ALL")
            && (cleanEv.isEmpty || cleanEv == "ALL")
            && cleanSearch.isEmpty
    }

    public static func filterSalaryAdvanceRequests(
        requests: [SalaryAdvanceRequestSummary],
        completionFilter: SalaryAdvanceCompletionFilter,
        roleMode: SalaryAdvanceQueueRoleMode = .projectAccountantAndDisbursing,
        requestStateFilter: String = "ALL",
        evidenceStateFilter: String = "ALL",
        appliedSearch: String = ""
    ) -> SalaryAdvanceFilteredRequestsResult {
        var pendingCount = 0
        var completedCount = 0
        for item in requests {
            if isSalaryAdvanceRequestCompleted(item, roleMode: roleMode) {
                completedCount += 1
            } else {
                pendingCount += 1
            }
        }
        let autoHiding = shouldAutoHideCompletedRequests(
            completionFilter: completionFilter,
            requestStateFilter: requestStateFilter,
            evidenceStateFilter: evidenceStateFilter,
            appliedSearch: appliedSearch
        )
        let visible: [SalaryAdvanceRequestSummary]
        switch completionFilter {
        case .completed:
            visible = requests.filter { isSalaryAdvanceRequestCompleted($0, roleMode: roleMode) }
        case .pending:
            visible = autoHiding
                ? requests.filter { !isSalaryAdvanceRequestCompleted($0, roleMode: roleMode) }
                : requests
        case .all:
            visible = requests
        }
        return SalaryAdvanceFilteredRequestsResult(
            pendingCount: pendingCount,
            completedCount: completedCount,
            autoHidingCompleted: autoHiding,
            visibleRequests: visible
        )
    }

    public static func evidenceSimpleStatusLabel(_ state: String) -> String {
        switch state.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "PENDING_REVIEW", "UPLOADED_PENDING_REVIEW":
            return "Chờ Kế toán xác nhận"
        case "REVIEWED":
            return "Đã đối chiếu"
        case "RETAKE_REQUIRED":
            return "Cần chụp lại"
        default:
            return "Chưa có ảnh"
        }
    }

    public static func buildDisbursementBatchBillPath(
        batchId: String,
        billId: String? = nil,
        cacheBust: String? = nil
    ) -> String {
        let encodedBatch = batchId.trimmingCharacters(in: .whitespacesAndNewlines)
            .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? batchId
        let base = "/api/salary-advance/disbursement-batches/\(encodedBatch)/bill"
        var params: [String] = []
        if let cleanBill = billId?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanBill.isEmpty {
            let encBill = cleanBill.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cleanBill
            params.append("bill_id=\(encBill)")
        }
        if let cleanBust = cacheBust?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanBust.isEmpty {
            let encBust = cleanBust.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cleanBust
            params.append("v=\(encBust)")
        }
        return params.isEmpty ? base : "\(base)?\(params.joined(separator: "&"))"
    }

    /// Extracts ONLY payment bills / cash vouchers uploaded by the Disbursing Accountant
    /// (`PROJECT_ACCOUNTANT` / `ADMIN_BOD` — Step: KT chi tiền → QLDA), strictly excluding
    /// QLDA handover photos (`PROJECT_MANAGER`), even on `BANK_TRANSFER_RECEIPT`.
    /// Ordered newest-to-oldest (`evidenceVersion` descending).
    public static func extractSingleDisbursementAccountantBills(
        _ detail: SalaryAdvanceRequestDetail?
    ) -> [SalaryAdvanceEvidenceStageItem] {
        guard let detail else { return [] }
        let requestId = detail.request.requestId
        var items: [SalaryAdvanceEvidenceStageItem] = []
        for ev in detail.events {
            guard ev.eventType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "EVIDENCE_UPLOADED",
                  let evVer = ev.evidenceVersion, evVer >= 1 else {
                continue
            }
            let roleUpper = ev.actorRole.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard roleUpper == "PROJECT_ACCOUNTANT" || roleUpper == "ADMIN_BOD" else {
                continue
            }
            let kind = ev.evidenceKind?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "BANK_TRANSFER_RECEIPT"
                ? "BANK_TRANSFER_RECEIPT"
                : "CASH_HANDOVER_PHOTO"
            items.append(
                SalaryAdvanceEvidenceStageItem(
                    evidenceVersion: evVer,
                    previewUrl: buildEvidencePhotoPreviewPath(requestId: requestId, evidenceVersion: evVer),
                    uploadedByDisplayName: resolveActorDisplayName(ev.actorDisplayName, fallbackLabel: "Kế toán"),
                    uploadedAt: ev.createdAt,
                    captionNote: ev.messageText,
                    evidenceKind: kind,
                    actorRole: roleUpper
                )
            )
        }
        return items.sorted { $0.evidenceVersion > $1.evidenceVersion }
    }

    /// Extracts ONLY worker handover / payout evidence uploaded by QLDA (`PROJECT_MANAGER` —
    /// Step: QLDA giao/chuyển tiền → NLĐ), strictly separated from Disbursing Accountant bills.
    /// Ordered oldest-to-newest (`evidenceVersion` ascending) so UI labels them naturally `Ảnh #1`, `Ảnh #2`, ...
    public static func extractQldaHandoverEvidenceItems(
        _ detail: SalaryAdvanceRequestDetail?
    ) -> [SalaryAdvanceEvidenceStageItem] {
        guard let detail else { return [] }
        let requestId = detail.request.requestId
        var items: [SalaryAdvanceEvidenceStageItem] = []
        for ev in detail.events {
            guard ev.eventType.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "EVIDENCE_UPLOADED",
                  let evVer = ev.evidenceVersion, evVer >= 1 else {
                continue
            }
            let roleUpper = ev.actorRole.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard roleUpper == "PROJECT_MANAGER" else {
                continue
            }
            let kind = ev.evidenceKind?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "BANK_TRANSFER_RECEIPT"
                ? "BANK_TRANSFER_RECEIPT"
                : "CASH_HANDOVER_PHOTO"
            items.append(
                SalaryAdvanceEvidenceStageItem(
                    evidenceVersion: evVer,
                    previewUrl: buildEvidencePhotoPreviewPath(requestId: requestId, evidenceVersion: evVer),
                    uploadedByDisplayName: resolveActorDisplayName(ev.actorDisplayName, fallbackLabel: "QLDA"),
                    uploadedAt: ev.createdAt,
                    captionNote: ev.messageText,
                    evidenceKind: kind,
                    actorRole: roleUpper
                )
            )
        }
        return items.sorted { $0.evidenceVersion < $1.evidenceVersion }
    }

    public static func resolveViewerPresentation(
        detail: SalaryAdvanceRequestDetail,
        context: SalaryAdvanceActorContext?
    ) -> SalaryAdvanceViewerPresentation {
        let isCurrentPm = (context?.isProjectManager == true)
            && (context?.managedProjects.contains(where: { $0.projectId == detail.request.projectId }) == true)
        let isPureQlda = isCurrentPm
            && context?.isDisbursingAccountant != true
            && context?.isProjectAccountant != true
            && context?.isSupervisoryViewer != true
            && context?.isBod != true
            && context?.isFullAdmin != true
        let hasDisbursedAt = !(detail.request.disbursedAt?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        let hideRedundantUpload = hasDisbursedAt
            && (context?.isDisbursingAccountant == true)
            && !isCurrentPm
        return SalaryAdvanceViewerPresentation(
            isCurrentRequestProjectManager: isCurrentPm,
            isPureQldaViewer: isPureQlda,
            hideRedundantDisburserUploadForm: hideRedundantUpload
        )
    }

    public static func countCurrentCycleEvidencePhotos(detail: SalaryAdvanceRequestDetail) -> Int {
        var latestRetakeSeq = -1
        for ev in detail.events where ev.eventType.uppercased() == "EVIDENCE_RETAKE_REQUESTED" && ev.eventSeq > latestRetakeSeq {
            latestRetakeSeq = ev.eventSeq
        }
        if latestRetakeSeq < 0 {
            return detail.evidenceVersions.count
        }
        let uploadedAfterRetakeIds = Set(
            detail.events
                .filter { $0.eventType.uppercased() == "EVIDENCE_UPLOADED" && $0.eventSeq > latestRetakeSeq }
                .map(\.eventId)
        )
        return detail.evidenceVersions.filter { uploadedAfterRetakeIds.contains($0.eventId) }.count
    }

    public static func resolveTransitionDisbursementUiState(
        action: String,
        paymentMethod: String?,
        canDisburse: Bool = false,
        confirmDisbursedChecked: Bool,
        selectedFileCount: Int,
        remainingEvidenceSlots: Int,
        defaultSubmitLabel: String
    ) -> SalaryAdvanceTransitionDisbursementUiState {
        let cleanAction = action.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let showDisbursementSection = cleanAction == "CONFIRM_DISBURSED" || (cleanAction == "APPROVE" && canDisburse)
        let isBankTransfer = paymentMethod?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == paymentMethodBankTransfer
        let uploadSectionLabel = isBankTransfer
            ? "Bill chuyển khoản hoặc Phiếu chi (tùy chọn)"
            : "Phiếu chi hoặc Bill chuyển khoản (tùy chọn)"

        guard showDisbursementSection else {
            return SalaryAdvanceTransitionDisbursementUiState(
                showDisbursementSection: false,
                requireDisbursedCheckboxToSubmit: false,
                uploadButtonEnabled: false,
                submitBlockedByCheckbox: false,
                uploadButtonLabel: "Tải lên Bill CK / Phiếu chi",
                uploadSectionLabel: uploadSectionLabel,
                uploadHelperText: "",
                submitLabel: defaultSubmitLabel
            )
        }

        let requireDisbursedCheckboxToSubmit = cleanAction == "CONFIRM_DISBURSED"
        let submitBlockedByCheckbox = requireDisbursedCheckboxToSubmit && !confirmDisbursedChecked
        let hasRemainingSlots = (remainingEvidenceSlots - selectedFileCount) > 0
        let uploadButtonEnabled = confirmDisbursedChecked && hasRemainingSlots

        let uploadButtonLabel: String
        if selectedFileCount > 0 {
            uploadButtonLabel = "Chọn thêm ảnh Bill CK / Phiếu chi"
        } else {
            uploadButtonLabel = isBankTransfer
                ? "Tải lên Bill CK / Phiếu chi"
                : "Tải lên Phiếu chi / Bill CK"
        }

        let uploadHelperText: String
        if !confirmDisbursedChecked {
            uploadHelperText = "Tick «Xác nhận đã chi tiền» ở trên để bật nút tải lên Bill chuyển khoản hoặc Phiếu chi."
        } else if !hasRemainingSlots {
            uploadHelperText = "Đã đạt giới hạn tối đa \(evidenceMaxPhotosPerBatch) ảnh chứng từ cho đợt hiện tại."
        } else {
            uploadHelperText = "Đính kèm ảnh Bill chuyển khoản hoặc Phiếu chi (JPEG/PNG, tối đa 10 MB · không bắt buộc)."
        }

        var submitLabel = defaultSubmitLabel
        if cleanAction == "APPROVE" {
            if confirmDisbursedChecked {
                submitLabel = selectedFileCount > 0
                    ? "Chấp thuận, Xác nhận chi & Tải chứng từ"
                    : "Chấp thuận & Xác nhận đã chi tiền"
            }
        } else if cleanAction == "CONFIRM_DISBURSED" {
            submitLabel = selectedFileCount > 0
                ? "Xác nhận đã chi & Tải chứng từ"
                : defaultSubmitLabel
        }

        return SalaryAdvanceTransitionDisbursementUiState(
            showDisbursementSection: true,
            requireDisbursedCheckboxToSubmit: requireDisbursedCheckboxToSubmit,
            uploadButtonEnabled: uploadButtonEnabled,
            submitBlockedByCheckbox: submitBlockedByCheckbox,
            uploadButtonLabel: uploadButtonLabel,
            uploadSectionLabel: uploadSectionLabel,
            uploadHelperText: uploadHelperText,
            submitLabel: submitLabel
        )
    }

    private static let quickBankAccountRegex = try! NSRegularExpression(pattern: #"^[A-Za-z0-9]{1,64}$"#)

    public static func validateQuickBankAccountInput(
        bankId: String?,
        customBankName: String?,
        accountNumber: String?,
        accountHolderName: String?
    ) -> (errorMessage: String?, sanitizedAccountNumber: String, sanitizedHolder: String, useCatalogBank: Bool, resolvedBankId: String?, resolvedBankName: String?) {
        let strippedAcc = (accountNumber ?? "").filter { !$0.isWhitespace }
        let accRange = NSRange(strippedAcc.startIndex..<strippedAcc.endIndex, in: strippedAcc)
        guard !strippedAcc.isEmpty,
              quickBankAccountRegex.firstMatch(in: strippedAcc, options: [], range: accRange) != nil else {
            return ("Số tài khoản chỉ gồm chữ cái không dấu và chữ số (1–64 ký tự, không khoảng trắng).", "", "", false, nil, nil)
        }
        let trimmedHolder = (accountHolderName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHolder.isEmpty else {
            return ("Vui lòng nhập tên chủ tài khoản ngân hàng (chính chủ NLĐ).", strippedAcc, "", false, nil, nil)
        }
        let cleanBankId = (bankId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let useCatalog = !cleanBankId.isEmpty && cleanBankId != "__OTHER__"
        let cleanCustomName = (customBankName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard useCatalog || !cleanCustomName.isEmpty else {
            return ("Vui lòng chọn ngân hàng trong danh sách hoặc nhập tên ngân hàng / ví.", strippedAcc, trimmedHolder, false, nil, nil)
        }
        return (
            nil,
            strippedAcc,
            trimmedHolder,
            useCatalog,
            useCatalog ? cleanBankId : nil,
            useCatalog ? nil : cleanCustomName
        )
    }

    public static func buildQuickBankPrivilegedEditPatch(
        bankId: String?,
        customBankName: String?,
        accountNumber: String?,
        accountHolderName: String?
    ) throws -> [String: Any] {
        let checked = validateQuickBankAccountInput(
            bankId: bankId,
            customBankName: customBankName,
            accountNumber: accountNumber,
            accountHolderName: accountHolderName
        )
        if let err = checked.errorMessage {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: err])
        }
        let bankIdValue: Any
        if let resolvedBankId = checked.resolvedBankId {
            bankIdValue = resolvedBankId
        } else {
            bankIdValue = NSNull()
        }
        let bankNameValue: Any
        if let resolvedBankName = checked.resolvedBankName {
            bankNameValue = resolvedBankName
        } else {
            bankNameValue = NSNull()
        }
        return [
            "payment": [
                "state": "provided",
                "bank_id": bankIdValue,
                "bank_name": bankNameValue,
                "account_number": checked.sanitizedAccountNumber,
                "account_holder_name": checked.sanitizedHolder
            ]
        ]
    }

    public static func formatBorrowedIdBadge(
        isBorrowedId: Bool,
        holderFullName: String?,
        holderCccdMasked: String?
    ) -> String? {
        guard isBorrowedId else { return nil }
        let trimmedName = holderFullName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let holderName = trimmedName.isEmpty ? "Chủ CCCD" : trimmedName
        let masked = holderCccdMasked?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if masked.isEmpty {
            return "Mượn CCCD: \(holderName)"
        }
        return "Mượn CCCD: \(holderName) (\(masked))"
    }

    public static func formatBorrowedIdBadge(_ worker: SalaryAdvanceWorkerOption) -> String? {
        formatBorrowedIdBadge(
            isBorrowedId: worker.isBorrowedId,
            holderFullName: worker.borrowedHolderFullName,
            holderCccdMasked: worker.borrowedHolderCccdMasked
        )
    }

    public static func formatBorrowedIdBadge(_ request: SalaryAdvanceRequestSummary) -> String? {
        formatBorrowedIdBadge(
            isBorrowedId: request.isBorrowedId,
            holderFullName: request.borrowedHolderFullName,
            holderCccdMasked: request.borrowedHolderCccdMasked
        )
    }

    public static func formatBorrowedIdReminder(
        isBorrowedId: Bool,
        holderFullName: String?,
        holderCccdMasked: String?
    ) -> String? {
        guard let badge = formatBorrowedIdBadge(
            isBorrowedId: isBorrowedId,
            holderFullName: holderFullName,
            holderCccdMasked: holderCccdMasked
        ) else {
            return nil
        }
        return "\(badge) — cho phép CK qua STK người thân/chủ CCCD; QLDA cần tải kèm ảnh chứng minh mối quan hệ (tối đa \(evidenceMaxPhotosPerBatch) ảnh)"
    }

    public static func formatBorrowedIdReminder(_ worker: SalaryAdvanceWorkerOption) -> String? {
        formatBorrowedIdReminder(
            isBorrowedId: worker.isBorrowedId,
            holderFullName: worker.borrowedHolderFullName,
            holderCccdMasked: worker.borrowedHolderCccdMasked
        )
    }

    public static func formatBorrowedIdReminder(_ request: SalaryAdvanceRequestSummary) -> String? {
        formatBorrowedIdReminder(
            isBorrowedId: request.isBorrowedId,
            holderFullName: request.borrowedHolderFullName,
            holderCccdMasked: request.borrowedHolderCccdMasked
        )
    }

    public static let requestStateFilterOptions: [(key: String, label: String)] = [
        ("ALL", "Tất cả trạng thái"),
        ("OPEN", "Đang mở"),
        ("NEEDS_INFO", "Cần bổ sung"),
        ("APPROVED", "Đã chấp thuận"),
        ("REJECTED", "Đã từ chối"),
        ("WITHDRAWN", "Đã rút")
    ]

    public static let evidenceReviewStateFilterOptions: [(key: String, label: String)] = [
        ("ALL", "Tất cả đối chiếu"),
        ("NOT_UPLOADED", "Chưa có ảnh"),
        ("PENDING_REVIEW", "Chờ đối chiếu"),
        ("REVIEWED", "Đã đối chiếu"),
        ("RETAKE_REQUIRED", "Cần gửi lại ảnh")
    ]

    public static let workerPickerEligibilityFilterOptions: [(key: String, label: String)] = [
        ("ALL", "Tất cả"),
        ("ELIGIBLE", "Đủ điều kiện"),
        ("INELIGIBLE", "Chưa đủ ĐK")
    ]

    public static let periodModeCurrentMonth = "THIS_MONTH"
    public static let periodModeLast30Days = "LAST_30_DAYS"
    public static let periodModeMonth = "MONTH"
    public static let periodModeAll = "ALL"
    public static let periodModeCustomRange = "CUSTOM_RANGE"

    public static let historyPeriodModes: [(key: String, label: String)] = [
        (periodModeCurrentMonth, "Tháng này"),
        (periodModeLast30Days, "30 ngày gần nhất"),
        (periodModeMonth, "Chọn tháng"),
        (periodModeAll, "Toàn bộ"),
        (periodModeCustomRange, "Khoảng ngày")
    ]

    public static func canShowPmSalaryAdvanceEntry(_ context: SalaryAdvanceActorContext?) -> Bool {
        guard let context else { return false }
        return context.isProjectManager && !context.activeManagedProjects.isEmpty
    }

    public static func canOpenSalaryAdvanceWorkspace(_ context: SalaryAdvanceActorContext?) -> Bool {
        guard let context else { return false }
        return canShowPmSalaryAdvanceEntry(context)
            || context.isProjectAccountant
            || context.isDisbursingAccountant
            || !context.activeAccountantProjects.isEmpty
            || context.isSupervisoryViewer
            || !context.activeSupervisoryProjects.isEmpty
            || context.isBod
            || context.isFullAdmin
    }

    public static func availableQueues(for context: SalaryAdvanceActorContext?) -> [(key: String, label: String)] {
        guard let context else { return [] }
        var queues: [(key: String, label: String)] = []
        if context.isProjectAccountant || context.isDisbursingAccountant || !context.activeAccountantProjects.isEmpty {
            let isDisbursingOnly = context.isDisbursingAccountant && !context.isProjectAccountant
            queues.append(("ACCOUNTANT", isDisbursingOnly ? "Chi tiền & Up bill" : "Kế toán DA"))
        }
        if canShowPmSalaryAdvanceEntry(context) {
            queues.append(("PM", "QLDA"))
        }
        if context.isSupervisoryViewer || !context.activeSupervisoryProjects.isEmpty || context.isBod || context.isFullAdmin {
            queues.append(("SUPERVISORY", "Giám sát"))
        }
        return queues
    }

    public static func defaultQueue(for context: SalaryAdvanceActorContext?) -> String {
        guard let context else { return "PM" }
        if canShowPmSalaryAdvanceEntry(context) {
            return "PM"
        }
        if context.isProjectAccountant || context.isDisbursingAccountant || !context.activeAccountantProjects.isEmpty {
            return "ACCOUNTANT"
        }
        if context.isSupervisoryViewer || !context.activeSupervisoryProjects.isEmpty || context.isBod || context.isFullAdmin {
            return "SUPERVISORY"
        }
        return "PM"
    }

    public static func shouldHideProjectWorkerFromSelection(_ worker: SalaryAdvanceWorkerOption) -> Bool {
        let statusUpper = worker.employmentStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if statusUpper == "OFF" && !worker.isRecentOffEligible {
            return true
        }
        if statusUpper == "UNCONFIRMED" {
            return true
        }
        if worker.providerType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "vendor" {
            return true
        }
        if (worker.ineligibleReasons.contains("WORKER_STATUS_OFF") && !worker.isRecentOffEligible) ||
            worker.ineligibleReasons.contains("WORKER_VENDOR_RECRUITED") ||
            worker.ineligibleReasons.contains("WORKER_STATUS_UNCONFIRMED") {
            return true
        }
        return false
    }

    public static func filterSelectableProjectWorkers(
        _ workers: [SalaryAdvanceWorkerOption],
        includeIneligibleOnSearch: Bool = false
    ) -> [SalaryAdvanceWorkerOption] {
        if includeIneligibleOnSearch {
            var eligibleFirst: [SalaryAdvanceWorkerOption] = []
            var ineligibleAfter: [SalaryAdvanceWorkerOption] = []
            for worker in workers {
                let hidden = shouldHideProjectWorkerFromSelection(worker)
                if !hidden && describeWorkerEligibility(worker).isEligible {
                    eligibleFirst.append(worker)
                } else {
                    ineligibleAfter.append(worker)
                }
            }
            return eligibleFirst + ineligibleAfter
        }
        return workers.filter { !shouldHideProjectWorkerFromSelection($0) }
    }

    public static func workerIneligibleReasonLabel(_ code: String) -> String {
        switch code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "WORKER_STATUS_OFF":
            return "NLĐ đã nghỉ việc (OFF) quá 31 ngày"
        case "WORKER_STATUS_UNCONFIRMED":
            return "Chưa xác nhận đi làm (Đang chờ việc)"
        case "WORKER_VENDOR_RECRUITED":
            return "Thuộc nguồn tuyển dụng Vendor"
        case "WORKER_PORTRAIT_MISSING":
            return "Thiếu ảnh chân dung NLĐ"
        case "WORKER_DUPLICATE_CCCD":
            return "Hồ sơ đang bị trùng CCCD chưa chuẩn hóa"
        case "WORKER_MULTI_PROJECT_ON":
            return "Đang làm việc ở nhiều hơn 1 dự án"
        default:
            return "Chưa đủ điều kiện ứng lương"
        }
    }

    public static func bankIneligibleReasonLabel(_ code: String?) -> String? {
        switch code?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "BANK_ACCOUNT_MISSING":
            return "Hồ sơ NLĐ chưa có thông tin tài khoản ngân hàng (STK) hoặc ảnh mã QR nhận tiền (BANK_QR)"
        case "BANK_ACCOUNT_NUMBER_MISSING":
            return "Hồ sơ NLĐ thiếu số tài khoản ngân hàng (STK) hoặc ảnh mã QR nhận tiền (BANK_QR)"
        case "BANK_ACCOUNT_INSTITUTION_MISSING":
            return "Hồ sơ NLĐ thiếu tên ngân hàng"
        case "BANK_ACCOUNT_HOLDER_MISSING":
            return "Hồ sơ NLĐ thiếu tên chủ tài khoản"
        case "BANK_ACCOUNT_NOT_SELF_OWNED":
            return "Tên chủ tài khoản không trùng khớp chính chủ với họ tên NLĐ"
        default:
            return nil
        }
    }

    public static func describeWorkerEligibility(_ worker: SalaryAdvanceWorkerOption) -> SalaryAdvanceEligibilityDescription {
        var effectiveReasonCodes: [String] = []
        func appendUnique(_ code: String) {
            let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }
            if !effectiveReasonCodes.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                effectiveReasonCodes.append(trimmed)
            }
        }
        let statusUpper = worker.employmentStatus.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let isRecentOff = statusUpper == "OFF" && worker.isRecentOffEligible
        for code in worker.ineligibleReasons {
            if worker.isRecentOffEligible && code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "WORKER_STATUS_OFF" {
                continue
            }
            appendUnique(code)
        }
        if worker.providerType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "vendor" {
            appendUnique("WORKER_VENDOR_RECRUITED")
        }
        if statusUpper == "OFF" && !worker.isRecentOffEligible {
            appendUnique("WORKER_STATUS_OFF")
        }
        if statusUpper == "UNCONFIRMED" {
            appendUnique("WORKER_STATUS_UNCONFIRMED")
        }
        let vendorName = (worker.recruiterDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
            ($0.isEmpty || WorkerItem.isUuidLike($0)) ? nil : $0
        }
        let reasons = effectiveReasonCodes.map { code -> String in
            if code.caseInsensitiveCompare("WORKER_VENDOR_RECRUITED") == .orderedSame {
                if let vendorName {
                    return "Người lao động do Vendor tuyển dụng (\(vendorName)) không thuộc diện ứng lương trên BI"
                }
                return "Người lao động do Vendor tuyển dụng không thuộc diện ứng lương trên BI"
            }
            return workerIneligibleReasonLabel(code)
        }
        let portraitStatusLabel = worker.hasPortrait ? "Đã có ảnh chân dung" : "Thiếu ảnh chân dung"

        if (worker.isEligible || (isRecentOff && effectiveReasonCodes.isEmpty)) && reasons.isEmpty {
            if isRecentOff {
                let label: String
                if let rawOff = worker.offLeaveDate?.trimmingCharacters(in: .whitespacesAndNewlines), !rawOff.isEmpty {
                    let uiOff = DirectEntryContract.isoDateToUiDate(rawOff)
                    label = "Đã nghỉ ≤ 31 ngày (nghỉ \(uiOff.isEmpty ? rawOff : uiOff))"
                } else {
                    label = "Đã nghỉ ≤ 31 ngày"
                }
                return SalaryAdvanceEligibilityDescription(
                    isEligible: true,
                    statusLabel: label,
                    portraitStatusLabel: portraitStatusLabel,
                    reasonLabels: [],
                    blockingMessage: nil,
                    isWarningTone: true
                )
            }
            return SalaryAdvanceEligibilityDescription(
                isEligible: true,
                statusLabel: "Đủ điều kiện ứng lương",
                portraitStatusLabel: portraitStatusLabel,
                reasonLabels: [],
                blockingMessage: nil,
                isWarningTone: false
            )
        }
        let joined = reasons.isEmpty ? "Chưa đủ điều kiện ứng lương" : reasons.joined(separator: "; ")
        return SalaryAdvanceEligibilityDescription(
            isEligible: false,
            statusLabel: "Chưa đủ điều kiện",
            portraitStatusLabel: portraitStatusLabel,
            reasonLabels: reasons,
            blockingMessage: "Không thể gửi yêu cầu ứng lương: \(joined).",
            isWarningTone: false
        )
    }

    public static func describeWorkerBankTransferEligibility(_ worker: SalaryAdvanceWorkerOption) -> SalaryAdvanceBankStatusDescription {
        let bank = worker.bankAccount
        let reasonText = bankIneligibleReasonLabel(worker.bankIneligibleReason)
        if worker.bankTransferEligible {
            if bank?.isQrOnly == true {
                return SalaryAdvanceBankStatusDescription(
                    canUseBankTransfer: true,
                    isSelfOwned: bank?.isSelfOwned ?? true,
                    statusLabel: "Đủ điều kiện chuyển khoản bằng mã QR (BANK_QR)",
                    pickerStatusLabel: "Có mã QR (BANK_QR)",
                    blockingMessage: nil,
                    institutionName: bank?.institutionName,
                    accountNumberDisplay: bank?.accountNumber,
                    accountHolderName: bank?.accountHolderName
                )
            }
            let isSelfOwned = bank?.isSelfOwned ?? !worker.isBorrowedId
            if worker.isBorrowedId && !isSelfOwned {
                return SalaryAdvanceBankStatusDescription(
                    canUseBankTransfer: true,
                    isSelfOwned: false,
                    statusLabel: "Hợp lệ (Mượn CCCD · STK người thân/chủ CCCD)",
                    pickerStatusLabel: "Hợp lệ CK (Mượn CCCD)",
                    blockingMessage: nil,
                    institutionName: bank?.institutionName,
                    accountNumberDisplay: bank?.accountNumber,
                    accountHolderName: bank?.accountHolderName
                )
            }
            return SalaryAdvanceBankStatusDescription(
                canUseBankTransfer: true,
                isSelfOwned: isSelfOwned,
                statusLabel: "Đủ điều kiện chuyển khoản chính chủ",
                pickerStatusLabel: "Có TK chính chủ",
                blockingMessage: nil,
                institutionName: bank?.institutionName,
                accountNumberDisplay: bank?.accountNumber,
                accountHolderName: bank?.accountHolderName
            )
        }
        let detail = reasonText ?? "Hồ sơ NLĐ chưa có STK ngân hàng chính chủ hoặc ảnh mã QR nhận tiền (BANK_QR)"
        return SalaryAdvanceBankStatusDescription(
            canUseBankTransfer: false,
            isSelfOwned: false,
            statusLabel: "Chưa đủ điều kiện chuyển khoản",
            pickerStatusLabel: "Chưa có STK/QR",
            blockingMessage: "Không thể chọn Chuyển khoản: \(detail). Vui lòng chọn Tiền mặt hoặc cập nhật nhanh STK / ảnh mã QR nhận tiền (BANK_QR) bên dưới.",
            institutionName: bank?.institutionName,
            accountNumberDisplay: bank?.accountNumber,
            accountHolderName: bank?.accountHolderName
        )
    }

    public static func paymentMethodLabel(_ method: String) -> String {
        switch method.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "CASH":
            return "Tiền mặt"
        case "BANK_TRANSFER":
            return "Chuyển khoản"
        default:
            return method
        }
    }

    public static func requestStateShortLabel(_ state: String) -> String {
        switch state.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "OPEN":
            return "Đang mở"
        case "NEEDS_INFO":
            return "Cần bổ sung"
        case "APPROVED":
            return "Đã chấp thuận"
        case "REJECTED":
            return "Đã từ chối"
        case "WITHDRAWN":
            return "Đã rút"
        case "HANDLED_EXTERNALLY":
            return "Xử lý ngoài BI"
        default:
            return state
        }
    }

    public static func evidenceReviewStateShortLabel(_ state: String) -> String {
        switch state.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "NOT_UPLOADED":
            return "Chưa có ảnh"
        case "PENDING_REVIEW", "UPLOADED_PENDING_REVIEW":
            return "Chờ đối chiếu"
        case "REVIEWED":
            return "Đã đối chiếu"
        case "RETAKE_REQUIRED":
            return "Cần gửi lại ảnh"
        default:
            return state
        }
    }

    public static func eventTypeLabel(_ eventType: String?) -> String {
        switch eventType?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "REQUEST_CREATED":
            return "QLDA tạo yêu cầu ứng lương"
        case "MESSAGE_POSTED":
            return "Gửi tin nhắn trao đổi"
        case "INFO_REQUESTED":
            return "Kế toán yêu cầu bổ sung thông tin"
        case "INFO_PROVIDED":
            return "QLDA đã bổ sung thông tin"
        case "REQUEST_APPROVED":
            return "Kế toán chấp thuận ứng lương"
        case "REQUEST_REJECTED":
            return "Kế toán từ chối yêu cầu"
        case "REQUEST_WITHDRAWN":
            return "QLDA đã rút yêu cầu"
        case "HANDLED_EXTERNALLY_MARKED":
            return "Đánh dấu xử lý ngoài hệ thống"
        case "EVIDENCE_UPLOADED":
            return "Tải lên ảnh chứng từ nhận tiền"
        case "EVIDENCE_REVIEWED":
            return "Kế toán xác nhận đã đối chiếu chứng từ"
        case "EVIDENCE_RETAKE_REQUESTED":
            return "Kế toán yêu cầu gửi lại ảnh chứng từ"
        case "DISBURSEMENT_CONFIRMED":
            return "Xác nhận đã chi tiền"
        default:
            return eventType ?? ""
        }
    }

    public static func eventTypeIsSuccessTone(_ eventType: String?) -> Bool {
        switch eventType?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "DISBURSEMENT_CONFIRMED", "REQUEST_APPROVED", "EVIDENCE_REVIEWED":
            return true
        default:
            return false
        }
    }

    public static func actorRoleLabel(_ role: String?) -> String {
        switch role?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "PROJECT_MANAGER":
            return "Quản lý dự án (QLDA)"
        case "PROJECT_ACCOUNTANT":
            return "Kế toán dự án"
        default:
            return role ?? ""
        }
    }

    public static func resolveActorDisplayName(_ raw: String?, fallbackLabel: String = "Chưa cập nhật tên") -> String {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty || WorkerItem.isUuidLike(trimmed) {
            return fallbackLabel
        }
        return trimmed
    }

    public static func resolveActorDisplayName(
        displayName: String?,
        username: String? = nil,
        fallback: String = "Chưa cập nhật tên"
    ) -> String {
        let safeDisplay = displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !safeDisplay.isEmpty && !WorkerItem.isUuidLike(safeDisplay) {
            return safeDisplay
        }
        let safeUser = username?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !safeUser.isEmpty && !WorkerItem.isUuidLike(safeUser) {
            return safeUser
        }
        return fallback
    }

    public static func formatWorkerRecruiterLabel(
        recruiterDisplayName: String?,
        recruiterCode: String? = nil,
        providerType: String? = nil,
        fallbackLabel: String = "Chưa cập nhật"
    ) -> String {
        let safeName = (recruiterDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
            ($0.isEmpty || WorkerItem.isUuidLike($0)) ? nil : $0
        }
        let safeCode = (recruiterCode?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
            ($0.isEmpty || WorkerItem.isUuidLike($0)) ? nil : $0
        }
        let isVendor = providerType?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "vendor"
        guard var base = safeName ?? safeCode else {
            return isVendor ? "Vendor (Chưa cập nhật tên)" : fallbackLabel
        }
        if let safeName, let safeCode,
           safeName.caseInsensitiveCompare(safeCode) != .orderedSame,
           !safeName.localizedCaseInsensitiveContains(safeCode) {
            base = "\(safeName) (\(safeCode))"
        }
        if isVendor && !base.localizedCaseInsensitiveContains("vendor") {
            return "\(base) · Vendor"
        }
        return base
    }

    public static func formatWorkDateVi(_ rawDate: String?) -> String {
        let trimmed = rawDate?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return "—" }
        let ui = DirectEntryContract.isoDateToUiDate(trimmed)
        return ui.isEmpty ? trimmed : ui
    }

    public static func formatDateTimeVi(_ isoTimestamp: String?) -> String {
        let trimmed = isoTimestamp?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return "—" }
        if let epochMs = AttendanceTimeAnchorManager.parseIso8601ToEpochMs(trimmed) {
            let date = Date(timeIntervalSince1970: Double(epochMs) / 1000.0)
            let df = DateFormatter()
            df.locale = Locale(identifier: "vi_VN")
            df.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh") ?? .current
            df.dateFormat = "dd/MM/yyyy HH:mm"
            return df.string(from: date)
        }
        return trimmed
    }

    public static func formatFileSizeBytes(_ sizeBytes: Int64?) -> String {
        guard let sizeBytes, sizeBytes > 0 else { return "0 B" }
        if sizeBytes < 1024 { return "\(sizeBytes) B" }
        if sizeBytes < 1024 * 1024 { return String(format: "%.1f KB", Double(sizeBytes) / 1024.0) }
        return String(format: "%.2f MB", Double(sizeBytes) / (1024.0 * 1024.0))
    }

    public static func sha256Hex(_ data: Data) -> String {
        let digest = SHA256.hash(data: data)
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    public static func evaluateRequestAttention(_ item: SalaryAdvanceRequestSummary) -> SalaryAdvanceRequestAttentionView {
        let state = item.requestState.uppercased()
        let evState = item.evidenceReviewState.uppercased()
        let isCash = item.paymentMethod.uppercased() != "BANK_TRANSFER"
        let needsPmInfoResponse = state == "NEEDS_INFO"
        let needsPmEvidenceUpload = isCash && state == "APPROVED" && (evState == "NOT_UPLOADED" || evState == "RETAKE_REQUIRED")
        let needsPmAttention = needsPmInfoResponse || needsPmEvidenceUpload
        let pmAttentionReason: String? = {
            if needsPmInfoResponse {
                return "Cần bổ sung thông tin theo yêu cầu của Kế toán"
            }
            if state == "APPROVED" && isCash && evState == "RETAKE_REQUIRED" {
                return "Cần chụp/tải lại ảnh NLĐ nhận tiền mặt"
            }
            if state == "APPROVED" && isCash && evState == "NOT_UPLOADED" {
                return "Đã duyệt — chờ QLDA tải ảnh NLĐ nhận tiền mặt"
            }
            return nil
        }()
        return SalaryAdvanceRequestAttentionView(
            needsPmInfoResponse: needsPmInfoResponse,
            needsPmEvidenceUpload: needsPmEvidenceUpload,
            needsPmAttention: needsPmAttention,
            pmAttentionReason: pmAttentionReason
        )
    }

    public static func normalizeVietnameseForSearch(_ raw: String?) -> String {
        let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !text.isEmpty else { return "" }
        return text
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "vi_VN"))
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "d")
            .lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    public static func matchesVietnameseSearch(_ haystack: String?, query: String?) -> Bool {
        let normalizedQuery = normalizeVietnameseForSearch(query)
        if normalizedQuery.isEmpty { return true }
        let normalizedHaystack = normalizeVietnameseForSearch(haystack)
        guard !normalizedHaystack.isEmpty else { return false }
        return normalizedHaystack.contains(normalizedQuery)
    }

    public static func matchesWorkerSearchQuery(
        worker: SalaryAdvanceWorkerOption,
        query: String?,
        eligibilityFilter: String = "ALL"
    ) -> Bool {
        let cleanFilter = eligibilityFilter.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if cleanFilter == "ELIGIBLE" || cleanFilter == "INELIGIBLE" {
            let isEligible = describeWorkerEligibility(worker).isEligible
            if cleanFilter == "ELIGIBLE" && !isEligible { return false }
            if cleanFilter == "INELIGIBLE" && isEligible { return false }
        }
        let normalizedQuery = normalizeVietnameseForSearch(query)
        if normalizedQuery.isEmpty { return true }
        let tokens = normalizedQuery.split(separator: " ").map(String.init).filter { !$0.isEmpty }
        if tokens.isEmpty { return true }
        let searchable = [
            normalizeVietnameseForSearch(worker.displayName),
            normalizeVietnameseForSearch(worker.employeeCode),
            normalizeVietnameseForSearch(worker.workerCode),
            normalizeVietnameseForSearch(worker.recruiterDisplayName),
            normalizeVietnameseForSearch(worker.borrowedHolderFullName),
            normalizeVietnameseForSearch(worker.borrowedHolderCccdMasked)
        ].joined(separator: " ")
        let borrowedMaskedDigits = (worker.borrowedHolderCccdMasked ?? "").filter { $0.isASCII && $0.isNumber }
        return tokens.allSatisfy { token in
            if searchable.contains(token) {
                return true
            }
            // Server matches `borrowed_holder_cccd_normalized` and returns only masked suffix (e.g. `***8901`).
            // Keep server-matched borrowed-CCCD workers when user searches a 4-to-12-digit numeric token.
            let cleanedDigits = token
                .replacingOccurrences(of: "-", with: "")
                .replacingOccurrences(of: ".", with: "")
            if cleanedDigits.count >= 4 && cleanedDigits.count <= 12 &&
                cleanedDigits.unicodeScalars.allSatisfy({ $0.value >= 0x30 && $0.value <= 0x39 }) &&
                borrowedMaskedDigits.count >= 4 &&
                borrowedMaskedDigits.hasSuffix(String(cleanedDigits.suffix(4))) {
                return true
            }
            return false
        }
    }

    public static func buildWorkerPortraitPreviewPath(requestId: String, expectedDocumentId: String? = nil) -> String {
        let encodedReq = requestId.trimmingCharacters(in: .whitespacesAndNewlines).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? requestId
        if let docId = expectedDocumentId?.trimmingCharacters(in: .whitespacesAndNewlines), !docId.isEmpty {
            let encodedDoc = docId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? docId
            return "/api/salary-advance/requests/\(encodedReq)/worker-portrait?expected_document_id=\(encodedDoc)"
        }
        return "/api/salary-advance/requests/\(encodedReq)/worker-portrait"
    }

    public static func buildWorkerBankQrPreviewPath(requestId: String, documentId: String? = nil) -> String {
        let encodedReq = requestId.trimmingCharacters(in: .whitespacesAndNewlines).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? requestId
        if let docId = documentId?.trimmingCharacters(in: .whitespacesAndNewlines), !docId.isEmpty {
            let encodedDoc = docId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? docId
            return "/api/salary-advance/requests/\(encodedReq)/bank-qr?doc=\(encodedDoc)"
        }
        return "/api/salary-advance/requests/\(encodedReq)/bank-qr"
    }

    public static func buildListRequestsQueryItems(
        queue: String = "PM",
        projectFilter: String = "ALL",
        requestStateFilter: String = "ALL",
        evidenceStateFilter: String = "ALL",
        createdByUserId: String? = nil,
        search: String = "",
        cursor: String? = nil,
        pageSize: Int = 20,
        includeBadge: Bool = true
    ) -> [URLQueryItem] {
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "queue", value: queue.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()),
            URLQueryItem(name: "page_size", value: String(min(100, max(1, pageSize)))),
            URLQueryItem(name: "include_badge", value: includeBadge ? "1" : "0")
        ]
        let cleanProject = projectFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanProject.isEmpty && cleanProject.uppercased() != "ALL" {
            queryItems.append(URLQueryItem(name: "project_id", value: cleanProject))
        }
        let cleanRequestState = requestStateFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanRequestState.isEmpty && cleanRequestState.uppercased() != "ALL" {
            queryItems.append(URLQueryItem(name: "request_state", value: cleanRequestState))
        }
        let cleanEvidenceState = evidenceStateFilter.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanEvidenceState.isEmpty && cleanEvidenceState.uppercased() != "ALL" {
            queryItems.append(URLQueryItem(name: "evidence_review_state", value: cleanEvidenceState))
        }
        if let rawCreator = createdByUserId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawCreator.isEmpty,
           rawCreator.uppercased() != "ALL" {
            queryItems.append(URLQueryItem(name: "created_by_user_id", value: rawCreator))
        }
        let cleanSearch = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanSearch.isEmpty {
            queryItems.append(URLQueryItem(name: "search", value: cleanSearch))
        }
        if let cleanCursor = cursor?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanCursor.isEmpty {
            queryItems.append(URLQueryItem(name: "cursor", value: cleanCursor))
        }
        return queryItems
    }

    public static func buildEvidencePhotoPreviewPath(requestId: String, evidenceVersion: Int) -> String {
        let encodedReq = requestId.trimmingCharacters(in: .whitespacesAndNewlines).addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? requestId
        return "/api/salary-advance/requests/\(encodedReq)/evidence/\(evidenceVersion)/preview"
    }

    public static func buildEvidencePhotoPreviewPath(requestId: String, version: Int) -> String {
        buildEvidencePhotoPreviewPath(requestId: requestId, evidenceVersion: version)
    }

    public static func isConflictError(statusCode: Int?, errorCode: String?) -> Bool {
        if statusCode == 409 { return true }
        let clean = errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
        return [
            "SALARY_ADVANCE_VERSION_CONFLICT",
            "SALARY_ADVANCE_STATE_CONFLICT",
            "SALARY_ADVANCE_EVIDENCE_VERSION_CONFLICT",
            "SALARY_ADVANCE_WORKER_PORTRAIT_VERSION_CONFLICT",
            "SALARY_ADVANCE_IDEMPOTENCY_CONFLICT"
        ].contains(clean)
    }

    public static func formatWorkerRecruiterLabel(_ worker: SalaryAdvanceWorkerOption) -> String {
        formatWorkerRecruiterLabel(
            recruiterDisplayName: worker.recruiterDisplayName,
            recruiterCode: nil,
            providerType: worker.providerType,
            fallbackLabel: worker.providerType.lowercased() == "vendor" ? "Vendor" : "HRP"
        )
    }

    public static func normalizePositiveVndInput(_ raw: String) -> String? {
        let digitsOnly = raw.filter { $0.isNumber || !$0.isWhitespace && $0 != "." && $0 != "," }
        let trimmed = digitsOnly.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.allSatisfy(\.isNumber) else {
            return nil
        }
        let strippedLeadingZeros = String(trimmed.drop(while: { $0 == "0" }))
        guard !strippedLeadingZeros.isEmpty, strippedLeadingZeros.count <= 15 else {
            return nil
        }
        return strippedLeadingZeros
    }

    public static func formatVndAmount(_ rawDigits: String) -> String {
        let digits = rawDigits.trimmingCharacters(in: .whitespacesAndNewlines).filter(\.isNumber)
        let clean = String(digits.drop(while: { $0 == "0" }))
        if clean.isEmpty {
            return "0 đ"
        }
        var reversedChars: [Character] = []
        for (idx, ch) in clean.reversed().enumerated() {
            if idx > 0 && idx % 3 == 0 {
                reversedChars.append(".")
            }
            reversedChars.append(ch)
        }
        return "\(String(reversedChars.reversed())) đ"
    }

    public static func validateMissingWorkerMessage(workerSearchText: String) -> String {
        workerSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Vui lòng chọn người lao động."
            : "Vui lòng chọn một người lao động đủ điều kiện từ danh sách gợi ý bên dưới."
    }

    public static func buildCreateRequestPayload(
        projectId: String,
        workerEntryId: String,
        requestedAmountRaw: String,
        paymentMethod: String,
        initialContent: String,
        idempotencyKey: String
    ) throws -> [String: Any] {
        let cleanProject = projectId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanProject.isEmpty else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Vui lòng chọn dự án quản lý."])
        }
        let cleanWorker = workerEntryId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanWorker.isEmpty else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Vui lòng chọn người lao động cần ứng lương."])
        }
        guard let normalizedAmount = normalizePositiveVndInput(requestedAmountRaw) else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Số tiền ứng phải là số nguyên dương VND hợp lệ (lớn hơn 0)."])
        }
        let cleanMethod = paymentMethod.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard paymentMethods.contains(cleanMethod) else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Phương thức nhận tiền không hợp lệ (chỉ hỗ trợ Tiền mặt hoặc Chuyển khoản)."])
        }
        let cleanContent = initialContent.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanContent.count <= 2000 else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Nội dung đề nghị ứng lương tối đa 2.000 ký tự."])
        }
        let cleanIdem = idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanIdem.count >= 8 else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Mã chống gửi trùng (idempotency_key) không hợp lệ."])
        }

        return [
            "project_id": cleanProject,
            "worker_entry_id": cleanWorker,
            "requested_amount_vnd": normalizedAmount,
            "payment_method": cleanMethod,
            "initial_content": cleanContent,
            "idempotency_key": cleanIdem
        ]
    }

    public static func buildPostMessagePayload(
        expectedVersion: Int,
        messageText: String,
        idempotencyKey: String
    ) throws -> [String: Any] {
        let cleanText = messageText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanText.isEmpty else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Vui lòng nhập nội dung tin nhắn trao đổi."])
        }
        guard cleanText.count <= 2000 else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Nội dung tin nhắn tối đa 2.000 ký tự."])
        }
        let cleanIdem = idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanIdem.count >= 8 else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Mã chống gửi trùng không hợp lệ."])
        }
        return [
            "expected_version": max(1, expectedVersion),
            "message_text": cleanText,
            "idempotency_key": cleanIdem
        ]
    }

    public static func buildTransitionActionPayload(
        action: String,
        expectedVersion: Int,
        messageText: String?,
        idempotencyKey: String
    ) throws -> [String: Any] {
        let cleanAction = action.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard !cleanAction.isEmpty else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Thao tác xử lý không hợp lệ."])
        }
        let cleanMsg = messageText?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if cleanAction == "PROVIDE_INFO" || cleanAction == "REQUEST_INFO" {
            if cleanMsg.count > 2000 {
                throw NSError(
                    domain: "SalaryAdvance",
                    code: 400,
                    userInfo: [NSLocalizedDescriptionKey: "Nội dung ghi chú không được vượt quá 2.000 ký tự."]
                )
            }
        } else if cleanMsg.count > 1000 {
            throw NSError(
                domain: "SalaryAdvance",
                code: 400,
                userInfo: [
                    NSLocalizedDescriptionKey: BackendHttpClient.codeMessagesVi["SALARY_ADVANCE_REASON_TOO_LONG"]
                        ?? "Lý do không được vượt quá 1.000 ký tự."
                ]
            )
        }
        let cleanIdem = idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanIdem.count >= 8 else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Mã chống gửi trùng không hợp lệ."])
        }
        return [
            "action": cleanAction,
            "expected_version": max(1, expectedVersion),
            "message_text": cleanMsg.isEmpty ? NSNull() : cleanMsg,
            "idempotency_key": cleanIdem
        ]
    }

    public static func buildReserveEvidenceUploadPayload(
        expectedVersion: Int,
        mimeType: String,
        sizeBytes: Int64,
        sha256: String,
        captionNote: String?,
        idempotencyKey: String
    ) throws -> [String: Any] {
        let cleanMime = mimeType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard ["image/jpeg", "image/png"].contains(cleanMime) else {
            throw NSError(domain: "SalaryAdvance", code: 422, userInfo: [NSLocalizedDescriptionKey: "Ảnh chứng từ chỉ hỗ trợ định dạng JPG hoặc PNG."])
        }
        guard sizeBytes > 0 && sizeBytes <= Int64(evidenceMaxBytes) else {
            throw NSError(domain: "SalaryAdvance", code: 422, userInfo: [NSLocalizedDescriptionKey: "Dung lượng ảnh chứng từ vượt quá giới hạn 10 MB."])
        }
        let cleanSha = sha256.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanCaption = captionNote?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanIdem = idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanIdem.count >= 8 else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Mã chống gửi trùng không hợp lệ."])
        }
        return [
            "expected_version": max(1, expectedVersion),
            "mime_type": cleanMime,
            "size_bytes": sizeBytes,
            "checksum_sha256": cleanSha,
            "caption_note": cleanCaption.isEmpty ? NSNull() : cleanCaption,
            "idempotency_key": cleanIdem
        ]
    }

    public static func buildFinalizeEvidenceUploadPayload(
        expectedVersion: Int,
        idempotencyKey: String
    ) throws -> [String: Any] {
        let cleanIdem = idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanIdem.count >= 8 else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Mã chống gửi trùng không hợp lệ."])
        }
        return [
            "expected_version": max(1, expectedVersion),
            "idempotency_key": cleanIdem
        ]
    }

    /// Builds strict 8-key request body for `POST /api/salary-advance/requests/{requestId}/evidence/review`.
    /// - `evidence_kind`: strictly `"CASH_HANDOVER_PHOTO"` or `"BANK_TRANSFER_RECEIPT"` (never `"CASH_RECEIPT"`).
    /// - When `evidence_kind == "BANK_TRANSFER_RECEIPT"`, BOTH portrait lock keys MUST be `NSNull()` (`null`).
    public static func buildReviewEvidencePayload(
        expectedVersion: Int,
        evidenceVersion: Int,
        decision: String,
        evidenceKind: String?,
        expectedWorkerPortraitDocumentId: String?,
        expectedWorkerPortraitVersion: Int?,
        note: String?,
        idempotencyKey: String
    ) throws -> [String: Any] {
        let cleanDecision = decision.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard cleanDecision == "REVIEWED" || cleanDecision == "RETAKE_REQUIRED" else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Quyết định đối chiếu chứng từ không hợp lệ."])
        }
        guard evidenceVersion >= 1 else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Phiên bản ảnh chứng từ không hợp lệ."])
        }

        let rawKind = (evidenceKind ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let resolvedEvidenceKind: String = (rawKind == "BANK_TRANSFER_RECEIPT")
            ? "BANK_TRANSFER_RECEIPT"
            : "CASH_HANDOVER_PHOTO"

        let cleanNote = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if cleanNote.count > 1000 {
            throw NSError(
                domain: "SalaryAdvance",
                code: 400,
                userInfo: [
                    NSLocalizedDescriptionKey: BackendHttpClient.codeMessagesVi["SALARY_ADVANCE_REASON_TOO_LONG"]
                        ?? "Ghi chú đối chiếu chứng từ không được vượt quá 1.000 ký tự."
                ]
            )
        }

        let cleanIdem = idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleanIdem.count >= 8 else {
            throw NSError(domain: "SalaryAdvance", code: 400, userInfo: [NSLocalizedDescriptionKey: "Mã chống gửi trùng không hợp lệ."])
        }

        let portraitDocField: Any
        let portraitVerField: Any
        if resolvedEvidenceKind == "BANK_TRANSFER_RECEIPT" {
            portraitDocField = NSNull()
            portraitVerField = NSNull()
        } else {
            let cleanDocId = (expectedWorkerPortraitDocumentId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanVer = expectedWorkerPortraitVersion ?? 0
            if cleanDecision == "REVIEWED" && (cleanDocId.isEmpty || cleanVer < 1) {
                let msg = describeSalaryAdvanceError(
                    code: "SALARY_ADVANCE_WORKER_PORTRAIT_MISSING",
                    httpStatus: 422,
                    fallback: nil
                )
                throw NSError(domain: "SalaryAdvance", code: 422, userInfo: [NSLocalizedDescriptionKey: msg])
            }
            if !cleanDocId.isEmpty && cleanVer >= 1 {
                portraitDocField = cleanDocId
                portraitVerField = cleanVer
            } else {
                portraitDocField = NSNull()
                portraitVerField = NSNull()
            }
        }

        return [
            "expected_version": max(1, expectedVersion),
            "evidence_version": evidenceVersion,
            "decision": cleanDecision,
            "evidence_kind": resolvedEvidenceKind,
            "expected_worker_portrait_document_id": portraitDocField,
            "expected_worker_portrait_version": portraitVerField,
            "note": cleanNote.isEmpty ? NSNull() : cleanNote,
            "idempotency_key": cleanIdem
        ]
    }

    public static func describeSalaryAdvanceError(code: String?, httpStatus: Int, fallback: String?) -> String {
        switch code?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "SALARY_ADVANCE_PROJECT_MANAGER_REQUIRED":
            return "Chỉ Quản lý dự án (QLDA) đang phụ trách dự án này mới được tạo yêu cầu ứng lương."
        case "SALARY_ADVANCE_PROJECT_INACTIVE":
            return "Dự án đã chọn không còn hoạt động."
        case "SALARY_ADVANCE_ACCOUNTANT_REQUIRED":
            return "Dự án hiện chưa có Kế toán phụ trách đang hoạt động nên không thể tạo yêu cầu ứng lương."
        case "SALARY_ADVANCE_WORKER_NOT_FOUND":
            return "Không tìm thấy người lao động thuộc dự án đã chọn."
        case "SALARY_ADVANCE_WORKER_INELIGIBLE":
            return "Người lao động chưa đủ điều kiện ứng lương (phải đang làm việc, do HRP tuyển, có ảnh chân dung, không trùng CCCD và không đang làm ở nhiều dự án)."
        case "SALARY_ADVANCE_WORKER_DUPLICATE_CCCD":
            return "Hồ sơ NLĐ đang thuộc nhóm trùng CCCD chưa chuẩn hóa nên chưa được phép ứng lương."
        case "SALARY_ADVANCE_WORKER_MULTI_PROJECT_ON":
            return "NLĐ đang ở trạng thái Đang làm tại nhiều hơn 1 dự án nên chưa được phép ứng lương."
        case "SALARY_ADVANCE_BANK_TRANSFER_INELIGIBLE":
            return "Không đủ điều kiện chọn Chuyển khoản: NLĐ phải có tài khoản ngân hàng chính chủ (trùng họ tên NLĐ)."
        case "SALARY_ADVANCE_IDEMPOTENCY_CONFLICT", "SALARY_ADVANCE_VERSION_CONFLICT":
            return "Yêu cầu vừa thay đổi hoặc bị trùng phiên gửi trước đó. Đã làm mới mã phiên, vui lòng bấm gửi lại."
        case "SALARY_ADVANCE_HISTORY_FILTER_INVALID":
            return "Bộ lọc kỳ lịch sử ứng lương không hợp lệ. Vui lòng kiểm tra lại tháng hoặc khoảng ngày."
        case "SALARY_ADVANCE_STATE_CONFLICT":
            return BackendHttpClient.codeMessagesVi["SALARY_ADVANCE_STATE_CONFLICT"]
                ?? "Trạng thái đơn tạm ứng đã thay đổi trước đó. Vui lòng tải lại để cập nhật."
        case "SALARY_ADVANCE_WORKER_PORTRAIT_MISSING":
            return BackendHttpClient.codeMessagesVi["SALARY_ADVANCE_WORKER_PORTRAIT_MISSING"]
                ?? "Hồ sơ NLĐ hiện chưa có ảnh chân dung để đối chiếu chứng từ tiền mặt. Vui lòng cập nhật ảnh chân dung NLĐ trước khi xác nhận đã đối chiếu."
        case "SALARY_ADVANCE_PORTRAIT_LOCK_INVALID":
            return BackendHttpClient.codeMessagesVi["SALARY_ADVANCE_PORTRAIT_LOCK_INVALID"]
                ?? "Thông tin đối chiếu ảnh chân dung NLĐ không hợp lệ với loại chứng từ đã tải lên."
        case "SALARY_ADVANCE_MESSAGE_REQUIRED":
            return BackendHttpClient.codeMessagesVi["SALARY_ADVANCE_MESSAGE_REQUIRED"]
                ?? "Nội dung tin nhắn không hợp lệ (1–2.000 ký tự)."
        case "SALARY_ADVANCE_REASON_REQUIRED":
            return BackendHttpClient.codeMessagesVi["SALARY_ADVANCE_REASON_REQUIRED"]
                ?? "Lý do không hợp lệ (tối đa 1.000 ký tự)."
        case "SALARY_ADVANCE_NOTE_INVALID":
            return BackendHttpClient.codeMessagesVi["SALARY_ADVANCE_NOTE_INVALID"]
                ?? "Ghi chú hoặc lý do không hợp lệ (tối đa 1.000–2.000 ký tự)."
        case "SALARY_ADVANCE_CONTENT_INVALID":
            return BackendHttpClient.codeMessagesVi["SALARY_ADVANCE_CONTENT_INVALID"]
                ?? "Nội dung đề nghị ứng lương không hợp lệ (tối đa 2.000 ký tự)."
        case "SALARY_ADVANCE_REASON_TOO_LONG":
            return BackendHttpClient.codeMessagesVi["SALARY_ADVANCE_REASON_TOO_LONG"]
                ?? "Lý do không được vượt quá 1.000 ký tự."
        case "SALARY_ADVANCE_UNAVAILABLE":
            return "Hệ thống tạm thời chưa xử lý được yêu cầu. Vui lòng thử lại."
        default:
            if let upper = code?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
               let mapped = BackendHttpClient.codeMessagesVi[upper] {
                return mapped
            }
            if httpStatus == 409 {
                return "Yêu cầu bị xung đột phiên gửi. Đã làm mới mã phiên, vui lòng thử lại."
            }
            if httpStatus >= 500 {
                return "Hệ thống tạm thời chưa xử lý được yêu cầu. Vui lòng thử lại."
            }
            return fallback ?? "Không thể thực hiện thao tác ứng lương."
        }
    }

    // MARK: - JSON Parsers

    public static func parseContextResponse(_ root: [String: Any]) -> SalaryAdvanceActorContext {
        let data = (root["data"] as? [String: Any]) ?? root
        func parseProjectList(_ rawArray: [[String: Any]]) -> [SalaryAdvanceManagedProjectOption] {
            rawArray.compactMap { item -> SalaryAdvanceManagedProjectOption? in
                let pId = item.optString("project_id")
                guard !pId.isEmpty else { return nil }
                return SalaryAdvanceManagedProjectOption(
                    projectId: pId,
                    displayName: item.optString("display_name", defaultValue: pId),
                    active: item.optBool("active", defaultValue: true),
                    hasActiveAccountant: item.optBool("has_active_accountant", defaultValue: true),
                    accountantUserId: item.optNullableString("accountant_user_id"),
                    accountantDisplayName: item.optNullableString("accountant_display_name")
                )
            }
        }
        let projects = data.optObjectArray("managed_projects").compactMap { item -> SalaryAdvanceManagedProjectOption? in
            let pId = item.optString("project_id")
            guard !pId.isEmpty else { return nil }
            return SalaryAdvanceManagedProjectOption(
                projectId: pId,
                displayName: item.optString("display_name", defaultValue: pId),
                active: item.optBool("active", defaultValue: true),
                hasActiveAccountant: item.optBool("has_active_accountant", defaultValue: false),
                accountantUserId: item.optNullableString("accountant_user_id"),
                accountantDisplayName: item.optNullableString("accountant_display_name")
            )
        }
        let rawAccountantArr = data.optObjectArray("accountant_projects")
        let accountantProjects = parseProjectList(
            rawAccountantArr.isEmpty ? data.optObjectArray("assigned_accountant_projects") : rawAccountantArr
        )
        let supervisoryProjects = parseProjectList(data.optObjectArray("supervisory_projects"))
        let requestCreators = data.optObjectArray("request_creators").compactMap { item -> SalaryAdvanceRequestCreatorOption? in
            let uid = item.optString("user_id", "app_user_id")
            guard !uid.isEmpty else { return nil }
            return SalaryAdvanceRequestCreatorOption(
                userId: uid,
                displayName: item.optString("display_name", defaultValue: uid)
            )
        }
        return SalaryAdvanceActorContext(
            appUserId: data.optString("app_user_id"),
            displayName: data.optString("display_name"),
            authorizationDate: data.optString("authorization_date"),
            isFullAdmin: data.optBool("is_full_admin"),
            isBod: data.optBool("is_bod"),
            isProjectManager: data.optBool("is_project_manager"),
            isProjectAccountant: data.optBool("is_project_accountant") || !accountantProjects.isEmpty,
            isDisbursingAccountant: data.optBool("is_disbursing_accountant"),
            isSupervisoryViewer: data.optBool("is_supervisory_viewer") || !supervisoryProjects.isEmpty,
            managedProjects: projects,
            accountantProjects: accountantProjects,
            supervisoryProjects: supervisoryProjects,
            requestCreators: requestCreators
        )
    }

    public static func parseProjectWorkersPage(_ root: [String: Any]) -> SalaryAdvanceProjectWorkersPage {
        let data = (root["data"] as? [String: Any]) ?? root
        let workers = data.optObjectArray("workers").compactMap { w -> SalaryAdvanceWorkerOption? in
            let entryId = w.optString("worker_entry_id")
            guard !entryId.isEmpty else { return nil }
            let isBorrowedId = w.optBool("is_borrowed_id", defaultValue: false)
            let borrowedHolderFullName = w.optNullableString("borrowed_holder_full_name")
            let borrowedHolderCccdMasked = w.optNullableString("borrowed_holder_cccd_masked")
            let bankAccount: SalaryAdvanceWorkerBankAccountSummary? = {
                guard let bankObj = w["bank_account"] as? [String: Any] else { return nil }
                return SalaryAdvanceWorkerBankAccountSummary(
                    hasBankAccount: bankObj.optBool("has_bank_account"),
                    bankId: bankObj.optNullableString("bank_id"),
                    institutionName: bankObj.optNullableString("institution_name"),
                    accountNumber: bankObj.optNullableString("account_number"),
                    accountHolderName: bankObj.optNullableString("account_holder_name"),
                    isSelfOwned: bankObj.optBool("is_self_owned", defaultValue: !isBorrowedId),
                    isQrOnly: bankObj.optBool("is_qr_only", defaultValue: false)
                )
            }()
            let summary30d: SalaryAdvanceWorkerRollingAdvanceSummary? = {
                guard let sumObj = w["advance_30d_summary"] as? [String: Any] else { return nil }
                return parseRolling30dSummary(sumObj)
            }()
            let eligObj = w["eligibility"] as? [String: Any]
            let workerCode = w.optNullableString("worker_code") ?? eligObj?.optNullableString("worker_code")
            let offLeaveDate = w.optNullableString("off_leave_date") ?? eligObj?.optNullableString("off_leave_date")
            let offDaysSinceLeave = w.optNullableInt("off_days_since_leave") ?? eligObj?.optNullableInt("off_days_since_leave")
            let isRecentOffEligible = w.optBool(
                "is_recent_off_eligible",
                defaultValue: eligObj?.optBool("is_recent_off_eligible", defaultValue: false) ?? false
            )
            return SalaryAdvanceWorkerOption(
                workerEntryId: entryId,
                employeeCode: w.optString("employee_code"),
                workerCode: workerCode,
                displayName: w.optString("display_name", defaultValue: "(Chưa có họ tên)"),
                employmentStatus: w.optString("employment_status", defaultValue: "ON"),
                firstWorkDate: w.optString("first_work_date"),
                providerType: w.optString("provider_type", defaultValue: "hrp"),
                recruiterDisplayName: w.optNullableString("recruiter_display_name"),
                hasPortrait: w.optBool("has_portrait", defaultValue: false),
                isEligible: w.optBool("is_eligible", defaultValue: eligObj?.optBool("is_eligible", defaultValue: false) ?? false),
                ineligibleReasons: w.optStringArray("ineligible_reasons").isEmpty
                    ? (eligObj?.optStringArray("ineligible_reasons") ?? [])
                    : w.optStringArray("ineligible_reasons"),
                bankTransferEligible: w.optBool("bank_transfer_eligible", defaultValue: false),
                bankIneligibleReason: w.optNullableString("bank_ineligible_reason"),
                bankAccount: bankAccount,
                advance30dSummary: summary30d,
                isBorrowedId: isBorrowedId,
                borrowedHolderFullName: borrowedHolderFullName,
                borrowedHolderCccdMasked: borrowedHolderCccdMasked,
                offLeaveDate: offLeaveDate,
                offDaysSinceLeave: offDaysSinceLeave,
                isRecentOffEligible: isRecentOffEligible
            )
        }
        return SalaryAdvanceProjectWorkersPage(
            projectId: data.optString("project_id"),
            nextCursor: data.optNullableString("next_cursor"),
            hasMore: data.optBool("has_more"),
            workers: workers
        )
    }

    public static func parseWorkerHistoryResponse(_ root: [String: Any]) -> SalaryAdvanceWorkerHistoryResponse {
        let data = (root["data"] as? [String: Any]) ?? root
        let items = data.optObjectArray("items").compactMap { item -> SalaryAdvanceWorkerHistoryItem? in
            let reqId = item.optString("request_id")
            guard !reqId.isEmpty else { return nil }
            let curEvVer = item.optInt("current_evidence_version", defaultValue: 0)
            return SalaryAdvanceWorkerHistoryItem(
                requestId: reqId,
                requestState: item.optString("request_state", defaultValue: "OPEN"),
                evidenceReviewState: item.optString("evidence_review_state", defaultValue: "NOT_UPLOADED"),
                projectId: item.optString("project_id"),
                projectDisplayName: item.optString("project_display_name"),
                workerEntryId: item.optString("worker_entry_id"),
                workerEmployeeCode: item.optString("worker_employee_code"),
                workerDisplayName: item.optString("worker_display_name"),
                requestedAmountVnd: item.optString("requested_amount_vnd", defaultValue: "0"),
                paymentMethod: item.optString("payment_method", defaultValue: "CASH"),
                initialContent: item.optNullableString("initial_content"),
                createdByDisplayName: item.optNullableString("created_by_display_name"),
                effectiveDate: item.optString("effective_date"),
                effectiveAt: item.optString("effective_at"),
                createdAt: item.optString("created_at"),
                currentEvidenceVersion: curEvVer >= 1 ? curEvVer : nil,
                evidenceKind: item.optNullableString("evidence_kind")
            )
        }
        let rawHistoryRule = data.optString("qualifying_rule", defaultValue: qualifyingRuleApproved)
        return SalaryAdvanceWorkerHistoryResponse(
            workerEntryId: data.optString("worker_entry_id"),
            workerEmployeeCode: data.optString("worker_employee_code"),
            workerDisplayName: data.optString("worker_display_name"),
            periodMode: data.optString("period_mode", defaultValue: "THIS_MONTH"),
            month: data.optNullableString("month"),
            fromDate: data.optNullableString("from_date"),
            toDate: data.optNullableString("to_date"),
            qualifyingRule: rawHistoryRule == qualifyingRuleApprovedAndEvidenceReviewed
                ? qualifyingRuleApprovedAndEvidenceReviewed
                : qualifyingRuleApproved,
            totalCount: max(0, data.optInt("total_count", defaultValue: items.count)),
            totalAmountVnd: data.optString("total_amount_vnd", defaultValue: "0"),
            nextCursor: data.optNullableString("next_cursor"),
            hasMore: data.optBool("has_more"),
            items: items
        )
    }

    public static func parseAllowedActions(_ obj: [String: Any]?) -> SalaryAdvanceAllowedActions {
        guard let obj = obj else { return SalaryAdvanceAllowedActions() }
        return SalaryAdvanceAllowedActions(
            canPostMessage: obj.optBool("can_post_message"),
            canProvideInfo: obj.optBool("can_provide_info"),
            canWithdraw: obj.optBool("can_withdraw"),
            canUploadEvidence: obj.optBool("can_upload_evidence", "can_upload_cash_evidence"),
            canRequestInfo: obj.optBool("can_request_info"),
            canApprove: obj.optBool("can_approve"),
            canReject: obj.optBool("can_reject"),
            canMarkHandledExternally: obj.optBool("can_mark_handled_externally"),
            canReviewEvidence: obj.optBool("can_review_evidence", "can_confirm_cash_evidence"),
            canConfirmDisbursed: obj.optBool("can_confirm_disbursed")
        )
    }

    public static func parseRolling30dSummary(_ obj: [String: Any]?) -> SalaryAdvanceWorkerRollingAdvanceSummary? {
        guard let obj = obj else { return nil }
        let windowDays = obj.optInt("window_days", defaultValue: 30)
        let fromDate = obj.optString("window_from_date")
        let toDate = obj.optString("window_to_date")
        let rawRule = obj.optString("qualifying_rule", defaultValue: qualifyingRuleApproved)
        let rule = rawRule == qualifyingRuleApprovedAndEvidenceReviewed
            ? qualifyingRuleApprovedAndEvidenceReviewed
            : qualifyingRuleApproved
        let totalCount = max(0, obj.optInt("total_count", "count_30d", defaultValue: 0))
        let totalAmount = obj.optString("total_amount_vnd", "total_amount_vnd_30d", defaultValue: "0")
        return SalaryAdvanceWorkerRollingAdvanceSummary(
            windowDays: windowDays > 0 ? windowDays : 30,
            windowFromDate: fromDate,
            windowToDate: toDate,
            qualifyingRule: rule,
            totalCount: totalCount,
            totalAmountVnd: totalAmount.isEmpty ? "0" : totalAmount
        )
    }

    private static func parseWorkerPortraitMetaObject(_ raw: [String: Any]?) -> SalaryAdvanceWorkerPortraitMeta? {
        guard let raw else { return nil }
        let p = (raw["current_portrait"] as? [String: Any])
            ?? (raw["worker_portrait"] as? [String: Any])
            ?? raw
        let docId = p.optString("document_id", "worker_portrait_document_id")
        guard !docId.isEmpty else { return nil }
        return SalaryAdvanceWorkerPortraitMeta(
            documentId: docId,
            version: max(1, p.optInt("version", "worker_portrait_version", defaultValue: 1)),
            mimeType: p.optString("mime_type", defaultValue: "image/jpeg"),
            sizeBytes: p.optInt64("size_bytes") ?? 0,
            checksumSha256: p.optString("checksum_sha256")
        )
    }

    public static func parseRequestSummary(
        _ obj: [String: Any],
        fallback30d: SalaryAdvanceWorkerRollingAdvanceSummary? = nil,
        fallbackPortrait: SalaryAdvanceWorkerPortraitMeta? = nil
    ) -> SalaryAdvanceRequestSummary {
        let portraitMeta: SalaryAdvanceWorkerPortraitMeta? = parseWorkerPortraitMetaObject(obj["worker_portrait"] as? [String: Any])
            ?? parseWorkerPortraitMetaObject(obj["worker_portrait_comparison"] as? [String: Any])
            ?? fallbackPortrait

        let bankQrMeta: SalaryAdvanceWorkerBankQrMeta? = {
            guard let q = obj["worker_bank_qr"] as? [String: Any] else { return nil }
            let docId = q.optString("document_id")
            guard !docId.isEmpty else { return nil }
            return SalaryAdvanceWorkerBankQrMeta(
                documentId: docId,
                version: max(1, q.optInt("version", defaultValue: 1)),
                mimeType: q.optString("mime_type", defaultValue: "image/jpeg"),
                sizeBytes: q.optInt64("size_bytes") ?? 0
            )
        }()

        let currentEvidence: SalaryAdvanceCurrentEvidenceMeta? = {
            guard let ev = obj["current_evidence"] as? [String: Any] else { return nil }
            let ver = ev.optInt("evidence_version", "version", defaultValue: 0)
            guard ver > 0 else { return nil }
            let revVer = ev.optInt("reviewed_worker_portrait_version", defaultValue: 0)
            return SalaryAdvanceCurrentEvidenceMeta(
                evidenceVersion: ver,
                evidenceKind: ev.optString("evidence_kind", defaultValue: "CASH_HANDOVER_PHOTO"),
                mimeType: ev.optString("mime_type", defaultValue: "image/jpeg"),
                sizeBytes: ev.optInt64("size_bytes") ?? 0,
                checksumSha256: ev.optString("checksum_sha256"),
                uploadedByUserId: ev.optString("uploaded_by_user_id"),
                uploadedByDisplayName: ev.optString("uploaded_by_display_name"),
                uploadedAt: ev.optString("uploaded_at"),
                reviewedByUserId: ev.optNullableString("reviewed_by_user_id"),
                reviewedByDisplayName: ev.optNullableString("reviewed_by_display_name"),
                reviewedAt: ev.optNullableString("reviewed_at"),
                reviewNote: ev.optNullableString("review_note"),
                reviewedWorkerPortraitDocumentId: ev.optNullableString("reviewed_worker_portrait_document_id"),
                reviewedWorkerPortraitVersion: revVer > 0 ? revVer : nil
            )
        }()

        let paySnap: SalaryAdvancePaymentDestinationSnapshot? = {
            guard let s = obj["payment_destination_snapshot"] as? [String: Any] else { return nil }
            let inst = s.optString("institution_name", "bank_short_name")
            let acct = s.optString("account_number", "bank_account_number")
            let holder = s.optString("account_holder_name", "bank_account_holder_name")
            if inst.isEmpty && acct.isEmpty && holder.isEmpty { return nil }
            let masked = s.optString("account_number_masked")
            return SalaryAdvancePaymentDestinationSnapshot(
                bankId: s.optNullableString("bank_id", "bank_code"),
                institutionName: inst,
                accountNumber: acct,
                accountNumberMasked: masked.isEmpty ? acct : masked,
                accountHolderName: holder
            )
        }()

        let currentProjectAccountant: SalaryAdvanceProjectAccountantActor? = {
            if let a = obj["current_project_accountant"] as? [String: Any] {
                let userId = a.optString("app_user_id", "user_id")
                let name = a.optString("display_name")
                if !userId.isEmpty || !name.isEmpty {
                    return SalaryAdvanceProjectAccountantActor(appUserId: userId, displayName: name)
                }
            }
            if let firstAcc = obj.optObjectArray("project_accountants").first {
                let userId = firstAcc.optString("app_user_id", "user_id")
                let name = firstAcc.optString("display_name")
                if !userId.isEmpty || !name.isEmpty {
                    return SalaryAdvanceProjectAccountantActor(appUserId: userId, displayName: name)
                }
            }
            return nil
        }()

        let summary30d = parseRolling30dSummary(obj["worker_advance_30d_summary"] as? [String: Any])
            ?? fallback30d
            ?? SalaryAdvanceWorkerRollingAdvanceSummary()

        let parsedActions = parseAllowedActions(obj["allowed_actions"] as? [String: Any])
        let canConfirmDisbursed = obj.optBool("can_confirm_disbursed", defaultValue: parsedActions.canConfirmDisbursed)

        let disbursementBatch: SalaryAdvanceDisbursementBatchBadge? = {
            guard let b = obj["disbursement_batch"] as? [String: Any] else { return nil }
            let batchId = b.optString("batch_id")
            guard !batchId.isEmpty else { return nil }
            let parsedBills: [SalaryAdvanceDisbursementBatchBill] = b.optObjectArray("bills").compactMap { billObj in
                let billId = billObj.optString("bill_id")
                guard !billId.isEmpty else { return nil }
                return SalaryAdvanceDisbursementBatchBill(
                    billId: billId,
                    billMimeType: billObj.optString("bill_mime_type", defaultValue: "image/jpeg"),
                    billSizeBytes: billObj.optInt64("bill_size_bytes") ?? 0,
                    uploadedAt: billObj.optString("uploaded_at"),
                    uploadedByUserId: billObj.optString("uploaded_by_user_id"),
                    uploadedByDisplayName: billObj.optString("uploaded_by_display_name")
                )
            }
            let rawHasBill = b.optBool("has_bill", defaultValue: !parsedBills.isEmpty)
            let rawBillCount = b.optNullableInt("bill_count")
            return SalaryAdvanceDisbursementBatchBadge(
                batchId: batchId,
                batchCode: b.optString("batch_code", defaultValue: batchId),
                recipientUserId: b.optString("recipient_user_id"),
                recipientDisplayName: b.optString("recipient_display_name"),
                totalAmountVnd: b.optString("total_amount_vnd", defaultValue: "0"),
                requestCount: max(0, b.optInt("request_count", defaultValue: 0)),
                hasBill: rawHasBill,
                billCount: rawBillCount,
                bills: parsedBills,
                note: b.optNullableString("note"),
                disbursedByUserId: b.optString("disbursed_by_user_id"),
                disbursedByDisplayName: b.optString("disbursed_by_display_name"),
                disbursedAt: b.optString("disbursed_at")
            )
        }()

        return SalaryAdvanceRequestSummary(
            requestId: obj.optString("request_id"),
            projectId: obj.optString("project_id"),
            projectDisplayName: obj.optString("project_display_name"),
            workerEntryId: obj.optString("worker_entry_id"),
            workerEmployeeCode: obj.optString("worker_employee_code"),
            workerCode: obj.optNullableString("worker_code", "worker_profile_code"),
            workerDisplayName: obj.optString("worker_display_name"),
            workerFirstWorkDate: obj.optNullableString("worker_first_work_date", "worker_start_date"),
            workerRecruiterDisplayName: obj.optNullableString("worker_recruiter_display_name"),
            workerRecruiterCode: obj.optNullableString("worker_recruiter_code", "worker_recruiter_username"),
            workerProviderType: obj.optNullableString("worker_provider_type"),
            workerPortrait: portraitMeta,
            workerBankQr: bankQrMeta,
            requestedAmountVnd: obj.optString("requested_amount_vnd", defaultValue: "0"),
            paymentMethod: obj.optString("payment_method", defaultValue: "CASH"),
            paymentDestinationSnapshot: paySnap,
            initialContent: obj.optString("initial_content"),
            requestState: obj.optString("request_state", defaultValue: "OPEN"),
            evidenceReviewState: obj.optString("evidence_review_state", defaultValue: "NOT_UPLOADED"),
            version: max(1, obj.optInt("version", defaultValue: 1)),
            createdByUserId: obj.optString("created_by_user_id"),
            createdByDisplayName: obj.optString("created_by_display_name"),
            decidedByUserId: obj.optNullableString("decided_by_user_id"),
            decidedByDisplayName: obj.optNullableString("decided_by_display_name"),
            decidedAt: obj.optNullableString("decided_at"),
            decisionNote: obj.optNullableString("decision_note"),
            handledExternallyByUserId: obj.optNullableString("handled_externally_by_user_id"),
            handledExternallyByDisplayName: obj.optNullableString("handled_externally_by_display_name"),
            handledExternallyAt: obj.optNullableString("handled_externally_at"),
            handledExternallyNote: obj.optNullableString("handled_externally_note"),
            withdrawnByUserId: obj.optNullableString("withdrawn_by_user_id"),
            withdrawnByDisplayName: obj.optNullableString("withdrawn_by_display_name"),
            withdrawnAt: obj.optNullableString("withdrawn_at"),
            withdrawnNote: obj.optNullableString("withdrawn_note"),
            currentEvidence: currentEvidence,
            currentProjectAccountant: currentProjectAccountant,
            workerAdvance30dSummary: summary30d,
            allowedActions: parsedActions,
            lastActivityAt: obj.optString("last_activity_at"),
            createdAt: obj.optString("created_at"),
            updatedAt: obj.optString("updated_at"),
            isBorrowedId: obj.optBool("is_borrowed_id", defaultValue: false),
            borrowedHolderFullName: obj.optNullableString("borrowed_holder_full_name"),
            borrowedHolderCccdMasked: obj.optNullableString("borrowed_holder_cccd_masked"),
            canConfirmDisbursed: canConfirmDisbursed,
            disbursedByUserId: obj.optNullableString("disbursed_by_user_id"),
            disbursedByDisplayName: obj.optNullableString("disbursed_by_display_name"),
            disbursedAt: obj.optNullableString("disbursed_at"),
            disbursedNote: obj.optNullableString("disbursed_note"),
            disbursementBatch: disbursementBatch
        )
    }

    public static func parseRequestListResponse(_ root: [String: Any]) -> SalaryAdvanceRequestListResponse {
        let data = (root["data"] as? [String: Any]) ?? root
        let rawList = data.optObjectArray("requests", "items")
        let requests = rawList.compactMap { item -> SalaryAdvanceRequestSummary? in
            let parsed = parseRequestSummary(item)
            return (parsed.requestId.isEmpty || parsed.projectId.isEmpty || parsed.workerEntryId.isEmpty) ? nil : parsed
        }
        var badgeCount: Int? = nil
        if data["badge_count"] != nil && !(data["badge_count"] is NSNull) {
            badgeCount = max(0, data.optInt("badge_count", defaultValue: 0))
        } else if let badgeObj = data["badge"] as? [String: Any],
                  badgeObj["pm_badge_count"] != nil && !(badgeObj["pm_badge_count"] is NSNull) {
            badgeCount = max(0, badgeObj.optInt("pm_badge_count", defaultValue: 0))
        }
        return SalaryAdvanceRequestListResponse(
            requests: requests,
            hasMore: data.optBool("has_more"),
            nextCursor: data.optNullableString("next_cursor"),
            badgeCount: badgeCount,
            badgeCountCapped: data.optBool("badge_count_capped")
        )
    }

    public static func parseRequestDetail(_ root: [String: Any]) -> SalaryAdvanceRequestDetail {
        let data = (root["data"] as? [String: Any]) ?? root
        let reqObj = (data["request"] as? [String: Any]) ?? data
        let rootSummary30d = parseRolling30dSummary(data["worker_advance_30d_summary"] as? [String: Any])
        let rootPortrait = parseWorkerPortraitMetaObject(data["worker_portrait_comparison"] as? [String: Any])
            ?? parseWorkerPortraitMetaObject(data["worker_portrait"] as? [String: Any])
        let summary = parseRequestSummary(reqObj, fallback30d: rootSummary30d, fallbackPortrait: rootPortrait)

        let events = data.optObjectArray("events").enumerated().compactMap { idx, ev -> SalaryAdvanceEventItem? in
            let eid = ev.optString("event_id")
            guard !eid.isEmpty else { return nil }
            let evVer = ev.optInt("evidence_version", defaultValue: 0)
            let revVer = ev.optInt("reviewed_worker_portrait_version", defaultValue: 0)
            let evSize = ev.optInt64("evidence_size_bytes") ?? 0
            return SalaryAdvanceEventItem(
                eventId: eid,
                eventSeq: max(1, ev.optInt("event_seq", defaultValue: idx + 1)),
                eventType: ev.optString("event_type"),
                actorUserId: ev.optString("actor_user_id"),
                actorDisplayName: ev.optString("actor_display_name"),
                actorRole: ev.optString("actor_role", "actor_role_context"),
                fromRequestState: ev.optNullableString("from_request_state"),
                toRequestState: ev.optString("to_request_state"),
                fromEvidenceReviewState: ev.optNullableString("from_evidence_review_state"),
                toEvidenceReviewState: ev.optString("to_evidence_review_state"),
                messageText: ev.optNullableString("message_text"),
                evidenceVersion: evVer > 0 ? evVer : nil,
                evidenceKind: ev.optNullableString("evidence_kind"),
                evidenceMimeType: ev.optNullableString("evidence_mime_type"),
                evidenceSizeBytes: evSize > 0 ? evSize : nil,
                evidenceChecksumSha256: ev.optNullableString("evidence_checksum_sha256"),
                reviewedWorkerPortraitDocumentId: ev.optNullableString("reviewed_worker_portrait_document_id"),
                reviewedWorkerPortraitVersion: revVer > 0 ? revVer : nil,
                createdAt: ev.optString("created_at")
            )
        }.sorted { $0.eventSeq < $1.eventSeq }
        let evidenceVersions = data.optObjectArray("evidence_versions").compactMap { ev -> SalaryAdvanceEvidenceVersionItem? in
            let ver = ev.optInt("evidence_version", "version", defaultValue: 0)
            guard ver > 0 else { return nil }
            return SalaryAdvanceEvidenceVersionItem(
                evidenceVersion: ver,
                evidenceKind: ev.optString("evidence_kind", defaultValue: "CASH_HANDOVER_PHOTO"),
                eventId: ev.optString("event_id", "evidence_id", defaultValue: "ev-\(ver)"),
                mimeType: ev.optString("mime_type", defaultValue: "image/jpeg"),
                sizeBytes: ev.optInt64("size_bytes") ?? 0,
                checksumSha256: ev.optString("checksum_sha256", "sha256"),
                captionNote: ev.optNullableString("caption_note"),
                uploadedByUserId: ev.optString("uploaded_by_user_id"),
                uploadedByDisplayName: ev.optString("uploaded_by_display_name"),
                uploadedAt: ev.optString("uploaded_at")
            )
        }.sorted { $0.evidenceVersion > $1.evidenceVersion }

        return SalaryAdvanceRequestDetail(
            request: summary,
            events: events,
            evidenceVersions: evidenceVersions,
            workerAdvance30dSummary: rootSummary30d ?? summary.workerAdvance30dSummary,
            replayed: data.optBool("replayed")
        )
    }
}

// MARK: - Salary Advance Service (`SalaryAdvanceService`)

public final class SalaryAdvanceService {
    public static let shared = SalaryAdvanceService()

    private let httpClient: BackendHttpClient

    public init(httpClient: BackendHttpClient = .shared) {
        self.httpClient = httpClient
    }

    public func fetchContext() async -> MiniBiApiResult<SalaryAdvanceActorContext> {
        let response = await httpClient.request(
            method: "GET",
            path: "/api/salary-advance/context"
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: SalaryAdvanceContract.describeSalaryAdvanceError(
                    code: response.errorCode,
                    httpStatus: response.statusCode,
                    fallback: response.errorMessage
                ),
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(SalaryAdvanceContract.parseContextResponse(root), statusCode: response.statusCode)
    }

    public func listProjectWorkers(
        projectId: String,
        search: String = "",
        cursor: String? = nil,
        pageSize: Int = 30
    ) async -> MiniBiApiResult<SalaryAdvanceProjectWorkersPage> {
        let cleanProject = projectId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanProject.isEmpty else {
            return .failure(message: "Vui lòng chọn dự án quản lý.")
        }
        let encodedProject = cleanProject.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanProject
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "page_size", value: String(min(100, max(1, pageSize))))
        ]
        let cleanSearch = search.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanSearch.isEmpty {
            queryItems.append(URLQueryItem(name: "search", value: cleanSearch))
        }
        if let cleanCursor = cursor?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanCursor.isEmpty {
            queryItems.append(URLQueryItem(name: "cursor", value: cleanCursor))
        }

        let response = await httpClient.request(
            method: "GET",
            path: "/api/salary-advance/projects/\(encodedProject)/workers",
            queryItems: queryItems
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: SalaryAdvanceContract.describeSalaryAdvanceError(
                    code: response.errorCode,
                    httpStatus: response.statusCode,
                    fallback: response.errorMessage
                ),
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(SalaryAdvanceContract.parseProjectWorkersPage(root), statusCode: response.statusCode)
    }

    public func createRequest(
        projectId: String,
        workerEntryId: String,
        requestedAmountRaw: String,
        paymentMethod: String,
        initialContent: String,
        idempotencyKey: String
    ) async -> MiniBiApiResult<String> {
        let payload: [String: Any]
        do {
            payload = try SalaryAdvanceContract.buildCreateRequestPayload(
                projectId: projectId,
                workerEntryId: workerEntryId,
                requestedAmountRaw: requestedAmountRaw,
                paymentMethod: paymentMethod,
                initialContent: initialContent,
                idempotencyKey: idempotencyKey
            )
        } catch {
            return .failure(message: error.localizedDescription)
        }

        let cleanIdem = idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let response = await httpClient.request(
            method: "POST",
            path: "/api/salary-advance/requests",
            jsonBody: payload,
            additionalHeaders: ["Idempotency-Key": cleanIdem]
        )
        guard response.isSuccess else {
            return .failure(
                message: SalaryAdvanceContract.describeSalaryAdvanceError(
                    code: response.errorCode,
                    httpStatus: response.statusCode,
                    fallback: response.errorMessage
                ),
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        let data = (response.jsonObject?["data"] as? [String: Any]) ?? response.jsonObject ?? [:]
        let reqObj = (data["request"] as? [String: Any]) ?? data
        let reqId = reqObj.optString("request_id", defaultValue: "created")
        return .success(reqId, statusCode: response.statusCode)
    }

    public func listRequests(
        queue: String = "PM",
        projectFilter: String = "ALL",
        requestStateFilter: String = "ALL",
        evidenceStateFilter: String = "ALL",
        createdByUserId: String? = nil,
        search: String = "",
        cursor: String? = nil,
        pageSize: Int = 20,
        includeBadge: Bool = true
    ) async -> MiniBiApiResult<SalaryAdvanceRequestListResponse> {
        let queryItems = SalaryAdvanceContract.buildListRequestsQueryItems(
            queue: queue,
            projectFilter: projectFilter,
            requestStateFilter: requestStateFilter,
            evidenceStateFilter: evidenceStateFilter,
            createdByUserId: createdByUserId,
            search: search,
            cursor: cursor,
            pageSize: pageSize,
            includeBadge: includeBadge
        )

        let response = await httpClient.request(
            method: "GET",
            path: "/api/salary-advance/requests",
            queryItems: queryItems
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: SalaryAdvanceContract.describeSalaryAdvanceError(
                    code: response.errorCode,
                    httpStatus: response.statusCode,
                    fallback: response.errorMessage
                ),
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(SalaryAdvanceContract.parseRequestListResponse(root), statusCode: response.statusCode)
    }

    public func getRequestDetail(requestId: String) async -> MiniBiApiResult<SalaryAdvanceRequestDetail> {
        let cleanId = requestId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else {
            return .failure(message: "Không xác định được mã yêu cầu ứng lương.")
        }
        let encodedId = cleanId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanId
        let response = await httpClient.request(
            method: "GET",
            path: "/api/salary-advance/requests/\(encodedId)"
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: SalaryAdvanceContract.describeSalaryAdvanceError(
                    code: response.errorCode,
                    httpStatus: response.statusCode,
                    fallback: response.errorMessage
                ),
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(SalaryAdvanceContract.parseRequestDetail(root), statusCode: response.statusCode)
    }

    public func postMessage(
        requestId: String,
        expectedVersion: Int,
        messageText: String,
        idempotencyKey: String
    ) async -> MiniBiApiResult<SalaryAdvanceRequestDetail> {
        let cleanId = requestId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else {
            return .failure(message: "Không xác định được mã yêu cầu ứng lương.")
        }
        let payload: [String: Any]
        do {
            payload = try SalaryAdvanceContract.buildPostMessagePayload(
                expectedVersion: expectedVersion,
                messageText: messageText,
                idempotencyKey: idempotencyKey
            )
        } catch {
            return .failure(message: error.localizedDescription)
        }

        let encodedId = cleanId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanId
        let cleanIdem = idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let response = await httpClient.request(
            method: "POST",
            path: "/api/salary-advance/requests/\(encodedId)/messages",
            jsonBody: payload,
            additionalHeaders: ["Idempotency-Key": cleanIdem]
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: SalaryAdvanceContract.describeSalaryAdvanceError(
                    code: response.errorCode,
                    httpStatus: response.statusCode,
                    fallback: response.errorMessage
                ),
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(SalaryAdvanceContract.parseRequestDetail(root), statusCode: response.statusCode)
    }

    public func submitTransitionAction(
        requestId: String,
        action: String,
        expectedVersion: Int,
        messageText: String?,
        idempotencyKey: String
    ) async -> MiniBiApiResult<SalaryAdvanceRequestDetail> {
        let cleanId = requestId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else {
            return .failure(message: "Không xác định được mã yêu cầu ứng lương.")
        }
        let payload: [String: Any]
        do {
            payload = try SalaryAdvanceContract.buildTransitionActionPayload(
                action: action,
                expectedVersion: expectedVersion,
                messageText: messageText,
                idempotencyKey: idempotencyKey
            )
        } catch {
            return .failure(message: error.localizedDescription)
        }

        let encodedId = cleanId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanId
        let cleanIdem = idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let response = await httpClient.request(
            method: "POST",
            path: "/api/salary-advance/requests/\(encodedId)/actions",
            jsonBody: payload,
            additionalHeaders: ["Idempotency-Key": cleanIdem]
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: SalaryAdvanceContract.describeSalaryAdvanceError(
                    code: response.errorCode,
                    httpStatus: response.statusCode,
                    fallback: response.errorMessage
                ),
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(SalaryAdvanceContract.parseRequestDetail(root), statusCode: response.statusCode)
    }

    public func uploadEvidenceBytes(
        requestId: String,
        expectedVersion: Int,
        imageData: Data,
        mimeType: String,
        captionNote: String?,
        reserveIdempotencyKey: String,
        finalizeIdempotencyKey: String
    ) async -> MiniBiApiResult<SalaryAdvanceRequestDetail> {
        let cleanId = requestId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else {
            return .failure(message: "Không xác định được mã yêu cầu ứng lương.")
        }
        let sha256HexStr = SalaryAdvanceContract.sha256Hex(imageData)
        let reservePayload: [String: Any]
        do {
            reservePayload = try SalaryAdvanceContract.buildReserveEvidenceUploadPayload(
                expectedVersion: expectedVersion,
                mimeType: mimeType,
                sizeBytes: Int64(imageData.count),
                sha256: sha256HexStr,
                captionNote: captionNote,
                idempotencyKey: reserveIdempotencyKey
            )
        } catch {
            return .failure(message: error.localizedDescription)
        }

        let encodedId = cleanId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanId
        let cleanReserveIdem = reserveIdempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let reserveResp = await httpClient.request(
            method: "POST",
            path: "/api/salary-advance/requests/\(encodedId)/evidence/reserve",
            jsonBody: reservePayload,
            additionalHeaders: ["Idempotency-Key": cleanReserveIdem]
        )
        guard reserveResp.isSuccess, let reserveRoot = reserveResp.jsonObject else {
            return .failure(
                message: SalaryAdvanceContract.describeSalaryAdvanceError(
                    code: reserveResp.errorCode,
                    httpStatus: reserveResp.statusCode,
                    fallback: reserveResp.errorMessage
                ),
                httpStatus: reserveResp.statusCode,
                errorCode: reserveResp.errorCode
            )
        }

        let reserveData = (reserveRoot["data"] as? [String: Any]) ?? reserveRoot
        let uploadObj = (reserveData["upload"] as? [String: Any]) ?? reserveData
        let uploadId = reserveData.optString("upload_id", "evidence_id").isEmpty
            ? uploadObj.optString("upload_id", "evidence_id")
            : reserveData.optString("upload_id", "evidence_id")
        let putUrl = uploadObj.optString("url", "put_url", "presigned_put_url")

        guard !uploadId.isEmpty && !putUrl.isEmpty else {
            return .failure(message: "Máy chủ không trả về liên kết tải ảnh chứng từ hợp lệ.")
        }

        var extraPutHeaders: [String: String] = [:]
        if let headersObj = (uploadObj["required_headers"] as? [String: Any]) ?? (uploadObj["headers"] as? [String: Any]) {
            for (k, v) in headersObj {
                if let strVal = v as? String, !strVal.isEmpty, k.lowercased() != "content-type" {
                    extraPutHeaders[k] = strVal
                }
            }
        }

        let putResp = await httpClient.putPresignedUrl(
            uploadUrl: putUrl,
            fileData: imageData,
            contentType: mimeType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            additionalHeaders: extraPutHeaders
        )
        guard putResp.isSuccess else {
            return .failure(
                message: putResp.errorMessage ?? "Không thể tải ảnh chứng từ lên kho lưu trữ (HTTP \(putResp.statusCode)).",
                httpStatus: putResp.statusCode
            )
        }

        let finalizePayload: [String: Any]
        do {
            finalizePayload = try SalaryAdvanceContract.buildFinalizeEvidenceUploadPayload(
                expectedVersion: expectedVersion,
                idempotencyKey: finalizeIdempotencyKey
            )
        } catch {
            return .failure(message: error.localizedDescription)
        }

        let encodedUploadId = uploadId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? uploadId
        let cleanFinalizeIdem = finalizeIdempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalizeResp = await httpClient.request(
            method: "POST",
            path: "/api/salary-advance/requests/\(encodedId)/evidence/\(encodedUploadId)/finalize",
            jsonBody: finalizePayload,
            additionalHeaders: ["Idempotency-Key": cleanFinalizeIdem]
        )
        guard finalizeResp.isSuccess, let finalizeRoot = finalizeResp.jsonObject else {
            return .failure(
                message: SalaryAdvanceContract.describeSalaryAdvanceError(
                    code: finalizeResp.errorCode,
                    httpStatus: finalizeResp.statusCode,
                    fallback: finalizeResp.errorMessage
                ),
                httpStatus: finalizeResp.statusCode,
                errorCode: finalizeResp.errorCode
            )
        }
        httpClient.invalidateBinaryCache()
        return .success(SalaryAdvanceContract.parseRequestDetail(finalizeRoot), statusCode: finalizeResp.statusCode)
    }

    /// `POST /api/salary-advance/requests/{requestId}/evidence/review`
    public func reviewEvidence(
        requestId: String,
        expectedVersion: Int,
        evidenceVersion: Int,
        decision: String,
        evidenceKind: String?,
        expectedWorkerPortraitDocumentId: String?,
        expectedWorkerPortraitVersion: Int?,
        note: String?,
        idempotencyKey: String
    ) async -> MiniBiApiResult<SalaryAdvanceRequestDetail> {
        let cleanId = requestId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else {
            return .failure(message: "Không xác định được mã yêu cầu ứng lương.")
        }
        let payload: [String: Any]
        do {
            payload = try SalaryAdvanceContract.buildReviewEvidencePayload(
                expectedVersion: expectedVersion,
                evidenceVersion: evidenceVersion,
                decision: decision,
                evidenceKind: evidenceKind,
                expectedWorkerPortraitDocumentId: expectedWorkerPortraitDocumentId,
                expectedWorkerPortraitVersion: expectedWorkerPortraitVersion,
                note: note,
                idempotencyKey: idempotencyKey
            )
        } catch {
            return .failure(message: error.localizedDescription)
        }

        let encodedId = cleanId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanId
        let cleanIdem = idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines)
        let response = await httpClient.request(
            method: "POST",
            path: "/api/salary-advance/requests/\(encodedId)/evidence/review",
            jsonBody: payload,
            additionalHeaders: ["Idempotency-Key": cleanIdem]
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: SalaryAdvanceContract.describeSalaryAdvanceError(
                    code: response.errorCode,
                    httpStatus: response.statusCode,
                    fallback: response.errorMessage
                ),
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(SalaryAdvanceContract.parseRequestDetail(root), statusCode: response.statusCode)
    }

    public func fetchWorkerHistoryForRequest(
        requestId: String,
        periodMode: String = "THIS_MONTH",
        month: String? = nil,
        fromDate: String? = nil,
        toDate: String? = nil,
        cursor: String? = nil,
        pageSize: Int = 20
    ) async -> MiniBiApiResult<SalaryAdvanceWorkerHistoryResponse> {
        let cleanId = requestId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanId.isEmpty else {
            return .failure(message: "Không xác định được mã yêu cầu ứng lương.")
        }
        let encodedId = cleanId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanId
        let cleanMode = periodMode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "period_mode", value: cleanMode),
            URLQueryItem(name: "page_size", value: String(min(100, max(1, pageSize))))
        ]
        if cleanMode == "MONTH", let m = month?.trimmingCharacters(in: .whitespacesAndNewlines), !m.isEmpty {
            queryItems.append(URLQueryItem(name: "month", value: m))
        }
        if cleanMode == "CUSTOM_RANGE" {
            let fIso = DirectEntryContract.uiDateToIsoDate(fromDate ?? "")
            let tIso = DirectEntryContract.uiDateToIsoDate(toDate ?? "")
            if !fIso.isEmpty { queryItems.append(URLQueryItem(name: "from_date", value: fIso)) }
            if !tIso.isEmpty { queryItems.append(URLQueryItem(name: "to_date", value: tIso)) }
        }
        if let cleanCursor = cursor?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanCursor.isEmpty {
            queryItems.append(URLQueryItem(name: "cursor", value: cleanCursor))
        }

        let response = await httpClient.request(
            method: "GET",
            path: "/api/salary-advance/requests/\(encodedId)/worker-history",
            queryItems: queryItems
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: SalaryAdvanceContract.describeSalaryAdvanceError(
                    code: response.errorCode,
                    httpStatus: response.statusCode,
                    fallback: response.errorMessage
                ),
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(SalaryAdvanceContract.parseWorkerHistoryResponse(root), statusCode: response.statusCode)
    }

    public func fetchWorkerHistoryForPm(
        projectId: String,
        workerEntryId: String,
        periodMode: String = "THIS_MONTH",
        month: String? = nil,
        fromDate: String? = nil,
        toDate: String? = nil,
        cursor: String? = nil,
        pageSize: Int = 20
    ) async -> MiniBiApiResult<SalaryAdvanceWorkerHistoryResponse> {
        let cleanProject = projectId.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanWorker = workerEntryId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanProject.isEmpty && !cleanWorker.isEmpty else {
            return .failure(message: "Không xác định được dự án hoặc người lao động.")
        }
        let encodedProject = cleanProject.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanProject
        let encodedWorker = cleanWorker.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? cleanWorker
        let cleanMode = periodMode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()

        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "period_mode", value: cleanMode),
            URLQueryItem(name: "page_size", value: String(min(100, max(1, pageSize))))
        ]
        if cleanMode == "MONTH", let m = month?.trimmingCharacters(in: .whitespacesAndNewlines), !m.isEmpty {
            queryItems.append(URLQueryItem(name: "month", value: m))
        }
        if cleanMode == "CUSTOM_RANGE" {
            let fIso = DirectEntryContract.uiDateToIsoDate(fromDate ?? "")
            let tIso = DirectEntryContract.uiDateToIsoDate(toDate ?? "")
            if !fIso.isEmpty { queryItems.append(URLQueryItem(name: "from_date", value: fIso)) }
            if !tIso.isEmpty { queryItems.append(URLQueryItem(name: "to_date", value: tIso)) }
        }
        if let cleanCursor = cursor?.trimmingCharacters(in: .whitespacesAndNewlines), !cleanCursor.isEmpty {
            queryItems.append(URLQueryItem(name: "cursor", value: cleanCursor))
        }

        let response = await httpClient.request(
            method: "GET",
            path: "/api/salary-advance/projects/\(encodedProject)/workers/\(encodedWorker)/worker-history",
            queryItems: queryItems
        )
        guard response.isSuccess, let root = response.jsonObject else {
            return .failure(
                message: SalaryAdvanceContract.describeSalaryAdvanceError(
                    code: response.errorCode,
                    httpStatus: response.statusCode,
                    fallback: response.errorMessage
                ),
                httpStatus: response.statusCode,
                errorCode: response.errorCode
            )
        }
        return .success(SalaryAdvanceContract.parseWorkerHistoryResponse(root), statusCode: response.statusCode)
    }
}
