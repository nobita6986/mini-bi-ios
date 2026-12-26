import CoreFoundation
import Foundation

public struct RecruitmentPostProjectSummary: Equatable, Sendable {
    public let projectId: String
    public let displayName: String

    public init(projectId: String, displayName: String) {
        self.projectId = projectId
        self.displayName = displayName
    }
}

public struct RecruitmentPostIndustrialParkSummary: Identifiable, Equatable, Sendable {
    public var id: String { industrialParkId }
    public let industrialParkId: String
    public let industrialParkCode: String
    public let displayName: String
    public let active: Bool
    public var jobCount: Int

    public var formattedLabel: String {
        "\(displayName) (\(jobCount))"
    }

    public init(
        industrialParkId: String,
        industrialParkCode: String,
        displayName: String,
        active: Bool,
        jobCount: Int = 0
    ) {
        self.industrialParkId = industrialParkId
        self.industrialParkCode = industrialParkCode
        self.displayName = displayName
        self.active = active
        self.jobCount = jobCount
    }
}

public struct RecruitmentPostProvinceSummary: Equatable, Sendable {
    public let provinceId: String
    public let provinceCode: String
    public let displayName: String

    public init(provinceId: String, provinceCode: String, displayName: String) {
        self.provinceId = provinceId
        self.provinceCode = provinceCode
        self.displayName = displayName
    }
}

public struct RecruitmentPostLaborTypeSummary: Identifiable, Equatable, Sendable {
    public var id: String { laborTypeKey }
    public let laborTypeKey: String
    public let displayName: String
    public var jobCount: Int

    public var formattedLabel: String {
        "\(displayName) (\(jobCount))"
    }

    public init(laborTypeKey: String, displayName: String, jobCount: Int = 0) {
        self.laborTypeKey = laborTypeKey
        self.displayName = displayName
        self.jobCount = jobCount
    }
}

public struct RecruitmentPostGeneralSection: Equatable, Sendable {
    public let customerName: String
    public let investmentOrigin: String?
    public let manufacturingIndustry: String?
    public let jobDescription: String
    public let environmentTypes: [String]
    public let workPostures: [String]
    public let shiftPattern: String
    public let shiftDetails: String?
    public let managerName: String
    public let managerPhone: String
    public let laborTypes: [RecruitmentPostLaborTypeSummary]
    public let supplyScheduleText: String?
    public let expectedHeadcount: Int?
}

public struct RecruitmentPostCandidateSection: Equatable, Sendable {
    public let ageMin: Int?
    public let ageMax: Int?
    public let genderRequirement: String
    public let educationRequirement: String
    public let experienceRequired: Bool
    public let experienceDetails: String?
    public let acceptFormerCustomerWorkers: Bool
    public let entryAssessmentText: String?
    public let otherRequirementsText: String?
}

public struct RecruitmentPostCompensationSection: Equatable, Sendable {
    public let baseSalaryVnd: String?
    public let baseSalaryConditions: String?
    public let attendanceBonusVnd: String?
    public let attendanceBonusConditions: String?
    public let livingAllowanceVnd: String?
    public let livingAllowanceConditions: String?
    public let seniorityAllowanceVnd: String?
    public let seniorityAllowanceConditions: String?
    public let eyesightAllowanceVnd: String?
    public let eyesightAllowanceConditions: String?
    public let otherAllowanceText: String?
    public let averageIncomeMinVnd: String?
    public let averageIncomeMaxVnd: String?
    public let salaryPaymentSchedule: String?
    public let salaryAdvanceAvailable: Bool
    public let salaryAdvanceAmountVnd: String?
    public let salaryAdvanceSchedule: String?
    public let weeklySalaryAvailable: Bool
    public let weeklySalaryPaymentSchedule: String?
    public let dayShift8hVnd: String?
    public let dayShift11hVnd: String?
    public let nightShift8hVnd: String?
    public let nightShift11hVnd: String?
    public let sundayDay11hVnd: String?
    public let sundayNight11hVnd: String?
    public let holidayDay11hVnd: String?
    public let holidayNight11hVnd: String?
    public let ppeProvided: Bool
    public let ppeDetails: String?
    public let otherBenefits: String?

    public init(
        baseSalaryVnd: String? = nil,
        baseSalaryConditions: String? = nil,
        attendanceBonusVnd: String? = nil,
        attendanceBonusConditions: String? = nil,
        livingAllowanceVnd: String? = nil,
        livingAllowanceConditions: String? = nil,
        seniorityAllowanceVnd: String? = nil,
        seniorityAllowanceConditions: String? = nil,
        eyesightAllowanceVnd: String? = nil,
        eyesightAllowanceConditions: String? = nil,
        otherAllowanceText: String? = nil,
        averageIncomeMinVnd: String? = nil,
        averageIncomeMaxVnd: String? = nil,
        salaryPaymentSchedule: String? = nil,
        salaryAdvanceAvailable: Bool = false,
        salaryAdvanceAmountVnd: String? = nil,
        salaryAdvanceSchedule: String? = nil,
        weeklySalaryAvailable: Bool = false,
        weeklySalaryPaymentSchedule: String? = nil,
        dayShift8hVnd: String? = nil,
        dayShift11hVnd: String? = nil,
        nightShift8hVnd: String? = nil,
        nightShift11hVnd: String? = nil,
        sundayDay11hVnd: String? = nil,
        sundayNight11hVnd: String? = nil,
        holidayDay11hVnd: String? = nil,
        holidayNight11hVnd: String? = nil,
        ppeProvided: Bool = false,
        ppeDetails: String? = nil,
        otherBenefits: String? = nil
    ) {
        self.baseSalaryVnd = baseSalaryVnd
        self.baseSalaryConditions = baseSalaryConditions
        self.attendanceBonusVnd = attendanceBonusVnd
        self.attendanceBonusConditions = attendanceBonusConditions
        self.livingAllowanceVnd = livingAllowanceVnd
        self.livingAllowanceConditions = livingAllowanceConditions
        self.seniorityAllowanceVnd = seniorityAllowanceVnd
        self.seniorityAllowanceConditions = seniorityAllowanceConditions
        self.eyesightAllowanceVnd = eyesightAllowanceVnd
        self.eyesightAllowanceConditions = eyesightAllowanceConditions
        self.otherAllowanceText = otherAllowanceText
        self.averageIncomeMinVnd = averageIncomeMinVnd
        self.averageIncomeMaxVnd = averageIncomeMaxVnd
        self.salaryPaymentSchedule = salaryPaymentSchedule
        self.salaryAdvanceAvailable = salaryAdvanceAvailable
        self.salaryAdvanceAmountVnd = salaryAdvanceAmountVnd
        self.salaryAdvanceSchedule = salaryAdvanceSchedule
        self.weeklySalaryAvailable = weeklySalaryAvailable
        self.weeklySalaryPaymentSchedule = weeklySalaryPaymentSchedule
        self.dayShift8hVnd = dayShift8hVnd
        self.dayShift11hVnd = dayShift11hVnd
        self.nightShift8hVnd = nightShift8hVnd
        self.nightShift11hVnd = nightShift11hVnd
        self.sundayDay11hVnd = sundayDay11hVnd
        self.sundayNight11hVnd = sundayNight11hVnd
        self.holidayDay11hVnd = holidayDay11hVnd
        self.holidayNight11hVnd = holidayNight11hVnd
        self.ppeProvided = ppeProvided
        self.ppeDetails = ppeDetails
        self.otherBenefits = otherBenefits
    }
}

public struct RecruitmentPostDocumentsSection: Equatable, Sendable {
    public let requireOriginalCccdAndCopy: Bool
    public let requireCertifiedResume: Bool
    public let requireHealthCertificateWithin6Months: Bool
    public let requirePhoto3x4: Bool
    public let requireDegreeOrCertificate: Bool
    public let requireSocialInsuranceBook: Bool
    public let requireOtherDocuments: Bool
    public let otherDocumentsText: String?

    public init(
        requireOriginalCccdAndCopy: Bool = false,
        requireCertifiedResume: Bool = false,
        requireHealthCertificateWithin6Months: Bool = false,
        requirePhoto3x4: Bool = false,
        requireDegreeOrCertificate: Bool = false,
        requireSocialInsuranceBook: Bool = false,
        requireOtherDocuments: Bool = false,
        otherDocumentsText: String? = nil
    ) {
        self.requireOriginalCccdAndCopy = requireOriginalCccdAndCopy
        self.requireCertifiedResume = requireCertifiedResume
        self.requireHealthCertificateWithin6Months = requireHealthCertificateWithin6Months
        self.requirePhoto3x4 = requirePhoto3x4
        self.requireDegreeOrCertificate = requireDegreeOrCertificate
        self.requireSocialInsuranceBook = requireSocialInsuranceBook
        self.requireOtherDocuments = requireOtherDocuments
        self.otherDocumentsText = otherDocumentsText
    }
}

public struct RecruitmentPostAllowedActions: Equatable, Sendable {
    public let canEdit: Bool
    public let canWithdraw: Bool
}

public struct RecruitmentPostItem: Equatable, Identifiable, Sendable {
    public var id: String { briefId }
    public let briefId: String
    public let version: Int
    public let status: String
    public let project: RecruitmentPostProjectSummary
    public let industrialPark: RecruitmentPostIndustrialParkSummary
    public let province: RecruitmentPostProvinceSummary
    public let publishedAt: String
    public let updatedAt: String
    public let withdrawnAt: String?
    public let createdByDisplayName: String
    public let updatedByDisplayName: String
    public let withdrawnByDisplayName: String?
    public let general: RecruitmentPostGeneralSection
    public let candidate: RecruitmentPostCandidateSection
    public let compensation: RecruitmentPostCompensationSection
    public let documents: RecruitmentPostDocumentsSection
    public let allowedActions: RecruitmentPostAllowedActions
}

public struct RecruitmentPostProvinceOption: Identifiable, Equatable, Sendable {
    public var id: String { provinceId }
    public let provinceId: String
    public let provinceCode: String
    public let displayName: String
    public let active: Bool

    public init(provinceId: String, provinceCode: String, displayName: String, active: Bool) {
        self.provinceId = provinceId
        self.provinceCode = provinceCode
        self.displayName = displayName
        self.active = active
    }
}

public struct RecruitmentPostIndustrialParkOption: Identifiable, Equatable, Sendable {
    public var id: String { industrialParkId }
    public let industrialParkId: String
    public let industrialParkCode: String
    public let provinceId: String
    public let displayName: String
    public let active: Bool

    public init(
        industrialParkId: String,
        industrialParkCode: String,
        provinceId: String,
        displayName: String,
        active: Bool
    ) {
        self.industrialParkId = industrialParkId
        self.industrialParkCode = industrialParkCode
        self.provinceId = provinceId
        self.displayName = displayName
        self.active = active
    }
}

public struct RecruitmentPostLaborTypeOption: Identifiable, Equatable, Sendable {
    public var id: String { laborTypeKey }
    public let laborTypeKey: String
    public let displayName: String
    public let active: Bool

    public init(laborTypeKey: String, displayName: String, active: Bool) {
        self.laborTypeKey = laborTypeKey
        self.displayName = displayName
        self.active = active
    }
}

public struct RecruitmentPostContext: Equatable, Sendable {
    public let canCreate: Bool
    public let managedProjects: [RecruitmentPostProjectSummary]
    public let filterProjects: [RecruitmentPostProjectSummary]
    public let provinces: [RecruitmentPostProvinceOption]
    public let industrialParks: [RecruitmentPostIndustrialParkOption]
    public let laborTypes: [RecruitmentPostLaborTypeOption]
    public let actorPhone: String?
    public let hasActorPhoneField: Bool

    public init(
        canCreate: Bool,
        managedProjects: [RecruitmentPostProjectSummary],
        filterProjects: [RecruitmentPostProjectSummary],
        provinces: [RecruitmentPostProvinceOption],
        industrialParks: [RecruitmentPostIndustrialParkOption],
        laborTypes: [RecruitmentPostLaborTypeOption],
        actorPhone: String? = nil,
        hasActorPhoneField: Bool = false
    ) {
        self.canCreate = canCreate
        self.managedProjects = managedProjects
        self.filterProjects = filterProjects
        self.provinces = provinces
        self.industrialParks = industrialParks
        self.laborTypes = laborTypes
        let trimmedActorPhone = actorPhone?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.actorPhone = (trimmedActorPhone?.isEmpty == false) ? trimmedActorPhone : nil
        self.hasActorPhoneField = hasActorPhoneField
    }
}

public struct RecruitmentPostMutationResult: Equatable, Sendable {
    public let post: RecruitmentPostItem
    public let changed: Bool
    public let replayed: Bool

    public init(post: RecruitmentPostItem, changed: Bool, replayed: Bool) {
        self.post = post
        self.changed = changed
        self.replayed = replayed
    }
}

public struct RecruitmentPostContentDraft: Equatable, Sendable {
    // 1. General
    public var customerName: String = ""
    public var investmentOrigin: String = ""
    public var manufacturingIndustry: String = ""
    public var jobDescription: String = ""
    public var environmentTypes: [String] = []
    public var workPostures: [String] = []
    public var shiftPattern: String = "TWO_SHIFTS"
    public var shiftDetails: String = ""
    public var managerName: String = ""
    public var managerPhone: String = ""
    public var laborTypeKeys: [String] = []
    public var supplyScheduleText: String = ""
    public var expectedHeadcountText: String = ""

    // 2. Candidate
    public var ageMinText: String = ""
    public var ageMaxText: String = ""
    public var genderRequirement: String = "ANY"
    public var educationRequirement: String = "NONE"
    public var experienceRequired: Bool = false
    public var experienceDetails: String = ""
    public var acceptFormerCustomerWorkers: Bool = true
    public var entryAssessmentText: String = ""
    public var otherRequirementsText: String = ""

    // 3. Compensation
    public var baseSalaryVnd: String = ""
    public var baseSalaryConditions: String = ""
    public var attendanceBonusVnd: String = ""
    public var attendanceBonusConditions: String = ""
    public var livingAllowanceVnd: String = ""
    public var livingAllowanceConditions: String = ""
    public var seniorityAllowanceVnd: String = ""
    public var seniorityAllowanceConditions: String = ""
    public var eyesightAllowanceVnd: String = ""
    public var eyesightAllowanceConditions: String = ""
    public var otherAllowanceText: String = ""
    public var averageIncomeMinVnd: String = ""
    public var averageIncomeMaxVnd: String = ""
    public var salaryPaymentSchedule: String = ""
    public var salaryAdvanceAvailable: Bool = false
    public var salaryAdvanceAmountVnd: String = ""
    public var salaryAdvanceSchedule: String = ""
    public var weeklySalaryAvailable: Bool = false
    public var weeklySalaryPaymentSchedule: String = ""
    public var dayShift8hVnd: String = ""
    public var dayShift11hVnd: String = ""
    public var nightShift8hVnd: String = ""
    public var nightShift11hVnd: String = ""
    public var sundayDay11hVnd: String = ""
    public var sundayNight11hVnd: String = ""
    public var holidayDay11hVnd: String = ""
    public var holidayNight11hVnd: String = ""
    public var ppeProvided: Bool = false
    public var ppeDetails: String = ""
    public var otherBenefits: String = ""

    // 4. Documents
    public var requireOriginalCccdAndCopy: Bool = true
    public var requireCertifiedResume: Bool = false
    public var requireHealthCertificateWithin6Months: Bool = false
    public var requirePhoto3x4: Bool = false
    public var requireDegreeOrCertificate: Bool = false
    public var requireSocialInsuranceBook: Bool = false
    public var requireOtherDocuments: Bool = false
    public var otherDocumentsText: String = ""

    public init() {}

    public static func empty(
        defaultManagerName: String = "",
        defaultLaborTypeKey: String? = nil
    ) -> RecruitmentPostContentDraft {
        var draft = RecruitmentPostContentDraft()
        draft.managerName = defaultManagerName.trimmingCharacters(in: .whitespacesAndNewlines)
        if let key = defaultLaborTypeKey?.trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty {
            draft.laborTypeKeys = [key]
        }
        return draft
    }

    public static func fromItem(_ item: RecruitmentPostItem) -> RecruitmentPostContentDraft {
        var d = RecruitmentPostContentDraft()
        let g = item.general
        d.customerName = g.customerName
        d.investmentOrigin = g.investmentOrigin ?? ""
        d.manufacturingIndustry = g.manufacturingIndustry ?? ""
        d.jobDescription = g.jobDescription
        d.environmentTypes = g.environmentTypes
        d.workPostures = g.workPostures
        d.shiftPattern = g.shiftPattern
        d.shiftDetails = g.shiftDetails ?? ""
        d.managerName = g.managerName
        d.managerPhone = g.managerPhone
        d.laborTypeKeys = g.laborTypes.map(\.laborTypeKey)
        d.supplyScheduleText = g.supplyScheduleText ?? ""
        d.expectedHeadcountText = g.expectedHeadcount.map(String.init) ?? ""

        let c = item.candidate
        d.ageMinText = c.ageMin.map(String.init) ?? ""
        d.ageMaxText = c.ageMax.map(String.init) ?? ""
        d.genderRequirement = c.genderRequirement
        d.educationRequirement = c.educationRequirement
        d.experienceRequired = c.experienceRequired
        d.experienceDetails = c.experienceDetails ?? ""
        d.acceptFormerCustomerWorkers = c.acceptFormerCustomerWorkers
        d.entryAssessmentText = c.entryAssessmentText ?? ""
        d.otherRequirementsText = c.otherRequirementsText ?? ""

        let comp = item.compensation
        d.baseSalaryVnd = comp.baseSalaryVnd ?? ""
        d.baseSalaryConditions = comp.baseSalaryConditions ?? ""
        d.attendanceBonusVnd = comp.attendanceBonusVnd ?? ""
        d.attendanceBonusConditions = comp.attendanceBonusConditions ?? ""
        d.livingAllowanceVnd = comp.livingAllowanceVnd ?? ""
        d.livingAllowanceConditions = comp.livingAllowanceConditions ?? ""
        d.seniorityAllowanceVnd = comp.seniorityAllowanceVnd ?? ""
        d.seniorityAllowanceConditions = comp.seniorityAllowanceConditions ?? ""
        d.eyesightAllowanceVnd = comp.eyesightAllowanceVnd ?? ""
        d.eyesightAllowanceConditions = comp.eyesightAllowanceConditions ?? ""
        d.otherAllowanceText = comp.otherAllowanceText ?? ""
        d.averageIncomeMinVnd = comp.averageIncomeMinVnd ?? ""
        d.averageIncomeMaxVnd = comp.averageIncomeMaxVnd ?? ""
        d.salaryPaymentSchedule = comp.salaryPaymentSchedule ?? ""
        d.salaryAdvanceAvailable = comp.salaryAdvanceAvailable
        d.salaryAdvanceAmountVnd = comp.salaryAdvanceAmountVnd ?? ""
        d.salaryAdvanceSchedule = comp.salaryAdvanceSchedule ?? ""
        d.weeklySalaryAvailable = comp.weeklySalaryAvailable
        d.weeklySalaryPaymentSchedule = comp.weeklySalaryPaymentSchedule ?? ""
        d.dayShift8hVnd = comp.dayShift8hVnd ?? ""
        d.dayShift11hVnd = comp.dayShift11hVnd ?? ""
        d.nightShift8hVnd = comp.nightShift8hVnd ?? ""
        d.nightShift11hVnd = comp.nightShift11hVnd ?? ""
        d.sundayDay11hVnd = comp.sundayDay11hVnd ?? ""
        d.sundayNight11hVnd = comp.sundayNight11hVnd ?? ""
        d.holidayDay11hVnd = comp.holidayDay11hVnd ?? ""
        d.holidayNight11hVnd = comp.holidayNight11hVnd ?? ""
        d.ppeProvided = comp.ppeProvided
        d.ppeDetails = comp.ppeDetails ?? ""
        d.otherBenefits = comp.otherBenefits ?? ""

        let doc = item.documents
        d.requireOriginalCccdAndCopy = doc.requireOriginalCccdAndCopy
        d.requireCertifiedResume = doc.requireCertifiedResume
        d.requireHealthCertificateWithin6Months = doc.requireHealthCertificateWithin6Months
        d.requirePhoto3x4 = doc.requirePhoto3x4
        d.requireDegreeOrCertificate = doc.requireDegreeOrCertificate
        d.requireSocialInsuranceBook = doc.requireSocialInsuranceBook
        d.requireOtherDocuments = doc.requireOtherDocuments
        d.otherDocumentsText = doc.otherDocumentsText ?? ""
        return d
    }

    private static func trimOrEmpty(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func nullableStr(_ raw: String) -> Any {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? NSNull() : trimmed
    }

    private static func cleanVndDigits(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ".", with: "")
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
    }

    private static func nullableVnd(_ raw: String) -> Any {
        let cleaned = cleanVndDigits(raw)
        return cleaned.isEmpty ? NSNull() : cleaned
    }

    private static func nullableInt(_ raw: String) -> Any {
        let cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, let val = Int(cleaned) else { return NSNull() }
        return val
    }

    public func validateLocal() -> String? {
        if Self.trimOrEmpty(customerName).isEmpty {
            return "Vui lòng nhập tên khách hàng / nhà máy."
        }
        if Self.trimOrEmpty(jobDescription).isEmpty {
            return "Vui lòng nhập mô tả công việc."
        }
        if Self.trimOrEmpty(managerName).isEmpty {
            return "Vui lòng nhập tên quản lý phụ trách."
        }
        let phone = Self.trimOrEmpty(managerPhone)
        let phoneDigits = phone.filter(\.isNumber)
        if phoneDigits.count < 6 || !RecruitmentPostContract.isValidManagerPhone(phone) {
            return "Số điện thoại quản lý không hợp lệ (tối thiểu 6 chữ số)."
        }
        if laborTypeKeys.map(Self.trimOrEmpty).filter({ !$0.isEmpty }).isEmpty {
            return "Vui lòng chọn ít nhất một hình thức lao động."
        }
        if shiftPattern == "OTHER" && Self.trimOrEmpty(shiftDetails).isEmpty {
            return "Vui lòng mô tả chi tiết ca làm việc khi chọn Khác."
        }

        let headStr = Self.trimOrEmpty(expectedHeadcountText)
        if !headStr.isEmpty {
            guard let count = Int(headStr),
                  count >= 0,
                  count <= RecruitmentPostContract.maxExpectedHeadcount else {
                return "Số lượng dự kiến phải là số nguyên không âm (<= 1.000.000)."
            }
        }

        var parsedAgeMin: Int?
        var parsedAgeMax: Int?
        let ageMinStr = Self.trimOrEmpty(ageMinText)
        if !ageMinStr.isEmpty {
            guard let v = Int(ageMinStr),
                  v >= RecruitmentPostContract.ageMin,
                  v <= RecruitmentPostContract.ageMax else {
                return "Độ tuổi tối thiểu phải từ \(RecruitmentPostContract.ageMin) đến \(RecruitmentPostContract.ageMax)."
            }
            parsedAgeMin = v
        }
        let ageMaxStr = Self.trimOrEmpty(ageMaxText)
        if !ageMaxStr.isEmpty {
            guard let v = Int(ageMaxStr),
                  v >= RecruitmentPostContract.ageMin,
                  v <= RecruitmentPostContract.ageMax else {
                return "Độ tuổi tối đa phải từ \(RecruitmentPostContract.ageMin) đến \(RecruitmentPostContract.ageMax)."
            }
            parsedAgeMax = v
        }
        if let minAge = parsedAgeMin, let maxAge = parsedAgeMax, maxAge < minAge {
            return "Độ tuổi tối đa không được nhỏ hơn độ tuổi tối thiểu."
        }
        if experienceRequired && Self.trimOrEmpty(experienceDetails).isEmpty {
            return "Vui lòng nhập chi tiết kinh nghiệm khi yêu cầu kinh nghiệm."
        }

        let vndPairs: [(label: String, raw: String)] = [
            ("Lương cơ bản", baseSalaryVnd),
            ("Thưởng chuyên cần", attendanceBonusVnd),
            ("Phụ cấp sinh hoạt", livingAllowanceVnd),
            ("Phụ cấp thâm niên", seniorityAllowanceVnd),
            ("Phụ cấp thị lực", eyesightAllowanceVnd),
            ("Thu nhập TB tối thiểu", averageIncomeMinVnd),
            ("Thu nhập TB tối đa", averageIncomeMaxVnd),
            ("Mức ứng lương", salaryAdvanceAvailable ? salaryAdvanceAmountVnd : ""),
            ("Đơn giá ca ngày 8h", dayShift8hVnd),
            ("Đơn giá ca ngày 11h", dayShift11hVnd),
            ("Đơn giá ca đêm 8h", nightShift8hVnd),
            ("Đơn giá ca đêm 11h", nightShift11hVnd),
            ("Đơn giá CN ngày 11h", sundayDay11hVnd),
            ("Đơn giá CN đêm 11h", sundayNight11hVnd),
            ("Đơn giá Lễ ngày 11h", holidayDay11hVnd),
            ("Đơn giá Lễ đêm 11h", holidayNight11hVnd)
        ]
        for pair in vndPairs {
            let cleaned = Self.cleanVndDigits(pair.raw)
            if !cleaned.isEmpty && !RecruitmentPostContract.isValidVndAmountString(cleaned) {
                return "\(pair.label) phải là số nguyên VND hợp lệ."
            }
        }
        let minIncome = Self.cleanVndDigits(averageIncomeMinVnd)
        let maxIncome = Self.cleanVndDigits(averageIncomeMaxVnd)
        if !minIncome.isEmpty && !maxIncome.isEmpty && RecruitmentPostContract.compareVndStrings(maxIncome, minIncome) < 0 {
            return "Thu nhập trung bình tối đa không được nhỏ hơn tối thiểu."
        }
        if requireOtherDocuments && Self.trimOrEmpty(otherDocumentsText).isEmpty {
            return "Vui lòng mô tả giấy tờ khác khi bật Yêu cầu giấy tờ khác."
        }
        return nil
    }

    public func toWireContentDictionary() -> [String: Any] {
        let sortedEnvs = Array(Set(environmentTypes.map(Self.trimOrEmpty).filter { !$0.isEmpty })).sorted()
        let sortedPostures = Array(Set(workPostures.map(Self.trimOrEmpty).filter { !$0.isEmpty })).sorted()
        let sortedLaborKeys = Array(Set(laborTypeKeys.map(Self.trimOrEmpty).filter { !$0.isEmpty })).sorted()

        let general: [String: Any] = [
            "customer_name": Self.trimOrEmpty(customerName),
            "investment_origin": Self.nullableStr(investmentOrigin),
            "manufacturing_industry": Self.nullableStr(manufacturingIndustry),
            "job_description": Self.trimOrEmpty(jobDescription),
            "environment_types": sortedEnvs,
            "work_postures": sortedPostures,
            "shift_pattern": Self.trimOrEmpty(shiftPattern),
            "shift_details": Self.nullableStr(shiftDetails),
            "manager_name": Self.trimOrEmpty(managerName),
            "manager_phone": Self.trimOrEmpty(managerPhone),
            "labor_type_keys": sortedLaborKeys,
            "supply_schedule_text": Self.nullableStr(supplyScheduleText),
            "expected_headcount": Self.nullableInt(expectedHeadcountText)
        ]

        let candidate: [String: Any] = [
            "age_min": Self.nullableInt(ageMinText),
            "age_max": Self.nullableInt(ageMaxText),
            "gender_requirement": Self.trimOrEmpty(genderRequirement),
            "education_requirement": Self.trimOrEmpty(educationRequirement),
            "experience_required": experienceRequired,
            "experience_details": experienceRequired ? Self.nullableStr(experienceDetails) : NSNull(),
            "accept_former_customer_workers": acceptFormerCustomerWorkers,
            "entry_assessment_text": Self.nullableStr(entryAssessmentText),
            "other_requirements_text": Self.nullableStr(otherRequirementsText)
        ]

        let compensation: [String: Any] = [
            "base_salary_vnd": Self.nullableVnd(baseSalaryVnd),
            "base_salary_conditions": Self.nullableStr(baseSalaryConditions),
            "attendance_bonus_vnd": Self.nullableVnd(attendanceBonusVnd),
            "attendance_bonus_conditions": Self.nullableStr(attendanceBonusConditions),
            "living_allowance_vnd": Self.nullableVnd(livingAllowanceVnd),
            "living_allowance_conditions": Self.nullableStr(livingAllowanceConditions),
            "seniority_allowance_vnd": Self.nullableVnd(seniorityAllowanceVnd),
            "seniority_allowance_conditions": Self.nullableStr(seniorityAllowanceConditions),
            "eyesight_allowance_vnd": Self.nullableVnd(eyesightAllowanceVnd),
            "eyesight_allowance_conditions": Self.nullableStr(eyesightAllowanceConditions),
            "other_allowance_text": Self.nullableStr(otherAllowanceText),
            "average_income_min_vnd": Self.nullableVnd(averageIncomeMinVnd),
            "average_income_max_vnd": Self.nullableVnd(averageIncomeMaxVnd),
            "salary_payment_schedule": Self.nullableStr(salaryPaymentSchedule),
            "salary_advance_available": salaryAdvanceAvailable,
            "salary_advance_amount_vnd": salaryAdvanceAvailable ? Self.nullableVnd(salaryAdvanceAmountVnd) : NSNull(),
            "salary_advance_schedule": salaryAdvanceAvailable ? Self.nullableStr(salaryAdvanceSchedule) : NSNull(),
            "weekly_salary_available": weeklySalaryAvailable,
            "weekly_salary_payment_schedule": weeklySalaryAvailable ? Self.nullableStr(weeklySalaryPaymentSchedule) : NSNull(),
            "day_shift_8h_vnd": Self.nullableVnd(dayShift8hVnd),
            "day_shift_11h_vnd": Self.nullableVnd(dayShift11hVnd),
            "night_shift_8h_vnd": Self.nullableVnd(nightShift8hVnd),
            "night_shift_11h_vnd": Self.nullableVnd(nightShift11hVnd),
            "sunday_day_11h_vnd": Self.nullableVnd(sundayDay11hVnd),
            "sunday_night_11h_vnd": Self.nullableVnd(sundayNight11hVnd),
            "holiday_day_11h_vnd": Self.nullableVnd(holidayDay11hVnd),
            "holiday_night_11h_vnd": Self.nullableVnd(holidayNight11hVnd),
            "ppe_provided": ppeProvided,
            "ppe_details": Self.nullableStr(ppeDetails),
            "other_benefits": Self.nullableStr(otherBenefits)
        ]

        let documents: [String: Any] = [
            "require_original_cccd_and_copy": requireOriginalCccdAndCopy,
            "require_certified_resume": requireCertifiedResume,
            "require_health_certificate_within_6_months": requireHealthCertificateWithin6Months,
            "require_photo_3x4": requirePhoto3x4,
            "require_degree_or_certificate": requireDegreeOrCertificate,
            "require_social_insurance_book": requireSocialInsuranceBook,
            "require_other_documents": requireOtherDocuments,
            "other_documents_text": requireOtherDocuments ? Self.nullableStr(otherDocumentsText) : NSNull()
        ]

        return [
            "general": general,
            "candidate": candidate,
            "compensation": compensation,
            "documents": documents
        ]
    }
}

public struct RecruitmentPostListResult: Equatable, Sendable {
    public let items: [RecruitmentPostItem]
    public let pageSize: Int
    public let hasMore: Bool
    public let nextCursor: String?
    public let snapshotToken: String
    public let totalCount: Int?
    public let industrialParks: [RecruitmentPostIndustrialParkSummary]
    public let laborTypes: [RecruitmentPostLaborTypeSummary]

    public init(
        items: [RecruitmentPostItem],
        pageSize: Int,
        hasMore: Bool,
        nextCursor: String?,
        snapshotToken: String,
        totalCount: Int? = nil,
        industrialParks: [RecruitmentPostIndustrialParkSummary] = [],
        laborTypes: [RecruitmentPostLaborTypeSummary] = []
    ) {
        self.items = items
        self.pageSize = pageSize
        self.hasMore = hasMore
        self.nextCursor = nextCursor
        self.snapshotToken = snapshotToken
        self.totalCount = totalCount
        self.industrialParks = industrialParks
        self.laborTypes = laborTypes
    }
}

public struct RecruitmentPostCardViewModel: Equatable, Identifiable, Sendable {
    public var id: String { briefId }
    public let briefId: String
    public let version: Int
    public let projectName: String
    public let customerNameDisplay: String
    public let provinceName: String
    public let industrialParkId: String
    public let industrialParkName: String
    public let locationDisplay: String
    public let jobDescriptionDisplay: String
    public let laborTypes: [RecruitmentPostLaborTypeSummary]
    public let laborTypesDisplay: String
    public let expectedHeadcountDisplay: String
    public let genderDisplay: String
    public let ageRangeDisplay: String
    public let genderAndAgeDisplay: String
    public let baseSalaryDisplay: String
    public let incomeRangeDisplay: String
    public let baseSalaryAndIncomeDisplay: String
    public let contactPersonDisplay: String
    public let contactPhoneDisplay: String
    public let contactDisplay: String
    public let createdByDisplayName: String
    public let updatedAtDisplay: String
}

public struct RecruitmentPostDetailGeneralViewModel: Equatable, Sendable {
    public let projectName: String
    public let industrialParkName: String
    public let provinceName: String
    public let customerNameDisplay: String
    public let investmentOriginDisplay: String
    public let manufacturingIndustryDisplay: String
    public let jobDescriptionDisplay: String
    public let environmentTypesDisplay: String
    public let workPosturesDisplay: String
    public let shiftPatternDisplay: String
    public let shiftDetailsDisplay: String
    public let contactPersonDisplay: String
    public let contactPhoneDisplay: String
    public let laborTypesDisplay: String
    public let supplyScheduleTextDisplay: String
    public let expectedHeadcountDisplay: String
}

public struct RecruitmentPostDetailCandidateViewModel: Equatable, Sendable {
    public let ageFromDisplay: String
    public let ageToDisplay: String
    public let ageRangeDisplay: String
    public let genderDisplay: String
    public let minimumEducationDisplay: String
    public let experienceRequiredDisplay: String
    public let experienceDetailsDisplay: String
    public let acceptsFormerWorkersDisplay: String
    public let entryTestFormatDisplay: String
    public let otherRequirementsDisplay: String
}

public struct RecruitmentPostDetailCompensationViewModel: Equatable, Sendable {
    public let baseSalaryVndDisplay: String
    public let baseSalaryConditionsDisplay: String
    public let attendanceBonusVndDisplay: String
    public let attendanceBonusConditionsDisplay: String
    public let livingAllowanceVndDisplay: String
    public let livingAllowanceConditionsDisplay: String
    public let seniorityAllowanceVndDisplay: String
    public let seniorityAllowanceConditionsDisplay: String
    public let eyesightAllowanceVndDisplay: String
    public let eyesightAllowanceConditionsDisplay: String
    public let otherAllowanceTextDisplay: String
    public let averageIncomeMinVndDisplay: String
    public let averageIncomeMaxVndDisplay: String
    public let incomeRangeDisplay: String
    public let salaryPaymentScheduleDisplay: String
    public let salaryAdvanceAvailableDisplay: String
    public let salaryAdvanceAmountVndDisplay: String
    public let salaryAdvanceScheduleDisplay: String
    public let weeklySalaryAvailableDisplay: String
    public let weeklySalaryPaymentScheduleDisplay: String
    public let dayShift8hVndDisplay: String
    public let dayShift11hVndDisplay: String
    public let nightShift8hVndDisplay: String
    public let nightShift11hVndDisplay: String
    public let sundayDay11hVndDisplay: String
    public let sundayNight11hVndDisplay: String
    public let holidayDay11hVndDisplay: String
    public let holidayNight11hVndDisplay: String
    public let ppeProvidedDisplay: String
    public let ppeDetailsDisplay: String
    public let otherBenefitsDisplay: String
}

public struct RecruitmentPostDetailDocumentsViewModel: Equatable, Sendable {
    public let requireOriginalCccdAndCopy: Bool
    public let requireOriginalCccdAndCopyDisplay: String
    public let requireCertifiedResume: Bool
    public let requireCertifiedResumeDisplay: String
    public let requireHealthCertificateWithin6Months: Bool
    public let requireHealthCertificateWithin6MonthsDisplay: String
    public let requirePhoto3x4: Bool
    public let requirePhoto3x4Display: String
    public let requireDegreeOrCertificate: Bool
    public let requireDegreeOrCertificateDisplay: String
    public let requireSocialInsuranceBook: Bool
    public let requireSocialInsuranceBookDisplay: String
    public let requireOtherDocuments: Bool
    public let requireOtherDocumentsDisplay: String
    public let otherDocumentsTextDisplay: String
}

public struct RecruitmentPostDetailViewModel: Equatable, Sendable {
    public let briefId: String
    public let version: Int
    public let status: String
    public let createdByDisplayName: String
    public let updatedByDisplayName: String
    public let publishedAtDisplay: String
    public let updatedAtDisplay: String
    public let section1General: RecruitmentPostDetailGeneralViewModel
    public let section2CandidateRequirements: RecruitmentPostDetailCandidateViewModel
    public let section3CompensationBenefits: RecruitmentPostDetailCompensationViewModel
    public let section4ApplicationDocuments: RecruitmentPostDetailDocumentsViewModel
}

public enum RecruitmentPostContractError: Error, LocalizedError, Equatable {
    case invalidContract(String)

    public var errorDescription: String? {
        switch self {
        case .invalidContract(let reason):
            return reason
        }
    }
}

public enum RecruitmentPostContract {
    public static let defaultPageSize = 10
    public static let maxPageSize = 10
    public static let ageMin = 15
    public static let ageMax = 70
    public static let maxExpectedHeadcount = 1_000_000
    public static let unprovidedLabel = "Chưa cung cấp"
    public static let defaultSupportHotline = "0366 060 116"

    private static let uuidRegex = try! NSRegularExpression(
        pattern: "^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"
    )
    private static let projectIdRegex = try! NSRegularExpression(
        pattern: "^[a-zA-Z0-9][a-zA-Z0-9._:-]{0,127}$"
    )
    private static let vndStringRegex = try! NSRegularExpression(pattern: "^(0|[1-9][0-9]*)$")
    private static let laborTypeKeyRegex = try! NSRegularExpression(pattern: "^[A-Za-z0-9][A-Za-z0-9_]{0,63}$")
    private static let locationCodeRegex = try! NSRegularExpression(pattern: "^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$")
    private static let managerPhoneRegex = try! NSRegularExpression(pattern: "^[0-9+(). -]{6,32}$")
    private static let isoTimestampRegex = try! NSRegularExpression(
        pattern: "^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}(?:\\.\\d{1,9})?(?:Z|[+-]\\d{2}:\\d{2})$"
    )
    private static let isoFractionRegex = try! NSRegularExpression(
        pattern: "\\.(\\d{1,9})(?=Z|[+-])"
    )
    private static let maxSafeVndString = "9007199254740991"

    public static let environmentTypeLabels: [String: String] = [
        "CLEAN_ROOM": "Phòng sạch",
        "NORMAL_ROOM": "Phòng thường",
        "SEMI_CLEAN_ROOM": "Phòng bán sạch"
    ]

    public static let workPostureLabels: [String: String] = [
        "STANDING": "Đứng",
        "SITTING": "Ngồi"
    ]

    public static let shiftPatternLabels: [String: String] = [
        "DAY_ONLY": "Chuyên ngày",
        "TWO_SHIFTS": "Hai ca",
        "THREE_SHIFTS": "Ba ca",
        "OTHER": "Khác"
    ]

    public static let genderRequirementLabels: [String: String] = [
        "FEMALE": "Nữ",
        "MALE": "Nam",
        "ANY": "Nam/Nữ"
    ]

    public static let educationRequirementLabels: [String: String] = [
        "SECONDARY": "THCS (Cấp 2)",
        "HIGH_SCHOOL": "THPT (Cấp 3)",
        "NONE": "Không yêu cầu"
    ]

    private static let postItemKeys: Set<String> = [
        "brief_id",
        "version",
        "status",
        "project",
        "industrial_park",
        "province",
        "published_at",
        "updated_at",
        "withdrawn_at",
        "created_by_display_name",
        "updated_by_display_name",
        "withdrawn_by_display_name",
        "general",
        "candidate",
        "compensation",
        "documents",
        "allowed_actions"
    ]

    private static let projectKeys: Set<String> = ["project_id", "display_name"]
    private static let industrialParkKeys: Set<String> = [
        "industrial_park_id",
        "industrial_park_code",
        "display_name",
        "active"
    ]
    private static let provinceKeys: Set<String> = ["province_id", "province_code", "display_name"]
    private static let laborTypeKeys: Set<String> = ["labor_type_key", "display_name"]
    private static let allowedActionsKeys: Set<String> = ["can_edit", "can_withdraw"]

    private static let generalKeys: Set<String> = [
        "customer_name",
        "investment_origin",
        "manufacturing_industry",
        "job_description",
        "environment_types",
        "work_postures",
        "shift_pattern",
        "shift_details",
        "manager_name",
        "manager_phone",
        "labor_types",
        "supply_schedule_text",
        "expected_headcount"
    ]

    private static let candidateKeys: Set<String> = [
        "age_min",
        "age_max",
        "gender_requirement",
        "education_requirement",
        "experience_required",
        "experience_details",
        "accept_former_customer_workers",
        "entry_assessment_text",
        "other_requirements_text"
    ]

    private static let compensationKeys: Set<String> = [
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
        "salary_advance_available",
        "salary_advance_amount_vnd",
        "salary_advance_schedule",
        "weekly_salary_available",
        "weekly_salary_payment_schedule",
        "day_shift_8h_vnd",
        "day_shift_11h_vnd",
        "night_shift_8h_vnd",
        "night_shift_11h_vnd",
        "sunday_day_11h_vnd",
        "sunday_night_11h_vnd",
        "holiday_day_11h_vnd",
        "holiday_night_11h_vnd",
        "ppe_provided",
        "ppe_details",
        "other_benefits"
    ]

    private static let documentsKeys: Set<String> = [
        "require_original_cccd_and_copy",
        "require_certified_resume",
        "require_health_certificate_within_6_months",
        "require_photo_3x4",
        "require_degree_or_certificate",
        "require_social_insurance_book",
        "require_other_documents",
        "other_documents_text"
    ]

    private static let listDataKeys: Set<String> = [
        "items",
        "page_size",
        "has_more",
        "next_cursor",
        "snapshot_token"
    ]

    private static let listOptionalKeys: Set<String> = [
        "total_count",
        "industrial_parks",
        "labor_types"
    ]

    private static let detailDataKeys: Set<String> = ["post"]
    private static let mutationDataKeys: Set<String> = ["post", "changed", "replayed"]
    private static let contextDataKeys: Set<String> = [
        "can_create",
        "managed_projects",
        "filter_projects",
        "provinces",
        "industrial_parks",
        "labor_types"
    ]
    private static let contextProvinceKeys: Set<String> = [
        "province_id",
        "province_code",
        "display_name",
        "active"
    ]
    private static let contextIndustrialParkKeys: Set<String> = [
        "industrial_park_id",
        "industrial_park_code",
        "province_id",
        "display_name",
        "active"
    ]
    private static let contextLaborTypeKeys: Set<String> = [
        "labor_type_key",
        "display_name",
        "active"
    ]

    public static func isValidManagerPhone(_ phone: String) -> Bool {
        matchesRegex(phone, managerPhoneRegex)
    }

    public static func isValidVndAmountString(_ value: String) -> Bool {
        value.count <= 16
            && matchesRegex(value, vndStringRegex)
            && compareCanonicalVndStrings(value, maxSafeVndString) <= 0
    }

    public static func compareVndStrings(_ a: String, _ b: String) -> Int {
        compareCanonicalVndStrings(a, b)
    }

    public static func errorMessageForCode(_ code: String?) -> String {
        switch code?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "UNAUTHENTICATED", "AUTH_UNAUTHENTICATED":
            return "Phiên đăng nhập đã hết hạn. Vui lòng đăng nhập lại."
        case "ACTOR_NOT_AVAILABLE":
            return "Tài khoản hiện không khả dụng."
        case "CSRF_ORIGIN_DENIED":
            return "Yêu cầu không hợp lệ từ nguồn hiện tại."
        case "RECRUITMENT_POST_ACCESS_DENIED":
            return "Bạn không có quyền truy cập hoặc chỉnh sửa Tin tuyển dụng này."
        case "RECRUITMENT_POST_NOT_FOUND":
            return "Tin tuyển dụng không còn hiệu lực."
        case "RECRUITMENT_POST_STALE":
            return "Tin tuyển dụng đã được cập nhật ở phiên bản mới hơn. Đang tải lại chi tiết mới nhất."
        case "RECRUITMENT_POST_ALREADY_WITHDRAWN":
            return "Tin tuyển dụng này đã được rút trước đó."
        case "RECRUITMENT_POST_IDEMPOTENCY_CONFLICT":
            return "Mã yêu cầu bị trùng với một thao tác khác. Vui lòng thử lại."
        case "RECRUITMENT_POST_IDEMPOTENCY_INVALID":
            return "Thiếu hoặc sai định dạng mã chống gửi lặp."
        case "RECRUITMENT_POST_CONTENT_INVALID", "RECRUITMENT_POST_INPUT_INVALID":
            return "Dữ liệu tin tuyển dụng chưa đúng định dạng hoặc thiếu trường bắt buộc."
        case "CLIENT_AUTHORITY_FIELD_FORBIDDEN":
            return "Yêu cầu chứa trường quyền hạn không được phép."
        case "RECRUITMENT_POST_SNAPSHOT_INVALID":
            return "Danh sách tin tuyển dụng đã thay đổi, đang làm mới dữ liệu."
        case "RECRUITMENT_POST_ACTOR_PHONE_REQUIRED":
            return "Bạn cần cập nhật Số điện thoại trong Hồ sơ cá nhân trước khi đăng tin tuyển dụng."
        case "RECRUITMENT_POST_UNAVAILABLE":
            return "Không thể tải dữ liệu tin tuyển dụng lúc này. Vui lòng thử lại."
        default:
            return "Không thể tải dữ liệu tin tuyển dụng lúc này. Vui lòng thử lại."
        }
    }

    public static func buildListPath(
        pageSize: Int = defaultPageSize,
        cursor: String? = nil,
        snapshotToken: String? = nil,
        industrialParkId: String? = nil,
        laborTypeKey: String? = nil,
        includeFacets: Bool = false
    ) -> String {
        let safePageSize = min(max(pageSize, 1), maxPageSize)
        var components = URLComponents()
        components.path = "/api/recruitment-posts"
        var queryItems: [URLQueryItem] = []
        if includeFacets {
            queryItems.append(URLQueryItem(name: "include_facets", value: "true"))
        }
        queryItems.append(URLQueryItem(name: "page_size", value: String(safePageSize)))
        let cleanIndustrialParkId = industrialParkId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !cleanIndustrialParkId.isEmpty {
            queryItems.append(URLQueryItem(name: "industrial_park_id", value: cleanIndustrialParkId))
        }
        let cleanLaborTypeKey = laborTypeKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !cleanLaborTypeKey.isEmpty {
            queryItems.append(URLQueryItem(name: "labor_type_key", value: cleanLaborTypeKey))
        }
        let cleanCursor = cursor?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanSnapshot = snapshotToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !cleanCursor.isEmpty && !cleanSnapshot.isEmpty {
            queryItems.append(URLQueryItem(name: "snapshot_token", value: cleanSnapshot))
            queryItems.append(URLQueryItem(name: "cursor", value: cleanCursor))
        }
        components.queryItems = queryItems
        if let query = components.percentEncodedQuery, !query.isEmpty {
            return "\(components.path)?\(query)"
        }
        return components.path
    }

    public static func buildDetailPath(briefId: String) -> String {
        let clean = briefId.trimmingCharacters(in: .whitespacesAndNewlines)
        let encoded = clean.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? clean
        return "/api/recruitment-posts/\(encoded)"
    }

    public static func buildContextPath(includeActorPhone: Bool = false) -> String {
        includeActorPhone
            ? "/api/recruitment-posts/context?include_actor_phone=true"
            : "/api/recruitment-posts/context"
    }

    public static func buildMineListPath(
        pageSize: Int = defaultPageSize,
        cursor: String? = nil,
        snapshotToken: String? = nil
    ) -> String {
        let safePageSize = min(max(pageSize, 1), 15)
        var components = URLComponents()
        components.path = "/api/recruitment-posts/mine"
        var queryItems: [URLQueryItem] = [
            URLQueryItem(name: "page_size", value: String(safePageSize))
        ]
        let cleanCursor = cursor?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let cleanSnapshot = snapshotToken?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !cleanCursor.isEmpty && !cleanSnapshot.isEmpty {
            queryItems.append(URLQueryItem(name: "snapshot_token", value: cleanSnapshot))
            queryItems.append(URLQueryItem(name: "cursor", value: cleanCursor))
        }
        components.queryItems = queryItems
        if let query = components.percentEncodedQuery, !query.isEmpty {
            return "\(components.path)?\(query)"
        }
        return components.path
    }

    public static func buildWithdrawPath(briefId: String) -> String {
        "\(buildDetailPath(briefId: briefId))/withdraw"
    }

    public static func buildCreateBody(
        projectId: String,
        industrialParkId: String,
        content: RecruitmentPostContentDraft
    ) -> [String: Any] {
        [
            "project_id": projectId.trimmingCharacters(in: .whitespacesAndNewlines),
            "industrial_park_id": industrialParkId.trimmingCharacters(in: .whitespacesAndNewlines),
            "content": content.toWireContentDictionary()
        ]
    }

    public static func buildUpdateBody(
        expectedVersion: Int,
        content: RecruitmentPostContentDraft
    ) -> [String: Any] {
        [
            "expected_version": expectedVersion,
            "content": content.toWireContentDictionary()
        ]
    }

    public static func buildWithdrawBody(expectedVersion: Int) -> [String: Any] {
        [
            "expected_version": expectedVersion
        ]
    }

    public static func mergeUniqueItems(
        current: [RecruitmentPostItem],
        incoming: [RecruitmentPostItem]
    ) -> [RecruitmentPostItem] {
        var result: [RecruitmentPostItem] = []
        var indexById: [String: Int] = [:]
        for item in current {
            indexById[item.briefId] = result.count
            result.append(item)
        }
        for item in incoming {
            if let existingIdx = indexById[item.briefId] {
                result[existingIdx] = item
            } else {
                indexById[item.briefId] = result.count
                result.append(item)
            }
        }
        return result
    }

    public static func formatText(_ raw: String?) -> String {
        let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? unprovidedLabel : trimmed
    }

    public static func formatVnd(_ canonicalVnd: String?) -> String {
        let trimmed = canonicalVnd?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty, matchesRegex(trimmed, vndStringRegex) else {
            return unprovidedLabel
        }
        return SalaryAdvanceContract.formatVndAmount(trimmed)
    }

    public static func formatHeadcount(_ headcount: Int?) -> String {
        guard let headcount, headcount >= 0 else { return unprovidedLabel }
        let formatted = SalaryAdvanceContract.formatVndAmount(String(headcount))
        let numberPart = formatted.hasSuffix(" đ")
            ? String(formatted.dropLast(2))
            : String(headcount)
        return "\(numberPart) người"
    }

    public static func formatAgeBound(_ age: Int?) -> String {
        guard let age, age >= ageMin, age <= ageMax else { return unprovidedLabel }
        return "\(age) tuổi"
    }

    public static func formatAgeRange(ageMin minVal: Int?, ageMax maxVal: Int?) -> String {
        let hasMin = minVal != nil && minVal! >= ageMin && minVal! <= ageMax
        let hasMax = maxVal != nil && maxVal! >= ageMin && maxVal! <= ageMax
        if hasMin && hasMax {
            return minVal == maxVal ? "\(minVal!) tuổi" : "\(minVal!) – \(maxVal!) tuổi"
        }
        if hasMin {
            return "Từ \(minVal!) tuổi"
        }
        if hasMax {
            return "Đến \(maxVal!) tuổi"
        }
        return unprovidedLabel
    }

    public static func formatIncomeRange(minVnd: String?, maxVnd: String?) -> String {
        let minFormatted = formatVnd(minVnd)
        let maxFormatted = formatVnd(maxVnd)
        let hasMin = minFormatted != unprovidedLabel
        let hasMax = maxFormatted != unprovidedLabel
        if hasMin && hasMax {
            return minFormatted == maxFormatted ? minFormatted : "\(minFormatted) – \(maxFormatted)"
        }
        if hasMin {
            return "Từ \(minFormatted)"
        }
        if hasMax {
            return "Đến \(maxFormatted)"
        }
        return unprovidedLabel
    }

    public static func formatTimestampVi(_ isoUtc: String?) -> String {
        let trimmed = isoUtc?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else { return unprovidedLabel }
        let normalized = normalizeIsoFractionToMillis(trimmed)
        let formatted = SalaryAdvanceContract.formatDateTimeVi(normalized)
        return (formatted == "—" || formatted.isEmpty) ? unprovidedLabel : formatted
    }

    private static func normalizeIsoFractionToMillis(_ iso: String) -> String {
        let nsRange = NSRange(iso.startIndex..<iso.endIndex, in: iso)
        guard let match = isoFractionRegex.firstMatch(in: iso, options: [], range: nsRange),
              let digitsRange = Range(match.range(at: 1), in: iso),
              let fullMatchRange = Range(match.range(at: 0), in: iso) else {
            return iso
        }
        let digits = String(iso[digitsRange])
        let prefix3 = String(digits.prefix(3))
        let padded3 = prefix3.padding(toLength: 3, withPad: "0", startingAt: 0)
        var copy = iso
        copy.replaceSubrange(fullMatchRange, with: ".\(padded3)")
        return copy
    }

    public static func dialablePhoneUrl(from rawPhone: String?) -> URL? {
        let trimmed = rawPhone?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty, trimmed != unprovidedLabel else { return nil }
        var hasLeadingPlus = false
        var digits = ""
        digits.reserveCapacity(trimmed.unicodeScalars.count)
        for (index, scalar) in trimmed.unicodeScalars.enumerated() {
            let value = scalar.value
            if value >= 0x30 && value <= 0x39 {
                digits.unicodeScalars.append(scalar)
            } else if value == 0x2B && index == 0 {
                hasLeadingPlus = true
            } else if value == 0x20 || value == 0x09 || value == 0x2D || value == 0x2E || value == 0x28 || value == 0x29 || value == 0x00A0 {
                continue
            } else {
                return nil
            }
        }
        guard digits.count >= 6 else { return nil }
        return URL(string: "tel:\(hasLeadingPlus ? "+" : "")\(digits)")
    }

    public static func toCardViewModel(_ item: RecruitmentPostItem) -> RecruitmentPostCardViewModel {
        let projectName = formatText(item.project.displayName)
        let customerNameDisplay = formatText(item.general.customerName)
        let provinceName = formatText(item.province.displayName)
        let industrialParkName = formatText(item.industrialPark.displayName)
        let locationDisplay = "\(provinceName) · \(industrialParkName)"
        let jobDescriptionDisplay = formatText(item.general.jobDescription)
        let laborTypesDisplay = item.general.laborTypes.isEmpty
            ? unprovidedLabel
            : item.general.laborTypes.map(\.displayName).joined(separator: ", ")
        let expectedHeadcountDisplay = formatHeadcount(item.general.expectedHeadcount)
        let genderDisplay = genderRequirementLabels[item.candidate.genderRequirement] ?? unprovidedLabel
        let ageRangeDisplay = formatAgeRange(ageMin: item.candidate.ageMin, ageMax: item.candidate.ageMax)
        let genderAndAgeDisplay = "\(genderDisplay) · Độ tuổi: \(ageRangeDisplay)"
        let baseSalaryDisplay = formatVnd(item.compensation.baseSalaryVnd)
        let incomeRangeDisplay = formatIncomeRange(
            minVnd: item.compensation.averageIncomeMinVnd,
            maxVnd: item.compensation.averageIncomeMaxVnd
        )
        let baseSalaryAndIncomeDisplay = "LCB: \(baseSalaryDisplay) · Thu nhập: \(incomeRangeDisplay)"
        // Contact person MUST come from created_by_display_name, NEVER general.manager_name
        let createdByDisplayName = formatText(item.createdByDisplayName)
        let contactPhoneDisplay = formatText(item.general.managerPhone)
        let contactDisplay = "\(createdByDisplayName) · \(contactPhoneDisplay)"
        let updatedAtDisplay = formatTimestampVi(item.updatedAt)

        return RecruitmentPostCardViewModel(
            briefId: item.briefId,
            version: item.version,
            projectName: projectName,
            customerNameDisplay: customerNameDisplay,
            provinceName: provinceName,
            industrialParkId: item.industrialPark.industrialParkId,
            industrialParkName: industrialParkName,
            locationDisplay: locationDisplay,
            jobDescriptionDisplay: jobDescriptionDisplay,
            laborTypes: item.general.laborTypes,
            laborTypesDisplay: laborTypesDisplay,
            expectedHeadcountDisplay: expectedHeadcountDisplay,
            genderDisplay: genderDisplay,
            ageRangeDisplay: ageRangeDisplay,
            genderAndAgeDisplay: genderAndAgeDisplay,
            baseSalaryDisplay: baseSalaryDisplay,
            incomeRangeDisplay: incomeRangeDisplay,
            baseSalaryAndIncomeDisplay: baseSalaryAndIncomeDisplay,
            contactPersonDisplay: createdByDisplayName,
            contactPhoneDisplay: contactPhoneDisplay,
            contactDisplay: contactDisplay,
            createdByDisplayName: createdByDisplayName,
            updatedAtDisplay: updatedAtDisplay
        )
    }

    public static func toDetailViewModel(_ item: RecruitmentPostItem) -> RecruitmentPostDetailViewModel {
        let environmentTypesDisplay = item.general.environmentTypes.isEmpty
            ? unprovidedLabel
            : item.general.environmentTypes.map { environmentTypeLabels[$0] ?? $0 }.joined(separator: ", ")
        let workPosturesDisplay = item.general.workPostures.isEmpty
            ? unprovidedLabel
            : item.general.workPostures.map { workPostureLabels[$0] ?? $0 }.joined(separator: ", ")
        let shiftPatternDisplay = shiftPatternLabels[item.general.shiftPattern] ?? unprovidedLabel
        let laborTypesDisplay = item.general.laborTypes.isEmpty
            ? unprovidedLabel
            : item.general.laborTypes.map(\.displayName).joined(separator: ", ")
        let docRequiredLabel: (Bool) -> String = { $0 ? "Có yêu cầu" : "Không" }
        let createdByDisplayName = formatText(item.createdByDisplayName)

        return RecruitmentPostDetailViewModel(
            briefId: item.briefId,
            version: item.version,
            status: item.status,
            createdByDisplayName: createdByDisplayName,
            updatedByDisplayName: formatText(item.updatedByDisplayName),
            publishedAtDisplay: formatTimestampVi(item.publishedAt),
            updatedAtDisplay: formatTimestampVi(item.updatedAt),
            section1General: RecruitmentPostDetailGeneralViewModel(
                projectName: formatText(item.project.displayName),
                industrialParkName: formatText(item.industrialPark.displayName),
                provinceName: formatText(item.province.displayName),
                customerNameDisplay: formatText(item.general.customerName),
                investmentOriginDisplay: formatText(item.general.investmentOrigin),
                manufacturingIndustryDisplay: formatText(item.general.manufacturingIndustry),
                jobDescriptionDisplay: formatText(item.general.jobDescription),
                environmentTypesDisplay: environmentTypesDisplay,
                workPosturesDisplay: workPosturesDisplay,
                shiftPatternDisplay: shiftPatternDisplay,
                shiftDetailsDisplay: formatText(item.general.shiftDetails),
                // Contact person MUST come from created_by_display_name, NEVER general.manager_name
                contactPersonDisplay: createdByDisplayName,
                contactPhoneDisplay: formatText(item.general.managerPhone),
                laborTypesDisplay: laborTypesDisplay,
                supplyScheduleTextDisplay: formatText(item.general.supplyScheduleText),
                expectedHeadcountDisplay: formatHeadcount(item.general.expectedHeadcount)
            ),
            section2CandidateRequirements: RecruitmentPostDetailCandidateViewModel(
                ageFromDisplay: formatAgeBound(item.candidate.ageMin),
                ageToDisplay: formatAgeBound(item.candidate.ageMax),
                ageRangeDisplay: formatAgeRange(ageMin: item.candidate.ageMin, ageMax: item.candidate.ageMax),
                genderDisplay: genderRequirementLabels[item.candidate.genderRequirement] ?? unprovidedLabel,
                minimumEducationDisplay: educationRequirementLabels[item.candidate.educationRequirement] ?? unprovidedLabel,
                experienceRequiredDisplay: item.candidate.experienceRequired ? "Có" : "Không",
                experienceDetailsDisplay: item.candidate.experienceRequired
                    ? formatText(item.candidate.experienceDetails)
                    : "Không yêu cầu kinh nghiệm",
                acceptsFormerWorkersDisplay: item.candidate.acceptFormerCustomerWorkers ? "Có nhận" : "Không nhận",
                entryTestFormatDisplay: formatText(item.candidate.entryAssessmentText),
                otherRequirementsDisplay: formatText(item.candidate.otherRequirementsText)
            ),
            section3CompensationBenefits: RecruitmentPostDetailCompensationViewModel(
                baseSalaryVndDisplay: formatVnd(item.compensation.baseSalaryVnd),
                baseSalaryConditionsDisplay: formatText(item.compensation.baseSalaryConditions),
                attendanceBonusVndDisplay: formatVnd(item.compensation.attendanceBonusVnd),
                attendanceBonusConditionsDisplay: formatText(item.compensation.attendanceBonusConditions),
                livingAllowanceVndDisplay: formatVnd(item.compensation.livingAllowanceVnd),
                livingAllowanceConditionsDisplay: formatText(item.compensation.livingAllowanceConditions),
                seniorityAllowanceVndDisplay: formatVnd(item.compensation.seniorityAllowanceVnd),
                seniorityAllowanceConditionsDisplay: formatText(item.compensation.seniorityAllowanceConditions),
                eyesightAllowanceVndDisplay: formatVnd(item.compensation.eyesightAllowanceVnd),
                eyesightAllowanceConditionsDisplay: formatText(item.compensation.eyesightAllowanceConditions),
                otherAllowanceTextDisplay: formatText(item.compensation.otherAllowanceText),
                averageIncomeMinVndDisplay: formatVnd(item.compensation.averageIncomeMinVnd),
                averageIncomeMaxVndDisplay: formatVnd(item.compensation.averageIncomeMaxVnd),
                incomeRangeDisplay: formatIncomeRange(
                    minVnd: item.compensation.averageIncomeMinVnd,
                    maxVnd: item.compensation.averageIncomeMaxVnd
                ),
                salaryPaymentScheduleDisplay: formatText(item.compensation.salaryPaymentSchedule),
                salaryAdvanceAvailableDisplay: item.compensation.salaryAdvanceAvailable ? "Có" : "Không",
                salaryAdvanceAmountVndDisplay: item.compensation.salaryAdvanceAvailable
                    ? formatVnd(item.compensation.salaryAdvanceAmountVnd)
                    : unprovidedLabel,
                salaryAdvanceScheduleDisplay: item.compensation.salaryAdvanceAvailable
                    ? formatText(item.compensation.salaryAdvanceSchedule)
                    : unprovidedLabel,
                weeklySalaryAvailableDisplay: item.compensation.weeklySalaryAvailable ? "Có" : "Không",
                weeklySalaryPaymentScheduleDisplay: item.compensation.weeklySalaryAvailable
                    ? formatText(item.compensation.weeklySalaryPaymentSchedule)
                    : unprovidedLabel,
                dayShift8hVndDisplay: formatVnd(item.compensation.dayShift8hVnd),
                dayShift11hVndDisplay: formatVnd(item.compensation.dayShift11hVnd),
                nightShift8hVndDisplay: formatVnd(item.compensation.nightShift8hVnd),
                nightShift11hVndDisplay: formatVnd(item.compensation.nightShift11hVnd),
                sundayDay11hVndDisplay: formatVnd(item.compensation.sundayDay11hVnd),
                sundayNight11hVndDisplay: formatVnd(item.compensation.sundayNight11hVnd),
                holidayDay11hVndDisplay: formatVnd(item.compensation.holidayDay11hVnd),
                holidayNight11hVndDisplay: formatVnd(item.compensation.holidayNight11hVnd),
                ppeProvidedDisplay: item.compensation.ppeProvided ? "Có cấp phát" : "Không",
                ppeDetailsDisplay: formatText(item.compensation.ppeDetails),
                otherBenefitsDisplay: formatText(item.compensation.otherBenefits)
            ),
            section4ApplicationDocuments: RecruitmentPostDetailDocumentsViewModel(
                requireOriginalCccdAndCopy: item.documents.requireOriginalCccdAndCopy,
                requireOriginalCccdAndCopyDisplay: docRequiredLabel(item.documents.requireOriginalCccdAndCopy),
                requireCertifiedResume: item.documents.requireCertifiedResume,
                requireCertifiedResumeDisplay: docRequiredLabel(item.documents.requireCertifiedResume),
                requireHealthCertificateWithin6Months: item.documents.requireHealthCertificateWithin6Months,
                requireHealthCertificateWithin6MonthsDisplay: docRequiredLabel(
                    item.documents.requireHealthCertificateWithin6Months
                ),
                requirePhoto3x4: item.documents.requirePhoto3x4,
                requirePhoto3x4Display: docRequiredLabel(item.documents.requirePhoto3x4),
                requireDegreeOrCertificate: item.documents.requireDegreeOrCertificate,
                requireDegreeOrCertificateDisplay: docRequiredLabel(item.documents.requireDegreeOrCertificate),
                requireSocialInsuranceBook: item.documents.requireSocialInsuranceBook,
                requireSocialInsuranceBookDisplay: docRequiredLabel(item.documents.requireSocialInsuranceBook),
                requireOtherDocuments: item.documents.requireOtherDocuments,
                requireOtherDocumentsDisplay: docRequiredLabel(item.documents.requireOtherDocuments),
                otherDocumentsTextDisplay: item.documents.requireOtherDocuments
                    ? formatText(item.documents.otherDocumentsText)
                    : "Không yêu cầu giấy tờ khác"
            )
        )
    }

    public static func parseListEnvelope(
        _ root: [String: Any],
        allowWithdrawn: Bool = false
    ) throws -> RecruitmentPostListResult {
        guard try requireBoolean(root, "ok") == true else {
            throw RecruitmentPostContractError.invalidContract("Phản hồi danh sách thiếu ok=true.")
        }
        guard let data = root["data"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Phản hồi danh sách thiếu data.")
        }
        return try parseListData(data, allowWithdrawn: allowWithdrawn)
    }

    public static func parseDetailEnvelope(_ root: [String: Any]) throws -> RecruitmentPostItem {
        guard try requireBoolean(root, "ok") == true else {
            throw RecruitmentPostContractError.invalidContract("Phản hồi chi tiết thiếu ok=true.")
        }
        guard let data = root["data"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Phản hồi chi tiết thiếu data.")
        }
        return try parseDetailData(data)
    }

    public static func parseContextEnvelope(_ root: [String: Any]) throws -> RecruitmentPostContext {
        guard try requireBoolean(root, "ok") == true else {
            throw RecruitmentPostContractError.invalidContract("Phản hồi context thiếu ok=true.")
        }
        guard let data = root["data"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Phản hồi context thiếu data.")
        }
        try requireExactKeys(data, contextDataKeys, label: "recruitment context")
        let canCreate = try requireBoolean(data, "can_create")

        func parseProjects(_ rawKey: String) throws -> [RecruitmentPostProjectSummary] {
            guard let rawArr = data[rawKey] as? [[String: Any]] else {
                throw RecruitmentPostContractError.invalidContract("Trường \(rawKey) phải là mảng.")
            }
            return try rawArr.map { obj in
                try requireExactKeys(obj, projectKeys, label: rawKey)
                return RecruitmentPostProjectSummary(
                    projectId: try requireProjectId(obj, "project_id"),
                    displayName: try requireNonEmptyString(obj, "display_name")
                )
            }
        }

        let managedProjects = try parseProjects("managed_projects")
        let filterProjects = try parseProjects("filter_projects")

        guard let rawProvinces = data["provinces"] as? [[String: Any]] else {
            throw RecruitmentPostContractError.invalidContract("Trường provinces phải là mảng.")
        }
        let provinces = try rawProvinces.map { obj -> RecruitmentPostProvinceOption in
            try requireExactKeys(obj, contextProvinceKeys, label: "provinces")
            let code = try requireNonEmptyString(obj, "province_code")
            guard matchesRegex(code, locationCodeRegex) else {
                throw RecruitmentPostContractError.invalidContract("province_code không hợp lệ.")
            }
            return RecruitmentPostProvinceOption(
                provinceId: try requireUuid(obj, "province_id"),
                provinceCode: code,
                displayName: try requireNonEmptyString(obj, "display_name"),
                active: try requireBoolean(obj, "active")
            )
        }

        guard let rawParks = data["industrial_parks"] as? [[String: Any]] else {
            throw RecruitmentPostContractError.invalidContract("Trường industrial_parks phải là mảng.")
        }
        let industrialParks = try rawParks.map { obj -> RecruitmentPostIndustrialParkOption in
            try requireExactKeys(obj, contextIndustrialParkKeys, label: "industrial_parks")
            let code = try requireNonEmptyString(obj, "industrial_park_code")
            guard matchesRegex(code, locationCodeRegex) else {
                throw RecruitmentPostContractError.invalidContract("industrial_park_code không hợp lệ.")
            }
            return RecruitmentPostIndustrialParkOption(
                industrialParkId: try requireUuid(obj, "industrial_park_id"),
                industrialParkCode: code,
                provinceId: try requireUuid(obj, "province_id"),
                displayName: try requireNonEmptyString(obj, "display_name"),
                active: try requireBoolean(obj, "active")
            )
        }

        guard let rawLaborTypes = data["labor_types"] as? [[String: Any]] else {
            throw RecruitmentPostContractError.invalidContract("Trường labor_types phải là mảng.")
        }
        let laborTypes = try rawLaborTypes.map { obj -> RecruitmentPostLaborTypeOption in
            try requireExactKeys(obj, contextLaborTypeKeys, label: "labor_types")
            let key = try requireNonEmptyString(obj, "labor_type_key")
            guard matchesRegex(key, laborTypeKeyRegex) else {
                throw RecruitmentPostContractError.invalidContract("labor_type_key không hợp lệ.")
            }
            return RecruitmentPostLaborTypeOption(
                laborTypeKey: key,
                displayName: try requireNonEmptyString(obj, "display_name"),
                active: try requireBoolean(obj, "active")
            )
        }

        let hasActorPhoneField = data.keys.contains("actor_phone")
        let rawActorPhone = (data["actor_phone"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let actorPhone = (rawActorPhone?.isEmpty == false) ? rawActorPhone : nil

        return RecruitmentPostContext(
            canCreate: canCreate,
            managedProjects: managedProjects,
            filterProjects: filterProjects,
            provinces: provinces,
            industrialParks: industrialParks,
            laborTypes: laborTypes,
            actorPhone: actorPhone,
            hasActorPhoneField: hasActorPhoneField
        )
    }

    public static func parseMutationEnvelope(_ root: [String: Any]) throws -> RecruitmentPostMutationResult {
        guard try requireBoolean(root, "ok") == true else {
            throw RecruitmentPostContractError.invalidContract("Phản hồi thao tác thiếu ok=true.")
        }
        guard let data = root["data"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Phản hồi thao tác thiếu data.")
        }
        try requireExactKeys(data, mutationDataKeys, label: "mutation data")
        guard let postObj = data["post"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Phản hồi thao tác thiếu post.")
        }
        return RecruitmentPostMutationResult(
            post: try parsePostItem(postObj),
            changed: try requireBoolean(data, "changed"),
            replayed: try requireBoolean(data, "replayed")
        )
    }

    public static func parseListData(
        _ data: [String: Any],
        allowWithdrawn: Bool = false
    ) throws -> RecruitmentPostListResult {
        let actualKeys = Set(data.keys)
        if !listDataKeys.isSubset(of: actualKeys) {
            throw RecruitmentPostContractError.invalidContract("Cấu trúc list data không khớp contract.")
        }
        guard let rawItems = data["items"] as? [Any] else {
            throw RecruitmentPostContractError.invalidContract("Trường items phải là mảng.")
        }
        let pageSize = try requirePositiveInt(data, "page_size", min: 1, max: maxPageSize)
        let hasMore = try requireBoolean(data, "has_more")
        let nextCursor = try requireNullableNonEmptyString(data, "next_cursor")
        let snapshotToken = try requireNonEmptyString(data, "snapshot_token")

        if hasMore && nextCursor == nil {
            throw RecruitmentPostContractError.invalidContract("has_more=true nhưng thiếu next_cursor.")
        }
        if !hasMore && nextCursor != nil {
            throw RecruitmentPostContractError.invalidContract("has_more=false nhưng next_cursor khác null.")
        }
        if rawItems.count > pageSize {
            throw RecruitmentPostContractError.invalidContract("Số lượng items vượt quá page_size.")
        }

        var items: [RecruitmentPostItem] = []
        items.reserveCapacity(rawItems.count)
        for (idx, rawElem) in rawItems.enumerated() {
            guard let itemObj = rawElem as? [String: Any] else {
                throw RecruitmentPostContractError.invalidContract("items[\(idx)] không phải object.")
            }
            let parsed = try parsePostItem(itemObj)
            if !allowWithdrawn && parsed.status != "PUBLISHED" {
                throw RecruitmentPostContractError.invalidContract("Danh sách feed chỉ chấp nhận tin PUBLISHED.")
            }
            items.append(parsed)
        }

        let optionalTotalCount: Int?
        if let rawTotal = data["total_count"], !(rawTotal is NSNull) {
            optionalTotalCount = try requirePositiveInt(data, "total_count", min: 0, max: Int.max)
        } else {
            optionalTotalCount = nil
        }

        var optionalIndustrialParks: [RecruitmentPostIndustrialParkSummary] = []
        if let rawParks = data["industrial_parks"] as? [Any] {
            for elem in rawParks {
                if let nameStr = elem as? String {
                    let cleanName = nameStr.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !cleanName.isEmpty else { continue }
                    optionalIndustrialParks.append(
                        RecruitmentPostIndustrialParkSummary(
                            industrialParkId: cleanName,
                            industrialParkCode: cleanName,
                            displayName: cleanName,
                            active: true,
                            jobCount: 0
                        )
                    )
                } else if let obj = elem as? [String: Any] {
                    let displayName = (
                        (obj["display_name"] as? String)
                        ?? (obj["industrial_park_name"] as? String)
                        ?? (obj["name"] as? String)
                        ?? ""
                    ).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !displayName.isEmpty else { continue }
                    let parkId = (
                        (obj["industrial_park_id"] as? String)
                        ?? (obj["id"] as? String)
                        ?? displayName
                    ).trimmingCharacters(in: .whitespacesAndNewlines)
                    let parkCode = (
                        (obj["industrial_park_code"] as? String)
                        ?? (obj["code"] as? String)
                        ?? displayName
                    ).trimmingCharacters(in: .whitespacesAndNewlines)
                    let active = (obj["active"] as? Bool) ?? true
                    let jobCount: Int
                    if let countInt = obj["job_count"] as? Int {
                        jobCount = max(0, countInt)
                    } else if let num = obj["job_count"] as? NSNumber {
                        jobCount = max(0, num.intValue)
                    } else {
                        jobCount = 0
                    }
                    optionalIndustrialParks.append(
                        RecruitmentPostIndustrialParkSummary(
                            industrialParkId: parkId.isEmpty ? displayName : parkId,
                            industrialParkCode: parkCode.isEmpty ? displayName : parkCode,
                            displayName: displayName,
                            active: active,
                            jobCount: jobCount
                        )
                    )
                }
            }
        }

        var optionalLaborTypes: [RecruitmentPostLaborTypeSummary] = []
        if let rawLaborTypes = data["labor_types"] as? [Any] {
            for elem in rawLaborTypes {
                guard let obj = elem as? [String: Any] else { continue }
                let key = (
                    (obj["labor_type_key"] as? String)
                    ?? (obj["key"] as? String)
                    ?? ""
                ).trimmingCharacters(in: .whitespacesAndNewlines)
                let displayName = (
                    (obj["display_name"] as? String)
                    ?? (obj["name"] as? String)
                    ?? key
                ).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !key.isEmpty, !displayName.isEmpty else { continue }
                let jobCount: Int
                if let countInt = obj["job_count"] as? Int {
                    jobCount = max(0, countInt)
                } else if let num = obj["job_count"] as? NSNumber {
                    jobCount = max(0, num.intValue)
                } else {
                    jobCount = 0
                }
                optionalLaborTypes.append(
                    RecruitmentPostLaborTypeSummary(
                        laborTypeKey: key,
                        displayName: displayName,
                        jobCount: jobCount
                    )
                )
            }
        }

        return RecruitmentPostListResult(
            items: items,
            pageSize: pageSize,
            hasMore: hasMore,
            nextCursor: nextCursor,
            snapshotToken: snapshotToken,
            totalCount: optionalTotalCount,
            industrialParks: optionalIndustrialParks,
            laborTypes: optionalLaborTypes
        )
    }

    public static func parseDetailData(_ data: [String: Any]) throws -> RecruitmentPostItem {
        try requireExactKeys(data, detailDataKeys, label: "detail data")
        guard let postObj = data["post"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Trường post không hợp lệ.")
        }
        return try parsePostItem(postObj)
    }

    public static func parsePostItem(_ obj: [String: Any]) throws -> RecruitmentPostItem {
        try requireExactKeys(obj, postItemKeys, label: "post item")
        let briefId = try requireUuid(obj, "brief_id")
        let version = try requirePositiveInt(obj, "version", min: 1, max: Int.max)
        let status = try requireNonEmptyString(obj, "status")
        guard status == "PUBLISHED" || status == "WITHDRAWN" else {
            throw RecruitmentPostContractError.invalidContract("status không hợp lệ: \(status)")
        }

        guard let projectObj = obj["project"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Thiếu project.")
        }
        try requireExactKeys(projectObj, projectKeys, label: "project")
        let project = RecruitmentPostProjectSummary(
            projectId: try requireProjectId(projectObj, "project_id"),
            displayName: try requireNonEmptyString(projectObj, "display_name")
        )

        guard let parkObj = obj["industrial_park"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Thiếu industrial_park.")
        }
        try requireExactKeys(parkObj, industrialParkKeys, label: "industrial_park")
        let parkCode = try requireNonEmptyString(parkObj, "industrial_park_code")
        guard matchesRegex(parkCode, locationCodeRegex) else {
            throw RecruitmentPostContractError.invalidContract("industrial_park_code không hợp lệ.")
        }
        let industrialPark = RecruitmentPostIndustrialParkSummary(
            industrialParkId: try requireUuid(parkObj, "industrial_park_id"),
            industrialParkCode: parkCode,
            displayName: try requireNonEmptyString(parkObj, "display_name"),
            active: try requireBoolean(parkObj, "active")
        )

        guard let provinceObj = obj["province"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Thiếu province.")
        }
        try requireExactKeys(provinceObj, provinceKeys, label: "province")
        let provinceCode = try requireNonEmptyString(provinceObj, "province_code")
        guard matchesRegex(provinceCode, locationCodeRegex) else {
            throw RecruitmentPostContractError.invalidContract("province_code không hợp lệ.")
        }
        let province = RecruitmentPostProvinceSummary(
            provinceId: try requireUuid(provinceObj, "province_id"),
            provinceCode: provinceCode,
            displayName: try requireNonEmptyString(provinceObj, "display_name")
        )

        let publishedAt = try requireIsoTimestamp(obj, "published_at")
        let updatedAt = try requireIsoTimestamp(obj, "updated_at")
        let withdrawnAt = try requireNullableNonEmptyString(obj, "withdrawn_at")
        if let withdrawnAt, !matchesRegex(withdrawnAt, isoTimestampRegex) {
            throw RecruitmentPostContractError.invalidContract("withdrawn_at không đúng định dạng ISO.")
        }
        let createdByDisplayName = try requireNonEmptyString(obj, "created_by_display_name")
        let updatedByDisplayName = try requireNonEmptyString(obj, "updated_by_display_name")
        let withdrawnByDisplayName = try requireNullableNonEmptyString(obj, "withdrawn_by_display_name")

        if status == "PUBLISHED" && (withdrawnAt != nil || withdrawnByDisplayName != nil) {
            throw RecruitmentPostContractError.invalidContract("Tin PUBLISHED không được có thông tin withdrawn.")
        }
        if status == "WITHDRAWN" && (withdrawnAt == nil || withdrawnByDisplayName == nil) {
            throw RecruitmentPostContractError.invalidContract("Tin WITHDRAWN bắt buộc có thông tin withdrawn.")
        }

        guard let generalObj = obj["general"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Thiếu general.")
        }
        let general = try parseGeneralSection(generalObj)

        guard let candidateObj = obj["candidate"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Thiếu candidate.")
        }
        let candidate = try parseCandidateSection(candidateObj)

        guard let compensationObj = obj["compensation"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Thiếu compensation.")
        }
        let compensation = try parseCompensationSection(compensationObj)

        guard let documentsObj = obj["documents"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Thiếu documents.")
        }
        let documents = try parseDocumentsSection(documentsObj)

        guard let allowedObj = obj["allowed_actions"] as? [String: Any] else {
            throw RecruitmentPostContractError.invalidContract("Thiếu allowed_actions.")
        }
        try requireExactKeys(allowedObj, allowedActionsKeys, label: "allowed_actions")
        let allowedActions = RecruitmentPostAllowedActions(
            canEdit: try requireBoolean(allowedObj, "can_edit"),
            canWithdraw: try requireBoolean(allowedObj, "can_withdraw")
        )

        return RecruitmentPostItem(
            briefId: briefId,
            version: version,
            status: status,
            project: project,
            industrialPark: industrialPark,
            province: province,
            publishedAt: publishedAt,
            updatedAt: updatedAt,
            withdrawnAt: withdrawnAt,
            createdByDisplayName: createdByDisplayName,
            updatedByDisplayName: updatedByDisplayName,
            withdrawnByDisplayName: withdrawnByDisplayName,
            general: general,
            candidate: candidate,
            compensation: compensation,
            documents: documents,
            allowedActions: allowedActions
        )
    }

    private static func parseGeneralSection(_ obj: [String: Any]) throws -> RecruitmentPostGeneralSection {
        try requireExactKeys(obj, generalKeys, label: "general")
        let customerName = try requireNonEmptyString(obj, "customer_name")
        let investmentOrigin = try requireNullableNonEmptyString(obj, "investment_origin")
        let manufacturingIndustry = try requireNullableNonEmptyString(obj, "manufacturing_industry")
        let jobDescription = try requireNonEmptyString(obj, "job_description")

        guard let rawEnv = obj["environment_types"] as? [Any] else {
            throw RecruitmentPostContractError.invalidContract("environment_types phải là mảng.")
        }
        if rawEnv.count > environmentTypeLabels.count {
            throw RecruitmentPostContractError.invalidContract("environment_types vượt quá số lượng tối đa.")
        }
        var environmentTypes: [String] = []
        var seenEnv = Set<String>()
        for elem in rawEnv {
            guard let str = elem as? String else {
                throw RecruitmentPostContractError.invalidContract("Phần tử environment_types phải là chuỗi.")
            }
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            guard environmentTypeLabels[trimmed] != nil, seenEnv.insert(trimmed).inserted else {
                throw RecruitmentPostContractError.invalidContract("environment_types không hợp lệ hoặc bị trùng.")
            }
            environmentTypes.append(trimmed)
        }

        guard let rawPostures = obj["work_postures"] as? [Any] else {
            throw RecruitmentPostContractError.invalidContract("work_postures phải là mảng.")
        }
        if rawPostures.count > workPostureLabels.count {
            throw RecruitmentPostContractError.invalidContract("work_postures vượt quá số lượng tối đa.")
        }
        var workPostures: [String] = []
        var seenPostures = Set<String>()
        for elem in rawPostures {
            guard let str = elem as? String else {
                throw RecruitmentPostContractError.invalidContract("Phần tử work_postures phải là chuỗi.")
            }
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            guard workPostureLabels[trimmed] != nil, seenPostures.insert(trimmed).inserted else {
                throw RecruitmentPostContractError.invalidContract("work_postures không hợp lệ hoặc bị trùng.")
            }
            workPostures.append(trimmed)
        }

        let shiftPattern = try requireNonEmptyString(obj, "shift_pattern")
        guard shiftPatternLabels[shiftPattern] != nil else {
            throw RecruitmentPostContractError.invalidContract("shift_pattern không hợp lệ.")
        }
        let shiftDetails = try requireNullableNonEmptyString(obj, "shift_details")
        if shiftPattern == "OTHER" && shiftDetails == nil {
            throw RecruitmentPostContractError.invalidContract("shift_pattern=OTHER bắt buộc có shift_details.")
        }

        let managerName = try requireNonEmptyString(obj, "manager_name")
        let managerPhone = try requireNonEmptyString(obj, "manager_phone")

        guard let rawLaborTypes = obj["labor_types"] as? [Any], !rawLaborTypes.isEmpty else {
            throw RecruitmentPostContractError.invalidContract("labor_types phải là mảng không rỗng.")
        }
        var laborTypes: [RecruitmentPostLaborTypeSummary] = []
        var seenLaborKeys = Set<String>()
        for elem in rawLaborTypes {
            guard let ltObj = elem as? [String: Any] else {
                throw RecruitmentPostContractError.invalidContract("Phần tử labor_types phải là object.")
            }
            try requireExactKeys(ltObj, laborTypeKeys, label: "labor_types item")
            let key = try requireNonEmptyString(ltObj, "labor_type_key")
            guard matchesRegex(key, laborTypeKeyRegex), seenLaborKeys.insert(key).inserted else {
                throw RecruitmentPostContractError.invalidContract("labor_type_key không hợp lệ hoặc bị trùng.")
            }
            let displayName = try requireNonEmptyString(ltObj, "display_name")
            laborTypes.append(RecruitmentPostLaborTypeSummary(laborTypeKey: key, displayName: displayName))
        }

        let supplyScheduleText = try requireNullableNonEmptyString(obj, "supply_schedule_text")
        let expectedHeadcount = try requireNullableInt(obj, "expected_headcount", min: 0, max: maxExpectedHeadcount)

        return RecruitmentPostGeneralSection(
            customerName: customerName,
            investmentOrigin: investmentOrigin,
            manufacturingIndustry: manufacturingIndustry,
            jobDescription: jobDescription,
            environmentTypes: environmentTypes,
            workPostures: workPostures,
            shiftPattern: shiftPattern,
            shiftDetails: shiftDetails,
            managerName: managerName,
            managerPhone: managerPhone,
            laborTypes: laborTypes,
            supplyScheduleText: supplyScheduleText,
            expectedHeadcount: expectedHeadcount
        )
    }

    private static func parseCandidateSection(_ obj: [String: Any]) throws -> RecruitmentPostCandidateSection {
        try requireExactKeys(obj, candidateKeys, label: "candidate")
        let minVal = try requireNullableInt(obj, "age_min", min: ageMin, max: ageMax)
        let maxVal = try requireNullableInt(obj, "age_max", min: ageMin, max: ageMax)
        if let minVal, let maxVal, maxVal < minVal {
            throw RecruitmentPostContractError.invalidContract("age_max nhỏ hơn age_min.")
        }

        let genderRequirement = try requireNonEmptyString(obj, "gender_requirement")
        guard genderRequirementLabels[genderRequirement] != nil else {
            throw RecruitmentPostContractError.invalidContract("gender_requirement không hợp lệ.")
        }

        let educationRequirement = try requireNonEmptyString(obj, "education_requirement")
        guard educationRequirementLabels[educationRequirement] != nil else {
            throw RecruitmentPostContractError.invalidContract("education_requirement không hợp lệ.")
        }

        let experienceRequired = try requireBoolean(obj, "experience_required")
        let experienceDetails = try requireNullableNonEmptyString(obj, "experience_details")
        if experienceRequired && experienceDetails == nil {
            throw RecruitmentPostContractError.invalidContract("experience_required=true nhưng thiếu experience_details.")
        }
        if !experienceRequired && experienceDetails != nil {
            throw RecruitmentPostContractError.invalidContract("experience_required=false nhưng experience_details khác null.")
        }

        let acceptFormerCustomerWorkers = try requireBoolean(obj, "accept_former_customer_workers")
        let entryAssessmentText = try requireNullableNonEmptyString(obj, "entry_assessment_text")
        let otherRequirementsText = try requireNullableNonEmptyString(obj, "other_requirements_text")

        return RecruitmentPostCandidateSection(
            ageMin: minVal,
            ageMax: maxVal,
            genderRequirement: genderRequirement,
            educationRequirement: educationRequirement,
            experienceRequired: experienceRequired,
            experienceDetails: experienceDetails,
            acceptFormerCustomerWorkers: acceptFormerCustomerWorkers,
            entryAssessmentText: entryAssessmentText,
            otherRequirementsText: otherRequirementsText
        )
    }

    public static func parseCompensationSection(_ obj: [String: Any]) throws -> RecruitmentPostCompensationSection {
        try requireExactKeys(obj, compensationKeys, label: "compensation")
        let baseSalaryVnd = try requireNullableVndString(obj, "base_salary_vnd")
        let baseSalaryConditions = try requireNullableNonEmptyString(obj, "base_salary_conditions")
        let attendanceBonusVnd = try requireNullableVndString(obj, "attendance_bonus_vnd")
        let attendanceBonusConditions = try requireNullableNonEmptyString(obj, "attendance_bonus_conditions")
        let livingAllowanceVnd = try requireNullableVndString(obj, "living_allowance_vnd")
        let livingAllowanceConditions = try requireNullableNonEmptyString(obj, "living_allowance_conditions")
        let seniorityAllowanceVnd = try requireNullableVndString(obj, "seniority_allowance_vnd")
        let seniorityAllowanceConditions = try requireNullableNonEmptyString(obj, "seniority_allowance_conditions")
        let eyesightAllowanceVnd = try requireNullableVndString(obj, "eyesight_allowance_vnd")
        let eyesightAllowanceConditions = try requireNullableNonEmptyString(obj, "eyesight_allowance_conditions")
        let otherAllowanceText = try requireNullableNonEmptyString(obj, "other_allowance_text")
        let averageIncomeMinVnd = try requireNullableVndString(obj, "average_income_min_vnd")
        let averageIncomeMaxVnd = try requireNullableVndString(obj, "average_income_max_vnd")
        if let minStr = averageIncomeMinVnd, let maxStr = averageIncomeMaxVnd {
            if compareCanonicalVndStrings(maxStr, minStr) < 0 {
                throw RecruitmentPostContractError.invalidContract("average_income_max_vnd nhỏ hơn average_income_min_vnd.")
            }
        }
        let salaryPaymentSchedule = try requireNullableNonEmptyString(obj, "salary_payment_schedule")
        let salaryAdvanceAvailable = try requireBoolean(obj, "salary_advance_available")
        let salaryAdvanceAmountVnd = try requireNullableVndString(obj, "salary_advance_amount_vnd")
        let salaryAdvanceSchedule = try requireNullableNonEmptyString(obj, "salary_advance_schedule")
        if !salaryAdvanceAvailable && (salaryAdvanceAmountVnd != nil || salaryAdvanceSchedule != nil) {
            throw RecruitmentPostContractError.invalidContract("salary_advance_available=false nhưng có thông tin ứng lương.")
        }
        let weeklySalaryAvailable = try requireBoolean(obj, "weekly_salary_available")
        let weeklySalaryPaymentSchedule = try requireNullableNonEmptyString(obj, "weekly_salary_payment_schedule")
        if !weeklySalaryAvailable && weeklySalaryPaymentSchedule != nil {
            throw RecruitmentPostContractError.invalidContract("weekly_salary_available=false nhưng có lịch trả lương tuần.")
        }
        let dayShift8hVnd = try requireNullableVndString(obj, "day_shift_8h_vnd")
        let dayShift11hVnd = try requireNullableVndString(obj, "day_shift_11h_vnd")
        let nightShift8hVnd = try requireNullableVndString(obj, "night_shift_8h_vnd")
        let nightShift11hVnd = try requireNullableVndString(obj, "night_shift_11h_vnd")
        let sundayDay11hVnd = try requireNullableVndString(obj, "sunday_day_11h_vnd")
        let sundayNight11hVnd = try requireNullableVndString(obj, "sunday_night_11h_vnd")
        let holidayDay11hVnd = try requireNullableVndString(obj, "holiday_day_11h_vnd")
        let holidayNight11hVnd = try requireNullableVndString(obj, "holiday_night_11h_vnd")
        let ppeProvided = try requireBoolean(obj, "ppe_provided")
        let ppeDetails = try requireNullableNonEmptyString(obj, "ppe_details")
        let otherBenefits = try requireNullableNonEmptyString(obj, "other_benefits")

        return RecruitmentPostCompensationSection(
            baseSalaryVnd: baseSalaryVnd,
            baseSalaryConditions: baseSalaryConditions,
            attendanceBonusVnd: attendanceBonusVnd,
            attendanceBonusConditions: attendanceBonusConditions,
            livingAllowanceVnd: livingAllowanceVnd,
            livingAllowanceConditions: livingAllowanceConditions,
            seniorityAllowanceVnd: seniorityAllowanceVnd,
            seniorityAllowanceConditions: seniorityAllowanceConditions,
            eyesightAllowanceVnd: eyesightAllowanceVnd,
            eyesightAllowanceConditions: eyesightAllowanceConditions,
            otherAllowanceText: otherAllowanceText,
            averageIncomeMinVnd: averageIncomeMinVnd,
            averageIncomeMaxVnd: averageIncomeMaxVnd,
            salaryPaymentSchedule: salaryPaymentSchedule,
            salaryAdvanceAvailable: salaryAdvanceAvailable,
            salaryAdvanceAmountVnd: salaryAdvanceAmountVnd,
            salaryAdvanceSchedule: salaryAdvanceSchedule,
            weeklySalaryAvailable: weeklySalaryAvailable,
            weeklySalaryPaymentSchedule: weeklySalaryPaymentSchedule,
            dayShift8hVnd: dayShift8hVnd,
            dayShift11hVnd: dayShift11hVnd,
            nightShift8hVnd: nightShift8hVnd,
            nightShift11hVnd: nightShift11hVnd,
            sundayDay11hVnd: sundayDay11hVnd,
            sundayNight11hVnd: sundayNight11hVnd,
            holidayDay11hVnd: holidayDay11hVnd,
            holidayNight11hVnd: holidayNight11hVnd,
            ppeProvided: ppeProvided,
            ppeDetails: ppeDetails,
            otherBenefits: otherBenefits
        )
    }

    public static func parseDocumentsSection(_ obj: [String: Any]) throws -> RecruitmentPostDocumentsSection {
        try requireExactKeys(obj, documentsKeys, label: "documents")
        let requireOriginalCccdAndCopy = try requireBoolean(obj, "require_original_cccd_and_copy")
        let requireCertifiedResume = try requireBoolean(obj, "require_certified_resume")
        let requireHealthCertificateWithin6Months = try requireBoolean(obj, "require_health_certificate_within_6_months")
        let requirePhoto3x4 = try requireBoolean(obj, "require_photo_3x4")
        let requireDegreeOrCertificate = try requireBoolean(obj, "require_degree_or_certificate")
        let requireSocialInsuranceBook = try requireBoolean(obj, "require_social_insurance_book")
        let requireOtherDocuments = try requireBoolean(obj, "require_other_documents")
        let otherDocumentsText = try requireNullableNonEmptyString(obj, "other_documents_text")

        if requireOtherDocuments && otherDocumentsText == nil {
            throw RecruitmentPostContractError.invalidContract("require_other_documents=true nhưng thiếu other_documents_text.")
        }
        if !requireOtherDocuments && otherDocumentsText != nil {
            throw RecruitmentPostContractError.invalidContract("require_other_documents=false nhưng other_documents_text khác null.")
        }

        return RecruitmentPostDocumentsSection(
            requireOriginalCccdAndCopy: requireOriginalCccdAndCopy,
            requireCertifiedResume: requireCertifiedResume,
            requireHealthCertificateWithin6Months: requireHealthCertificateWithin6Months,
            requirePhoto3x4: requirePhoto3x4,
            requireDegreeOrCertificate: requireDegreeOrCertificate,
            requireSocialInsuranceBook: requireSocialInsuranceBook,
            requireOtherDocuments: requireOtherDocuments,
            otherDocumentsText: otherDocumentsText
        )
    }

    private static func requireExactKeys(_ obj: [String: Any], _ expectedKeys: Set<String>, label: String) throws {
        let actualKeys = Set(obj.keys)
        if !expectedKeys.isSubset(of: actualKeys) {
            throw RecruitmentPostContractError.invalidContract("Cấu trúc \(label) không khớp contract.")
        }
    }

    private static func requireNonEmptyString(_ obj: [String: Any], _ key: String) throws -> String {
        guard let raw = obj[key], !(raw is NSNull) else {
            throw RecruitmentPostContractError.invalidContract("Thiếu trường chuỗi bắt buộc \(key).")
        }
        guard let str = raw as? String else {
            throw RecruitmentPostContractError.invalidContract("Trường \(key) phải là String.")
        }
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            throw RecruitmentPostContractError.invalidContract("Trường \(key) không được rỗng.")
        }
        return trimmed
    }

    public static func requireOptionalString(_ obj: [String: Any], _ key: String) -> String? {
        obj.optNullableString(key)
    }

    private static func requireNullableNonEmptyString(_ obj: [String: Any], _ key: String) throws -> String? {
        guard let raw = obj[key] else {
            throw RecruitmentPostContractError.invalidContract("Thiếu trường \(key).")
        }
        if raw is NSNull {
            return nil
        }
        guard let str = raw as? String else {
            throw RecruitmentPostContractError.invalidContract("Trường \(key) phải là String hoặc null.")
        }
        let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return nil
        }
        return trimmed
    }

    private static func requireProjectId(_ obj: [String: Any], _ key: String) throws -> String {
        let value = try requireNonEmptyString(obj, key)
        guard matchesRegex(value, projectIdRegex) else {
            throw RecruitmentPostContractError.invalidContract("Trường \(key) không đúng định dạng project_id.")
        }
        return value
    }

    private static func requireUuid(_ obj: [String: Any], _ key: String) throws -> String {
        let value = try requireNonEmptyString(obj, key)
        guard matchesRegex(value, uuidRegex) else {
            throw RecruitmentPostContractError.invalidContract("Trường \(key) không đúng định dạng UUID.")
        }
        return value.lowercased()
    }

    private static func requireIsoTimestamp(_ obj: [String: Any], _ key: String) throws -> String {
        let value = try requireNonEmptyString(obj, key)
        guard matchesRegex(value, isoTimestampRegex) else {
            throw RecruitmentPostContractError.invalidContract("Trường \(key) không đúng định dạng thời gian ISO.")
        }
        return value
    }

    private static func requireBoolean(_ obj: [String: Any], _ key: String) throws -> Bool {
        guard let raw = obj[key], !(raw is NSNull) else {
            throw RecruitmentPostContractError.invalidContract("Thiếu trường boolean \(key).")
        }
        if let num = raw as? NSNumber, CFGetTypeID(num) == CFBooleanGetTypeID() {
            return num.boolValue
        }
        if let boolVal = raw as? Bool {
            return boolVal
        }
        throw RecruitmentPostContractError.invalidContract("Trường \(key) phải là kiểu Bool.")
    }

    private static func requirePositiveInt(_ obj: [String: Any], _ key: String, min: Int, max: Int) throws -> Int {
        guard let val = try requireNullableInt(obj, key, min: min, max: max) else {
            throw RecruitmentPostContractError.invalidContract("Trường \(key) không được null.")
        }
        return val
    }

    private static func requireNullableInt(_ obj: [String: Any], _ key: String, min: Int, max: Int) throws -> Int? {
        guard let raw = obj[key] else {
            throw RecruitmentPostContractError.invalidContract("Thiếu trường \(key).")
        }
        if raw is NSNull {
            return nil
        }
        if let num = raw as? NSNumber {
            if CFGetTypeID(num) == CFBooleanGetTypeID() {
                throw RecruitmentPostContractError.invalidContract("Trường \(key) phải là số nguyên, không phải Bool.")
            }
            let doubleVal = num.doubleValue
            if !doubleVal.isFinite || floor(doubleVal) != doubleVal {
                throw RecruitmentPostContractError.invalidContract("Trường \(key) phải là số nguyên.")
            }
            let intVal = num.intValue
            if intVal < min || intVal > max {
                throw RecruitmentPostContractError.invalidContract("Trường \(key) nằm ngoài khoảng [\(min), \(max)].")
            }
            return intVal
        }
        throw RecruitmentPostContractError.invalidContract("Trường \(key) phải là số nguyên.")
    }

    private static func requireNullableVndString(_ obj: [String: Any], _ key: String) throws -> String? {
        guard let str = try requireNullableNonEmptyString(obj, key) else {
            return nil
        }
        guard str.count <= 16,
              matchesRegex(str, vndStringRegex),
              compareCanonicalVndStrings(str, maxSafeVndString) <= 0 else {
            throw RecruitmentPostContractError.invalidContract("Trường tiền tệ \(key) không hợp lệ.")
        }
        return str
    }

    private static func compareCanonicalVndStrings(_ a: String, _ b: String) -> Int {
        if a.count != b.count {
            return a.count < b.count ? -1 : 1
        }
        if a == b { return 0 }
        return a < b ? -1 : 1
    }

    private static func matchesRegex(_ text: String, _ regex: NSRegularExpression) -> Bool {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.firstMatch(in: text, options: [], range: range) != nil
    }
}

public final class RecruitmentPostService: @unchecked Sendable {
    public static let shared = RecruitmentPostService(httpClient: MiniBiRepository.shared.httpClient)

    private let httpClient: BackendHttpClient

    public init(httpClient: BackendHttpClient) {
        self.httpClient = httpClient
    }

    public func listRecruitmentPosts(
        pageSize: Int = RecruitmentPostContract.defaultPageSize,
        cursor: String? = nil,
        snapshotToken: String? = nil,
        industrialParkId: String? = nil,
        laborTypeKey: String? = nil,
        includeFacets: Bool = true
    ) async -> MiniBiApiResult<RecruitmentPostListResult> {
        let path = RecruitmentPostContract.buildListPath(
            pageSize: pageSize,
            cursor: cursor,
            snapshotToken: snapshotToken,
            industrialParkId: industrialParkId,
            laborTypeKey: laborTypeKey,
            includeFacets: includeFacets
        )
        let response = await httpClient.request(method: "GET", path: path)
        guard response.isSuccess, let root = response.jsonObject else {
            let code = response.errorCode
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode(code),
                httpStatus: response.statusCode > 0 ? response.statusCode : nil,
                errorCode: code
            )
        }
        do {
            let parsed = try RecruitmentPostContract.parseListEnvelope(root)
            return .success(parsed, statusCode: response.statusCode)
        } catch {
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_UNAVAILABLE"),
                httpStatus: response.statusCode,
                errorCode: "RECRUITMENT_POST_UNAVAILABLE"
            )
        }
    }

    public func getRecruitmentPostDetail(briefId: String) async -> MiniBiApiResult<RecruitmentPostItem> {
        let cleanBriefId = briefId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanBriefId.isEmpty else {
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_INPUT_INVALID"),
                httpStatus: 400,
                errorCode: "RECRUITMENT_POST_INPUT_INVALID"
            )
        }
        let path = RecruitmentPostContract.buildDetailPath(briefId: cleanBriefId)
        let response = await httpClient.request(method: "GET", path: path)
        guard response.isSuccess, let root = response.jsonObject else {
            let code = response.errorCode
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode(code),
                httpStatus: response.statusCode > 0 ? response.statusCode : nil,
                errorCode: code
            )
        }
        do {
            let parsed = try RecruitmentPostContract.parseDetailEnvelope(root)
            return .success(parsed, statusCode: response.statusCode)
        } catch {
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_UNAVAILABLE"),
                httpStatus: response.statusCode,
                errorCode: "RECRUITMENT_POST_UNAVAILABLE"
            )
        }
    }

    public func getContext() async -> MiniBiApiResult<RecruitmentPostContext> {
        var response = await httpClient.request(
            method: "GET",
            path: RecruitmentPostContract.buildContextPath(includeActorPhone: true)
        )
        let normalizedCode = response.errorCode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if response.statusCode == 400 && normalizedCode == "RECRUITMENT_POST_INPUT_INVALID" {
            response = await httpClient.request(
                method: "GET",
                path: RecruitmentPostContract.buildContextPath(includeActorPhone: false)
            )
        }
        guard response.isSuccess, let root = response.jsonObject else {
            let code = response.errorCode
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode(code),
                httpStatus: response.statusCode > 0 ? response.statusCode : nil,
                errorCode: code
            )
        }
        do {
            let parsed = try RecruitmentPostContract.parseContextEnvelope(root)
            return .success(parsed, statusCode: response.statusCode)
        } catch {
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_UNAVAILABLE"),
                httpStatus: response.statusCode,
                errorCode: "RECRUITMENT_POST_UNAVAILABLE"
            )
        }
    }

    public func listMyRecruitmentPosts(
        pageSize: Int = RecruitmentPostContract.defaultPageSize,
        cursor: String? = nil,
        snapshotToken: String? = nil
    ) async -> MiniBiApiResult<RecruitmentPostListResult> {
        let path = RecruitmentPostContract.buildMineListPath(
            pageSize: pageSize,
            cursor: cursor,
            snapshotToken: snapshotToken
        )
        let response = await httpClient.request(method: "GET", path: path)
        guard response.isSuccess, let root = response.jsonObject else {
            let code = response.errorCode
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode(code),
                httpStatus: response.statusCode > 0 ? response.statusCode : nil,
                errorCode: code
            )
        }
        do {
            let parsed = try RecruitmentPostContract.parseListEnvelope(root, allowWithdrawn: true)
            return .success(parsed, statusCode: response.statusCode)
        } catch {
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_UNAVAILABLE"),
                httpStatus: response.statusCode,
                errorCode: "RECRUITMENT_POST_UNAVAILABLE"
            )
        }
    }

    public func createRecruitmentPost(
        projectId: String,
        industrialParkId: String,
        content: RecruitmentPostContentDraft,
        idempotencyKey: String
    ) async -> MiniBiApiResult<RecruitmentPostMutationResult> {
        let cleanKey = idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanKey.isEmpty else {
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_IDEMPOTENCY_INVALID"),
                httpStatus: 400,
                errorCode: "RECRUITMENT_POST_IDEMPOTENCY_INVALID"
            )
        }
        let body = RecruitmentPostContract.buildCreateBody(
            projectId: projectId,
            industrialParkId: industrialParkId,
            content: content
        )
        let response = await httpClient.request(
            method: "POST",
            path: "/api/recruitment-posts",
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": cleanKey]
        )
        return parseMutationResponse(response)
    }

    public func updateRecruitmentPost(
        briefId: String,
        expectedVersion: Int,
        content: RecruitmentPostContentDraft,
        idempotencyKey: String
    ) async -> MiniBiApiResult<RecruitmentPostMutationResult> {
        let cleanBriefId = briefId.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanKey = idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanBriefId.isEmpty, expectedVersion >= 1 else {
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_INPUT_INVALID"),
                httpStatus: 400,
                errorCode: "RECRUITMENT_POST_INPUT_INVALID"
            )
        }
        guard !cleanKey.isEmpty else {
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_IDEMPOTENCY_INVALID"),
                httpStatus: 400,
                errorCode: "RECRUITMENT_POST_IDEMPOTENCY_INVALID"
            )
        }
        let body = RecruitmentPostContract.buildUpdateBody(
            expectedVersion: expectedVersion,
            content: content
        )
        let response = await httpClient.request(
            method: "PATCH",
            path: RecruitmentPostContract.buildDetailPath(briefId: cleanBriefId),
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": cleanKey]
        )
        return parseMutationResponse(response)
    }

    public func withdrawRecruitmentPost(
        briefId: String,
        expectedVersion: Int,
        idempotencyKey: String
    ) async -> MiniBiApiResult<RecruitmentPostMutationResult> {
        let cleanBriefId = briefId.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanKey = idempotencyKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !cleanBriefId.isEmpty, expectedVersion >= 1 else {
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_INPUT_INVALID"),
                httpStatus: 400,
                errorCode: "RECRUITMENT_POST_INPUT_INVALID"
            )
        }
        guard !cleanKey.isEmpty else {
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_IDEMPOTENCY_INVALID"),
                httpStatus: 400,
                errorCode: "RECRUITMENT_POST_IDEMPOTENCY_INVALID"
            )
        }
        let body = RecruitmentPostContract.buildWithdrawBody(expectedVersion: expectedVersion)
        let response = await httpClient.request(
            method: "POST",
            path: RecruitmentPostContract.buildWithdrawPath(briefId: cleanBriefId),
            jsonBody: body,
            additionalHeaders: ["Idempotency-Key": cleanKey]
        )
        return parseMutationResponse(response)
    }

    private func parseMutationResponse(
        _ response: BackendHttpResponse
    ) -> MiniBiApiResult<RecruitmentPostMutationResult> {
        guard response.isSuccess, let root = response.jsonObject else {
            let code = response.errorCode
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode(code),
                httpStatus: response.statusCode > 0 ? response.statusCode : nil,
                errorCode: code
            )
        }
        do {
            let parsed = try RecruitmentPostContract.parseMutationEnvelope(root)
            return .success(parsed, statusCode: response.statusCode)
        } catch {
            return .failure(
                message: RecruitmentPostContract.errorMessageForCode("RECRUITMENT_POST_UNAVAILABLE"),
                httpStatus: response.statusCode,
                errorCode: "RECRUITMENT_POST_UNAVAILABLE"
            )
        }
    }
}
