import CoreFoundation
import Foundation

// MARK: - Partner Vendor Finance Contract, Enums & DTOs (BI PR #65)
// Strictly read-only vendor ledger & monthly statements.
// Security invariants:
// 1. NEVER convert `*_minor` decimal integer strings to Int64, Double, or Decimal.
// 2. NEVER send self-declared identity query params or headers (`vendor_id`, `app_user_id`, etc.).
// 3. NEVER persist financial responses in UserDefaults, Keychain, or file caches.
// 4. NEVER log (`print` / `NSLog`) financial payloads or balances.

// MARK: - Enums

public enum PartnerFinanceSubTab: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable {
    case overview = "overview"
    case transactions = "transactions"
    case monthly = "monthly"

    public var id: String { rawValue }

    public var titleVi: String {
        switch self {
        case .overview: return "Công nợ hiện tại"
        case .transactions: return "Lịch sử giao dịch"
        case .monthly: return "Báo cáo tháng"
        }
    }
}

public enum PartnerFinanceContractTypeFilter: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable {
    case all = "all"
    case seasonal = "SEASONAL"
    case official = "OFFICIAL"
    case unclassified = "UNCLASSIFIED"

    public var id: String { rawValue }

    public var titleVi: String {
        switch self {
        case .all: return "Tất cả"
        case .seasonal: return "Thời vụ"
        case .official: return "Chính thức"
        case .unclassified: return "Chưa phân loại"
        }
    }

    public static func parse(_ raw: String?) -> PartnerFinanceContractTypeFilter {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return .all
        }
        switch trimmed.uppercased() {
        case "SEASONAL": return .seasonal
        case "OFFICIAL": return .official
        case "UNCLASSIFIED": return .unclassified
        case "ALL": return .all
        default: return .all
        }
    }
}

public enum PartnerFinanceTransactionCategoryFilter: String, CaseIterable, Identifiable, Equatable, Hashable, Sendable {
    case all = "all"
    case opening = "OPENING"
    case obligation = "OBLIGATION"
    case payment = "PAYMENT"
    case advance = "ADVANCE"
    case offset = "OFFSET"
    case refund = "REFUND"
    case adjustment = "ADJUSTMENT"
    case reversal = "REVERSAL"

    public var id: String { rawValue }

    public var titleVi: String {
        switch self {
        case .all: return "Tất cả"
        case .opening: return "Đầu kỳ"
        case .obligation: return "Phát sinh nợ"
        case .payment: return "Thanh toán"
        case .advance: return "Tạm ứng"
        case .offset: return "Bù trừ ứng"
        case .refund: return "Hoàn ứng"
        case .adjustment: return "Điều chỉnh"
        case .reversal: return "Đảo bút toán"
        }
    }

    public static func parse(_ raw: String?) -> PartnerFinanceTransactionCategoryFilter {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return .all
        }
        switch trimmed.uppercased() {
        case "OPENING": return .opening
        case "OBLIGATION": return .obligation
        case "PAYMENT": return .payment
        case "ADVANCE": return .advance
        case "OFFSET": return .offset
        case "REFUND": return .refund
        case "ADJUSTMENT": return .adjustment
        case "REVERSAL": return .reversal
        case "ALL": return .all
        default: return .all
        }
    }
}

public enum PartnerFinanceBalanceDirection: String, CaseIterable, Equatable, Hashable, Sendable {
    case payable = "PAYABLE"
    case advance = "ADVANCE"
    case balanced = "BALANCED"

    public var titleVi: String {
        switch self {
        case .payable: return "HRP còn phải trả"
        case .advance: return "Đang dư ứng"
        case .balanced: return "Cân bằng"
        }
    }
}

public enum PartnerFinanceLedgerScope: String, CaseIterable, Equatable, Hashable, Sendable {
    case projectAccountant = "PROJECT_ACCOUNTANT"
    case legacyUnallocated = "LEGACY_UNALLOCATED"

    public var titleVi: String {
        switch self {
        case .projectAccountant: return "Sổ theo dự án"
        case .legacyUnallocated: return "Sổ chưa phân bổ (Legacy)"
        }
    }
}

public enum PartnerFinanceTransactionLedgerScope: String, CaseIterable, Equatable, Hashable, Sendable {
    case projectAccountant = "PROJECT_ACCOUNTANT"
    case legacyUnallocated = "LEGACY_UNALLOCATED"
    case sharedAdvance = "SHARED_ADVANCE"

    public var titleVi: String {
        switch self {
        case .projectAccountant: return "Sổ theo dự án"
        case .legacyUnallocated: return "Sổ chưa phân bổ (Legacy)"
        case .sharedAdvance: return "Quỹ ứng chung"
        }
    }
}

public enum PartnerFinanceTransactionSourceKind: String, CaseIterable, Equatable, Hashable, Sendable {
    case subLedger = "SUB_LEDGER"
    case sharedAdvance = "SHARED_ADVANCE"

    public var titleVi: String {
        switch self {
        case .subLedger: return "Sổ công nợ"
        case .sharedAdvance: return "Quỹ ứng chung"
        }
    }
}

public enum PartnerFinanceErrorKind: String, Equatable, Hashable, Sendable {
    case unauthorized
    case forbidden
    case notFound
    case unavailable
    case invalid
    case network
}

public enum PartnerFinanceParseError: Error, Equatable, Sendable {
    case notOk(code: String?, message: String?)
    case forbiddenPiiField
    case missingField(String)
    case invalidField(String)
}

// MARK: - DTOs

public struct PartnerFinanceVendorInfo: Equatable, Sendable {
    public let vendorId: String
    public let displayName: String

    public init(vendorId: String, displayName: String) {
        self.vendorId = vendorId
        self.displayName = displayName
    }
}

public struct PartnerFinanceAvailableProject: Identifiable, Equatable, Hashable, Sendable {
    public var id: String { projectId }
    public let projectId: String
    public let displayName: String
    public let active: Bool

    public init(projectId: String, displayName: String, active: Bool) {
        self.projectId = projectId
        self.displayName = displayName
        self.active = active
    }
}

public struct PartnerFinanceOverviewFilters: Equatable, Sendable {
    public let projectId: String?
    public let contractType: PartnerFinanceContractTypeFilter

    public init(projectId: String? = nil, contractType: PartnerFinanceContractTypeFilter = .all) {
        self.projectId = projectId
        self.contractType = contractType
    }
}

public struct PartnerFinanceSummary: Equatable, Sendable {
    public let payableMinor: String
    public let subLedgerAdvanceMinor: String
    public let sharedAdvanceBalanceMinor: String
    public let sharedAdvanceMovementCount: Int
    public let subLedgerCount: Int
    public let hasAnyLedger: Bool

    public init(
        payableMinor: String,
        subLedgerAdvanceMinor: String,
        sharedAdvanceBalanceMinor: String,
        sharedAdvanceMovementCount: Int,
        subLedgerCount: Int,
        hasAnyLedger: Bool
    ) {
        self.payableMinor = payableMinor
        self.subLedgerAdvanceMinor = subLedgerAdvanceMinor
        self.sharedAdvanceBalanceMinor = sharedAdvanceBalanceMinor
        self.sharedAdvanceMovementCount = sharedAdvanceMovementCount
        self.subLedgerCount = subLedgerCount
        self.hasAnyLedger = hasAnyLedger
    }
}

public struct PartnerFinanceSubLedger: Identifiable, Equatable, Sendable {
    public var id: String { bookKey }
    public let bookKey: String
    public let ledgerScope: PartnerFinanceLedgerScope
    public let projectId: String?
    public let projectDisplayName: String?
    public let projectActive: Bool
    public let contractType: String
    public let currentBalanceMinor: String
    public let balanceDirection: PartnerFinanceBalanceDirection
    public let payableMinor: String
    public let advanceMinor: String
    public let entryCount: Int
    public let hasOpeningEntry: Bool
    public let latestEffectiveDate: String?

    public init(
        bookKey: String,
        ledgerScope: PartnerFinanceLedgerScope,
        projectId: String?,
        projectDisplayName: String?,
        projectActive: Bool,
        contractType: String,
        currentBalanceMinor: String,
        balanceDirection: PartnerFinanceBalanceDirection,
        payableMinor: String,
        advanceMinor: String,
        entryCount: Int,
        hasOpeningEntry: Bool,
        latestEffectiveDate: String?
    ) {
        self.bookKey = bookKey
        self.ledgerScope = ledgerScope
        self.projectId = projectId
        self.projectDisplayName = projectDisplayName
        self.projectActive = projectActive
        self.contractType = contractType
        self.currentBalanceMinor = currentBalanceMinor
        self.balanceDirection = balanceDirection
        self.payableMinor = payableMinor
        self.advanceMinor = advanceMinor
        self.entryCount = entryCount
        self.hasOpeningEntry = hasOpeningEntry
        self.latestEffectiveDate = latestEffectiveDate
    }
}

public struct PartnerFinanceOverview: Equatable, Sendable {
    public let authorizationDate: String
    public let vendor: PartnerFinanceVendorInfo
    public let filters: PartnerFinanceOverviewFilters
    public let summary: PartnerFinanceSummary
    public let subLedgers: [PartnerFinanceSubLedger]
    public let availableProjects: [PartnerFinanceAvailableProject]

    public init(
        authorizationDate: String,
        vendor: PartnerFinanceVendorInfo,
        filters: PartnerFinanceOverviewFilters,
        summary: PartnerFinanceSummary,
        subLedgers: [PartnerFinanceSubLedger],
        availableProjects: [PartnerFinanceAvailableProject]
    ) {
        self.authorizationDate = authorizationDate
        self.vendor = vendor
        self.filters = filters
        self.summary = summary
        self.subLedgers = subLedgers
        self.availableProjects = availableProjects
    }
}

public struct PartnerFinanceTransactionsFilters: Equatable, Sendable {
    public let projectId: String?
    public let contractType: PartnerFinanceContractTypeFilter
    public let month: String?
    public let category: PartnerFinanceTransactionCategoryFilter

    public init(
        projectId: String? = nil,
        contractType: PartnerFinanceContractTypeFilter = .all,
        month: String? = nil,
        category: PartnerFinanceTransactionCategoryFilter = .all
    ) {
        self.projectId = projectId
        self.contractType = contractType
        self.month = month
        self.category = category
    }
}

public struct PartnerFinancePagination: Equatable, Sendable {
    public let page: Int
    public let pageSize: Int
    public let totalCount: Int
    public let totalPages: Int

    public var hasPrevious: Bool { page > 1 }
    public var hasNext: Bool { page < totalPages }

    public init(page: Int, pageSize: Int, totalCount: Int, totalPages: Int) {
        self.page = page
        self.pageSize = pageSize
        self.totalCount = totalCount
        self.totalPages = totalPages
    }
}

public struct PartnerFinanceTransactionItem: Identifiable, Equatable, Sendable {
    public var id: String { transactionId }
    public let transactionId: String
    public let sourceKind: PartnerFinanceTransactionSourceKind
    public let ledgerScope: PartnerFinanceTransactionLedgerScope
    public let effectiveDate: String
    public let documentNo: String
    public let projectId: String?
    public let projectDisplayName: String?
    public let contractType: String?
    public let transactionType: String
    public let transactionCategory: String
    public let amountMinor: String
    public let balanceDeltaMinor: String
    public let balanceAfterMinor: String
    public let isReversed: Bool
    public let reversedDocumentNo: String?
    public let createdAt: String

    public init(
        transactionId: String,
        sourceKind: PartnerFinanceTransactionSourceKind,
        ledgerScope: PartnerFinanceTransactionLedgerScope,
        effectiveDate: String,
        documentNo: String,
        projectId: String?,
        projectDisplayName: String?,
        contractType: String?,
        transactionType: String,
        transactionCategory: String,
        amountMinor: String,
        balanceDeltaMinor: String,
        balanceAfterMinor: String,
        isReversed: Bool,
        reversedDocumentNo: String?,
        createdAt: String
    ) {
        self.transactionId = transactionId
        self.sourceKind = sourceKind
        self.ledgerScope = ledgerScope
        self.effectiveDate = effectiveDate
        self.documentNo = documentNo
        self.projectId = projectId
        self.projectDisplayName = projectDisplayName
        self.contractType = contractType
        self.transactionType = transactionType
        self.transactionCategory = transactionCategory
        self.amountMinor = amountMinor
        self.balanceDeltaMinor = balanceDeltaMinor
        self.balanceAfterMinor = balanceAfterMinor
        self.isReversed = isReversed
        self.reversedDocumentNo = reversedDocumentNo
        self.createdAt = createdAt
    }
}

public struct PartnerFinanceTransactionsPage: Equatable, Sendable {
    public let filters: PartnerFinanceTransactionsFilters
    public let pagination: PartnerFinancePagination
    public let items: [PartnerFinanceTransactionItem]

    public init(
        filters: PartnerFinanceTransactionsFilters,
        pagination: PartnerFinancePagination,
        items: [PartnerFinanceTransactionItem]
    ) {
        self.filters = filters
        self.pagination = pagination
        self.items = items
    }
}

public struct PartnerFinanceMonthlyFilters: Equatable, Sendable {
    public let month: String
    public let projectId: String?
    public let contractType: PartnerFinanceContractTypeFilter

    public init(
        month: String,
        projectId: String? = nil,
        contractType: PartnerFinanceContractTypeFilter = .all
    ) {
        self.month = month
        self.projectId = projectId
        self.contractType = contractType
    }
}

public struct PartnerFinanceMonthlyTotals: Equatable, Sendable {
    public let subLedgerCount: Int
    public let balanceBeforeMonthPayableMinor: String
    public let balanceBeforeMonthAdvanceMinor: String
    public let openingPayableInMonthMinor: String
    public let openingAdvanceInMonthMinor: String
    public let openingPayableMinor: String
    public let openingAdvanceMinor: String
    public let obligationsInMonthMinor: String
    public let paidInMonthMinor: String
    public let advancedInMonthMinor: String
    public let advanceOffsetInMonthMinor: String
    public let paidAndAdvancedInMonthMinor: String
    public let closingPayableMinor: String
    public let closingAdvanceMinor: String

    public init(
        subLedgerCount: Int,
        balanceBeforeMonthPayableMinor: String,
        balanceBeforeMonthAdvanceMinor: String,
        openingPayableInMonthMinor: String,
        openingAdvanceInMonthMinor: String,
        openingPayableMinor: String,
        openingAdvanceMinor: String,
        obligationsInMonthMinor: String,
        paidInMonthMinor: String,
        advancedInMonthMinor: String,
        advanceOffsetInMonthMinor: String,
        paidAndAdvancedInMonthMinor: String,
        closingPayableMinor: String,
        closingAdvanceMinor: String
    ) {
        self.subLedgerCount = subLedgerCount
        self.balanceBeforeMonthPayableMinor = balanceBeforeMonthPayableMinor
        self.balanceBeforeMonthAdvanceMinor = balanceBeforeMonthAdvanceMinor
        self.openingPayableInMonthMinor = openingPayableInMonthMinor
        self.openingAdvanceInMonthMinor = openingAdvanceInMonthMinor
        self.openingPayableMinor = openingPayableMinor
        self.openingAdvanceMinor = openingAdvanceMinor
        self.obligationsInMonthMinor = obligationsInMonthMinor
        self.paidInMonthMinor = paidInMonthMinor
        self.advancedInMonthMinor = advancedInMonthMinor
        self.advanceOffsetInMonthMinor = advanceOffsetInMonthMinor
        self.paidAndAdvancedInMonthMinor = paidAndAdvancedInMonthMinor
        self.closingPayableMinor = closingPayableMinor
        self.closingAdvanceMinor = closingAdvanceMinor
    }
}

public struct PartnerFinanceMonthlyReportRow: Identifiable, Equatable, Sendable {
    public var id: String { bookKey }
    public let bookKey: String
    public let projectId: String
    public let projectDisplayName: String
    public let projectActive: Bool
    public let contractType: String
    public let balanceBeforeMonthMinor: String
    public let openingPayableInMonthMinor: String
    public let openingAdvanceInMonthMinor: String
    public let openingPayableMinor: String
    public let openingAdvanceMinor: String
    public let obligationsInMonthMinor: String
    public let paidInMonthMinor: String
    public let advancedInMonthMinor: String
    public let advanceOffsetInMonthMinor: String
    public let paidAndAdvancedInMonthMinor: String
    public let netChangeInMonthMinor: String
    public let closingBalanceMinor: String
    public let closingDirection: PartnerFinanceBalanceDirection
    public let closingPayableMinor: String
    public let closingAdvanceMinor: String
    public let currentBalanceMinor: String
    public let inMonthEntryCount: Int
    public let totalEntryCount: Int

    public init(
        bookKey: String,
        projectId: String,
        projectDisplayName: String,
        projectActive: Bool,
        contractType: String,
        balanceBeforeMonthMinor: String,
        openingPayableInMonthMinor: String,
        openingAdvanceInMonthMinor: String,
        openingPayableMinor: String,
        openingAdvanceMinor: String,
        obligationsInMonthMinor: String,
        paidInMonthMinor: String,
        advancedInMonthMinor: String,
        advanceOffsetInMonthMinor: String,
        paidAndAdvancedInMonthMinor: String,
        netChangeInMonthMinor: String,
        closingBalanceMinor: String,
        closingDirection: PartnerFinanceBalanceDirection,
        closingPayableMinor: String,
        closingAdvanceMinor: String,
        currentBalanceMinor: String,
        inMonthEntryCount: Int,
        totalEntryCount: Int
    ) {
        self.bookKey = bookKey
        self.projectId = projectId
        self.projectDisplayName = projectDisplayName
        self.projectActive = projectActive
        self.contractType = contractType
        self.balanceBeforeMonthMinor = balanceBeforeMonthMinor
        self.openingPayableInMonthMinor = openingPayableInMonthMinor
        self.openingAdvanceInMonthMinor = openingAdvanceInMonthMinor
        self.openingPayableMinor = openingPayableMinor
        self.openingAdvanceMinor = openingAdvanceMinor
        self.obligationsInMonthMinor = obligationsInMonthMinor
        self.paidInMonthMinor = paidInMonthMinor
        self.advancedInMonthMinor = advancedInMonthMinor
        self.advanceOffsetInMonthMinor = advanceOffsetInMonthMinor
        self.paidAndAdvancedInMonthMinor = paidAndAdvancedInMonthMinor
        self.netChangeInMonthMinor = netChangeInMonthMinor
        self.closingBalanceMinor = closingBalanceMinor
        self.closingDirection = closingDirection
        self.closingPayableMinor = closingPayableMinor
        self.closingAdvanceMinor = closingAdvanceMinor
        self.currentBalanceMinor = currentBalanceMinor
        self.inMonthEntryCount = inMonthEntryCount
        self.totalEntryCount = totalEntryCount
    }
}

public struct PartnerFinanceMonthlyLegacyRow: Identifiable, Equatable, Sendable {
    public let id: String
    public let balanceBeforeMonthMinor: String
    public let obligationsInMonthMinor: String
    public let paidAndAdvancedInMonthMinor: String
    public let closingBalanceMinor: String
    public let closingDirection: PartnerFinanceBalanceDirection
    public let inMonthEntryCount: Int

    public init(
        id: String,
        balanceBeforeMonthMinor: String,
        obligationsInMonthMinor: String,
        paidAndAdvancedInMonthMinor: String,
        closingBalanceMinor: String,
        closingDirection: PartnerFinanceBalanceDirection,
        inMonthEntryCount: Int
    ) {
        self.id = id
        self.balanceBeforeMonthMinor = balanceBeforeMonthMinor
        self.obligationsInMonthMinor = obligationsInMonthMinor
        self.paidAndAdvancedInMonthMinor = paidAndAdvancedInMonthMinor
        self.closingBalanceMinor = closingBalanceMinor
        self.closingDirection = closingDirection
        self.inMonthEntryCount = inMonthEntryCount
    }
}

public struct PartnerFinanceMonthlyReport: Equatable, Sendable {
    public let authorizationDate: String
    public let vendor: PartnerFinanceVendorInfo
    public let filters: PartnerFinanceMonthlyFilters
    public let totals: PartnerFinanceMonthlyTotals
    public let rows: [PartnerFinanceMonthlyReportRow]
    public let legacyRows: [PartnerFinanceMonthlyLegacyRow]

    public init(
        authorizationDate: String,
        vendor: PartnerFinanceVendorInfo,
        filters: PartnerFinanceMonthlyFilters,
        totals: PartnerFinanceMonthlyTotals,
        rows: [PartnerFinanceMonthlyReportRow],
        legacyRows: [PartnerFinanceMonthlyLegacyRow]
    ) {
        self.authorizationDate = authorizationDate
        self.vendor = vendor
        self.filters = filters
        self.totals = totals
        self.rows = rows
        self.legacyRows = legacyRows
    }
}

// MARK: - PartnerFinanceContract (Pure Formatters, Validators, Query Builders, Parsers & Error Classifier)

public enum PartnerFinanceContract {
    public static let overviewPath = "/api/partner/finance"
    public static let transactionsPath = "/api/partner/finance/transactions"
    public static let monthlyPath = "/api/partner/finance/monthly"
    public static let defaultPageSize = 25
    public static let maxPageSize = 100

    public static let forbiddenAuthorityQueryKeys: Set<String> = [
        "vendor_id",
        "vendorid",
        "app_user_id",
        "appuserid",
        "auth_subject",
        "authsubject",
        "partner_id",
        "partnerid",
        "collaborator_id",
        "collaboratorid",
        "accountant_user_id",
        "accountantuserid",
        "responsible_accountant_user_id",
        "user_id",
        "userid",
        "actor_id",
        "actorid",
        "x-vendor-id",
        "x_vendor_id",
        "x-partner-id",
        "x-app-user-id",
        "x-auth-subject"
    ]

    public static let forbiddenOutputPiiKeys: Set<String> = [
        "accountant_user_id",
        "responsible_accountant_user_id",
        "responsible_accountant_display_name",
        "accountant_display_name",
        "accountant_name",
        "accountant_email",
        "auth_subject",
        "app_user_id",
        "created_by_user_id",
        "created_by_email",
        "created_by_display_name",
        "updated_by_user_id",
        "updated_by_email",
        "updated_by_display_name",
        "reversed_by_user_id",
        "reversed_by_email",
        "internal_note",
        "internal_notes"
    ]

    // MARK: - Pure-String Money Validation & VND Formatting (Arbitrary Precision)

    /// Validates canonical signed integer string matching `^(?:0|-?[1-9][0-9]*)$`.
    /// Never parses into Int64/Double/Decimal so arbitrary-length values are preserved.
    public static func isValidSignedMoneyString(_ raw: String) -> Bool {
        guard !raw.isEmpty else { return false }
        if raw == "0" { return true }
        var index = raw.startIndex
        if raw[index] == "-" {
            index = raw.index(after: index)
            guard index < raw.endIndex else { return false }
        }
        let firstDigit = raw[index]
        guard firstDigit >= "1" && firstDigit <= "9" else { return false }
        index = raw.index(after: index)
        while index < raw.endIndex {
            let ch = raw[index]
            guard ch >= "0" && ch <= "9" else { return false }
            index = raw.index(after: index)
        }
        return true
    }

    /// Validates canonical non-negative integer string matching `^(?:0|[1-9][0-9]*)$`.
    public static func isValidNonNegativeMoneyString(_ raw: String) -> Bool {
        guard !raw.hasPrefix("-") else { return false }
        return isValidSignedMoneyString(raw)
    }

    /// Formats canonical VND minor-unit integer strings purely via String grouping (`.` separator + `" ₫"`).
    /// Supports arbitrarily large numbers exceeding `Int64.max`. Returns `"—"` if nil or malformed.
    public static func formatMinorVnd(_ raw: String?) -> String {
        guard let raw, isValidSignedMoneyString(raw) else {
            return "—"
        }
        let isNegative = raw.hasPrefix("-")
        let digits = isNegative ? raw.dropFirst() : raw[...]
        let count = digits.count
        var result = ""
        result.reserveCapacity(count + (count / 3) + (isNegative ? 3 : 2))
        if isNegative {
            result.append("-")
        }
        var remaining = count
        for ch in digits {
            result.append(ch)
            remaining -= 1
            if remaining > 0 && remaining % 3 == 0 {
                result.append(".")
            }
        }
        result.append(" ₫")
        return result
    }

    // MARK: - Year-Month Helpers (`Asia/Ho_Chi_Minh`)

    public static func currentHcmYearMonth(now: Date = Date()) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")
            ?? TimeZone(secondsFromGMT: 7 * 3600)
            ?? .current
        let comps = calendar.dateComponents([.year, .month], from: now)
        let year = min(max(comps.year ?? 2026, 1970), 2999)
        let month = min(max(comps.month ?? 1, 1), 12)
        return String(format: "%04d-%02d", year, month)
    }

    public static func parseYearMonthComponents(_ raw: String) -> (year: Int, month: Int)? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count == 7 else { return nil }
        let chars = Array(trimmed)
        guard chars[4] == "-" else { return nil }
        for idx in [0, 1, 2, 3, 5, 6] {
            guard chars[idx] >= "0" && chars[idx] <= "9" else { return nil }
        }
        guard let year = Int(String(chars[0...3])),
              let month = Int(String(chars[5...6])),
              (1970...2999).contains(year),
              (1...12).contains(month) else {
            return nil
        }
        return (year, month)
    }

    public static func isValidYearMonth(_ raw: String) -> Bool {
        parseYearMonthComponents(raw) != nil
    }

    public static func shiftYearMonth(_ ym: String, byMonths delta: Int) -> String {
        let base = parseYearMonthComponents(ym) ?? parseYearMonthComponents(currentHcmYearMonth()) ?? (2026, 1)
        let minTotal = 1970 * 12 + 0
        let maxTotal = 2999 * 12 + 11
        let rawTotal = base.year * 12 + (base.month - 1) + delta
        let clamped = min(max(rawTotal, minTotal), maxTotal)
        let nextYear = clamped / 12
        let nextMonth = (clamped % 12) + 1
        return String(format: "%04d-%02d", nextYear, nextMonth)
    }

    public static func formatYearMonthVi(_ ym: String) -> String {
        guard let comps = parseYearMonthComponents(ym) else {
            return ym
        }
        return String(format: "%02d/%04d", comps.month, comps.year)
    }

    // MARK: - Vietnamese Labels

    public static func contractTypeLabel(_ raw: String?) -> String {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return "—"
        }
        switch trimmed.uppercased() {
        case "SEASONAL": return "Thời vụ"
        case "OFFICIAL": return "Chính thức"
        case "UNCLASSIFIED": return "Chưa phân loại"
        case "ALL": return "Tất cả"
        default: return trimmed
        }
    }

    public static func transactionCategoryLabel(_ raw: String?) -> String {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return "—"
        }
        switch trimmed.uppercased() {
        case "OPENING": return "Đầu kỳ"
        case "OBLIGATION": return "Phát sinh nợ"
        case "PAYMENT": return "Thanh toán"
        case "ADVANCE": return "Tạm ứng"
        case "OFFSET": return "Bù trừ ứng"
        case "REFUND": return "Hoàn ứng"
        case "ADJUSTMENT": return "Điều chỉnh"
        case "REVERSAL": return "Đảo bút toán"
        case "ALL": return "Tất cả"
        default: return trimmed
        }
    }

    public static func transactionTypeLabel(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "—" }
        switch trimmed.uppercased() {
        case "OPENING_PAYABLE": return "Số dư đầu kỳ (Phải trả)"
        case "OPENING_ADVANCE": return "Số dư đầu kỳ (Dư ứng)"
        case "OPENING_BALANCE", "OPENING": return "Số dư đầu kỳ"
        case "PAYABLE_OBLIGATION", "OBLIGATION", "SERVICE_FEE_OBLIGATION", "INVOICE_OBLIGATION":
            return "Phát sinh công nợ"
        case "PAYMENT", "PAYABLE_PAYMENT", "SETTLEMENT_PAYMENT":
            return "Thanh toán công nợ"
        case "ADVANCE", "SUB_LEDGER_ADVANCE", "DIRECT_ADVANCE":
            return "Tạm ứng theo sổ"
        case "SHARED_ADVANCE_DISBURSEMENT", "SHARED_ADVANCE":
            return "Tạm ứng chung"
        case "SHARED_ADVANCE_ALLOCATION", "ADVANCE_ALLOCATION":
            return "Phân bổ tạm ứng"
        case "ADVANCE_OFFSET", "OFFSET":
            return "Bù trừ tạm ứng"
        case "ADVANCE_REFUND", "SHARED_ADVANCE_REFUND", "REFUND":
            return "Hoàn tạm ứng"
        case "ADJUSTMENT", "ADJUSTMENT_INCREASE", "ADJUSTMENT_DECREASE":
            return "Điều chỉnh công nợ"
        case "REVERSAL", "ENTRY_REVERSAL", "SHARED_ADVANCE_REVERSAL":
            return "Đảo bút toán"
        default:
            return transactionCategoryLabel(trimmed)
        }
    }

    // MARK: - Forbidden PII Output Guard

    public static func containsForbiddenOutputPiiKey(_ obj: Any) -> Bool {
        if let dict = obj as? [String: Any] {
            for (key, value) in dict {
                if forbiddenOutputPiiKeys.contains(key.lowercased()) {
                    return true
                }
                if containsForbiddenOutputPiiKey(value) {
                    return true
                }
            }
            return false
        }
        if let array = obj as? [Any] {
            for element in array {
                if containsForbiddenOutputPiiKey(element) {
                    return true
                }
            }
            return false
        }
        return false
    }

    // MARK: - Query Builders (Never Emit Self-Declared Identity Params)

    private static func appendSafeQueryItem(
        to items: inout [URLQueryItem],
        seenKeys: inout Set<String>,
        name: String,
        value: String?
    ) {
        let lowerKey = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !lowerKey.isEmpty,
              !forbiddenAuthorityQueryKeys.contains(lowerKey),
              !seenKeys.contains(lowerKey) else {
            return
        }
        let trimmedVal = value?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmedVal.isEmpty else { return }
        seenKeys.insert(lowerKey)
        items.append(URLQueryItem(name: name, value: trimmedVal))
    }

    public static func buildOverviewQueryItems(
        projectId: String?,
        contractType: PartnerFinanceContractTypeFilter
    ) -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        var seen = Set<String>()
        appendSafeQueryItem(to: &items, seenKeys: &seen, name: "project_id", value: projectId)
        if contractType != .all {
            appendSafeQueryItem(to: &items, seenKeys: &seen, name: "contract_type", value: contractType.rawValue)
        }
        return items
    }

    public static func buildTransactionsQueryItems(
        projectId: String?,
        contractType: PartnerFinanceContractTypeFilter,
        month: String?,
        category: PartnerFinanceTransactionCategoryFilter,
        page: Int,
        pageSize: Int
    ) -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        var seen = Set<String>()
        appendSafeQueryItem(to: &items, seenKeys: &seen, name: "project_id", value: projectId)
        if contractType != .all {
            appendSafeQueryItem(to: &items, seenKeys: &seen, name: "contract_type", value: contractType.rawValue)
        }
        if let rawMonth = month?.trimmingCharacters(in: .whitespacesAndNewlines),
           isValidYearMonth(rawMonth) {
            appendSafeQueryItem(to: &items, seenKeys: &seen, name: "month", value: rawMonth)
        }
        if category != .all {
            appendSafeQueryItem(to: &items, seenKeys: &seen, name: "category", value: category.rawValue)
        }
        let safePage = max(1, page)
        let safePageSize = min(max(pageSize, 1), maxPageSize)
        appendSafeQueryItem(to: &items, seenKeys: &seen, name: "page", value: String(safePage))
        appendSafeQueryItem(to: &items, seenKeys: &seen, name: "page_size", value: String(safePageSize))
        return items
    }

    public static func buildMonthlyQueryItems(
        month: String,
        projectId: String?,
        contractType: PartnerFinanceContractTypeFilter
    ) -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        var seen = Set<String>()
        let trimmedMonth = month.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedMonth = isValidYearMonth(trimmedMonth) ? trimmedMonth : currentHcmYearMonth()
        appendSafeQueryItem(to: &items, seenKeys: &seen, name: "month", value: resolvedMonth)
        appendSafeQueryItem(to: &items, seenKeys: &seen, name: "project_id", value: projectId)
        if contractType != .all {
            appendSafeQueryItem(to: &items, seenKeys: &seen, name: "contract_type", value: contractType.rawValue)
        }
        return items
    }

    // MARK: - Strict JSON Parsing Helpers

    public static func strictBool(_ raw: Any?) -> Bool? {
        guard let raw, !(raw is NSNull) else { return nil }
        if let number = raw as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return number.boolValue
            }
            return nil
        }
        return nil
    }

    private static func strictInt(_ raw: Any?) -> Int? {
        guard let raw, !(raw is NSNull) else { return nil }
        if let number = raw as? NSNumber {
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                return nil
            }
            let doubleVal = number.doubleValue
            if doubleVal.isFinite && doubleVal == floor(doubleVal)
                && abs(doubleVal) <= 9_007_199_254_740_991.0 {
                return number.intValue
            }
            return nil
        }
        return nil
    }

    private static func requireInt(_ dict: [String: Any], key: String) throws -> Int {
        guard let raw = dict[key], !(raw is NSNull) else {
            throw PartnerFinanceParseError.missingField(key)
        }
        guard let value = strictInt(raw) else {
            throw PartnerFinanceParseError.invalidField(key)
        }
        return value
    }

    private static func requireBool(_ dict: [String: Any], key: String) throws -> Bool {
        guard let raw = dict[key], !(raw is NSNull) else {
            throw PartnerFinanceParseError.missingField(key)
        }
        guard let value = strictBool(raw) else {
            throw PartnerFinanceParseError.invalidField(key)
        }
        return value
    }

    private static func optionalBool(_ dict: [String: Any], key: String, defaultValue: Bool) throws -> Bool {
        guard let raw = dict[key], !(raw is NSNull) else {
            return defaultValue
        }
        guard let value = strictBool(raw) else {
            throw PartnerFinanceParseError.invalidField(key)
        }
        return value
    }

    private static func requireNonEmptyString(_ dict: [String: Any], key: String) throws -> String {
        guard let raw = dict[key], !(raw is NSNull) else {
            throw PartnerFinanceParseError.missingField(key)
        }
        guard let str = raw as? String else {
            throw PartnerFinanceParseError.invalidField(key)
        }
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw PartnerFinanceParseError.invalidField(key)
        }
        return trimmed
    }

    private static func optionalString(_ dict: [String: Any], key: String) throws -> String? {
        guard let raw = dict[key], !(raw is NSNull) else {
            return nil
        }
        guard let str = raw as? String else {
            throw PartnerFinanceParseError.invalidField(key)
        }
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func requireSignedMoneyString(_ dict: [String: Any], key: String) throws -> String {
        guard let raw = dict[key], !(raw is NSNull) else {
            throw PartnerFinanceParseError.missingField(key)
        }
        guard let str = raw as? String, isValidSignedMoneyString(str) else {
            throw PartnerFinanceParseError.invalidField(key)
        }
        return str
    }

    private static func requireNonNegativeMoneyString(_ dict: [String: Any], key: String) throws -> String {
        guard let raw = dict[key], !(raw is NSNull) else {
            throw PartnerFinanceParseError.missingField(key)
        }
        guard let str = raw as? String, isValidNonNegativeMoneyString(str) else {
            throw PartnerFinanceParseError.invalidField(key)
        }
        return str
    }

    private static func requireDict(_ dict: [String: Any], key: String) throws -> [String: Any] {
        guard let raw = dict[key], !(raw is NSNull) else {
            throw PartnerFinanceParseError.missingField(key)
        }
        guard let nested = raw as? [String: Any] else {
            throw PartnerFinanceParseError.invalidField(key)
        }
        return nested
    }

    private static func requireDictArray(_ dict: [String: Any], key: String, allowMissing: Bool = false) throws -> [[String: Any]] {
        guard let raw = dict[key], !(raw is NSNull) else {
            if allowMissing { return [] }
            throw PartnerFinanceParseError.missingField(key)
        }
        guard let arr = raw as? [Any] else {
            throw PartnerFinanceParseError.invalidField(key)
        }
        var result: [[String: Any]] = []
        result.reserveCapacity(arr.count)
        for item in arr {
            guard let itemDict = item as? [String: Any] else {
                throw PartnerFinanceParseError.invalidField(key)
            }
            result.append(itemDict)
        }
        return result
    }

    private static func validateEnvelopeAndPii(_ root: [String: Any]) throws {
        if containsForbiddenOutputPiiKey(root) {
            throw PartnerFinanceParseError.forbiddenPiiField
        }
        if let rawOk = root["ok"] {
            guard let okBool = strictBool(rawOk) else {
                throw PartnerFinanceParseError.invalidField("ok")
            }
            if !okBool {
                let errDict = root["error"] as? [String: Any]
                let code = (errDict?["code"] as? String) ?? (root["code"] as? String)
                let msg = (errDict?["message"] as? String) ?? (root["message"] as? String)
                throw PartnerFinanceParseError.notOk(code: code, message: msg)
            }
        }
    }

    private static func parseVendorInfo(_ dict: [String: Any]) throws -> PartnerFinanceVendorInfo {
        let vendorId = try requireNonEmptyString(dict, key: "vendor_id")
        let displayName = try optionalString(dict, key: "display_name") ?? ""
        return PartnerFinanceVendorInfo(vendorId: vendorId, displayName: displayName)
    }

    private static func parseBalanceDirection(_ dict: [String: Any], key: String) throws -> PartnerFinanceBalanceDirection {
        let raw = try requireNonEmptyString(dict, key: key)
        guard let direction = PartnerFinanceBalanceDirection(rawValue: raw.uppercased()) else {
            throw PartnerFinanceParseError.invalidField(key)
        }
        return direction
    }

    // MARK: - Response Parsers

    public static func parseOverviewResponse(_ root: [String: Any]) throws -> PartnerFinanceOverview {
        try validateEnvelopeAndPii(root)
        let payload: [String: Any]
        if let nested = root["overview"] as? [String: Any] {
            payload = nested
        } else if root["overview"] != nil {
            throw PartnerFinanceParseError.invalidField("overview")
        } else {
            payload = root
        }

        let authorizationDate = try optionalString(payload, key: "authorization_date") ?? ""
        let vendor = try parseVendorInfo(try requireDict(payload, key: "vendor"))

        let filtersDict = (payload["filters"] as? [String: Any]) ?? [:]
        let filters = PartnerFinanceOverviewFilters(
            projectId: try optionalString(filtersDict, key: "project_id"),
            contractType: PartnerFinanceContractTypeFilter.parse(try optionalString(filtersDict, key: "contract_type"))
        )

        let summaryDict = try requireDict(payload, key: "summary")
        let summary = PartnerFinanceSummary(
            payableMinor: try requireNonNegativeMoneyString(summaryDict, key: "payable_minor"),
            subLedgerAdvanceMinor: try requireNonNegativeMoneyString(summaryDict, key: "sub_ledger_advance_minor"),
            sharedAdvanceBalanceMinor: try requireSignedMoneyString(summaryDict, key: "shared_advance_balance_minor"),
            sharedAdvanceMovementCount: try requireInt(summaryDict, key: "shared_advance_movement_count"),
            subLedgerCount: try requireInt(summaryDict, key: "sub_ledger_count"),
            hasAnyLedger: try requireBool(summaryDict, key: "has_any_ledger")
        )

        let rawSubLedgers = try requireDictArray(payload, key: "sub_ledgers")
        let subLedgers: [PartnerFinanceSubLedger] = try rawSubLedgers.map { item in
            let bookKey = try requireNonEmptyString(item, key: "book_key")
            let rawScope = try requireNonEmptyString(item, key: "ledger_scope")
            guard let scope = PartnerFinanceLedgerScope(rawValue: rawScope.uppercased()) else {
                throw PartnerFinanceParseError.invalidField("ledger_scope")
            }
            return PartnerFinanceSubLedger(
                bookKey: bookKey,
                ledgerScope: scope,
                projectId: try optionalString(item, key: "project_id"),
                projectDisplayName: try optionalString(item, key: "project_display_name"),
                projectActive: try optionalBool(item, key: "project_active", defaultValue: false),
                contractType: try optionalString(item, key: "contract_type") ?? "UNCLASSIFIED",
                currentBalanceMinor: try requireSignedMoneyString(item, key: "current_balance_minor"),
                balanceDirection: try parseBalanceDirection(item, key: "balance_direction"),
                payableMinor: try requireNonNegativeMoneyString(item, key: "payable_minor"),
                advanceMinor: try requireNonNegativeMoneyString(item, key: "advance_minor"),
                entryCount: try requireInt(item, key: "entry_count"),
                hasOpeningEntry: try optionalBool(item, key: "has_opening_entry", defaultValue: false),
                latestEffectiveDate: try optionalString(item, key: "latest_effective_date")
            )
        }

        let rawProjects = try requireDictArray(payload, key: "available_projects", allowMissing: true)
        let availableProjects: [PartnerFinanceAvailableProject] = try rawProjects.map { item in
            PartnerFinanceAvailableProject(
                projectId: try requireNonEmptyString(item, key: "project_id"),
                displayName: try requireNonEmptyString(item, key: "display_name"),
                active: try optionalBool(item, key: "active", defaultValue: true)
            )
        }

        return PartnerFinanceOverview(
            authorizationDate: authorizationDate,
            vendor: vendor,
            filters: filters,
            summary: summary,
            subLedgers: subLedgers,
            availableProjects: availableProjects
        )
    }

    public static func parseTransactionsResponse(_ root: [String: Any]) throws -> PartnerFinanceTransactionsPage {
        try validateEnvelopeAndPii(root)
        let payload: [String: Any]
        if let nested = root["transactions"] as? [String: Any] {
            payload = nested
        } else if root["transactions"] != nil {
            throw PartnerFinanceParseError.invalidField("transactions")
        } else {
            payload = root
        }

        let filtersDict = (payload["filters"] as? [String: Any]) ?? [:]
        let filters = PartnerFinanceTransactionsFilters(
            projectId: try optionalString(filtersDict, key: "project_id"),
            contractType: PartnerFinanceContractTypeFilter.parse(try optionalString(filtersDict, key: "contract_type")),
            month: try optionalString(filtersDict, key: "month"),
            category: PartnerFinanceTransactionCategoryFilter.parse(try optionalString(filtersDict, key: "category"))
        )

        let paginationDict = try requireDict(payload, key: "pagination")
        let pagination = PartnerFinancePagination(
            page: try requireInt(paginationDict, key: "page"),
            pageSize: try requireInt(paginationDict, key: "page_size"),
            totalCount: try requireInt(paginationDict, key: "total_count"),
            totalPages: try requireInt(paginationDict, key: "total_pages")
        )

        let rawItems = try requireDictArray(payload, key: "items")
        let items: [PartnerFinanceTransactionItem] = try rawItems.map { item in
            let transactionId = try requireNonEmptyString(item, key: "transaction_id")
            let rawSourceKind = try requireNonEmptyString(item, key: "source_kind")
            guard let sourceKind = PartnerFinanceTransactionSourceKind(rawValue: rawSourceKind.uppercased()) else {
                throw PartnerFinanceParseError.invalidField("source_kind")
            }
            let rawLedgerScope = try requireNonEmptyString(item, key: "ledger_scope")
            guard let ledgerScope = PartnerFinanceTransactionLedgerScope(rawValue: rawLedgerScope.uppercased()) else {
                throw PartnerFinanceParseError.invalidField("ledger_scope")
            }
            return PartnerFinanceTransactionItem(
                transactionId: transactionId,
                sourceKind: sourceKind,
                ledgerScope: ledgerScope,
                effectiveDate: try requireNonEmptyString(item, key: "effective_date"),
                documentNo: try requireNonEmptyString(item, key: "document_no"),
                projectId: try optionalString(item, key: "project_id"),
                projectDisplayName: try optionalString(item, key: "project_display_name"),
                contractType: try optionalString(item, key: "contract_type"),
                transactionType: try requireNonEmptyString(item, key: "transaction_type"),
                transactionCategory: try requireNonEmptyString(item, key: "transaction_category"),
                amountMinor: try requireSignedMoneyString(item, key: "amount_minor"),
                balanceDeltaMinor: try requireSignedMoneyString(item, key: "balance_delta_minor"),
                balanceAfterMinor: try requireSignedMoneyString(item, key: "balance_after_minor"),
                isReversed: try optionalBool(item, key: "is_reversed", defaultValue: false),
                reversedDocumentNo: try optionalString(item, key: "reversed_document_no"),
                createdAt: try optionalString(item, key: "created_at") ?? ""
            )
        }

        return PartnerFinanceTransactionsPage(
            filters: filters,
            pagination: pagination,
            items: items
        )
    }

    public static func parseMonthlyReportResponse(_ root: [String: Any]) throws -> PartnerFinanceMonthlyReport {
        try validateEnvelopeAndPii(root)
        let payload: [String: Any]
        if let nested = root["report"] as? [String: Any] {
            payload = nested
        } else if root["report"] != nil {
            throw PartnerFinanceParseError.invalidField("report")
        } else if let nestedMonthly = root["monthly"] as? [String: Any] {
            payload = nestedMonthly
        } else {
            payload = root
        }

        let authorizationDate = try optionalString(payload, key: "authorization_date") ?? ""
        let vendor = try parseVendorInfo(try requireDict(payload, key: "vendor"))

        let filtersDict = try requireDict(payload, key: "filters")
        let filters = PartnerFinanceMonthlyFilters(
            month: try requireNonEmptyString(filtersDict, key: "month"),
            projectId: try optionalString(filtersDict, key: "project_id"),
            contractType: PartnerFinanceContractTypeFilter.parse(try optionalString(filtersDict, key: "contract_type"))
        )

        let totalsDict = try requireDict(payload, key: "totals")
        let totals = PartnerFinanceMonthlyTotals(
            subLedgerCount: try requireInt(totalsDict, key: "sub_ledger_count"),
            balanceBeforeMonthPayableMinor: try requireNonNegativeMoneyString(totalsDict, key: "balance_before_month_payable_minor"),
            balanceBeforeMonthAdvanceMinor: try requireNonNegativeMoneyString(totalsDict, key: "balance_before_month_advance_minor"),
            openingPayableInMonthMinor: try requireNonNegativeMoneyString(totalsDict, key: "opening_payable_in_month_minor"),
            openingAdvanceInMonthMinor: try requireNonNegativeMoneyString(totalsDict, key: "opening_advance_in_month_minor"),
            openingPayableMinor: try requireNonNegativeMoneyString(totalsDict, key: "opening_payable_minor"),
            openingAdvanceMinor: try requireNonNegativeMoneyString(totalsDict, key: "opening_advance_minor"),
            obligationsInMonthMinor: try requireSignedMoneyString(totalsDict, key: "obligations_in_month_minor"),
            paidInMonthMinor: try requireSignedMoneyString(totalsDict, key: "paid_in_month_minor"),
            advancedInMonthMinor: try requireSignedMoneyString(totalsDict, key: "advanced_in_month_minor"),
            advanceOffsetInMonthMinor: try requireSignedMoneyString(totalsDict, key: "advance_offset_in_month_minor"),
            paidAndAdvancedInMonthMinor: try requireSignedMoneyString(totalsDict, key: "paid_and_advanced_in_month_minor"),
            closingPayableMinor: try requireNonNegativeMoneyString(totalsDict, key: "closing_payable_minor"),
            closingAdvanceMinor: try requireNonNegativeMoneyString(totalsDict, key: "closing_advance_minor")
        )

        let rawRows = try requireDictArray(payload, key: "rows")
        let rows: [PartnerFinanceMonthlyReportRow] = try rawRows.map { item in
            PartnerFinanceMonthlyReportRow(
                bookKey: try requireNonEmptyString(item, key: "book_key"),
                projectId: try requireNonEmptyString(item, key: "project_id"),
                projectDisplayName: try requireNonEmptyString(item, key: "project_display_name"),
                projectActive: try optionalBool(item, key: "project_active", defaultValue: true),
                contractType: try optionalString(item, key: "contract_type") ?? "UNCLASSIFIED",
                balanceBeforeMonthMinor: try requireSignedMoneyString(item, key: "balance_before_month_minor"),
                openingPayableInMonthMinor: try requireNonNegativeMoneyString(item, key: "opening_payable_in_month_minor"),
                openingAdvanceInMonthMinor: try requireNonNegativeMoneyString(item, key: "opening_advance_in_month_minor"),
                openingPayableMinor: try requireNonNegativeMoneyString(item, key: "opening_payable_minor"),
                openingAdvanceMinor: try requireNonNegativeMoneyString(item, key: "opening_advance_minor"),
                obligationsInMonthMinor: try requireSignedMoneyString(item, key: "obligations_in_month_minor"),
                paidInMonthMinor: try requireSignedMoneyString(item, key: "paid_in_month_minor"),
                advancedInMonthMinor: try requireSignedMoneyString(item, key: "advanced_in_month_minor"),
                advanceOffsetInMonthMinor: try requireSignedMoneyString(item, key: "advance_offset_in_month_minor"),
                paidAndAdvancedInMonthMinor: try requireSignedMoneyString(item, key: "paid_and_advanced_in_month_minor"),
                netChangeInMonthMinor: try requireSignedMoneyString(item, key: "net_change_in_month_minor"),
                closingBalanceMinor: try requireSignedMoneyString(item, key: "closing_balance_minor"),
                closingDirection: try parseBalanceDirection(item, key: "closing_direction"),
                closingPayableMinor: try requireNonNegativeMoneyString(item, key: "closing_payable_minor"),
                closingAdvanceMinor: try requireNonNegativeMoneyString(item, key: "closing_advance_minor"),
                currentBalanceMinor: try requireSignedMoneyString(item, key: "current_balance_minor"),
                inMonthEntryCount: try requireInt(item, key: "in_month_entry_count"),
                totalEntryCount: try requireInt(item, key: "total_entry_count")
            )
        }

        let rawLegacyRows = try requireDictArray(payload, key: "legacy_rows", allowMissing: true)
        let legacyRows: [PartnerFinanceMonthlyLegacyRow] = try rawLegacyRows.enumerated().map { idx, item in
            let rowId = try optionalString(item, key: "book_key")
                ?? optionalString(item, key: "id")
                ?? "legacy-\(idx)"
            return PartnerFinanceMonthlyLegacyRow(
                id: rowId,
                balanceBeforeMonthMinor: try requireSignedMoneyString(item, key: "balance_before_month_minor"),
                obligationsInMonthMinor: try requireSignedMoneyString(item, key: "obligations_in_month_minor"),
                paidAndAdvancedInMonthMinor: try requireSignedMoneyString(item, key: "paid_and_advanced_in_month_minor"),
                closingBalanceMinor: try requireSignedMoneyString(item, key: "closing_balance_minor"),
                closingDirection: try parseBalanceDirection(item, key: "closing_direction"),
                inMonthEntryCount: try requireInt(item, key: "in_month_entry_count")
            )
        }

        return PartnerFinanceMonthlyReport(
            authorizationDate: authorizationDate,
            vendor: vendor,
            filters: filters,
            totals: totals,
            rows: rows,
            legacyRows: legacyRows
        )
    }

    // MARK: - Error Classification

    public static func classifyError(
        statusCode: Int?,
        errorCode: String?,
        fallbackMessage: String?
    ) -> (kind: PartnerFinanceErrorKind, message: String) {
        let code = errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        let rawFallback = fallbackMessage?.trimmingCharacters(in: .whitespacesAndNewlines)
        let meaningfulFallback: String? = {
            guard let msg = rawFallback, !msg.isEmpty else { return nil }
            if msg.hasPrefix("Yêu cầu thất bại (HTTP ") { return nil }
            return msg
        }()

        if statusCode == 401
            || code == "UNAUTHENTICATED"
            || code == "AUTH_UNAUTHENTICATED"
            || code == "SESSION_EXPIRED" {
            return (.unauthorized, "Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại.")
        }

        if statusCode == 403
            || code == "PARTNER_FORBIDDEN"
            || code == "ACCOUNT_PENDING_ACTIVATION"
            || code == "FORBIDDEN"
            || code == "PARTNER_FINANCE_FORBIDDEN" {
            if code == "ACCOUNT_PENDING_ACTIVATION" {
                return (.forbidden, "Tài khoản đối tác đang chờ kích hoạt. Vui lòng liên hệ HRP để hoàn tất kích hoạt.")
            }
            return (.forbidden, meaningfulFallback ?? "Tài khoản của bạn không có quyền truy cập tính năng Sổ công nợ.")
        }

        if statusCode == 404
            || code == "NOT_FOUND"
            || code == "PARTNER_FINANCE_NOT_FOUND" {
            return (.notFound, "Máy chủ hiện tại chưa phục vụ tính năng Sổ công nợ.")
        }

        if statusCode == 503
            || code == "PARTNER_UNAVAILABLE"
            || code == "SERVICE_UNAVAILABLE"
            || ((statusCode ?? 0) >= 500 && (statusCode ?? 0) <= 599) {
            return (.unavailable, meaningfulFallback ?? "Hệ thống Sổ công nợ đang tạm thời gián đoạn. Vui lòng thử lại sau ít phút.")
        }

        if statusCode == 400
            || statusCode == 422
            || code == "INVALID_RESPONSE"
            || code == "INVALID_FILTER"
            || code == "PARTNER_FINANCE_INVALID"
            || code == "FORBIDDEN_PII_FIELD" {
            return (.invalid, meaningfulFallback ?? "Dữ liệu hoặc bộ lọc Sổ công nợ không hợp lệ. Vui lòng kiểm tra lại.")
        }

        if statusCode == nil
            || statusCode == 0
            || code == "NETWORK_ERROR"
            || code == "NON_HTTP_RESPONSE"
            || code == "INVALID_URL" {
            return (.network, meaningfulFallback ?? "Không thể kết nối máy chủ Sổ công nợ. Vui lòng kiểm tra mạng và thử lại.")
        }

        if let statusCode, (400...499).contains(statusCode) {
            return (.invalid, meaningfulFallback ?? "Yêu cầu Sổ công nợ không hợp lệ.")
        }

        return (.network, meaningfulFallback ?? "Không thể tải dữ liệu Sổ công nợ lúc này. Vui lòng thử lại.")
    }
}

// MARK: - PartnerFinanceService (Session-Authenticated Read-Only Client)

public final class PartnerFinanceService: @unchecked Sendable {
    public static let shared = PartnerFinanceService()

    public let httpClient: BackendHttpClient

    public init(httpClient: BackendHttpClient = .shared) {
        self.httpClient = httpClient
    }

    public func fetchOverview(
        projectId: String? = nil,
        contractType: PartnerFinanceContractTypeFilter = .all
    ) async -> MiniBiApiResult<PartnerFinanceOverview> {
        let queryItems = PartnerFinanceContract.buildOverviewQueryItems(
            projectId: projectId,
            contractType: contractType
        )
        let response = await httpClient.request(
            method: "GET",
            path: PartnerFinanceContract.overviewPath,
            queryItems: queryItems,
            jsonBody: nil,
            additionalHeaders: [:]
        )
        return mapResponse(response) { root in
            try PartnerFinanceContract.parseOverviewResponse(root)
        }
    }

    public func fetchTransactions(
        projectId: String? = nil,
        contractType: PartnerFinanceContractTypeFilter = .all,
        month: String? = nil,
        category: PartnerFinanceTransactionCategoryFilter = .all,
        page: Int = 1,
        pageSize: Int = PartnerFinanceContract.defaultPageSize
    ) async -> MiniBiApiResult<PartnerFinanceTransactionsPage> {
        let queryItems = PartnerFinanceContract.buildTransactionsQueryItems(
            projectId: projectId,
            contractType: contractType,
            month: month,
            category: category,
            page: page,
            pageSize: pageSize
        )
        let response = await httpClient.request(
            method: "GET",
            path: PartnerFinanceContract.transactionsPath,
            queryItems: queryItems,
            jsonBody: nil,
            additionalHeaders: [:]
        )
        return mapResponse(response) { root in
            try PartnerFinanceContract.parseTransactionsResponse(root)
        }
    }

    public func fetchMonthlyReport(
        month: String,
        projectId: String? = nil,
        contractType: PartnerFinanceContractTypeFilter = .all
    ) async -> MiniBiApiResult<PartnerFinanceMonthlyReport> {
        let queryItems = PartnerFinanceContract.buildMonthlyQueryItems(
            month: month,
            projectId: projectId,
            contractType: contractType
        )
        let response = await httpClient.request(
            method: "GET",
            path: PartnerFinanceContract.monthlyPath,
            queryItems: queryItems,
            jsonBody: nil,
            additionalHeaders: [:]
        )
        return mapResponse(response) { root in
            try PartnerFinanceContract.parseMonthlyReportResponse(root)
        }
    }

    // MARK: - Private Response Mapping

    private func mapResponse<T>(
        _ response: BackendHttpResponse,
        parser: ([String: Any]) throws -> T
    ) -> MiniBiApiResult<T> {
        if response.errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "REQUEST_CANCELLED" {
            return .failure(message: "", httpStatus: nil, errorCode: "REQUEST_CANCELLED", rawBody: nil)
        }

        let effectiveStatus: Int? = response.statusCode == 0 ? nil : response.statusCode

        guard response.isSuccess else {
            let classified = PartnerFinanceContract.classifyError(
                statusCode: effectiveStatus,
                errorCode: response.errorCode,
                fallbackMessage: response.errorMessage
            )
            return .failure(
                message: classified.message,
                httpStatus: effectiveStatus,
                errorCode: response.errorCode,
                rawBody: nil
            )
        }

        guard let root = response.jsonObject else {
            let classified = PartnerFinanceContract.classifyError(
                statusCode: effectiveStatus,
                errorCode: "INVALID_RESPONSE",
                fallbackMessage: "Phản hồi Sổ công nợ từ máy chủ không hợp lệ."
            )
            return .failure(
                message: classified.message,
                httpStatus: effectiveStatus,
                errorCode: "INVALID_RESPONSE",
                rawBody: nil
            )
        }

        do {
            let parsed = try parser(root)
            return .success(parsed, statusCode: response.statusCode)
        } catch let parseError as PartnerFinanceParseError {
            switch parseError {
            case .notOk(let code, let message):
                let classified = PartnerFinanceContract.classifyError(
                    statusCode: effectiveStatus,
                    errorCode: code,
                    fallbackMessage: message
                )
                return .failure(
                    message: classified.message,
                    httpStatus: effectiveStatus,
                    errorCode: code ?? "INVALID_RESPONSE",
                    rawBody: nil
                )
            case .forbiddenPiiField:
                return .failure(
                    message: "Phản hồi Sổ công nợ chứa trường dữ liệu không được phép.",
                    httpStatus: effectiveStatus,
                    errorCode: "FORBIDDEN_PII_FIELD",
                    rawBody: nil
                )
            case .missingField, .invalidField:
                return .failure(
                    message: "Không thể đọc dữ liệu Sổ công nợ từ máy chủ.",
                    httpStatus: effectiveStatus,
                    errorCode: "INVALID_RESPONSE",
                    rawBody: nil
                )
            }
        } catch {
            return .failure(
                message: "Không thể đọc dữ liệu Sổ công nợ từ máy chủ.",
                httpStatus: effectiveStatus,
                errorCode: "INVALID_RESPONSE",
                rawBody: nil
            )
        }
    }
}
