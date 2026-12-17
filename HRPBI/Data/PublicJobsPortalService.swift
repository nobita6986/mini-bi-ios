import Foundation

// MARK: - Public Jobs Portal Contract & DTOs (`https://vieclammienbac.com.vn` — PR #63)

public enum PublicJobsPortalContract {
    public static let defaultBaseUrl = "https://vieclammienbac.com.vn"
    public static let baseUrlOverrideDefaultsKey = "hrp.public_jobs_portal.base_url_override"
    public static let defaultPageSize = 12
    public static let maxPageSize = 50
    public static let schemaVersion = 1
}

public enum PublicJobsSortOrder: String, CaseIterable, Identifiable, Equatable, Sendable {
    case updatedDesc = "updated_desc"
    case publishedDesc = "published_desc"

    public var id: String { rawValue }

    public var titleVi: String {
        switch self {
        case .updatedDesc: return "Mới cập nhật"
        case .publishedDesc: return "Mới đăng"
        }
    }
}

public struct PublicJobsQuery: Equatable, Sendable {
    public var q: String?
    public var provinceCode: String?
    public var industrialParkCode: String?
    public var laborTypeKey: String?
    public var shiftPattern: String?
    public var genderRequirement: String?
    public var salaryAdvanceAvailableOnly: Bool
    public var sort: PublicJobsSortOrder
    public var page: Int
    public var pageSize: Int

    public init(
        q: String? = nil,
        provinceCode: String? = nil,
        industrialParkCode: String? = nil,
        laborTypeKey: String? = nil,
        shiftPattern: String? = nil,
        genderRequirement: String? = nil,
        salaryAdvanceAvailableOnly: Bool = false,
        sort: PublicJobsSortOrder = .updatedDesc,
        page: Int = 1,
        pageSize: Int = PublicJobsPortalContract.defaultPageSize
    ) {
        self.q = q
        self.provinceCode = provinceCode
        self.industrialParkCode = industrialParkCode
        self.laborTypeKey = laborTypeKey
        self.shiftPattern = shiftPattern
        self.genderRequirement = genderRequirement
        self.salaryAdvanceAvailableOnly = salaryAdvanceAvailableOnly
        self.sort = sort
        self.page = page
        self.pageSize = pageSize
    }

    public var hasActiveFilters: Bool {
        let texts = [q, provinceCode, industrialParkCode, laborTypeKey, shiftPattern, genderRequirement]
        if texts.contains(where: { !($0?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true) }) {
            return true
        }
        return salaryAdvanceAvailableOnly
    }

    public func buildQueryItems() -> [URLQueryItem] {
        var items: [URLQueryItem] = []
        var seenKeys = Set<String>()

        func appendIfNonEmpty(_ name: String, _ rawValue: String?) {
            guard !seenKeys.contains(name) else { return }
            let trimmed = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            guard !trimmed.isEmpty else { return }
            seenKeys.insert(name)
            items.append(URLQueryItem(name: name, value: trimmed))
        }

        appendIfNonEmpty("q", q)
        appendIfNonEmpty("province_code", provinceCode)
        appendIfNonEmpty("industrial_park_code", industrialParkCode)
        appendIfNonEmpty("labor_type_key", laborTypeKey)
        appendIfNonEmpty("shift_pattern", shiftPattern)
        appendIfNonEmpty("gender_requirement", genderRequirement)

        if salaryAdvanceAvailableOnly {
            seenKeys.insert("salary_advance_available")
            items.append(URLQueryItem(name: "salary_advance_available", value: "true"))
        }

        seenKeys.insert("sort")
        items.append(URLQueryItem(name: "sort", value: sort.rawValue))

        let safePage = max(1, page)
        seenKeys.insert("page")
        items.append(URLQueryItem(name: "page", value: String(safePage)))

        let safePageSize = min(max(pageSize, 1), PublicJobsPortalContract.maxPageSize)
        seenKeys.insert("page_size")
        items.append(URLQueryItem(name: "page_size", value: String(safePageSize)))

        return items
    }
}

public struct PublicJobLocation: Equatable, Sendable {
    public let provinceCode: String
    public let provinceName: String
    public let industrialParkCode: String
    public let industrialParkName: String

    public init(
        provinceCode: String,
        provinceName: String,
        industrialParkCode: String,
        industrialParkName: String
    ) {
        self.provinceCode = provinceCode
        self.provinceName = provinceName
        self.industrialParkCode = industrialParkCode
        self.industrialParkName = industrialParkName
    }
}

public struct PublicJobLaborType: Identifiable, Equatable, Sendable {
    public var id: String { laborTypeKey }
    public let laborTypeKey: String
    public let displayName: String

    public init(laborTypeKey: String, displayName: String) {
        self.laborTypeKey = laborTypeKey
        self.displayName = displayName
    }
}

public struct PublicJobGeneral: Equatable, Sendable {
    public let customerName: String
    public let investmentOrigin: String?
    public let manufacturingIndustry: String?
    public let jobDescription: String
    public let environmentTypes: [String]
    public let workPostures: [String]
    public let shiftPattern: String
    public let shiftDetails: String?
    public let laborTypes: [PublicJobLaborType]
    public let supplyScheduleText: String?
    public let expectedHeadcount: Int?

    public init(
        customerName: String,
        investmentOrigin: String? = nil,
        manufacturingIndustry: String? = nil,
        jobDescription: String,
        environmentTypes: [String] = [],
        workPostures: [String] = [],
        shiftPattern: String = "OTHER",
        shiftDetails: String? = nil,
        laborTypes: [PublicJobLaborType] = [],
        supplyScheduleText: String? = nil,
        expectedHeadcount: Int? = nil
    ) {
        self.customerName = customerName
        self.investmentOrigin = investmentOrigin
        self.manufacturingIndustry = manufacturingIndustry
        self.jobDescription = jobDescription
        self.environmentTypes = environmentTypes
        self.workPostures = workPostures
        self.shiftPattern = shiftPattern
        self.shiftDetails = shiftDetails
        self.laborTypes = laborTypes
        self.supplyScheduleText = supplyScheduleText
        self.expectedHeadcount = expectedHeadcount
    }
}

public struct PublicJobCandidate: Equatable, Sendable {
    public let ageMin: Int?
    public let ageMax: Int?
    public let genderRequirement: String
    public let genderLabel: String
    public let educationRequirement: String
    public let experienceRequired: Bool
    public let experienceDetails: String?
    public let acceptFormerCustomerWorkers: Bool
    public let entryAssessmentText: String?
    public let otherRequirementsText: String?

    public init(
        ageMin: Int? = nil,
        ageMax: Int? = nil,
        genderRequirement: String = "ANY",
        genderLabel: String = "Nam/Nữ",
        educationRequirement: String = "NONE",
        experienceRequired: Bool = false,
        experienceDetails: String? = nil,
        acceptFormerCustomerWorkers: Bool = false,
        entryAssessmentText: String? = nil,
        otherRequirementsText: String? = nil
    ) {
        self.ageMin = ageMin
        self.ageMax = ageMax
        self.genderRequirement = genderRequirement
        self.genderLabel = genderLabel
        self.educationRequirement = educationRequirement
        self.experienceRequired = experienceRequired
        self.experienceDetails = experienceDetails
        self.acceptFormerCustomerWorkers = acceptFormerCustomerWorkers
        self.entryAssessmentText = entryAssessmentText
        self.otherRequirementsText = otherRequirementsText
    }
}

public struct PublicJobItem: Identifiable, Equatable, Sendable {
    public var id: String { publicSlug }
    public let itemId: String
    public let briefId: String
    public let publicSlug: String
    public let version: Int
    public let publishedAt: String
    public let updatedAt: String
    public let location: PublicJobLocation
    public let general: PublicJobGeneral
    public let candidate: PublicJobCandidate
    public let compensation: RecruitmentPostCompensationSection
    public let documents: RecruitmentPostDocumentsSection
    public let contactPhone: String?
    public let contactName: String?
    public let contactRole: String?

    public var contactPhoneDisplay: String? {
        let trimmed = contactPhone?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    public var contactDisplayLabel: String {
        let cleanName = contactName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        switch contactRole?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "PROJECT_MANAGER":
            return cleanName.isEmpty ? "QLDA" : "QLDA · \(cleanName)"
        case "POSTER":
            return cleanName.isEmpty ? "Người đăng tin" : cleanName
        default:
            return cleanName.isEmpty ? "Liên hệ" : cleanName
        }
    }

    public var dialableContactPhoneUrl: URL? {
        RecruitmentPostContract.dialablePhoneUrl(from: contactPhone)
    }

    public init(
        itemId: String,
        briefId: String,
        publicSlug: String,
        version: Int = 1,
        publishedAt: String = "",
        updatedAt: String = "",
        location: PublicJobLocation,
        general: PublicJobGeneral,
        candidate: PublicJobCandidate,
        compensation: RecruitmentPostCompensationSection,
        documents: RecruitmentPostDocumentsSection,
        contactPhone: String? = nil,
        contactName: String? = nil,
        contactRole: String? = nil
    ) {
        self.itemId = itemId
        self.briefId = briefId
        self.publicSlug = publicSlug
        self.version = version
        self.publishedAt = publishedAt
        self.updatedAt = updatedAt
        self.location = location
        self.general = general
        self.candidate = candidate
        self.compensation = compensation
        self.documents = documents
        self.contactPhone = contactPhone
        self.contactName = contactName
        self.contactRole = contactRole
    }
}

public struct PublicJobsPagination: Equatable, Sendable {
    public let page: Int
    public let pageSize: Int
    public let totalCount: Int
    public let totalPages: Int

    public var hasMore: Bool { page < totalPages }

    public init(page: Int, pageSize: Int, totalCount: Int, totalPages: Int) {
        self.page = page
        self.pageSize = pageSize
        self.totalCount = totalCount
        self.totalPages = totalPages
    }
}

public struct PublicJobProvinceFacet: Identifiable, Equatable, Sendable {
    public var id: String { provinceCode }
    public let provinceCode: String
    public let displayName: String
    public let jobCount: Int

    public var formattedLabel: String {
        "\(displayName) (\(jobCount))"
    }

    public init(provinceCode: String, displayName: String, jobCount: Int) {
        self.provinceCode = provinceCode
        self.displayName = displayName
        self.jobCount = jobCount
    }
}

public struct PublicJobIndustrialParkFacet: Identifiable, Equatable, Sendable {
    public var id: String { industrialParkCode }
    public let industrialParkCode: String
    public let provinceCode: String
    public let displayName: String
    public let jobCount: Int

    public var formattedLabel: String {
        "\(displayName) (\(jobCount))"
    }

    public init(industrialParkCode: String, provinceCode: String, displayName: String, jobCount: Int) {
        self.industrialParkCode = industrialParkCode
        self.provinceCode = provinceCode
        self.displayName = displayName
        self.jobCount = jobCount
    }
}

public struct PublicJobLaborTypeFacet: Identifiable, Equatable, Sendable {
    public var id: String { laborTypeKey }
    public let laborTypeKey: String
    public let displayName: String
    public let jobCount: Int

    public var formattedLabel: String {
        "\(displayName) (\(jobCount))"
    }

    public init(laborTypeKey: String, displayName: String, jobCount: Int) {
        self.laborTypeKey = laborTypeKey
        self.displayName = displayName
        self.jobCount = jobCount
    }
}

public struct PublicJobsFacets: Equatable, Sendable {
    public let totalPublishedCount: Int
    public let provinces: [PublicJobProvinceFacet]
    public let industrialParks: [PublicJobIndustrialParkFacet]
    public let laborTypes: [PublicJobLaborTypeFacet]

    public init(
        totalPublishedCount: Int = 0,
        provinces: [PublicJobProvinceFacet] = [],
        industrialParks: [PublicJobIndustrialParkFacet] = [],
        laborTypes: [PublicJobLaborTypeFacet] = []
    ) {
        self.totalPublishedCount = totalPublishedCount
        self.provinces = provinces
        self.industrialParks = industrialParks
        self.laborTypes = laborTypes
    }
}

public struct PublicJobsListResult: Equatable, Sendable {
    public let schemaVersion: Int
    public let items: [PublicJobItem]
    public let pagination: PublicJobsPagination
    public let facets: PublicJobsFacets

    public init(
        schemaVersion: Int = PublicJobsPortalContract.schemaVersion,
        items: [PublicJobItem],
        pagination: PublicJobsPagination,
        facets: PublicJobsFacets
    ) {
        self.schemaVersion = schemaVersion
        self.items = items
        self.pagination = pagination
        self.facets = facets
    }
}

public struct PublicJobDetailResult: Equatable, Sendable {
    public let schemaVersion: Int
    public let matchStatus: String
    public let canonicalSlug: String
    public let item: PublicJobItem
    public let relatedItems: [PublicJobItem]

    public init(
        schemaVersion: Int = PublicJobsPortalContract.schemaVersion,
        matchStatus: String,
        canonicalSlug: String,
        item: PublicJobItem,
        relatedItems: [PublicJobItem] = []
    ) {
        self.schemaVersion = schemaVersion
        self.matchStatus = matchStatus
        self.canonicalSlug = canonicalSlug
        self.item = item
        self.relatedItems = relatedItems
    }
}

public struct PublicQuickApplyResponse: Equatable, Sendable {
    public let status: String
    public let applicationId: String
    public let submittedAt: String
    public let idempotentReplay: Bool

    public init(
        status: String,
        applicationId: String,
        submittedAt: String,
        idempotentReplay: Bool
    ) {
        self.status = status
        self.applicationId = applicationId
        self.submittedAt = submittedAt
        self.idempotentReplay = idempotentReplay
    }
}

public struct PublicQuickApplyError: Error, LocalizedError, Equatable, Sendable {
    public let statusCode: Int
    public let code: String
    public let field: String?
    public let retryAfterSeconds: Int?
    public let messageVi: String

    public var errorDescription: String? { messageVi }

    public init(
        statusCode: Int,
        code: String,
        field: String? = nil,
        retryAfterSeconds: Int? = nil,
        messageVi: String
    ) {
        self.statusCode = statusCode
        self.code = code
        self.field = field
        self.retryAfterSeconds = retryAfterSeconds
        self.messageVi = messageVi
    }
}

// MARK: - Quick Apply Validation & Idempotency Contract

public enum PublicQuickApplyContract {
    private static let vnPhoneRegex = try! NSRegularExpression(pattern: "\\A0[0-9]{9,10}\\z")
    private static let vn84PrefixRegex = try! NSRegularExpression(pattern: "\\A84[0-9]{8,10}\\z")
    private static let idempotencyKeyRegex = try! NSRegularExpression(pattern: "\\A[A-Za-z0-9._:-]{16,128}\\z")

    public static func containsControlCharacters(_ raw: String) -> Bool {
        raw.unicodeScalars.contains { scalar in
            scalar.value <= 0x1F || scalar.value == 0x7F
        }
    }

    public static func normalizeApplicantName(_ raw: String) -> String? {
        guard !containsControlCharacters(raw) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let collapsed = trimmed.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        guard collapsed.count >= 2, collapsed.count <= 120 else { return nil }
        return collapsed
    }

    public static func normalizeVietnamPhone(_ raw: String) -> String? {
        guard !containsControlCharacters(raw) else { return nil }
        let stripped = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "[\\s.\\-]", with: "", options: .regularExpression)
        guard !stripped.isEmpty else { return nil }

        let candidate: String
        if stripped.hasPrefix("+84") {
            candidate = "0" + stripped.dropFirst(3)
        } else if matchesRegex(stripped, vn84PrefixRegex) {
            candidate = "0" + stripped.dropFirst(2)
        } else {
            candidate = stripped
        }

        guard matchesRegex(candidate, vnPhoneRegex) else { return nil }
        return candidate
    }

    public static func isValidIdempotencyKey(_ key: String) -> Bool {
        matchesRegex(key, idempotencyKeyRegex)
    }

    public static func makeQuickApplyBodyData(
        name: String,
        phone: String,
        idempotencyKey: String
    ) throws -> Data {
        guard let normalizedName = normalizeApplicantName(name) else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "APPLICATION_VALIDATION_FAILED",
                field: "applicant_name",
                messageVi: "Vui lòng nhập họ và tên hợp lệ (từ 2 đến 120 ký tự)."
            )
        }
        guard let normalizedPhone = normalizeVietnamPhone(phone) else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "APPLICATION_VALIDATION_FAILED",
                field: "applicant_phone",
                messageVi: "Số điện thoại Việt Nam chưa hợp lệ (hỗ trợ đầu số 0 hoặc +84)."
            )
        }
        guard isValidIdempotencyKey(idempotencyKey) else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "APPLICATION_VALIDATION_FAILED",
                field: "idempotency_key",
                messageVi: "Mã phiên gửi hồ sơ không hợp lệ. Vui lòng thử lại."
            )
        }

        let payload: [String: String] = [
            "applicant_name": normalizedName,
            "applicant_phone": normalizedPhone,
            "idempotency_key": idempotencyKey
        ]
        return try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
    }

    private static func matchesRegex(_ value: String, _ regex: NSRegularExpression) -> Bool {
        let range = NSRange(value.startIndex..<value.endIndex, in: value)
        return regex.firstMatch(in: value, options: [], range: range) != nil
    }
}

public struct PublicQuickApplyIdempotencyTracker: Equatable, Sendable {
    public private(set) var activeKey: String?
    public private(set) var lastFingerprint: String?

    public init(activeKey: String? = nil, lastFingerprint: String? = nil) {
        self.activeKey = activeKey
        self.lastFingerprint = lastFingerprint
    }

    public mutating func resolveKey(forSlug slug: String, name: String, phone: String) -> String {
        let cleanSlug = slug.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let cleanName = PublicQuickApplyContract.normalizeApplicantName(name)
            ?? name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanPhone = PublicQuickApplyContract.normalizeVietnamPhone(phone)
            ?? phone.trimmingCharacters(in: .whitespacesAndNewlines)
        let fingerprint = "\(cleanSlug)|\(cleanName)|\(cleanPhone)"

        if let existing = activeKey,
           lastFingerprint == fingerprint,
           PublicQuickApplyContract.isValidIdempotencyKey(existing) {
            return existing
        }

        let newKey = UUID().uuidString.lowercased()
        activeKey = newKey
        lastFingerprint = fingerprint
        return newKey
    }

    public mutating func resetForNewSession() {
        activeKey = nil
        lastFingerprint = nil
    }
}

// MARK: - Company Profile (`src/lib/portal/company-profile.ts`)

public enum HrpCompanyProfileData {
    public static let legalName = "CÔNG TY TNHH HRP VIỆT NAM"
    public static let englishName = "HRP VIET NAM COMPANY LIMITED"
    public static let taxCode = "2500754513"
    public static let tagline = "Connecting for Success."
    public static let address = "Khu đất DV Tân Ngọc, Thống Nhất, Bắc Kế, Xã Bình Tuyền, Tỉnh Phú Thọ, Việt Nam"
    public static let hotlines: [(display: String, tel: String)] = [
        ("0211 2216999", "02112216999"),
        ("0964 984 866", "0964984866")
    ]
    public static let email = "nhanluchrp@gmail.com"
    public static let website = "https://hrpvietnam.com/"
    public static let mapUrl = "https://www.google.com/maps?q=21.314035,105.680883"

    public static let services: [String] = [
        "Cung ứng và cho thuê lại lao động thời vụ ngắn hạn, dài hạn",
        "Dịch vụ gia công và kiểm tra, phân loại linh kiện điện tử",
        "Dịch vụ giới thiệu lao động, việc làm",
        "Dịch vụ bốc xếp hàng hóa",
        "Dịch vụ đóng gói hàng hóa"
    ]

    public static let aboutSections: [(id: String, title: String, paragraphs: [String])] = [
        (
            id: "hrp-viet-nam",
            title: "HRP Việt Nam – Kết nối doanh nghiệp và người lao động",
            paragraphs: [
                "Công ty TNHH HRP Việt Nam hoạt động trong lĩnh vực cung ứng, tuyển dụng, đào tạo và quản lý nhân sự. Với đội ngũ giàu kinh nghiệm cùng mạng lưới cộng tác viên tại nhiều tỉnh thành, HRP hướng tới việc đáp ứng nhanh chóng nhu cầu nhân lực, cung cấp đúng người, đúng việc và đồng hành lâu dài cùng doanh nghiệp cũng như người lao động.",
                "HRP cung cấp các giải pháp nhân sự từ lao động thời vụ, ngắn hạn và dài hạn đến tuyển dụng, đào tạo, thuê ngoài, quản lý và điều phối nhân lực tại nhà máy, công trường, kho bãi. Mỗi nhu cầu tuyển dụng được theo sát từ khâu tìm kiếm, sàng lọc đến hỗ trợ người lao động tiếp cận công việc phù hợp.",
                "Hoạt động của HRP được xây dựng trên các giá trị tận tâm, đạo đức, tôn trọng và tuân thủ. Công ty cam kết minh bạch, tuân thủ pháp luật lao động, chú trọng an toàn và bảo đảm quyền lợi chính đáng của người lao động."
            ]
        ),
        (
            id: "san-viec-lam-mien-bac",
            title: "Sàn Việc Làm Miền Bắc",
            paragraphs: [
                "Sàn Việc Làm Miền Bắc là nền tảng kết nối tuyển dụng của HRP, giúp người lao động dễ dàng tìm kiếm các cơ hội việc làm rõ ràng, phù hợp tại khu vực phía Bắc. Thông tin tuyển dụng được trình bày trực quan, hỗ trợ người tìm việc xem chi tiết và gửi đơn ứng tuyển thuận tiện.",
                "Đối với doanh nghiệp, nền tảng giúp công bố nhu cầu tuyển dụng, tiếp cận ứng viên và phối hợp với HRP trong quá trình tuyển chọn nhân sự. Đây là cầu nối số giữa doanh nghiệp, HRP và người lao động, hướng tới một thị trường tuyển dụng minh bạch, nhanh chóng và bền vững.",
                "HRP Việt Nam không chỉ cung cấp nhân lực mà còn mong muốn trở thành người bạn đồng hành tin cậy, giúp doanh nghiệp ổn định sản xuất và giúp người lao động tìm được công việc phù hợp."
            ]
        )
    ]
}

// MARK: - Session-Isolated Public Jobs HTTP Service

public final class PublicJobsPortalService: @unchecked Sendable {
    public static let shared = PublicJobsPortalService()

    public static let forbiddenInternalKeys: Set<String> = [
        "manager_phone",
        "manager_name"
    ]

    private let session: URLSession
    private let defaults: UserDefaults
    private let lock = NSLock()

    private static let compensationNullableKeys: [String] = [
        "base_salary_vnd",
        "base_salary_conditions",
        "attendance_bonus_vnd",
        "attendance_bonus_conditions",
        "living_allowance_vnd",
        "living_allowance_conditions",
        "seniority_allowance_vnd",
        "seniority_allowance_conditions",
        "eyesight_allowance_vnd",
        "eyesight_allowance_conditions",
        "other_allowance_text",
        "average_income_min_vnd",
        "average_income_max_vnd",
        "salary_payment_schedule",
        "salary_advance_amount_vnd",
        "salary_advance_schedule",
        "weekly_salary_payment_schedule",
        "day_shift_8h_vnd",
        "day_shift_11h_vnd",
        "night_shift_8h_vnd",
        "night_shift_11h_vnd",
        "sunday_day_11h_vnd",
        "sunday_night_11h_vnd",
        "holiday_day_11h_vnd",
        "holiday_night_11h_vnd",
        "ppe_details",
        "other_benefits"
    ]

    private static let compensationBoolKeys: [String] = [
        "salary_advance_available",
        "weekly_salary_available",
        "ppe_provided"
    ]

    private static let documentsBoolKeys: [String] = [
        "require_original_cccd_and_copy",
        "require_certified_resume",
        "require_health_certificate_within_6_months",
        "require_photo_3x4",
        "require_degree_or_certificate",
        "require_social_insurance_book",
        "require_other_documents"
    ]

    public static func makeEphemeralSessionConfiguration() -> URLSessionConfiguration {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        return config
    }

    public init(
        session: URLSession? = nil,
        defaults: UserDefaults = .standard,
        protocolClasses: [AnyClass]? = nil
    ) {
        self.defaults = defaults
        if let session {
            self.session = session
        } else {
            let config = Self.makeEphemeralSessionConfiguration()
            if let protocolClasses {
                config.protocolClasses = protocolClasses
            }
            self.session = URLSession(configuration: config)
        }
    }

    public static func normalizeBaseUrl(_ rawInput: String?) -> String? {
        guard let rawInput else { return nil }
        var trimmed = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if !trimmed.contains("://") {
            trimmed = "https://\(trimmed)"
        }
        guard let components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              let host = components.host?.lowercased(),
              !host.isEmpty else {
            return nil
        }
        let isLoopback = host == "localhost" || host == "127.0.0.1"
        if scheme != "https" && !(scheme == "http" && isLoopback) {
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

    public func currentBaseUrl() -> String {
        lock.lock()
        defer { lock.unlock() }
        if let override = defaults.string(forKey: PublicJobsPortalContract.baseUrlOverrideDefaultsKey),
           let normalized = Self.normalizeBaseUrl(override) {
            return normalized
        }
        return PublicJobsPortalContract.defaultBaseUrl
    }

    @discardableResult
    public func setBaseUrlOverride(_ raw: String?) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if trimmed.isEmpty {
            defaults.removeObject(forKey: PublicJobsPortalContract.baseUrlOverrideDefaultsKey)
            return true
        }
        guard let normalized = Self.normalizeBaseUrl(trimmed) else {
            return false
        }
        defaults.set(normalized, forKey: PublicJobsPortalContract.baseUrlOverrideDefaultsKey)
        return true
    }

    public func buildJobsListUrl(query: PublicJobsQuery = PublicJobsQuery()) -> URL? {
        guard var components = URLComponents(string: "\(currentBaseUrl())/api/public/jobs") else {
            return nil
        }
        var queryItems = query.buildQueryItems()
        if !queryItems.contains(where: { $0.name == "include_contact" }) {
            queryItems.append(URLQueryItem(name: "include_contact", value: "true"))
        }
        components.queryItems = queryItems
        return components.url
    }

    public func buildJobDetailUrl(slug: String) -> URL? {
        guard let encodedSlug = Self.encodeSlugPathSegment(slug),
              var components = URLComponents(string: "\(currentBaseUrl())/api/public/jobs/\(encodedSlug)") else {
            return nil
        }
        components.queryItems = [URLQueryItem(name: "include_contact", value: "true")]
        return components.url
    }

    public func buildQuickApplyUrl(slug: String) -> URL? {
        guard let encodedSlug = Self.encodeSlugPathSegment(slug) else { return nil }
        return URL(string: "\(currentBaseUrl())/api/public/jobs/\(encodedSlug)/apply")
    }

    private static func encodeSlugPathSegment(_ slug: String) -> String? {
        let clean = slug.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        return clean.addingPercentEncoding(withAllowedCharacters: allowed)
    }

    // MARK: - Network APIs (Zero BI Cookie / Auth Header Leakage)

    public func fetchJobs(query: PublicJobsQuery = PublicJobsQuery()) async throws -> PublicJobsListResult {
        guard let url = buildJobsListUrl(query: query) else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "INVALID_URL",
                messageVi: "Đường dẫn danh sách việc làm không hợp lệ."
            )
        }
        let req = makeGetRequest(url: url)
        let (data, httpResp) = try await executeDataRequest(req, defaultNotFoundCode: "NOT_FOUND")
        do {
            return try Self.parseJobsListResponse(data)
        } catch let err as PublicQuickApplyError {
            throw err
        } catch {
            throw PublicQuickApplyError(
                statusCode: httpResp.statusCode,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Dữ liệu danh sách việc làm không đúng định dạng."
            )
        }
    }

    public func fetchJobDetail(slug: String) async throws -> PublicJobDetailResult {
        guard let url = buildJobDetailUrl(slug: slug) else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "NOT_FOUND",
                messageVi: "Liên kết tin tuyển dụng không hợp lệ."
            )
        }
        let req = makeGetRequest(url: url)
        let (data, httpResp) = try await executeDataRequest(req, defaultNotFoundCode: "NOT_FOUND")
        do {
            return try Self.parseJobDetailResponse(data)
        } catch let err as PublicQuickApplyError {
            throw err
        } catch {
            throw PublicQuickApplyError(
                statusCode: httpResp.statusCode,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Dữ liệu chi tiết tin tuyển dụng không đúng định dạng."
            )
        }
    }

    public func submitQuickApply(
        slug: String,
        applicantName: String,
        applicantPhone: String,
        idempotencyKey: String
    ) async throws -> PublicQuickApplyResponse {
        let bodyData = try PublicQuickApplyContract.makeQuickApplyBodyData(
            name: applicantName,
            phone: applicantPhone,
            idempotencyKey: idempotencyKey
        )
        guard let url = buildQuickApplyUrl(slug: slug) else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "APPLICATION_JOB_UNAVAILABLE",
                messageVi: "Tin tuyển dụng không hợp lệ hoặc không còn nhận hồ sơ."
            )
        }

        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.httpShouldHandleCookies = false
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue(idempotencyKey, forHTTPHeaderField: "Idempotency-Key")
        req.httpBody = bodyData

        let (data, httpResp) = try await executeDataRequest(req, defaultNotFoundCode: "APPLICATION_JOB_UNAVAILABLE")
        do {
            return try Self.parseQuickApplyResponse(data, statusCode: httpResp.statusCode)
        } catch let err as PublicQuickApplyError {
            throw err
        } catch {
            throw PublicQuickApplyError(
                statusCode: httpResp.statusCode,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Phản hồi ứng tuyển từ máy chủ không hợp lệ."
            )
        }
    }

    private func makeGetRequest(url: URL) -> URLRequest {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        req.httpShouldHandleCookies = false
        req.cachePolicy = .reloadIgnoringLocalCacheData
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        return req
    }

    private func executeDataRequest(
        _ request: URLRequest,
        defaultNotFoundCode: String
    ) async throws -> (Data, HTTPURLResponse) {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            let nsError = error as NSError
            if (error as? URLError)?.code == .cancelled
                || error is CancellationError
                || (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled) {
                throw CancellationError()
            }
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "NETWORK_ERROR",
                messageVi: "Không thể kết nối cổng việc làm. Vui lòng kiểm tra mạng và thử lại."
            )
        }

        guard let httpResp = response as? HTTPURLResponse else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Phản hồi từ máy chủ không hợp lệ."
            )
        }

        guard (200...299).contains(httpResp.statusCode) else {
            throw Self.mapHttpError(
                statusCode: httpResp.statusCode,
                headers: httpResp.allHeaderFields,
                data: data,
                defaultNotFoundCode: defaultNotFoundCode
            )
        }

        return (data, httpResp)
    }

    // MARK: - Response Parsing

    public func parseJobsListResponse(_ data: Data) throws -> PublicJobsListResult {
        try Self.parseJobsListResponse(data)
    }

    public static func parseJobsListResponse(_ data: Data) throws -> PublicJobsListResult {
        guard let root = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Dữ liệu danh sách việc làm không hợp lệ."
            )
        }
        try rejectForbiddenInternalKeys(in: root)
        let schemaVersion = root.optInt("schema_version", defaultValue: PublicJobsPortalContract.schemaVersion)
        let dataObj: [String: Any]
        if let nested = root["data"] as? [String: Any] {
            dataObj = nested
        } else if root["items"] != nil {
            dataObj = root
        } else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Phản hồi danh sách việc làm thiếu trường data."
            )
        }

        guard let rawItems = dataObj["items"] as? [Any] else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Phản hồi danh sách việc làm thiếu danh sách items."
            )
        }

        var items: [PublicJobItem] = []
        items.reserveCapacity(rawItems.count)
        for rawElem in rawItems {
            guard let itemDict = rawElem as? [String: Any] else {
                throw PublicQuickApplyError(
                    statusCode: 0,
                    code: "PUBLIC_JOBS_UNAVAILABLE",
                    messageVi: "Phần tử việc làm không hợp lệ."
                )
            }
            items.append(try parseJobItem(itemDict))
        }

        let pagObj = (dataObj["pagination"] as? [String: Any]) ?? [:]
        let page = max(1, pagObj.optInt("page", defaultValue: 1))
        let pageSize = max(1, pagObj.optInt("page_size", defaultValue: PublicJobsPortalContract.defaultPageSize))
        let totalCount = max(0, pagObj.optInt("total_count", defaultValue: items.count))
        let defaultPages = totalCount > 0 ? max(1, (totalCount + pageSize - 1) / pageSize) : 0
        let totalPages = max(0, pagObj.optInt("total_pages", defaultValue: defaultPages))
        let pagination = PublicJobsPagination(
            page: page,
            pageSize: pageSize,
            totalCount: totalCount,
            totalPages: totalPages
        )

        let facets = parseFacets(dataObj["facets"] as? [String: Any], fallbackTotalCount: totalCount)

        return PublicJobsListResult(
            schemaVersion: schemaVersion,
            items: items,
            pagination: pagination,
            facets: facets
        )
    }

    public func parseJobDetailResponse(_ data: Data) throws -> PublicJobDetailResult {
        try Self.parseJobDetailResponse(data)
    }

    public static func parseJobDetailResponse(_ data: Data) throws -> PublicJobDetailResult {
        guard let root = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Dữ liệu chi tiết việc làm không hợp lệ."
            )
        }
        try rejectForbiddenInternalKeys(in: root)
        let schemaVersion = root.optInt("schema_version", defaultValue: PublicJobsPortalContract.schemaVersion)
        let dataObj: [String: Any]
        if let nested = root["data"] as? [String: Any] {
            dataObj = nested
        } else if root["item"] != nil {
            dataObj = root
        } else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Phản hồi chi tiết việc làm thiếu trường data."
            )
        }

        guard let itemDict = dataObj["item"] as? [String: Any] else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Phản hồi chi tiết việc làm thiếu item."
            )
        }
        let item = try parseJobItem(itemDict)
        let matchStatus = dataObj.optString("match_status", defaultValue: "FOUND_CANONICAL")
        let canonicalSlug = dataObj.optNullableString("canonical_slug") ?? item.publicSlug

        var relatedItems: [PublicJobItem] = []
        if let rawRelated = dataObj["related_items"] as? [Any] {
            for elem in rawRelated {
                if let relatedDict = elem as? [String: Any] {
                    relatedItems.append(try parseJobItem(relatedDict))
                }
            }
        }

        return PublicJobDetailResult(
            schemaVersion: schemaVersion,
            matchStatus: matchStatus,
            canonicalSlug: canonicalSlug,
            item: item,
            relatedItems: relatedItems
        )
    }

    public static func parseQuickApplyResponse(_ data: Data, statusCode: Int) throws -> PublicQuickApplyResponse {
        guard let root = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] else {
            throw PublicQuickApplyError(
                statusCode: statusCode,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Phản hồi ứng tuyển không hợp lệ."
            )
        }
        let dataObj = (root["data"] as? [String: Any]) ?? root
        let status = dataObj.optString("status", defaultValue: "ACCEPTED")
        let applicationId = dataObj.optString("application_id")
        guard !applicationId.isEmpty else {
            throw PublicQuickApplyError(
                statusCode: statusCode,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Phản hồi ứng tuyển thiếu mã hồ sơ."
            )
        }
        let submittedAt = dataObj.optString("submitted_at")
        let idempotentReplay: Bool
        if let rawReplay = dataObj["idempotent_replay"], !(rawReplay is NSNull) {
            idempotentReplay = dataObj.optBool("idempotent_replay", defaultValue: statusCode == 200)
        } else {
            idempotentReplay = (statusCode == 200)
        }

        return PublicQuickApplyResponse(
            status: status,
            applicationId: applicationId,
            submittedAt: submittedAt,
            idempotentReplay: idempotentReplay
        )
    }

    private static func containsForbiddenInternalKey(_ value: Any) -> Bool {
        if let dict = value as? [String: Any] {
            for (key, nested) in dict {
                if forbiddenInternalKeys.contains(key.lowercased()) || containsForbiddenInternalKey(nested) {
                    return true
                }
            }
        } else if let array = value as? [Any] {
            for elem in array {
                if containsForbiddenInternalKey(elem) {
                    return true
                }
            }
        }
        return false
    }

    private static func rejectForbiddenInternalKeys(in root: Any) throws {
        guard !containsForbiddenInternalKey(root) else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Dữ liệu tin tuyển dụng chứa trường nội bộ không hợp lệ."
            )
        }
    }

    private static func strictTrimmedString(_ obj: [String: Any], _ key: String) -> String? {
        guard let raw = obj[key] as? String else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func parseJobItem(_ obj: [String: Any]) throws -> PublicJobItem {
        let publicSlug = obj.optString("public_slug")
        let briefId = obj.optNullableString("brief_id") ?? obj.optNullableString("id") ?? ""
        let itemId = obj.optNullableString("id") ?? briefId
        guard !publicSlug.isEmpty, !itemId.isEmpty else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Tin tuyển dụng thiếu định danh công khai."
            )
        }

        let version = max(1, obj.optInt("version", defaultValue: 1))
        let publishedAt = obj.optString("published_at")
        let updatedAt = obj.optString("updated_at")

        guard let locObj = obj["location"] as? [String: Any] else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Tin tuyển dụng thiếu thông tin khu vực."
            )
        }
        let location = PublicJobLocation(
            provinceCode: locObj.optString("province_code"),
            provinceName: locObj.optString("province_name"),
            industrialParkCode: locObj.optString("industrial_park_code"),
            industrialParkName: locObj.optString("industrial_park_name")
        )

        guard let genObj = obj["general"] as? [String: Any] else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Tin tuyển dụng thiếu thông tin chung."
            )
        }
        let laborTypes: [PublicJobLaborType] = genObj.optObjectArray("labor_types").compactMap { ltObj in
            let key = ltObj.optString("labor_type_key", "key")
            let name = ltObj.optString("display_name", "name", defaultValue: key)
            guard !key.isEmpty, !name.isEmpty else { return nil }
            return PublicJobLaborType(laborTypeKey: key, displayName: name)
        }
        let customerName = genObj.optString("customer_name")
        guard !customerName.isEmpty else {
            throw PublicQuickApplyError(
                statusCode: 0,
                code: "PUBLIC_JOBS_UNAVAILABLE",
                messageVi: "Tin tuyển dụng thiếu tên doanh nghiệp."
            )
        }
        let general = PublicJobGeneral(
            customerName: customerName,
            investmentOrigin: genObj.optNullableString("investment_origin"),
            manufacturingIndustry: genObj.optNullableString("manufacturing_industry"),
            jobDescription: genObj.optString("job_description"),
            environmentTypes: genObj.optStringArray("environment_types"),
            workPostures: genObj.optStringArray("work_postures"),
            shiftPattern: genObj.optString("shift_pattern", defaultValue: "OTHER"),
            shiftDetails: genObj.optNullableString("shift_details"),
            laborTypes: laborTypes,
            supplyScheduleText: genObj.optNullableString("supply_schedule_text"),
            expectedHeadcount: genObj.optNullableInt("expected_headcount")
        )

        let candObj = (obj["candidate"] as? [String: Any]) ?? [:]
        let genderRequirement = candObj.optString("gender_requirement", defaultValue: "ANY")
        let defaultGenderLabel = RecruitmentPostContract.genderRequirementLabels[genderRequirement]
            ?? RecruitmentPostContract.unprovidedLabel
        let candidate = PublicJobCandidate(
            ageMin: candObj.optNullableInt("age_min"),
            ageMax: candObj.optNullableInt("age_max"),
            genderRequirement: genderRequirement,
            genderLabel: candObj.optString("gender_label", defaultValue: defaultGenderLabel),
            educationRequirement: candObj.optString("education_requirement", defaultValue: "NONE"),
            experienceRequired: candObj.optBool("experience_required", defaultValue: false),
            experienceDetails: candObj.optNullableString("experience_details"),
            acceptFormerCustomerWorkers: candObj.optBool("accept_former_customer_workers", defaultValue: false),
            entryAssessmentText: candObj.optNullableString("entry_assessment_text"),
            otherRequirementsText: candObj.optNullableString("other_requirements_text")
        )

        let compensation: RecruitmentPostCompensationSection
        if let compObj = obj["compensation"] as? [String: Any] {
            compensation = try parseNormalizedCompensation(compObj)
        } else {
            compensation = RecruitmentPostCompensationSection()
        }

        let documents: RecruitmentPostDocumentsSection
        if let docObj = obj["documents"] as? [String: Any] {
            documents = try parseNormalizedDocuments(docObj)
        } else {
            documents = RecruitmentPostDocumentsSection()
        }

        return PublicJobItem(
            itemId: itemId,
            briefId: briefId.isEmpty ? itemId : briefId,
            publicSlug: publicSlug,
            version: version,
            publishedAt: publishedAt,
            updatedAt: updatedAt,
            location: location,
            general: general,
            candidate: candidate,
            compensation: compensation,
            documents: documents,
            contactPhone: strictTrimmedString(obj, "contact_phone"),
            contactName: strictTrimmedString(obj, "contact_name"),
            contactRole: strictTrimmedString(obj, "contact_role")
        )
    }

    private static func parseNormalizedCompensation(_ rawObj: [String: Any]) throws -> RecruitmentPostCompensationSection {
        var normalized: [String: Any] = [:]
        for key in compensationNullableKeys {
            normalized[key] = rawObj[key] ?? NSNull()
        }
        for key in compensationBoolKeys {
            normalized[key] = rawObj[key] ?? false
        }
        return try RecruitmentPostContract.parseCompensationSection(normalized)
    }

    private static func parseNormalizedDocuments(_ rawObj: [String: Any]) throws -> RecruitmentPostDocumentsSection {
        var normalized: [String: Any] = [:]
        for key in documentsBoolKeys {
            normalized[key] = rawObj[key] ?? false
        }
        normalized["other_documents_text"] = rawObj["other_documents_text"] ?? NSNull()
        return try RecruitmentPostContract.parseDocumentsSection(normalized)
    }

    private static func parseFacets(
        _ facetsObj: [String: Any]?,
        fallbackTotalCount: Int
    ) -> PublicJobsFacets {
        guard let facetsObj else {
            return PublicJobsFacets(totalPublishedCount: fallbackTotalCount)
        }
        let totalPublished = max(0, facetsObj.optInt("total_published_count", defaultValue: fallbackTotalCount))
        let provinces: [PublicJobProvinceFacet] = facetsObj.optObjectArray("provinces").compactMap { obj in
            let code = obj.optString("province_code")
            let name = obj.optString("display_name", defaultValue: code)
            guard !code.isEmpty else { return nil }
            return PublicJobProvinceFacet(
                provinceCode: code,
                displayName: name,
                jobCount: max(0, obj.optInt("job_count", defaultValue: 0))
            )
        }
        let parks: [PublicJobIndustrialParkFacet] = facetsObj.optObjectArray("industrial_parks").compactMap { obj in
            let code = obj.optString("industrial_park_code")
            let provinceCode = obj.optString("province_code")
            let name = obj.optString("display_name", defaultValue: code)
            guard !code.isEmpty else { return nil }
            return PublicJobIndustrialParkFacet(
                industrialParkCode: code,
                provinceCode: provinceCode,
                displayName: name,
                jobCount: max(0, obj.optInt("job_count", defaultValue: 0))
            )
        }
        let laborTypes: [PublicJobLaborTypeFacet] = facetsObj.optObjectArray("labor_types").compactMap { obj in
            let key = obj.optString("labor_type_key", "key")
            let name = obj.optString("display_name", defaultValue: key)
            guard !key.isEmpty else { return nil }
            return PublicJobLaborTypeFacet(
                laborTypeKey: key,
                displayName: name,
                jobCount: max(0, obj.optInt("job_count", defaultValue: 0))
            )
        }
        return PublicJobsFacets(
            totalPublishedCount: totalPublished,
            provinces: provinces,
            industrialParks: parks,
            laborTypes: laborTypes
        )
    }

    internal static func mapHttpError(
        statusCode: Int,
        headers: [AnyHashable: Any],
        data: Data,
        defaultNotFoundCode: String
    ) -> PublicQuickApplyError {
        let root = (try? JSONSerialization.jsonObject(with: data, options: [])) as? [String: Any]
        let errObj = (root?["error"] as? [String: Any]) ?? root
        let rawCode = errObj?.optNullableString("code", "error_code")
            ?? root?.optNullableString("code", "error_code")
        let field = errObj?.optNullableString("field")
            ?? root?.optNullableString("field")
        let serverMessage = errObj?.optNullableString("message", "detail")
            ?? root?.optNullableString("message", "detail")
        let retryAfterSeconds = errObj?.optNullableInt("retry_after_seconds")
            ?? root?.optNullableInt("retry_after_seconds")
            ?? parseRetryAfterHeader(headers)

        switch statusCode {
        case 404:
            let code = (rawCode?.isEmpty == false ? rawCode! : defaultNotFoundCode)
            let msg = defaultNotFoundCode == "APPLICATION_JOB_UNAVAILABLE"
                ? "Tin tuyển dụng hiện không còn nhận hồ sơ hoặc đã đóng."
                : "Không tìm thấy tin tuyển dụng này."
            return PublicQuickApplyError(
                statusCode: statusCode,
                code: code,
                field: field,
                retryAfterSeconds: retryAfterSeconds,
                messageVi: msg
            )

        case 400, 422:
            let code = (rawCode?.isEmpty == false ? rawCode! : "APPLICATION_VALIDATION_FAILED")
            let msg: String
            switch field {
            case "applicant_name":
                msg = "Họ và tên không hợp lệ (cần từ 2 đến 120 ký tự, không chứa ký tự điều khiển)."
            case "applicant_phone":
                msg = "Số điện thoại Việt Nam chưa hợp lệ (hỗ trợ đầu số 0 hoặc +84)."
            case "idempotency_key":
                msg = "Mã phiên gửi hồ sơ không hợp lệ. Vui lòng thử lại."
            default:
                msg = (serverMessage?.isEmpty == false)
                    ? serverMessage!
                    : "Thông tin ứng tuyển chưa hợp lệ. Vui lòng kiểm tra lại."
            }
            return PublicQuickApplyError(
                statusCode: statusCode,
                code: code,
                field: field,
                retryAfterSeconds: retryAfterSeconds,
                messageVi: msg
            )

        case 429:
            let code = (rawCode?.isEmpty == false ? rawCode! : "RATE_LIMITED")
            let msg: String
            if let retryAfterSeconds, retryAfterSeconds > 0 {
                msg = "Bạn đã gửi quá nhiều yêu cầu. Vui lòng thử lại sau \(retryAfterSeconds) giây."
            } else {
                msg = "Bạn đã gửi quá nhiều yêu cầu. Vui lòng đợi ít phút rồi thử lại."
            }
            return PublicQuickApplyError(
                statusCode: statusCode,
                code: code,
                field: field,
                retryAfterSeconds: retryAfterSeconds,
                messageVi: msg
            )

        case 500...599:
            let code = (rawCode?.isEmpty == false ? rawCode! : "PUBLIC_JOBS_UNAVAILABLE")
            return PublicQuickApplyError(
                statusCode: statusCode,
                code: code,
                field: field,
                retryAfterSeconds: retryAfterSeconds,
                messageVi: (serverMessage?.isEmpty == false)
                    ? serverMessage!
                    : "Hệ thống tuyển dụng công khai tạm thời bận. Vui lòng thử lại sau."
            )

        default:
            let code = (rawCode?.isEmpty == false ? rawCode! : "PUBLIC_JOBS_UNAVAILABLE")
            return PublicQuickApplyError(
                statusCode: statusCode,
                code: code,
                field: field,
                retryAfterSeconds: retryAfterSeconds,
                messageVi: (serverMessage?.isEmpty == false)
                    ? serverMessage!
                    : "Không thể kết nối cổng việc làm lúc này (HTTP \(statusCode))."
            )
        }
    }

    private static func parseRetryAfterHeader(_ headers: [AnyHashable: Any]) -> Int? {
        for (rawKey, rawVal) in headers {
            guard let key = rawKey as? String, key.lowercased() == "retry-after" else { continue }
            if let intVal = rawVal as? Int {
                return max(0, intVal)
            }
            if let strVal = rawVal as? String,
               let parsed = Int(strVal.trimmingCharacters(in: .whitespacesAndNewlines)) {
                return max(0, parsed)
            }
        }
        return nil
    }
}
